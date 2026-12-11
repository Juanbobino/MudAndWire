import { uprightAt } from './battlefield-camera.js';
// emplacements and wire. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { multiSelectHeld } from './settings.js';
import { WORKS, XS, clamp, pick, rnd } from './configuration.js';
import { centralSapBuilt, organicWire, tLen, tSegDist, wireSvg, write_wireSvg } from './terrain-art.js';
import { SHELL_RELOAD, byId, fogHit, inT, isNight, isRain, label, later, linkState, msg, owner, rearDelay, soldierMorale, tn, wireOff, wireX } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { rotationRoute, routePoint } from './casualties-and-rotation.js';
import { BILLET_ROWS, chooseWaitingSpot, clearBilletMovement, ensureWaitingSpot, machineGunCrewSpot, posOf, returnFromWork, settleFriendlyBillets, standingOverlap, trenchBillet, trenchRoutePoints, trenchXAt, workRoutePrefix, write_machineGunCrewSpot, write_posOf } from './movement-and-work.js';
import { capture, write_capture } from './assaults.js';
import { impact, write_impact } from './artillery-and-gas.js';
import { doAct, processTrenchProjects, sel, workBlock, write_doAct, write_processTrenchProjects, write_workBlock } from './orders.js';
import { smoked, write_smokeAt } from './friendly-raids.js';
import { simStep, write_simStep } from './simulation.js';
import { battlefieldBounds, communicationLinkPaths, machineGunPosition, machineGunSvg, mapSvg, mgEmplacement, mgEmplacements, openObject, write_machineGunHitTargets, write_machineGunPosition, write_machineGunSvg, write_mapSvg, write_mgEmplacements, write_openObject } from './trench-and-map-rendering.js';
import { cannonAt, machineGunMuzzle, openMachineGunTarget, trenchManagementOverlay, write_cannonAt, write_trenchManagementOverlay } from './aiming-and-tour-end.js';
import { draw, updateScene, write_updateScene } from './scene-and-interface.js';
import { tutorial } from './tutorial.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { soundPlay } from './atmosphere-and-audio.js';
import { battlefieldObjectPanelMarkup, write_battlefieldObjectPanelMarkup } from './selection-orders.js';
import { mwRouteState } from './routes-and-hospital.js';
import { mwGunCanSee, mwVisionPointSeen, mwVisionGunFired } from './soldier-vision.js';

export let MW_COMBAT, mwGunContext, mwGunList, mwOriginalGunPosition, mwOriginalGunCrewSpot, mwOriginalCannonAt, mwImpactBefore, mwWireSvgBefore, mwCaptureBefore, mwEmplacementsBefore, mwOpenObjectBefore, mwWorkBlockBefore, mwWorkOverlayBefore, mwProjectsBefore, mwPosBefore, mwGunReliefPathCache, mwGunReliefTripIndex, mwPanelBefore, mwActBefore, mwSimBefore, mwMapBefore, mwSceneBefore, mwWireSvgUncached, mwWireCache, mwGunSvgUnkeyed;

export function mwGunState(t, index = 0) {
  const T = G.trenches[t];
  if (index === 0) return T;
  return T.extraGuns?.[index - 1] || null;
}

export function mwGunIndex(t, index) {
  return index ?? (mwGunContext?.t === t ? mwGunContext.index : 0);
}

export function mwGuns(t) {
  const T = G.trenches[t];
  if (!T) return [];
  return [T, ...(T.extraGuns || [])].map((g, index) => {
    g.t = t;
    g.index = index;
    return g;
  });
}

export function mwGunCrew(t, index) {
  index = mwGunIndex(t, index);
  return G.men.filter(s => s.alive && !s.wounded && s.t === t && s.role === 'mg' && s.side === owner(t) && (s.mgGun || 0) === index);
}

export function mwGunActive(t, index) {
  index = mwGunIndex(t, index);
  const g = mwGunState(t, index);
  return !!g && !g.mgDestroyed && mwGunCrew(t, index).length > 0 && G.trenches[t].supp <= 0 && g.mgAmmo >= 5 && G.seconds >= (g.mgJam || 0);
}

export function mwGunnerReadiness(t, index) {
  const c = mwGunCrew(t, index);
  if (!c.length) return .25;
  return Math.max(.28, c.reduce((sum, s) => sum + (1 - .006 * Math.max(0, s.fat - 25)) * Math.max(.4, soldierMorale(s) / 80), 0) / c.length);
}

export function mwGunPosition(g) {
  const direction = owner(g.t) === 0 ? 1 : -1,
    y = MW_COMBAT.guns.positions[g.index] ?? MW_COMBAT.guns.positions[0];
  return {
    x: trenchXAt(g.t, y - 6) + direction * 14,
    y,
    direction
  };
}

export function mwGunCrewSlot(s) {
  const crew = mwGunCrew(s.t, s.mgGun || 0),
    used = new Set();
  for (const member of crew) {
    const slot = member.mgSlot;
    if (Number.isInteger(slot) && slot >= 0 && !used.has(slot)) used.add(slot);else delete member.mgSlot;
  }
  for (const member of crew) if (!Number.isInteger(member.mgSlot)) {
    let slot = 0;
    while (used.has(slot)) slot++;
    member.mgSlot = slot;
    used.add(slot);
  }
  return Number.isInteger(s.mgSlot) ? s.mgSlot : 0;
}

export function mwDestroyGun(t, index = 0, observed = true, cause = 'shellfire') {
  const gun = mwGunState(t, index);
  if (!gun || gun.mgDestroyed) return false;
  gun.mgDestroyed = true;
  gun.mgCondition = 0;
  const observedPosition = mwGunPosition({ t, index });
  gun.mgObserved = owner(t) === 0 || observed && mwVisionPointSeen(0, observedPosition.x, observedPosition.y);
  gun.mgAmmo = 0;
  gun.mgRebuildDay = G.dayCount + MW_COMBAT.guns.rebuildDays;
  for (const s of mwGunCrew(t, index)) {
    s.role = 'line';
    s.mgGun = 0;
    s.job = null;
    delete s.mgSlot;
  }
  if (gun.mgObserved) msg(`${owner(t) === 0 ? 'Your' : 'Enemy'} machine gun ${index + 1} in ${tn(t)} destroyed by ${cause}.`);
  return true;
}

export function mwWithGun(t, index, fn) {
  if (!index) return fn();
  const T = G.trenches[t],
    g = mwGunState(t, index),
    old = mwGunContext;
  if (!g) return;
  const fields = ['mgAmmo', 'mgCapacity', 'mgClock', 'mgJam', 'mgDestroyed', 'mgCondition'];
  const saved = {};
  for (const k of fields) {
    saved[k] = T[k];
    T[k] = g[k] ?? 0;
  }
  mwGunContext = {
    t,
    index
  };
  try {
    return fn();
  } finally {
    for (const k of fields) {
      g[k] = T[k];
      T[k] = saved[k];
    }
    mwGunContext = old;
  }
}

