// movement and work. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { CAP, HOSPITAL, OFF_MAP, XS, clamp, pick, rnd, shuffle } from './configuration.js';
import { TRENCH_PATHS } from './sprite-definitions.js';
import { rifleCratePositions, tLen } from './terrain-art.js';
import { mk } from './initial-state.js';
import { byId, crewAll, inT, isRain, linkState, msg, owner, stockLine, tn } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { hospitalPath, queueHospitalEvac, routePoint } from './casualties-and-rotation.js';
import { assaultEdgeX, assaultSoldierPosition } from './assaults.js';
import { raidX } from './enemy-actions.js';
import { mwRouteHp } from './routes-and-hospital.js';

export let TRENCH_POINTS, IDLE_NAMES, standingCache, BILLET_ROWS;

// ---------- movement ----------

export function trenchRoutePoints(t, y1, y2, lane = 0) {
  const steps = Math.max(1, Math.ceil(Math.abs(y2 - y1) / 14)),
    points = [];
  for (let i = 1; i <= steps; i++) {
    const p = i / steps,
      y = y1 + (y2 - y1) * p;
    points.push({
      x: trenchXAt(t, y) + lane,
      y
    });
  }
  return points;
}

export function connectionTravelPoints(from, to, kind) {
  const top = kind === 'top',
    friendly = from <= 2 && to <= 2,
    enemy = from >= 3 && to >= 3;
  if (!friendly && !enemy) {
    const y = top ? 80 : 470;
    const points = [{
      x: trenchXAt(2, y),
      y
    }, {
      x: 365,
      y: y - 16
    }, {
      x: 405,
      y
    }, {
      x: 465,
      y
    }, {
      x: 505,
      y: y - 16
    }, {
      x: 545,
      y
    }, {
      x: 605,
      y
    }, {
      x: 645,
      y: y - 16
    }, {
      x: trenchXAt(3, y),
      y
    }];
    return from < to ? points : points.reverse();
  }
  const order = friendly ? [0, 1, 2] : [5, 4, 3],
    sign = friendly ? 1 : -1,
    edge = friendly ? 65 : 935,
    normalY = top ? 80 : 470,
    frontY = normalY;
  const pts = [{
      x: trenchXAt(order[0], normalY),
      y: normalY
    }, {
      x: edge + sign * 40,
      y: top ? 64 : 454
    }, {
      x: edge + sign * 80,
      y: normalY
    }, {
      x: trenchXAt(order[1], normalY),
      y: normalY
    }, {
      x: edge + sign * 180,
      y: top ? 64 : 454
    }, {
      x: edge + sign * 220,
      y: normalY
    }, {
      x: trenchXAt(order[2], normalY),
      y: normalY
    }, {
      x: trenchXAt(order[2], frontY),
      y: frontY
    }],
    index = t => order.indexOf(t) === 0 ? 0 : order.indexOf(t) === 1 ? 3 : 7,
    start = index(from),
    end = index(to);
  return start < end ? pts.slice(start, end + 1) : pts.slice(end, start + 1).reverse();
}

export function makeMoveRoute(start, end, from, to, slot) {
  const build = kind => {
    const connection = connectionTravelPoints(from, to, kind),
      entry = connection[0],
      exit = connection.at(-1),
      pts = [{
        x: start.x,
        y: start.y
      }],
      push = p => {
        const last = pts.at(-1);
        if (Math.hypot(last.x - p.x, last.y - p.y) > .01) pts.push({
          x: p.x,
          y: p.y
        });
      };
    // Join the actual communication-trench centreline once, without stepping back to a nominal trench X.
    for (const p of trenchRoutePoints(from, start.y, entry.y)) push(p);
    for (const p of connection) push(p);
    for (const p of trenchRoutePoints(to, exit.y, end.y)) push(p);
    push(end);
    let total = 0;
    for (let i = 1; i < pts.length; i++) total += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y);
    return {
      pts,
      total,
      connection: kind
    };
  };
  const top = build('top'),
    bottom = build('bottom');
  return top.total <= bottom.total ? top : bottom;
}