export function mwFreshGun() {
  return {
    mgAmmo: 0,
    mgCapacity: MW_COMBAT.guns.capacity,
    mgCondition: 100,
    mgClock: 0,
    mgJam: 0,
    mgDestroyed: false
  };
}

export function mwCombatState() {
  if (!G) return;
  for (let t = 0; t < 6; t++) {
    const T = G.trenches[t];
    T.extraGuns ||= [];
    T.mgCondition ??= T.mgDestroyed ? 0 : 100;
    if (!Array.isArray(T.wireSections)) {
      T.wireSections = Array(MW_COMBAT.wire.sections).fill(T.wire || 0);
      T.wireAggregate = T.wire || 0;
    }
    mwSyncWire(t);
  }
  if (!G.combatGunsInitialized) {
    G.combatGunsInitialized = true;
    for (let t = G.F + 1; t < 6; t++) {
      const want = MW_COMBAT.guns.enemyCounts[G.difficulty || 'line'] || 1;
      while (mwGuns(t).length < want) {
        const g = mwFreshGun();
        g.mgAmmo = 60;
        G.trenches[t].extraGuns.push(g);
      }
    }
  }
}

export function mwSyncWire(t) {
  const T = G.trenches[t];
  if (!T.wireSections) return;
  const avg = T.wireSections.reduce((a, b) => a + b, 0) / T.wireSections.length;
  if (Number.isFinite(T.wireAggregate) && Math.abs((T.wire || 0) - T.wireAggregate) > .001) {
    const diff = (T.wire || 0) - T.wireAggregate;
    T.wireSections = T.wireSections.map(v => clamp(v + diff));
  }
  T.wire = T.wireSections.reduce((a, b) => a + b, 0) / T.wireSections.length;
  T.wireAggregate = T.wire;
}

export function mwWireSection(t, y) {
  return Math.max(0, Math.min(MW_COMBAT.wire.sections - 1, Math.floor(Math.max(0, Math.min(519, y)) / 520 * MW_COMBAT.wire.sections)));
}

export function mwCutWire(t, y, amount) {
  mwCombatState();
  const T = G.trenches[t],
    idx = mwWireSection(t, y),
    old = T.wireSections[idx];
  T.wireSections[idx] = Math.max(0, old - amount);
  T.wire = T.wireSections.reduce((a, b) => a + b, 0) / T.wireSections.length;
  T.wireAggregate = T.wire;
  return old - T.wireSections[idx];
}

export function mwArtilleryScatter(x, y, side = 0) {
  const c = MW_COMBAT.artillery,
    ox = side ? 1000 : -42,
    oy = side ? 240 : 274,
    s = G.sides[side];
  let r = c.base + Math.hypot(x - ox, y - oy) / 100 * c.rangePer100 + c.wind + (isRain() ? c.rain : 0) + (G.fog || 0) * c.fog + (isNight() ? c.night : 0) + (100 - (s.equipment ?? 100)) * c.equipment;
  const aircraft = G.captainKnowledge?.reports?.some(q => /aerial|aircraft/i.test(q.source || '') && G.dayCount <= (q.expiresDay ?? q.day + 2));
  if (side === 0 && aircraft) r *= c.aircraft;
  const reports = G.raidRecords || [];
  const scouted = G.intel > G.seconds || G.reconReports?.length || G.captainKnowledge?.reports?.some(q => q.source && /scout|recon|aircraft|raid/i.test(q.source) && G.dayCount <= (q.expiresDay ?? q.day + 3)) || reports.some?.(q => q.task === 'scout' && q.taskComplete && q.finished && q.returned > 0 && G.dayCount - (q.returnDay || q.sentDay || 0) <= 3);
  if (side === 0 && scouted) r *= c.scouted;
  if (side) r *= c.enemy;
  return Math.max(c.min, Math.min(c.max, r));
}

export function mwClassifyShell(sh) {
  let nearest = 0,
    dist = Infinity;
  for (let t = 0; t < 6; t++) {
    const d = Math.abs(trenchXAt(t, sh.ty) - sh.tx);
    if (d < dist) {
      nearest = t;
      dist = d;
    }
  }
  sh.idx = nearest;
  sh.kind = dist < 22 ? 'trench' : 'ground';
  if (sh.gas || sh.smoke) {
    sh.kind = 'ground';
    return sh;
  }
  let best = null;
  for (let i = 0; i < 5; i++) for (const routePath of communicationLinkPaths(i)) {
    for (let j = 1; j < routePath.pts.length; j++) {
      const d = tSegDist({
        x: sh.tx,
        y: sh.ty
      }, routePath.pts[j - 1], routePath.pts[j]);
      if (d < 13 && (!best || d < best.d)) best = {
        i,
        route: routePath.kind,
        d
      };
    }
  }
  if (best) {
    sh.kind = 'link';
    sh.idx = best.i;
    sh.route = best.route;
  }
  return sh;
}

export function mwPrepareShell(sh) {
  if (sh.scatterApplied) return sh;
  const tx = sh.tx,
    ty = sh.ty ?? sh.y,
    r = mwArtilleryScatter(tx, ty, sh.side),
    angle = Math.random() * Math.PI * 2,
    rad = Math.sqrt(Math.random()) * r;
  sh.intendedX = tx;
  sh.intendedY = ty;
  sh.scatterRadius = r;
  sh.tx = tx + Math.cos(angle) * rad;
  sh.ty = ty + Math.sin(angle) * rad;
  sh.scatterApplied = true;
  mwClassifyShell(sh);
  if (!sh.flight) {
    sh.ox = sh.x;
    sh.oy = sh.y;
    sh.elapsed = 0;
    sh.flight = Math.max(.7, Math.hypot(sh.tx - sh.x, sh.ty - sh.y) / 540);
    sh.arc = 48;
  }
  return sh;
}

export function mwGunWreck(gun) {
  const p = mwGunPosition(gun);
  return `<g class="mg-wreck" transform="translate(${p.x} ${p.y})" pointer-events="none"><ellipse rx="19" ry="9" fill="#27251f"/><path d="M-14 5L-4 -7 8 3M-7 5L8 -6 17 -3M1 2L5 11M-10 3L-16 -6" stroke="#211f1b" stroke-width="4"/><path d="M-11 2L-4 -4M4 0L13 -4" stroke="#777266" stroke-width="1.5"/><title>Destroyed machine-gun emplacement</title></g>`;
}

export function mwReliefCandidates(t, index) {
  const crew = mwGunCrew(t, index);
  return G.men.filter(s => s.alive && s.side === 0 && !s.wounded && s.role === 'line' && !s.localWalk && Math.abs(s.t - t) <= 1 && s.fat < 70 && soldierMorale(s) >= 40 && (s.t === t || linkState(Math.min(t, s.t)) !== 'cut')).sort((a, b) => a.fat - b.fat || soldierMorale(b) - soldierMorale(a));
}

export function mwRotateGun(t, index) {
  const old = mwGunCrew(t, index).slice(),
    fresh = mwReliefCandidates(t, index);
  if (!G.running) {
    toast('Resume the battle before relieving the gun');
    return;
  }
  if (G.gunReliefs?.some(r => !r.done && r.trips.some(q => q.emplacement === `${t}:${index}`))) {
    toast('This machine-gun crew is already changing over');
    return;
  }
  if (!old.length || !fresh.length) {
    toast(!old.length ? 'This gun has no crew to relieve' : 'No fit, rested relief in this or an adjacent connected trench');
    return;
  }
  const slots = old.map(mwGunCrewSlot),
    count = Math.min(old.length, fresh.length),
    incoming = fresh.slice(0, count),
    usedBillets = [],
    plans = [];
  const gunPosts = G.men.filter(s => s.alive && s.side === 0 && s.role === 'mg').map(machineGunCrewSpot);
  for (let i = 0; i < count; i++) {
    const outgoing = old[i],
      replacement = incoming[i];
    let home = ensureWaitingSpot(replacement);
    // A newly assigned gun may occupy the replacement's old billet. Reserve a
    // clear rest billet now, so the outgoing crew never has to jump aside on arrival.
    if (home && (gunPosts.some(p => p.t === home.t && standingOverlap(p, home)) || usedBillets.some(p => p.t === home.t && standingOverlap(p, home)))) home = chooseWaitingSpot(replacement.t, home, replacement.id, usedBillets.filter(p => p.t === replacement.t));
    if (!home || gunPosts.some(p => p.t === home.t && standingOverlap(p, home)) || usedBillets.some(p => p.t === home.t && standingOverlap(p, home))) continue;
    usedBillets.push({
      ...home
    });
    const slot = slots[i],
      gunSpot = machineGunCrewSpot({
        t,
        mgGun: index,
        mgSlot: slot
      });
    plans.push({
      outgoing,
      replacement,
      slot,
      home: {
        ...home
      },
      gunSpot
    });
  }
  if (!plans.length) {
    toast('No clear relief billet is available. The crew stays at the gun.');
    return;
  }
  G.gunReliefs ||= [];
  for (const plan of plans) {
    const trips = [];
    // The relief takes the gunner’s post while the old gunner walks back to the
    // relief’s vacated billet. This is a true exchange, so neither trench gains men.
    for (const [s, dest, role, gun, slot, lane] of [[plan.replacement, plan.gunSpot, 'mg', index, plan.slot, 5], [plan.outgoing, plan.home, 'line', 0, null, -5]]) {
      const start = posOf(s),
        origin = {
          ...start
        },
        originalSpot = {
          ...(s.fixedSpot || trenchBillet(s.t, 258))
        },
        route = rotationRoute(start, dest, s.t, dest.t, lane);
      trips.push({
        id: s.id,
        from: s.t,
        to: dest.t,
        home: originalSpot,
        origin,
        originalSpot: s.role === 'mg' ? null : originalSpot,
        homeTrench: s.t,
        target: {
          ...dest,
          t: dest.t
        },
        role,
        gun,
        slot,
        lane,
        originalRole: s.role,
        originalGun: s.mgGun || 0,
        originalSlot: Number.isInteger(s.mgSlot) ? s.mgSlot : null,
        emplacement: `${t}:${index}`,
        route: route.pts,
        links: route.links || [],
        penalty: route.penalty || 1,
        age: 0,
        duration: Math.max(6, route.total / 20 * (route.penalty || 1)) * (isRain() ? 1.5 : 1)
      });
      clearBilletMovement(s);
      s.role = 'gunRelief';
      s.moveTarget = {
        ...dest
      };
      delete s.mgSlot;
    }
    G.gunReliefs.push({
      trips
    });
  }
  const moved = plans.length;
  msg(`${moved} machine-gun crew pair${moved === 1 ? '' : 's'} changing over in ${tn(t)}. The relief walks to the gun; the old crew returns to the vacated billets.`);
  G.selection = [];
  draw();
}

export function mwGunReliefTrip(id) {
  const reliefs = G.gunReliefs || [];
  let count = 0;
  for (const r of reliefs) count += r.trips?.length || 0;
  if (mwGunReliefTripIndex.source !== reliefs || mwGunReliefTripIndex.count !== count) {
    const byId = new Map();
    for (const r of reliefs) for (const trip of r.trips || []) byId.set(trip.id, trip);
    mwGunReliefTripIndex = {
      source: reliefs,
      count,
      byId
    };
  }
  return mwGunReliefTripIndex.byId.get(id);
}

export function mwGunReliefPosition(trip) {
  const points = trip.route || [];
  if (!points.length) return {
    x: trip.target?.x ?? 0,
    y: trip.target?.y ?? 0,
    walk: true
  };
  if (points.length === 1) return {
    x: points[0].x,
    y: points[0].y,
    walk: true
  };
  let path = mwGunReliefPathCache.get(points);
  if (!path || path.count !== points.length) {
    const cumulative = [0];
    for (let i = 1; i < points.length; i++) {
      const a = points[i - 1],
        b = points[i];
      cumulative.push(cumulative[i - 1] + Math.hypot(b.x - a.x, b.y - a.y));
    }
    path = {
      count: points.length,
      cumulative,
      total: cumulative.at(-1) || 0
    };
    mwGunReliefPathCache.set(points, path);
  }
  const distance = path.total * clamp(trip.age / Math.max(.001, trip.duration), 0, 1);
  let lo = 1,
    hi = points.length - 1;
  while (lo < hi) {
    const mid = lo + hi >> 1;
    if (path.cumulative[mid] < distance) lo = mid + 1;else hi = mid;
  }
  const a = points[lo - 1],
    b = points[lo],
    segment = path.cumulative[lo] - path.cumulative[lo - 1],
    f = segment ? clamp((distance - path.cumulative[lo - 1]) / segment, 0, 1) : 1;
  return {
    x: a.x + (b.x - a.x) * f,
    y: a.y + (b.y - a.y) * f,
    walk: true
  };
}

export function mwBeginGunReliefReturn(r, reason) {
  if (r.returning) return;
  r.returning = true;
  r.blocked = false;
  r.abortReason = reason;
  for (const q of r.trips) {
    const travelled = tLen(q.route) * clamp(q.age / q.duration, 0, 1),
      visited = workRoutePrefix(q.route, travelled),
      back = visited.reverse(),
      at = back.at(-1) || q.origin;
    if (q.originalRole === 'mg') {
      const nominal = trenchBillet(q.homeTrench, q.originalSpot?.y || 258);
      back.push(...trenchRoutePoints(q.homeTrench, at.y, nominal.y), {
        x: nominal.x,
        y: nominal.y
      });
    }
    q.route = back;
    q.age = 0;
    q.duration = Math.max(2, tLen(back) / 20);
    q.to = q.homeTrench;
    q.target = {
      ...(q.originalSpot || trenchBillet(q.homeTrench, 258)),
      t: q.homeTrench
    };
    q.role = q.originalRole === 'mg' ? 'line' : q.originalRole;
    q.gun = 0;
    q.slot = null;
  }
  msg(reason + ' The crew is walking back; no one will be assigned to the wreck.');
}
// Crew travel uses the frame clock, like other walkers, rather than the 0.2s combat clock.