export function startMove(ids, from, to, side) {
  const candidates = ids.map(byId).filter(s => s && s.alive && s.side === side && s.t === from && s.role === 'line'),
    dest = to;
  if (!candidates.length || dest === from || dest < 0 || dest > 5 || Math.abs(dest - from) !== 1 || owner(dest) !== side) {
    if (side === 0) toast('Choose available riflemen and an adjacent friendly line.');
    return 0;
  }
  if (linkState(Math.min(from, dest)) === 'cut') {
    if (side === 0) toast('That connection is cut. Repair it before moving.');
    return 0;
  }
  for (const x of G.men) if (x.alive && x.t === dest && !OFF_MAP.includes(x.role) && x.role !== 'mg') ensureWaitingSpot(x);
  const incoming = G.moves.filter(m => !m.done && m.to === dest).reduce((n, m) => n + m.ids.length, 0),
    room = Math.max(0, CAP - inT(dest, side).length - incoming),
    men = [],
    routes = [],
    homes = [],
    stops = [];
  for (const s of candidates) {
    const home = ensureWaitingSpot(s);
    if (!home) continue;
    const start = posOf(s),
      crates = stockLine(dest, side) ? rifleCratePositions(dest) : [],
      preferred = crates.length ? crates.reduce((a, b) => Math.abs(start.y - a.y) <= Math.abs(start.y - b.y) ? a : b) : {
        y: start.y
      },
      stop = men.length < room ? chooseWaitingSpot(dest, preferred, s.id, stops) : null;
    if (!stop) continue;
    men.push(s);
    homes.push(home);
    stops.push({
      ...stop
    });
    routes.push(makeMoveRoute(start, stop, from, dest, men.length - 1));
  }
  if (!men.length) {
    if (side === 0) {
      msg('Destination trench is full or has no free billets. The soldiers remain at their original waiting spots.');
      toast('Trench full — soldiers stay in place');
    }
    return 0;
  }
  if (side === 0 && men.length < candidates.length) {
    const note = `Only ${men.length} of ${candidates.length} selected soldiers can move; the destination has room for ${men.length}. The rest remain in ${tn(from)}.`;
    msg(note);
    toast(note);
  }
  const weather = (isRain() ? 1.5 : 1) * (1 + .6 * Math.max(G.trenches[from].water || 0, G.trenches[dest].water || 0) / 100) * (men.some(s => s.wounded || s.fat >= 70) ? 1.7 : 1) * (men.some(s => s.wounded && s.severe) ? 1.5 : 1),
    dur = Math.max(16, ...routes.map(route => route.total / 24 * (route.penalty || 1) * weather));
  men.forEach((s, j) => {
    s.role = 'move';
    s.job = null;
    s.idle = null;
    s.localWalk = null;
    s.walkTarget = null;
    s.moveTarget = {
      ...stops[j]
    };
    s.resupplyTarget = null;
    s.arrivalStand = null;
  });
  G.moves.push({
    ids: men.map(s => s.id),
    from,
    to: dest,
    side,
    age: 0,
    dur,
    routes,
    routeIds: men.map(s => s.id),
    homeSpots: homes,
    targetSpots: stops
  });
  return men.length;
}

export function movePos(m, j) {
  const route = m.routes?.[j];
  if (!route?.pts?.length) {
    const p = Math.min(1, m.age / m.dur),
      x0 = XS[m.from],
      x1 = XS[m.to];
    let x, y;
    if (p < .15) {
      x = x0;
      y = 414 + 56 * p / .15;
    } else if (p < .85) {
      x = x0 + (x1 - x0) * (p - .15) / .7;
      y = 470;
    } else {
      x = x1;
      y = 470 - 56 * (p - .85) / .15;
    }
    return {
      x: x + j % 2 * 7,
      y: y + Math.floor(j / 2) * 2
    };
  }
  let left = route.total * Math.min(1, m.age / m.dur);
  for (let i = 1; i < route.pts.length; i++) {
    const a = route.pts[i - 1],
      b = route.pts[i],
      len = Math.hypot(b.x - a.x, b.y - a.y);
    if (left <= len || i === route.pts.length - 1) {
      const p = len ? Math.min(1, left / len) : 1;
      return {
        x: a.x + (b.x - a.x) * p,
        y: a.y + (b.y - a.y) * p
      };
    }
    left -= len;
  }
  return route.pts[route.pts.length - 1];
}