// Crew travel uses the frame clock, like other walkers, rather than the 0.2s combat clock.
export function mwGunReliefsStep(dt) {
  if (!G.gunReliefs?.length) return;
  for (const r of G.gunReliefs) {
    if (r.done) continue;
    if (!r.returning) {
      const invalid = r.trips.some(q => q.role === 'mg' && (!mwGunState(q.to, q.gun) || mwGunState(q.to, q.gun).mgDestroyed || owner(q.to) !== 0));
      if (invalid) {
        mwBeginGunReliefReturn(r, 'The emplacement was destroyed or captured during the crew change.');
        continue;
      }
    }
    for (const q of r.trips) {
      if (r.returning || q.role !== 'mg') continue;
      const target = machineGunCrewSpot({
        t: q.to,
        mgGun: q.gun,
        mgSlot: q.slot ?? 0
      });
      if (Math.hypot(target.x - q.target.x, target.y - q.target.y) > .01) {
        const total = tLen(q.route),
          travelled = total * clamp(q.age / q.duration, 0, 1),
          speed = total / Math.max(.001, q.duration) || 20;
        q.route.push(...trenchRoutePoints(q.to, q.target.y, target.y), {
          x: target.x,
          y: target.y
        });
        q.target = {
          ...target
        };
        q.age = travelled / speed;
        q.duration = Math.max(6, tLen(q.route) / speed);
        const soldier = byId(q.id);
        if (soldier?.role === 'gunRelief') soldier.moveTarget = {
          ...target
        };
      }
    }
    if (!r.returning) {
      let blocked = false;
      for (const q of r.trips) {
        if (!q.links?.some(link => mwRouteState(link.index, link.kind) === 'cut')) continue;
        const current = routePoint(q.route, q.age / q.duration),
          visited = workRoutePrefix(q.route, tLen(q.route) * clamp(q.age / q.duration, 0, 1)),
          alternate = rotationRoute(q.origin, q.target, q.from, q.to, q.lane || 0);
        if (alternate.blocked) {
          blocked = true;
          continue;
        }
        alternate.pts = [current, ...visited.reverse(), ...alternate.pts.slice(1)];
        alternate.total = tLen(alternate.pts);
        q.route = alternate.pts;
        q.links = alternate.links || [];
        q.penalty = alternate.penalty || 1;
        q.age = 0;
        q.duration = Math.max(6, alternate.total / 20 * q.penalty * (isRain() ? 1.5 : 1));
      }
      r.blocked = blocked;
    } else r.blocked = r.trips.some(q => q.links?.some(link => mwRouteState(link.index, link.kind) === 'cut'));
    if (r.blocked) continue;
    for (const q of r.trips) q.age = Math.min(q.duration, q.age + dt);
    if (!r.trips.every(q => q.age >= q.duration)) continue;
    for (const q of r.trips) {
      const soldier = byId(q.id);
      if (!soldier?.alive || soldier.wounded || soldier.role !== 'gunRelief') continue;
      if (r.returning) {
        soldier.t = q.homeTrench;
        soldier.role = q.originalRole === 'mg' ? 'line' : q.originalRole;
        soldier.mgGun = 0;
        delete soldier.mgSlot;
        soldier.fixedSpot = q.originalRole === 'mg' ? null : {
          ...q.originalSpot
        };
      } else {
        soldier.t = q.to;
        soldier.role = q.role;
        soldier.mgGun = q.gun;
        if (q.role === 'mg' && Number.isInteger(q.slot)) soldier.mgSlot = q.slot;else delete soldier.mgSlot;
        soldier.fixedSpot = {
          ...(q.role === 'line' ? q.target : q.originalSpot || q.home)
        };
      }
      soldier.moveTarget = null;
      soldier.idleNext = G.seconds + 30;
    }
    r.done = true;
    if (r.returning) settleFriendlyBillets('The machine-gun crew returned after the emplacement became unavailable');
  }
  if (G.gunReliefs.some(r => r.done)) G.gunReliefs = G.gunReliefs.filter(r => !r.done);
}

export function mwGunChangingCrew(t, index) {
  return !!G.gunReliefs?.some(r => !r.done && r.trips.some(q => q.emplacement === `${t}:${index}`));
}

export function mwUnmannedGuns(t) {
  return mwGuns(t).filter(g => !g.mgDestroyed && !mwGunCrew(t, g.index).length && !mwGunChangingCrew(t, g.index));
}

export function mwNearestUnmannedGun(t, men) {
  const points = men.map(s => posOf(s)),
    averageY = points.length ? points.reduce((n, p) => n + p.y, 0) / points.length : 258;
  return mwUnmannedGuns(t).sort((a, b) => Math.abs(mwGunPosition(a).y - averageY) - Math.abs(mwGunPosition(b).y - averageY))[0];
}

export function mwAssignGunCrew(t, index, men) {
  const gun = mwGunState(t, index);
  if (!G.running || t > G.F || !gun || gun.mgDestroyed || mwGunChangingCrew(t, index) || mwGunCrew(t, index).length) return 0;
  const candidates = men.filter(s => s.alive && s.side === 0 && s.t === t && !s.wounded && s.role === 'line').slice(0, 2);
  if (!candidates.length) {
    toast('Select available riflemen from this trench first');
    return 0;
  }
  for (let slot = 0; slot < candidates.length; slot++) {
    const soldier = candidates[slot];
    clearBilletMovement(soldier);
    soldier.role = 'mg';
    soldier.mgGun = index;
    soldier.mgSlot = slot;
    soldier.job = null;
  }
  G.selection = [];
  msg(`${candidates.length} soldier${candidates.length === 1 ? '' : 's'} assigned to machine gun ${index + 1} in ${tn(t)}.`);
  return candidates.length;
}

export function mwExtraGunBurst(t, gun, target) {
  if (!mwGunCanSee(t, gun.index, target)) return;
  const side = owner(t),
    crew = mwGunCrew(t, gun.index),
    m = machineGunMuzzle(t, gun.index),
    p = posOf(target),
    dx = p.x - m.x,
    dy = p.y - m.y,
    length = Math.hypot(dx, dy);
  if (length < 1 || machineGunPosition(t, gun.index).direction * dx < 0) return;
  const veteran = crew.some(s => s.xp === 2) ? 1.15 : 1,
    garrison = inT(t, side).length;
  gun.mgAmmo -= 5;
  mwVisionGunFired(t, gun.index);
  gun.mgClock = Math.max(4, 18 / Math.sqrt(Math.max(1, garrison) * crew.length)) / veteran / mwGunnerReadiness(t, gun.index);
  G.bullets.push({
    x: m.x,
    y: m.y,
    originX: m.x,
    originY: m.y,
    machineGun: true,
    side,
    tx: p.x,
    ty: p.y,
    ux: dx / length,
    uy: dy / length,
    vx: dx / length * 1300,
    vy: dy / length * 1300,
    id: target.id,
    visionValidated: true,
    hit: Math.random() < .8 * mwGunnerReadiness(t, gun.index) * (isNight() ? .6 : 1) * (isRain() ? .85 : 1) * (smoked(m.x, m.y, p.x, p.y) ? .25 : 1) * fogHit()
  });
  soundPlay('machinegun', {
    pan: side === 0 ? -.25 : .25
  });
}

export function mwExtraGunCover(t, gun) {
  const side = owner(t),
    assault = G.assault[side];
  if (!assault || assault.from !== t || assault.returning || assault.engaged || gun.mgCover > 0 || !mwGunActive(t, gun.index)) return;
  const target = G.trenches[assault.to],
    y = rnd(120, 400),
    m = machineGunMuzzle(t, gun.index),
    dx = XS[assault.to] - m.x,
    dy = y - m.y,
    length = Math.hypot(dx, dy) || 1;
  gun.mgCover = 12;
  gun.mgAmmo -= 5;
  mwVisionGunFired(t, gun.index);
  target.supp = Math.max(target.supp, 1);
  G.bullets.push({
    x: m.x,
    y: m.y,
    originX: m.x,
    originY: m.y,
    machineGun: true,
    side,
    tx: XS[assault.to],
    ty: y,
    ux: dx / length,
    uy: dy / length,
    vx: dx / length * 1300,
    vy: dy / length * 1300,
    hit: false
  });
  soundPlay('machinegun', {
    pan: side === 0 ? -.25 : .25
  });
}

export function mwCombatStep(dt) {
  mwCombatState();
  G.mwGunSupplyClock = (G.mwGunSupplyClock || 0) + dt;
  const flow = G.mwGunSupplyClock >= 18;
  if (flow) G.mwGunSupplyClock %= 18;
  for (let t = 0; t < 6; t++) {
    const T = G.trenches[t],
      guns = mwGuns(t);
    if (flow && guns.length > 1) {
      const extra = guns.slice(1),
        cursor = (T.mgFeedCursor || 0) % extra.length;
      for (let i = 0; i < extra.length; i++) {
        const gun = extra[(cursor + i) % extra.length];
        if (!gun.mgDestroyed && gun.mgAmmo <= (gun.mgCapacity || 120) - 5 && T.mgAmmo >= 10) {
          T.mgAmmo -= 5;
          gun.mgAmmo += 5;
        }
      }
      T.mgFeedCursor = (cursor + 1) % extra.length;
    }
    for (const gun of guns) {
      if (gun.index > 0) {
        gun.mgClock = Math.max(0, (gun.mgClock || 0) - dt);
        gun.mgCover = Math.max(0, (gun.mgCover || 0) - dt);
      }
      if (gun.mgDestroyed) {
        if (owner(t) === 1 && G.dayCount >= gun.mgRebuildDay && T.consol >= 100) {
          gun.mgDestroyed = false;
          gun.mgCondition = 100;
          gun.mgObserved = false;
          gun.mgAmmo = 0;
        }
        continue;
      }
      if (owner(t) === 1 && !mwGunCrew(t, gun.index).length) {
        const c = inT(t, 1).find(s => s.role === 'line' && !s.wounded);
        if (c) {
          c.role = 'mg';
          c.mgGun = gun.index;
        }
      }
      if (!mwGunActive(t, gun.index)) continue;
      // The first gun's assault response runs in simStep. Its watch must still
      // respond to a visually detected raid after an alarm/flare has developed.
      const incoming = G.assault[1 - owner(t)];
      if (gun.index === 0 && incoming?.to === t) continue;
      if (gun.index > 0) mwExtraGunCover(t, gun);
      if (gun.mgClock > 0 || !mwGunActive(t, gun.index)) continue;
      const targets = G.men.filter(s => s.alive && s.side !== owner(t) && openMachineGunTarget(s) && Math.abs(posOf(s).x - XS[t]) < 550 && mwGunCanSee(t, gun.index, s));
      if (targets.length) mwExtraGunBurst(t, gun, pick(targets));
    }
    const op = G.companyEvents?.operations?.some(o => o.kind === 'enemy' && o.status === 'active');
    if (op && owner(t) === 1 && t === G.F + 1 && T.extraGuns.length < 1 && G.dayCount > (T.lastGunBuiltDay ?? 0) + 1) {
      const g = mwFreshGun();
      g.mgAmmo = 30;
      T.extraGuns.push(g);
      T.lastGunBuiltDay = G.dayCount;
    }
  }
}

export function mwGunSceneKey() {
  const parts = [];
  for (let t = 0; t < 6; t++) {
    parts.push(owner(t));
    for (const gun of mwGuns(t)) parts.push([gun.index, gun.mgDestroyed ? 1 : 0, gun.mgObserved ? 1 : 0, gun.mgAmmo, mwGunCrew(t, gun.index).map(s => s.id).join('.'), G.ui.radial?.type === 'mg' && G.ui.radial.arg === t && (G.ui.radial.gunIndex || 0) === gun.index ? 1 : 0].join(':'));
  }
  return parts.join('|');
}