export function rows() {
  const R = new Map(),
    n = {};
  for (const s of G.men) {
    if (!s.alive || s.role === 'mg' || OFF_MAP.includes(s.role) || s.role === 'work' && s.job && s.job.type === 'link') continue;
    const k = s.side + ':' + s.t;
    n[k] = n[k] || 0;
    R.set(s.id, n[k]++);
  }
  return R;
}

export function trenchXAt(t, y) {
  const pts = TRENCH_POINTS[t] || [],
    v = clamp(y, 80, 470);
  for (let i = 1; i < pts.length; i++) if (v <= pts[i].y) {
    const a = pts[i - 1],
      b = pts[i],
      p = (v - a.y) / (b.y - a.y || 1);
    return a.x + (b.x - a.x) * p;
  }
  return pts.at(-1)?.x ?? XS[t];
}

export function baseLinePos(s, R) {
  return {
    ...(ensureWaitingSpot(s) || trenchBillet(s.t, 258)),
    walk: false
  };
}

export function trenchLifeDanger(s) {
  if (!G || G.result || s.role !== 'line' || G.selection.includes(s.id) || G.standTo && s.t === G.F || G.attackPending || G.raid || G.assault[0] || G.assault[1]) return true;
  if (G.trenches[s.t]?.supp > 0) return true;
  if (G.gas.some(c => Math.abs(c.x - XS[s.t]) < 105)) return true;
  if (G.shells.some(sh => Math.abs(sh.tx - XS[s.t]) < 65)) return true;
  return false;
}

export function visibleIdle(s) {
  const a = s?.idle;
  return a && G.seconds >= a.start && G.seconds < a.end && !trenchLifeDanger(s) ? a : null;
}

export function idlePosition(s, a, R) {
  const dir = s.side === 0 ? 1 : -1;
  if (a.kind === 'walk') {
    const p = clamp((G.seconds - a.start) / (a.end - a.start), 0, 1),
      travel = p < .38 ? p / .38 : p < .68 ? 1 : (1 - p) / .32,
      e = travel * travel * (3 - 2 * travel),
      y = a.y0 + (a.y1 - a.y0) * e,
      moving = p < .38 || p > .68;
    return {
      x: trenchXAt(s.t, y) + dir * (a.lane || 0),
      y,
      walk: moving,
      flip: p > .68
    };
  }
  const spot = baseLinePos(s, R);
  return {
    ...spot,
    flip: !!a.flip
  };
}

export function setIdle(s, kind, dur, data = {}) {
  s.idle = {
    kind,
    start: G.seconds,
    end: G.seconds + dur,
    ...data
  };
  s.idleNext = s.idle.end + rnd(8, 28);
}

export function clearTrenchIdle(s, delay = true) {
  s.idle = null;
  if (delay) s.idleNext = G.seconds + rnd(8, 28);
}

export function updateTrenchLife(step) {
  G.lifeClock = Math.max(0, (G.lifeClock || 0) - step);
  for (const s of G.men) if (s.idle && (s.role !== 'line' || trenchLifeDanger(s) || G.seconds >= s.idle.end)) clearTrenchIdle(s);
  if (G.lifeClock > 0) return;
  G.lifeClock = rnd(4, 7);
  for (let t = 0; t <= G.F; t++) {
    const safe = inT(t, 0).filter(s => s.role === 'line' && !s.wounded && !s.localWalk && !s.resupplyTarget && !trenchLifeDanger(s) && G.seconds >= (s.idleNext || 0));
    for (const s of shuffle(safe).slice(0, 2)) {
      const p = baseLinePos(s);
      if (Math.random() < .55) setIdle(s, 'smoke', rnd(16, 32), {
        y: p.y,
        lane: 0
      });else {
        const options = trenchWaitingSpots(t).filter(q => Math.abs(q.y - p.y) >= 40 && !reservedWaitingSpots(t).some(r => standingOverlap(q, r)));
        if (options.length) beginWaitingSpotWalk(s, pick(options));else s.idleNext = G.seconds + rnd(15, 35);
      }
    }
  }
}

export function posOf(s, R) {
  if (s.role === 'rotation') {
    const trip = G.rotation?.trips.find(trip => trip.id === s.id);
    if (trip) return {
      ...routePoint(trip.route.pts, trip.age / trip.duration),
      flip: trip.to < trip.from === (s.side === 0)
    };
  }
  const dir = s.side === 0 ? 1 : -1;
  const stage = G.attackPending ? G.attackStage : null,
    stageIndex = stage?.ids?.indexOf(s.id) ?? -1;
  if (stageIndex >= 0 && s.alive && !s.wounded && (s.role === 'line' || s.role === 'assaultAssembly')) {
    const from = stage.starts[s.id] || s.fixedSpot || baseLinePos(s, R),
      y = from.y,
      x = assaultEdgeX(stage.from, from, dir),
      p = clamp(stage.age / stage.dur, 0, 1);
    return {
      x: from.x + (x - from.x) * p,
      y,
      walk: p < 1 && Math.abs(x - from.x) > .1,
      flip: false
    };
  }
  if (s.role === 'line' && s.localWalk) {
    const w = s.localWalk,
      p = routePoint(w.pts, w.age / w.dur);
    return {
      ...p,
      walk: true,
      flip: s.walkTarget.y < w.pts[0].y
    };
  }
  if (s.wounded && s.injury && !s.rescuedBy) return {
    x: s.injury.x,
    y: s.injury.y
  };
  if (s.role === 'medic' || s.role === 'hospital') {
    const run = G.hospitalRuns.find(r => r.medic === s.id || r.patient === s.id);
    if (run) {
      const q = run.phase === 'in' ? hospitalPath(run, run.progress) : run.phase === 'out' ? hospitalPath(run, run.progress) : hospitalWaitingSpot(s);
      return run.patient === s.id ? {
        x: q.x - 7,
        y: q.y + 6,
        walk: q.walk,
        flip: q.flip
      } : {
        x: q.x,
        y: q.y,
        walk: q.walk,
        flip: q.flip
      };
    }
    if (s.role === 'hospital') return hospitalWaitingSpot(s);
  }
  if (s.rescuedBy) {
    const carrier = byId(s.rescuedBy);
    if (carrier) {
      const p = posOf(carrier, R);
      return {
        x: p.x - 9,
        y: p.y + 8,
        walk: true,
        flip: p.flip
      };
    }
  }
  if (s.role === 'raid' && s.side === 1 && G.eraid) {
    const r = G.eraid,
      f = G.flare,
      lit = !!(f && f.lit);
    return {
      x: raidX(r),
      y: 170 + (r.slot[s.id] || 0) * 62,
      walk: r.phase !== 'work' && !lit,
      flip: r.phase === 'back'
    };
  }
  if (s.role === 'raid' && s.side === 0 && G.raid) {
    const r = G.raid;
    return {
      x: XS[r.from] + (XS[r.to] - XS[r.from]) * r.pos,
      y: 190 + (r.slot[s.id] || 0) * 42,
      walk: !r.frozen && r.phase !== 'work',
      flip: r.phase === 'back'
    };
  }
  if (s.role === 'rescue') {
    const r = G.rescues.find(r => r.bearer === s.id);
    if (r) return {
      x: r.x,
      y: r.y,
      walk: true,
      flip: r.phase === 'back'
    };
  }
  if (s.role === 'retreat') {
    const r = G.retreats?.find(r => r.id === s.id);
    if (r) return {
      ...routePoint(r.path, r.age / r.duration),
      walk: true,
      flip: true
    };
  }
  if (s.role === 'assault') {
    const a = G.assault[s.side];
    if (a) {
      const coverPhase = (a.elapsed || 0) + s.id * 2.31 + s.side * 1.1,
        cover = !a.engaged && !a.returning && coverPhase % 11 > 7.5 && coverPhase % 11 < 9.2,
        position = assaultSoldierPosition(a, s);
      return {
        ...position,
        walk: a.engaged ? !!position.walk : !cover,
        cover,
        flip: a.returning
      };
    }
  }
  if (s.role === 'move') {
    const m = G.moves.find(m => m.ids.includes(s.id));
    if (m) {
      const p = movePos(m, (m.routeIds || m.ids).indexOf(s.id));
      return {
        x: p.x,
        y: p.y,
        walk: true,
        flip: m.to < m.from === (s.side === 0)
      };
    }
  }
  if (s.role === 'mg') return machineGunCrewSpot(s);
  if (s.role === 'work' && s.workTravel) {
    const p = workTravelPosition(s);
    if (p) return p;
  }
  if (s.role === 'line') {
    const fight = G.assault[1 - s.side];
    if (fight?.engaged && fight.to === s.t && !s.wounded) {
      const base = baseLinePos(s, R),
        phase = (fight.engageTime + s.id * .83) % 5.8,
        step = phase < 1.8 ? Math.sin(phase / 1.8 * Math.PI) : 0;
      return {
        x: base.x + (s.side === 0 ? -5 : 5) + step * (s.side === 0 ? 2 : -2),
        y: base.y + step * 5,
        walk: phase < 1.8,
        flip: false
      };
    }
    const a = visibleIdle(s);
    if (a) return idlePosition(s, a, R);
  }
  return baseLinePos(s, R);
}