export function install_emplacements_and_wire() {
  MW_COMBAT = {
    artillery: {
      base: 10,
      rangePer100: 2.7,
      wind: 6,
      rain: 10,
      fog: 15,
      night: 10,
      equipment: .18,
      aircraft: .65,
      scouted: .7,
      enemy: 1.22,
      min: 7,
      max: 88
    },
    wire: {
      sections: 20,
      radius: 22,
      chance: .78,
      damage: 85
    },
    guns: {
      limit: 3,
      positions: [264, 370, 159],
      costAmmo: 12,
      costRations: 3,
      duration: 180,
      men: 2,
      capacity: 120,
      rebuildDays: 3,
      hitRadius: 22,
      enemyCounts: {
        reserve: 1,
        line: 1,
        front: 2,
        verdun: 3
      }
    }
  };
  mwGunContext = null;
  mwGunList = mwGuns;
  mwOriginalGunPosition = machineGunPosition;
  write_machineGunPosition(function (t, index) {
    return mwGunPosition({
      t,
      index: mwGunIndex(t, index)
    });
  });
  mwOriginalGunCrewSpot = machineGunCrewSpot;
  write_machineGunCrewSpot(function (s) {
    const gun = mwGunPosition({
        t: s.t,
        index: s.mgGun || 0
      }),
      slot = mwGunCrewSlot(s);
    // The operator's hands meet the breech; the loader occupies the next billet.
    // Use the gun's position so both nests share the same alignment and reservations.
    const operatorY = BILLET_ROWS.reduce((nearest, y) => Math.abs(y - (gun.y - 6)) < Math.abs(nearest - (gun.y - 6)) ? y : nearest, BILLET_ROWS[0]);
    return trenchBillet(s.t, operatorY + 35 * Math.min(slot, 1));
  });
  mwOriginalCannonAt = cannonAt;
  write_cannonAt(function (x, y, kind) {
    const s = G.sides[0];
    if (!G.running) return;
    if (s.gunReload > 0 || s.shells < 1) {
      toast('The cannon is reloading or has no shells');
      return;
    }
    s.shells--;
    if (tutorial) tutorial.shell = true;
    s.gunReload = SHELL_RELOAD;
    s.cool[kind === 'gas' ? 'gas' : kind === 'smoke' ? 'smoke' : 'artillery'] = SHELL_RELOAD;
    const shell = mwPrepareShell({
      x: -42,
      y: 274,
      ox: -42,
      oy: 274,
      tx: x,
      ty: y,
      flight: Math.max(.7, Math.hypot(x + 42, y - 274) / 540),
      elapsed: 0,
      arc: 48,
      side: 0,
      kind: 'ground',
      gas: kind === 'gas',
      smoke: kind === 'smoke'
    });
    G.lastArtilleryTarget = {
      x,
      y,
      r: shell.scatterRadius,
      until: G.seconds + 15
    };
    G.ui.aiming = '';
    G.ui.pointer = null;
    later(4 + rearDelay() * 2, 'gun', {
      shell,
      message: 'The shell is away. Impact may scatter from the marked aim point.'
    });
    msg(`Gun crew laying the piece. Estimated scatter radius ${Math.round(shell.scatterRadius)}m; one shell committed.`);
    draw();
  });
  write_smokeAt(function (x, y) {
    cannonAt(x, y, 'smoke');
  });
  mwImpactBefore = impact;
  write_impact(function (sh) {
    mwCombatState();
    mwImpactBefore(sh);
    if (sh.gas || sh.smoke) return;
    let nearest = null;
    for (let t = 0; t < 6; t++) {
      const i = mwWireSection(t, sh.ty ?? sh.y),
        yy = (i + .5) * 520 / MW_COMBAT.wire.sections,
        cx = wireX(t),
        xs = wireOff(t) === 75 ? [cx - 20, cx + 20] : [cx];
      for (const x of xs) {
        const d = Math.hypot(x - sh.tx, Math.max(0, Math.abs((sh.ty ?? sh.y) - yy) - 13));
        if (d <= MW_COMBAT.wire.radius && (!nearest || d < nearest.d)) nearest = {
          t,
          i,
          yy,
          d
        };
      }
    }
    if (nearest && Math.random() < MW_COMBAT.wire.chance) {
      const cut = mwCutWire(nearest.t, sh.ty ?? sh.y, MW_COMBAT.wire.damage);
      if (cut > 0 && owner(nearest.t) === 0) msg(`Shellfire tears a section of your ${tn(nearest.t)} wire. Repair it through Trench works.`);
    }
    for (let t = 0; t < 6; t++) for (const gun of mwGuns(t)) {
      const p = mwGunPosition(gun),
        d = Math.hypot(p.x - sh.tx, p.y - (sh.ty ?? sh.y));
      if (d > MW_COMBAT.guns.hitRadius) continue;
      gun.mgCondition = Math.max(0, gun.mgCondition - (d < 9 ? 100 : 65));
      if (gun.mgCondition <= 0 || d < 9) mwDestroyGun(t, gun.index, owner(t) === 0 || G.assault[0]?.engaged && G.assault[0].to === t, 'shellfire');
    }
  });
  mwWireSvgBefore = wireSvg;
  write_wireSvg(function (bounds) {
    mwCombatState();
    let html = '',
      defs = '';
    for (let t = 0; t < 6; t++) {
      const T = G.trenches[t],
        cx = wireX(t),
        xs = wireOff(t) === 75 ? [cx - 20, cx + 20] : [cx];
      if (T.wireSections.some(v => v > 0)) T.wireWasBuilt = true;
      for (let k = 0; k < xs.length; k++) {
        const x = xs[k],
          seed = (t + 1) * 40503 + (k + 3) * 9157 + Math.round(x * 13),
          id = `mw-wire-art-${t}-${k}`;
        defs += `<g id="${id}">${organicWire(x, bounds.y - 30, bounds.y + bounds.h + 30, 100, seed, y => centralSapBuilt() && (y > 438 && y < 490 || y > 48 && y < 94))}</g>`;
        for (let n = 0; n < MW_COMBAT.wire.sections; n++) {
          const strength = T.wireSections[n],
            y0 = n === 0 ? bounds.y - 30 : n * 26,
            y1 = n === MW_COMBAT.wire.sections - 1 ? bounds.y + bounds.h + 30 : (n + 1) * 26,
            clip = `mw-wire-clip-${t}-${k}-${n}`;
          if (strength > 12) {
            defs += `<clipPath id="${clip}"><rect x="${x - 32}" y="${y0}" width="64" height="${Math.max(0, y1 - y0)}"/></clipPath>`;
            html += `<use href="#${id}" clip-path="url(#${clip})" opacity="${(.45 + .55 * strength / 100).toFixed(2)}"/>`;
          } else if (T.wireWasBuilt) html += `<g transform="translate(${x} ${n * 26 + 12})" opacity=".7"><path d="M-6 -7l4 5m5 3l4 6M-8 7l5 -2m4 -7l5 -3" fill="none" stroke="#272923" stroke-width="1.4"/><path d="M-6 1l4 -2 2 3 5 -3" fill="none" stroke="#79766b" stroke-width=".9"/></g>`;
        }
      }
    }
    return `<g class="mw-wire-sectors" pointer-events="none"><defs>${defs}</defs>${html}</g>`;
  });
  mwCaptureBefore = capture;
  write_capture(function (side, a, att) {
    mwCombatState();
    const t = a.to;
    for (const gun of mwGuns(t)) mwDestroyGun(t, gun.index, true, 'the capture of the emplacement');
    mwCaptureBefore(side, a, att);
    const T = G.trenches[t];
    T.wireSections = Array(MW_COMBAT.wire.sections).fill(T.wire || 0);
    T.wireAggregate = T.wire || 0;
  });
  write_machineGunSvg(function () {
    mwCombatState();
    let html = '';
    for (let t = 0; t < 6; t++) for (const gun of mwGuns(t)) {
      const p = mwGunPosition(gun),
        crew = mwGunCrew(t, gun.index).length,
        observed = owner(t) === 0 || gun.mgObserved,
        selected = G.ui.radial?.type === 'mg' && G.ui.radial.arg === t && (G.ui.radial.gunIndex || 0) === gun.index;
      if (gun.mgDestroyed && observed) {
        html += mwGunWreck(gun);
        continue;
      }
      html += `<g class="mg ${selected ? 'selected' : ''}" data-mg-trench="${t}" data-mg-index="${gun.index}" transform="translate(${p.x} ${p.y})${uprightAt(p.direction*26,-6)} scale(${p.direction} 1)" pointer-events="none"><use class="object-art machine-gun-sprite" href="#machine-gun-wwi" x="-12" y="-10" width="38" height="17.558" opacity="${owner(t) === 1 || crew ? 1 : .78}"/><title>${owner(t) === 0 ? `Machine gun ${gun.index + 1} · ${crew}/2 crew · ${gun.mgAmmo} rounds` : 'Enemy machine-gun emplacement · condition unconfirmed'}</title></g>`;
    }
    return `<g class="mw-gun-layer">${html}</g>`;
  });
  write_machineGunHitTargets(function () {
    return Array.from({
      length: G.F + 1
    }, (_, t) => mwGuns(t).map(g => {
      const p = mwGunPosition(g);
      return `<rect class="mg-hit-target" transform="${uprightAt(p.x+p.direction*26,p.y-6)}" x="${p.x - 20}" y="${p.y - 15}" width="45" height="31" fill="transparent" pointer-events="all" cursor="pointer" data-act="object" data-arg="mg:${t}:${g.index}"><title>Machine gun ${g.index + 1} · click for orders</title></rect>`;
    }).join('')).join('');
  });
  mwEmplacementsBefore = mgEmplacements;
  write_mgEmplacements(function () {
    mwCombatState();
    return Array.from({
      length: 6
    }, (_, t) => mwGuns(t).map(g => {
      const p = mwGunPosition(g);
      return `<g pointer-events="none" transform="translate(${p.x} ${p.y}) scale(${p.direction} 1)">${mgEmplacement()}</g>`;
    }).join('')).join('');
  });
  mwOpenObjectBefore = openObject;
  write_openObject(function (key, event) {
    const parts = key.split(':');
    if (parts[0] === 'mg') {
      mwOpenObjectBefore('mg:' + parts[1], event);
      G.ui.radial.gunIndex = +(parts[2] || 0);
      G.ui.aimGun = {
        t: +parts[1],
        index: +(parts[2] || 0)
      };
      draw();
      return;
    }
    mwOpenObjectBefore(key, event);
  });
  WORKS.mgBuild = {
    name: 'Build machine gun',
    men: MW_COMBAT.guns.men,
    ammo: MW_COMBAT.guns.costAmmo,
    rations: MW_COMBAT.guns.costRations,
    dur: MW_COMBAT.guns.duration
  };
  WORKS.mgRebuild = {
    name: 'Rebuild destroyed machine gun',
    men: 2,
    ammo: 8,
    rations: 2,
    dur: 150
  };
  mwWorkBlockBefore = workBlock;
  write_workBlock(function (type, idx) {
    mwCombatState();
    if (type === 'mgBuild' && mwGuns(idx).length >= MW_COMBAT.guns.limit) return 'Maximum three emplacements in this trench';
    if (type === 'mgRebuild' && !mwGuns(idx).some(g => g.mgDestroyed)) return 'No destroyed emplacement here';
    return mwWorkBlockBefore(type, idx);
  });
  mwWorkOverlayBefore = trenchManagementOverlay;
  write_trenchManagementOverlay(function () {
    let html = mwWorkOverlayBefore();
    return html.replace('<h3>Build machine gun</h3><p>undefined', '<h3>Build machine gun</h3><p>Add a fixed nest with its own ammunition and crew. The first is in the middle, the second at the bottom, and the third at the top. Maximum three per trench. Crew and belts must be supplied after construction.').replace('<h3>Rebuild destroyed machine gun</h3><p>undefined', '<h3>Rebuild destroyed machine gun</h3><p>Restore one wrecked emplacement. Rebuilt guns are empty and need a crew.');
  });
  mwProjectsBefore = processTrenchProjects;
  write_processTrenchProjects(function () {
    mwCombatState();
    const held = [];
    for (let t = 0; t < 6; t++) {
      const T = G.trenches[t],
        p = T.project;
      if (!p || !['mgBuild', 'mgRebuild'].includes(p.type)) continue;
      T.project = null;
      held.push({
        t,
        p
      });
    }
    mwProjectsBefore();
    for (const {
      t,
      p
    } of held) {
      const T = G.trenches[t],
        crew = p.workerIds.map(byId).filter(s => s?.alive && !s.wounded && s.role === 'work');
      if (owner(t) !== 0 || crew.length < WORKS[p.type].men) {
        crew.forEach(returnFromWork);
        msg(`Machine-gun work stopped in ${tn(t)}: the working party is unavailable.`);
        continue;
      }
      if (G.adminSeconds < p.endsAt) {
        T.project = p;
        continue;
      }
      if (p.type === 'mgBuild' && mwGuns(t).length < MW_COMBAT.guns.limit) T.extraGuns.push(mwFreshGun());else {
        const gun = mwGuns(t).find(g => g.mgDestroyed);
        if (gun) {
          gun.mgDestroyed = false;
          gun.mgCondition = 100;
          gun.mgObserved = true;
          gun.mgAmmo = 0;
          gun.mgJam = 0;
        }
      }
      crew.forEach(returnFromWork);
      msg(`Machine-gun emplacement ready in ${tn(t)}. Assign a crew and allow ammunition to arrive.`);
      draw();
    }
  });
  mwPosBefore = posOf;
  mwGunReliefPathCache = new WeakMap();
  mwGunReliefTripIndex = {
    source: null,
    count: -1,
    byId: null
  };
  write_posOf(function (s, R) {
    if (s.role === 'gunRelief') {
      const trip = mwGunReliefTrip(s.id);
      if (trip) return {
        ...mwGunReliefPosition(trip),
        walk: trip.age < trip.duration,
        flip: trip.to < trip.from
      };
    }
    return mwPosBefore(s, R);
  });
  mwPanelBefore = battlefieldObjectPanelMarkup;
  write_battlefieldObjectPanelMarkup(function () {
    const m = G.ui.radial;
    if (m?.type !== 'mg') return mwPanelBefore();
    mwCombatState();
    const t = m.arg,
      index = m.gunIndex || 0,
      g = mwGunState(t, index),
      c = mwGunCrew(t, index),
      selected = sel(),
      canCrew = selected.t === t && selected.fit.length > 0,
      ready = mwGunActive(t, index),
      relief = G.gunReliefs?.find(r => r.trips.some(q => q.emplacement === `${t}:${index}`)),
      waiting = !!relief,
      why = !c.length ? 'No gunner assigned' : !mwReliefCandidates(t, index).length ? 'No rested, fit replacement in this or an adjacent connected trench' : '';
    const btn = (a, label, disabled = false, title = '') => `<button data-act="${a}" ${disabled ? 'disabled' : ''} title="${tourEscape(title)}">${label}</button>`;
    let actions = g.mgDestroyed ? btn('mwGunWorks', 'Rebuild in Trench works') : (c.length ? btn('unmanMG', 'Unman machine gun', !G.running || waiting) : btn('mg', 'Man machine gun', !G.running || waiting || !canCrew)) + btn('mwRotateGun', 'Rotate crew', !G.running || !c.length || !!why || waiting, why);
    return `<section class="selection-panel"><header><div><b>Machine gun ${index + 1} · ${tn(t)}</b><span>${g.mgDestroyed ? 'DESTROYED · rebuild required' : `${c.length}/2 crew · ${g.mgAmmo}/${g.mgCapacity || 120} rounds · condition ${Math.round(g.mgCondition ?? 100)}% · ${G.seconds < (g.mgJam || 0) ? 'Out of action' : g.mgClock > 0 ? Math.ceil(g.mgClock) + 's reload' : 'Ready'}`}</span></div><button class="orders-close" data-act="ordersClose">ESC</button></header><nav>${actions}</nav><div class="orders-detail">${c.length ? c.map(s => `<p>${tourEscape(label(s))}: fatigue ${Math.round(s.fat)}% · morale ${Math.round(soldierMorale(s))}%</p>`).join('') : '<p>Select fit riflemen from this trench to assign a crew.</p>'}<p>${relief ? relief.blocked ? 'Crew relief halted at a cut connection. Repair the route the party is using to resume.' : relief.returning ? 'The exchange was interrupted; both soldiers are walking back to their starting places.' : 'Crew relief and the old gunner are walking to exchange billets.' : why || 'Fresh relief is available. Rotation exchanges the crew and sends tired gunners to rest.'}</p><p>Each burst uses five rounds. Fatigue and morale affect the crew’s reload speed. Guns cannot hit protected trench occupants.</p></div></section>`;
  });
  mwActBefore = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'sel') {
      const s = byId(+arg);
      if (s?.role === 'mg' && s.side === 0 && !multiSelectHeld(event) && event) {
        openObject(`mg:${s.t}:${s.mgGun || 0}`, event);
        return;
      }
    }
    if (action === 'object' && String(arg || '').startsWith('mg:') && tutorial) tutorial.mg = true;
    const m = G?.ui.radial;
    if (m?.type === 'mg') {
      const t = m.arg,
        index = m.gunIndex || 0,
        g = mwGunState(t, index);
      if (action === 'mwRotateGun') {
        mwRotateGun(t, index);
        return;
      }
      if (action === 'mwGunWorks') {
        G.ui.trenchPick = t;
        G.ui.trenchMenu = true;
        G.ui.radial = null;
        draw();
        return;
      }
      if (action === 'unmanMG') {
        if (!G.running || mwGunChangingCrew(t, index)) return;
        const crew = mwGunCrew(t, index);
        for (const soldier of crew) {
          soldier.role = 'line';
          soldier.mgGun = 0;
          soldier.job = null;
          delete soldier.mgSlot;
          soldier.idleNext = G.seconds + rnd(12, 30);
        }
        if (crew.length) msg(`Machine gun ${index + 1} in ${tn(t)} unmanned; crew returned to rifle duty.`);
        draw();
        return;
      }
      if (action === 'mg') {
        const S = sel();
        if (S.t !== t || !S.fit.length) {
          toast('Select fit riflemen from this trench first');
          return;
        }
        mwAssignGunCrew(t, index, S.fit);
        draw();
        return;
      }
    }
    mwActBefore(action, arg, event);
  });
  mwSimBefore = simStep;
  write_simStep(function (dt) {
    mwCombatState();
    mwSimBefore(dt);
    if (!G.result) mwCombatStep(dt);
  });
  mwMapBefore = mapSvg;
  write_mapSvg(function () {
    let html = mwMapBefore(),
      p = G.ui.pointer;
    const target = G.lastArtilleryTarget;
    if (p && ['shell', 'gas', 'smoke'].includes(G.ui.aiming)) {
      const r = mwArtilleryScatter(p.x, p.y);
      html = html.replace('</svg>', `<circle class="mw-scatter-preview" cx="${p.x}" cy="${p.y}" r="${r}" fill="#e9dfb7" fill-opacity=".025" stroke="#e9dfb7" stroke-opacity=".45" stroke-width="1" stroke-dasharray="3 4" pointer-events="none"/></svg>`);
    } else if (target && target.until > G.seconds) html = html.replace('</svg>', `<g pointer-events="none" opacity=".4"><circle cx="${target.x}" cy="${target.y}" r="${target.r}" fill="none" stroke="#e9dfb7" stroke-width="1" stroke-dasharray="3 4"/><path d="M${target.x - 3} ${target.y}h6M${target.x} ${target.y - 3}v6" stroke="#e9dfb7"/></g></svg>`);
    return html;
  });
  mwSceneBefore = updateScene;
  write_updateScene(function () {
    mwSceneBefore();
    const layer = document.querySelector('.mw-gun-layer'),
      gunKey = mwGunSceneKey();
    if (layer && layer.dataset.renderKey !== gunKey) {
      layer.outerHTML = machineGunSvg();
      const updated = document.querySelector('.mw-gun-layer');
      if (updated) updated.dataset.renderKey = gunKey;
    }
    const wire = document.querySelector('.mw-wire-sectors');
    if (wire) {
      const key = G.trenches.map(t => t.wireSections?.join(',')).join(';');
      if (wire.dataset.state !== key) {
        wire.outerHTML = wireSvg(battlefieldBounds());
        const updated = document.querySelector('.mw-wire-sectors');
        if (updated) updated.dataset.state = key;
      }
    }
    const preview = document.querySelector('.mw-scatter-preview');
    if (preview && G.ui.pointer) {
      preview.setAttribute('cx', G.ui.pointer.x);
      preview.setAttribute('cy', G.ui.pointer.y);
      preview.setAttribute('r', mwArtilleryScatter(G.ui.pointer.x, G.ui.pointer.y));
    }
  });
  
  // Perf: the wire art (~4,000 SVG nodes) only changes when wire sections change, so cache it,
  // and stamp the same change-keys the scene update checks, so it isn't rebuilt after each redraw.
  mwWireSvgUncached = wireSvg;
  mwWireCache = {
    key: null,
    html: ''
  };
  write_wireSvg(function (bounds) {
    mwCombatState();
    for (const T of G.trenches) if (T.wireSections?.some(v => v > 0)) T.wireWasBuilt = true;
    const state = G.trenches.map(t => t.wireSections?.join(',')).join(';');
    const key = [bounds.x, bounds.y, bounds.w, bounds.h, centralSapBuilt() ? 1 : 0, state, ...G.trenches.map((T, t) => [wireX(t), wireOff(t), T.wireWasBuilt ? 1 : 0].join('/'))].join('|');
    if (mwWireCache.key !== key) mwWireCache = {
      key,
      html: mwWireSvgUncached(bounds).replace('<g class="mw-wire-sectors"', '<g class="mw-wire-sectors" data-state="' + state + '"')
    };
    return mwWireCache.html;
  });
  mwGunSvgUnkeyed = machineGunSvg;
  write_machineGunSvg(function () {
    const key = mwGunSceneKey();
    return mwGunSvgUnkeyed().replace('<g class="mw-gun-layer"', '<g class="mw-gun-layer" data-render-key="' + key.replace(/"/g, '&quot;') + '"');
  });
  // Night patrols: held cover, audible work and physical bombing, using saved raid records.
}