// Each soldier owns a fixed standing place. Travellers reserve both ends until arrival.

export function standingOverlap(a, b) {
  return Math.abs(a.x - b.x) < 24 && Math.abs(a.y - b.y) < 35;
}

export function trenchBillet(t, y) {
  return {
    t,
    x: trenchXAt(t, y),
    y
  };
}

export function billetClearOfCrates(spot, t) {
  return !stockLine(t) || rifleCratePositions(t).every(crate => Math.abs(spot.x - crate.x) >= 20 || Math.abs(spot.y - crate.y) >= 28);
}

export function trenchWaitingSpots(t) {
  return BILLET_ROWS.map(y => trenchBillet(t, y)).filter(spot => billetClearOfCrates(spot, t));
}

export function validTrenchBillet(spot, t) {
  return spot?.t === t && BILLET_ROWS.includes(spot.y) && Math.abs(spot.x - trenchXAt(t, spot.y)) < .01 && billetClearOfCrates(spot, t);
}

export function machineGunCrewSpot(s) {
  return trenchBillet(s.t, 258 + 35 * Math.max(0, crewAll(s.t).indexOf(s)));
}

export function reservedWaitingSpots(t, exceptId = 0) {
  const exceptIds = Array.isArray(exceptId) ? new Set(exceptId) : new Set([exceptId]),
    reserved = [];
  for (const soldier of G.men) {
    if (!soldier.alive || exceptIds.has(soldier.id) || soldier.side !== owner(t)) continue;
    if (soldier.role === 'mg') {
      if (soldier.t === t && soldier.side === owner(t)) reserved.push(machineGunCrewSpot(soldier));
      continue;
    }
    for (const spot of [soldier.fixedSpot, soldier.walkTarget, soldier.moveTarget, soldier.role === 'work' && soldier.workTravel?.phase !== 'back' ? soldier.workTravel?.site : null]) if (validTrenchBillet(spot, t)) reserved.push(spot);
  }
  for (const run of G.hospitalRuns || []) if (!exceptIds.has(run.patient) && run.phase === 'out' && run.from === t && validTrenchBillet(run.destination, t)) reserved.push(run.destination);
  return reserved;
}

export function chooseWaitingSpot(t, preferred, exceptId = 0, extra = []) {
  const used = reservedWaitingSpots(t, exceptId).concat(extra);
  return trenchWaitingSpots(t).sort((a, b) => Math.abs(a.y - preferred.y) - Math.abs(b.y - preferred.y)).find(spot => !used.some(other => standingOverlap(spot, other))) || null;
}

export function queueSurplus(ids, reason = 'The friendly trenches are at capacity') {
  if (!ids.length) return;
  G.surplusOffer ??= {
    ids: [],
    reason
  };
  for (const id of ids) if (!G.surplusOffer.ids.includes(id)) G.surplusOffer.ids.push(id);
  G.surplusOffer.reason = reason;
}

export function clearBilletMovement(s) {
  s.idle = null;
  s.walkTarget = null;
  s.localWalk = null;
  s.moveTarget = null;
  s.arrivalStand = null;
  s.resupplyTarget = null;
}

export function placeInFriendlyTrench(s, from = s.t, preferred = s.fixedSpot || {
  y: 258
}) {
  if (G.F < 0) return false;
  const origin = clamp(from, 0, G.F);
  const trenches = Array.from({
    length: G.F + 1
  }, (_, t) => t).sort((a, b) => Math.abs(a - origin) - Math.abs(b - origin));
  for (const t of trenches) {
    let reachable = true;
    for (let link = Math.min(origin, t); link < Math.max(origin, t); link++) {
      if (linkState(link) === 'cut') {
        reachable = false;
        break;
      }
    }
    if (!reachable) continue;
    const spot = chooseWaitingSpot(t, preferred, s.id);
    if (!spot) continue;
    if (s.t !== t || s.role === 'reserve') {
      s.role = 'line';
      s.job = null;
    }
    s.t = t;
    s.fixedSpot = spot;
    s.rearWait = false;
    return true;
  }
  return false;
}

export function holdForOfficers(s) {
  s.reserveOrigin = s.t;
  clearBilletMovement(s);
  s.fixedSpot = null;
  s.rearWait = false;
  s.role = 'reserve';
  s.t = -1;
  s.job = null;
  G.selection = G.selection.filter(id => id !== s.id);
}

export function settleFriendlyBillets(reason) {
  if (G.F < 0) return;
  const occupied = new Set();
  for (let t = 0; t <= G.F; t++) {
    for (const gunner of G.men.filter(s => s.alive && s.side === 0 && s.t === t && s.role === 'mg')) occupied.add(t + ':' + machineGunCrewSpot(gunner).y);
  }
  const unseated = [];
  for (const soldier of G.men) {
    if (!soldier.alive || soldier.side !== 0 || OFF_MAP.includes(soldier.role) || soldier.role === 'mg') continue;
    const spot = soldier.fixedSpot,
      key = soldier.t + ':' + spot?.y;
    const valid = soldier.t >= 0 && soldier.t <= G.F && validTrenchBillet(spot, soldier.t) && !occupied.has(key);
    if (valid) {
      occupied.add(key);
      if (soldier.localWalk && !validTrenchBillet(soldier.walkTarget, soldier.t)) clearBilletMovement(soldier);
      continue;
    }
    unseated.push({
      soldier,
      preferred: spot || {
        y: 258
      }
    });
    soldier.fixedSpot = null;
    clearBilletMovement(soldier);
  }
  const overflow = [];
  for (const {
    soldier,
    preferred
  } of unseated) {
    if (placeInFriendlyTrench(soldier, soldier.t, preferred)) continue;
    if (soldier.wounded) {
      queueHospitalEvac(soldier);
      continue;
    }
    holdForOfficers(soldier);
    overflow.push(soldier.id);
  }
  queueSurplus(overflow, reason);
}

export function ensureWaitingSpot(s) {
  if (validTrenchBillet(s.fixedSpot, s.t)) return s.fixedSpot;
  if (s.t < 0 || s.t >= XS.length) return null;
  const spot = chooseWaitingSpot(s.t, s.fixedSpot || {
    y: 258
  }, s.id);
  if (spot) {
    s.fixedSpot = spot;
    s.rearWait = false;
  }
  return spot;
}

export function receiveReinforcements(count) {
  settleFriendlyBillets();
  let placed = 0;
  const held = [];
  for (let i = 0; i < count; i++) {
    const soldier = mk(0, -1, 'reserve');
    if (placeInFriendlyTrench(soldier)) placed++;else held.push(soldier.id);
  }
  queueSurplus(held);
  return {
    placed,
    held: held.length
  };
}

export function beginWaitingSpotWalk(s, target) {
  if (!validTrenchBillet(target, s.t)) return;
  const start = posOf(s),
    pts = [{
      x: start.x,
      y: start.y
    }, ...trenchRoutePoints(s.t, start.y, target.y), {
      x: target.x,
      y: target.y
    }];
  let total = 0;
  for (let i = 1; i < pts.length; i++) total += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y);
  s.idle = null;
  s.walkTarget = {
    ...target
  };
  s.localWalk = {
    pts,
    age: 0,
    dur: Math.max(4, total / 12)
  };
  s.idleNext = G.seconds + rnd(25, 50);
}

export function hospitalWaitingSpot() {
  return {
    x: HOSPITAL.x,
    y: HOSPITAL.y,
    walk: false
  };
}

export function advanceWaitingSpotWalks(dt) {
  for (const s of G.men) {
    const w = s.localWalk;
    if (!s.alive || !w) continue;
    if (s.role !== 'line') {
      s.localWalk = null;
      s.walkTarget = null;
      continue;
    }
    w.age += dt;
    if (w.age >= w.dur) {
      s.fixedSpot = {
        ...s.walkTarget
      };
      s.arrivalStand = null;
      s.resupplyTarget = null;
      s.localWalk = null;
      s.walkTarget = null;
      s.idleNext = G.seconds + rnd(12, 35);
    }
  }
}

// Working parties keep their billets reserved and walk both legs of the job.

// Working parties keep their billets reserved and walk both legs of the job.
export function workRoute(points) {
  const pts = [];
  for (const p of points) if (p && (!pts.length || Math.hypot(p.x - pts.at(-1).x, p.y - pts.at(-1).y) > .01)) pts.push({
    x: p.x,
    y: p.y
  });
  const total = tLen(pts);
  return {
    pts,
    total
  };
}

export function workRoutePrefix(points, distance) {
  const pts = [{
    ...points[0]
  }];
  let left = Math.max(0, distance);
  for (let i = 1; i < points.length && left > 0; i++) {
    const a = points[i - 1],
      b = points[i],
      len = Math.hypot(b.x - a.x, b.y - a.y);
    if (len <= left) {
      pts.push({
        ...b
      });
      left -= len;
    } else {
      pts.push({
        x: a.x + (b.x - a.x) * left / len,
        y: a.y + (b.y - a.y) * left / len
      });
      break;
    }
  }
  return pts;
}

export function workTravelDuration(s, route) {
  const slow = (isRain() ? 1.5 : 1) * (1 + .6 * (G.trenches[s.t]?.water || 0) / 100) * (s.fat >= 70 ? 1.4 : 1);
  return route.total < .01 ? 0 : Math.max(.5, route.total / 12 * slow);
}

export function workTravelPosition(s) {
  const trip = s.workTravel;
  if (!trip) return null;
  const p = trip.duration > 0 ? clamp((G.adminSeconds - trip.startedAt) / trip.duration, 0, 1) : 1;
  return {
    ...routePoint(trip.pts, p),
    walk: trip.phase !== 'work' && p < 1,
    flip: trip.phase === 'back'
  };
}

export function workReady(s) {
  return s.alive && !s.wounded && s.role === 'work' && s.workTravel?.phase === 'work';
}

export function assignWorkParty(crew, job) {
  const ids = crew.map(s => s.id),
    used = [],
    plans = crew.map(s => ({
      s,
      start: {
        ...posOf(s)
      },
      home: {
        ...ensureWaitingSpot(s)
      }
    }));
  for (let j = 0; j < plans.length; j++) {
    const {
      s,
      start,
      home
    } = plans[j];
    let route;
    if (job.type === 'link') {
      const other = s.t === job.idx ? job.idx + 1 : job.idx,
        choices = [];
      for (const kind of job.route ? [job.route] : ['top', 'bottom']) {
        const connection = connectionTravelPoints(s.t, other, kind),
          entry = connection[0],
          length = tLen(connection);
        // Work from this bank of a cut; never walk through the blocked crater.
        const centre = length * (s.t === job.idx ? .53 : .47),
          approach = mwRouteHp(job.idx, kind) < 30 ? 24 : 8;
        const toSite = workRoute([start, ...trenchRoutePoints(s.t, start.y, entry.y), ...workRoutePrefix(connection, Math.max(0, centre - approach))]);
        for (let slot = 0; slot < crew.length + 3; slot++) {
          const candidate = workRoute(workRoutePrefix(toSite.pts, Math.max(0, toSite.total - slot * 35))),
            target = candidate.pts.at(-1);
          if (used.some(p => standingOverlap(p, target))) continue;
          choices.push(candidate);
          break;
        }
      }
      route = choices.sort((a, b) => a.total - b.total)[0] || workRoute([start]);
    } else {
      const occupied = reservedWaitingSpots(s.t, ids),
        preferredY = 258 + (j - (crew.length - 1) / 2) * 35;
      const free = trenchWaitingSpots(s.t).filter(q => !occupied.some(p => standingOverlap(q, p)) && !used.some(p => standingOverlap(q, p)));
      const target = free.sort((a, b) => Math.abs(a.y - preferredY) - Math.abs(b.y - preferredY))[0] || home;
      route = workRoute([start, ...trenchRoutePoints(s.t, start.y, target.y), {
        x: target.x + 5,
        y: target.y
      }]);
    }
    used.push(route.pts.at(-1));
    clearBilletMovement(s);
    s.role = 'work';
    s.job = {
      ...job
    };
    s.workTravel = {
      version: 2,
      phase: route.total < .01 ? 'work' : 'out',
      home,
      site: trenchBillet(s.t, route.pts.at(-1).y),
      pts: route.pts,
      startedAt: G.adminSeconds,
      duration: workTravelDuration(s, route)
    };
  }
  return G.adminSeconds + Math.max(0, ...crew.map(s => s.workTravel.duration));
}

export function returnFromWork(s) {
  if (!s?.alive || s.role !== 'work' || s.workTravel?.phase === 'back') return;
  const trip = s.workTravel,
    home = trip?.home || ensureWaitingSpot(s),
    now = posOf(s);
  if (!home) return;
  let visited = trip?.pts;
  if (visited?.length) {
    const progress = trip.duration > 0 ? clamp((G.adminSeconds - trip.startedAt) / trip.duration, 0, 1) : 1;
    visited = workRoutePrefix(visited, tLen(visited) * progress).reverse();
  }
  const path = visited?.length ? visited : [{
      x: now.x,
      y: now.y
    }],
    last = path.at(-1);
  const route = workRoute([{
    x: now.x,
    y: now.y
  }, ...path, ...trenchRoutePoints(s.t, last.y, home.y), home]);
  s.job = null;
  s.workTravel = {
    version: 2,
    phase: 'back',
    home: {
      ...home
    },
    pts: route.pts,
    startedAt: G.adminSeconds,
    duration: workTravelDuration(s, route)
  };
}

export function advanceWorkTravel() {
  // Older saves had no journey for connection repairs. Start them from their billet.
  const legacy = new Map();
  for (const s of G.men) {
    if (!s.alive || s.role !== 'work') continue;
    if (!s.workTravel && s.job) {
      const key = s.job.type + ':' + s.job.idx;
      const group = legacy.get(key) || [];
      group.push(s);
      legacy.set(key, group);
    } else if (s.workTravel && !s.workTravel.phase) {
      const trip = s.workTravel;
      trip.version = 2;
      trip.phase = G.adminSeconds < trip.startedAt + trip.duration ? 'out' : 'work';
      trip.home = {
        ...(s.fixedSpot || trip.from)
      };
    }
  }
  for (const crew of legacy.values()) {
    const job = crew[0].job,
      arrival = assignWorkParty(crew, job),
      project = job.type === 'trenchWork' ? G.trenches[job.idx]?.project : null;
    if (project) {
      project.endsAt += Math.max(0, arrival - G.adminSeconds);
      project.arrivesAt = arrival;
    }
  }
  for (const s of G.men) {
    const trip = s.workTravel;
    if (!s.alive || s.role !== 'work' || !trip) continue;
    if (s.wounded && trip.phase !== 'back') {
      returnFromWork(s);
      continue;
    }
    if (G.adminSeconds < trip.startedAt + trip.duration) continue;
    if (trip.phase === 'out') {
      trip.phase = 'work';
      continue;
    }
    if (trip.phase === 'back') {
      s.fixedSpot = {
        ...trip.home
      };
      s.role = 'line';
      s.job = null;
      s.workTravel = null;
      s.idleNext = G.seconds + rnd(12, 30);
    }
  }
}

// ---------- assaults ----------

export function write_standingCache(value) { return standingCache = value; }
export function write_makeMoveRoute(value) { return makeMoveRoute = value; }
export function write_assignWorkParty(value) { return assignWorkParty = value; }
export function write_machineGunCrewSpot(value) { return machineGunCrewSpot = value; }
export function write_posOf(value) { return posOf = value; }
export function write_startMove(value) { return startMove = value; }

export function install_movement_and_work() {
  TRENCH_POINTS = TRENCH_PATHS.map(d => [...d.matchAll(/(-?[\d.]+) (-?[\d.]+)/g)].map(m => ({
    x: +m[1],
    y: +m[2]
  })));
  IDLE_NAMES = {
    walk: 'walking the trench',
    smoke: 'having a smoke'
  };
  standingCache = null;
  BILLET_ROWS = [118, 153, 188, 223, 258, 293, 328, 363, 398, 433];
}
