// casualties and rotation. Installed by composition.js in the original registration order.
import { mwVisionWitnessed } from './soldier-vision.js';
import { G } from './runtime.js';
import { CAP, HOSPITAL, OFF_MAP, OPEN_ROLES, XPN, XS, clamp, difficultyMoraleLoss, rnd } from './configuration.js';
import { tLen } from './terrain-art.js';
import { assaultInTrench, byId, foodRecovery, inT, isRain, label, linkState, msg, soldierMorale, tn, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { clearBilletMovement, connectionTravelPoints, ensureWaitingSpot, makeMoveRoute, posOf, rows, settleFriendlyBillets, trenchBillet, trenchRoutePoints, trenchXAt } from './movement-and-work.js';
import { draw } from './scene-and-interface.js';
import { mwRestRole } from './rest-and-dugouts.js';

// ---------- casualties ----------
export function removeFromAssault(s) {
  const a = G.assault[s.side];
  if (a) a.ids = a.ids.filter(id => id !== s.id);
}

export function dropRescue(r) {
  const t = byId(r.target);
  if (t && t.alive && t.rescuedBy === r.bearer) {
    t.rescuedBy = null;
    t.injury = {
      x: r.x,
      y: r.y
    };
  }
  G.rescues = G.rescues.filter(x => x !== r);
}

export function leaveParty(s) {
  if (G.raid?.memberIds?.includes(s.id)) {
    G.raid.casualties ||= [];
    const loss = G.raid.casualties.find(x => x.id === s.id);
    if (loss) loss.wounded = !!s.alive && !!s.wounded;else G.raid.casualties.push({
      id: s.id,
      wounded: !!s.alive && !!s.wounded
    });
  }
  removeFromAssault(s);
  if (G.raid) G.raid.ids = G.raid.ids.filter(id => id !== s.id);
  const r = G.rescues.find(r => r.bearer === s.id);
  if (r) dropRescue(r);
}

export function wound(s, x, y, cause, gas) {
  const contact = s.side === 0 && assaultInTrench(s);
  const open = s.side === 0 && OPEN_ROLES.includes(s.role) && !contact && !s.rescuedBy;
  s.wounded = true;
  s.heal = 0;
  s.job = null;
  s.severe = !gas && Math.random() < (open ? .5 : .3);
  leaveParty(s);
  G.selection = G.selection.filter(id => id !== s.id);
  if (open && s.severe) {
    s.role = 'down';
    s.bleed = 0;
    s.injury = {
      x: clamp(x, XS[Math.max(0, G.F)] + 26, XS[Math.min(5, G.F + 1)] - 26),
      y: clamp(y, 90, 440)
    };
    msg(`${label(s)} is badly wounded and lying out in no man’s land. Only a stretcher party can bring him in.`);
  } else {
    if (s.role !== 'move') s.role = contact ? 'down' : 'line';
    s.injury = contact ? {
      x,
      y
    } : null;
    if (contact) s.bleed = 0;
    if (s.side === 0) {
      msg(gas ? `${label(s)} is overcome by gas.` : `${label(s)} is ${s.severe ? 'badly' : 'lightly'} wounded ${cause}.`);
      if (!contact) queueHospitalEvac(s);
    }
  }
  if (s.side === 0) G.sides[0].morale = clamp(G.sides[0].morale - difficultyMoraleLoss(1));
}

export function rearHospitalRoute(from, start) {
  const build = side => {
    const top = side === 'top',
      entryY = top ? 80 : 470,
      pts = [{
        x: start.x,
        y: start.y
      }];
    const push = (x, y) => {
      const last = pts.at(-1);
      if (Math.hypot(last.x - x, last.y - y) > .5) pts.push({
        x,
        y
      });
    };
    push(trenchXAt(from, start.y), start.y);
    for (const point of trenchRoutePoints(from, start.y, entryY)) push(point.x, point.y);
    for (let trench = from; trench > 0; trench--) {
      for (const point of connectionTravelPoints(trench, trench - 1, side)) push(point.x, point.y);
    }
    const approach = top ? [[22, 80], [0, 90], [-36, 90], [-60, 80], [-82, 80], [-105, 95], [-105, 145], [-105, 205], [-105, 265], [-105, 325], [-105, 385], [-105, 425], [-82, 425]] : [[22, 470], [0, 480], [-36, 480], [-60, 470], [-82, 470], [-105, 455], [-105, 425], [-82, 425]];
    for (const [x, y] of approach) push(x, y);
    return {
      side,
      pts,
      total: tLen(pts)
    };
  };
  const top = build('top'),
    bottom = build('bottom');
  return top.total < bottom.total ? top : bottom;
}

export function routePoint(points, p) {
  if (!points?.length) return {
    x: HOSPITAL.x,
    y: HOSPITAL.y,
    walk: true
  };
  let total = 0;
  for (let i = 1; i < points.length; i++) total += Math.hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y);
  let left = total * clamp(p, 0, 1);
  for (let i = 1; i < points.length; i++) {
    const a = points[i - 1],
      b = points[i],
      d = Math.hypot(b.x - a.x, b.y - a.y);
    if (left <= d || i === points.length - 1) {
      const q = d ? Math.min(1, left / d) : 1;
      return {
        x: a.x + (b.x - a.x) * q,
        y: a.y + (b.y - a.y) * q,
        walk: true
      };
    }
    left -= d;
  }
  return {
    ...points.at(-1),
    walk: true
  };
}

export function hospitalRouteClear(from) {
  for (let link = 0; link < from; link++) if (linkState(link) === 'cut') return false;
  return true;
}

export function queueHospitalEvac(patient) {
  if (!patient?.alive || patient.side !== 0 || !patient.wounded || patient.role === 'down' || patient.role === 'retreat' || patient.role === 'hospital' || G.hospitalRuns.some(r => r.patient === patient.id)) return;
  const from = Math.max(0, Math.min(G.F, patient.t));
  if (!hospitalRouteClear(from)) return;
  const start = posOf(patient, rows()),
    medic = inT(from, 0).find(s => s.id !== patient.id && !s.wounded && s.role === 'line') || inT(0, 0).find(s => s.id !== patient.id && !s.wounded && s.role === 'line');
  patient.recoveryEstimate = patient.severe ? 180 : 90;
  for (const m of G.moves) m.ids = m.ids.filter(id => id !== patient.id);
  patient.role = 'hospital';
  patient.t = -1;
  if (!medic) {
    patient.recoverAt = G.adminSeconds + patient.recoveryEstimate;
    msg(`${label(patient)} is admitted by the hospital orderly. Estimated recovery: ${patient.recoveryEstimate} seconds; no stretcher bearer was available.`);
    return;
  }
  medic.role = 'medic';
  const route = rearHospitalRoute(from, start),
    run = {
      patient: patient.id,
      medic: medic.id,
      from,
      phase: 'in',
      progress: 0,
      duration: Math.max(24, route.total / 24) * (isRain() ? 1.5 : 1),
      path: route.pts,
      route: route.side
    };
  G.hospitalRuns.push(run);
  msg(`${label(medic)} takes ${label(patient)} to the hospital via the ${route.side} communication trench. Recovery time after arrival: ${patient.recoveryEstimate} seconds.`);
}

export function hospitalPath(r, p) {
  if (r.path?.length) return routePoint(r.path, r.phase === 'out' ? 1 - p : p);
  const start = {
      x: trenchXAt(r.from, 470),
      y: 470
    },
    end = HOSPITAL,
    back = {
      x: XS[0],
      y: 470
    };
  if (p < .42) {
    const q = p / .42;
    return r.phase === 'in' ? {
      x: start.x + (back.x - start.x) * q,
      y: 470,
      walk: true
    } : {
      x: back.x + (start.x - back.x) * q,
      y: 470,
      walk: true
    };
  }
  const q = (p - .42) / .58;
  return r.phase === 'in' ? {
    x: back.x + (end.x - back.x) * q,
    y: 470 + (end.y - 470) * q,
    walk: true
  } : {
    x: end.x + (back.x - end.x) * q,
    y: end.y + (470 - end.y) * q,
    walk: true
  };
}

export function advanceHospitalRuns(dt) {
  for (const patient of G.men) if (patient.alive && patient.side === 0 && patient.role === 'hospital' && patient.recoverAt > G.adminSeconds - dt) patient.recoverAt += dt * (1 - foodRecovery());
  for (const r of G.hospitalRuns.slice()) {
    const patient = byId(r.patient),
      medic = byId(r.medic);
    if (!patient?.alive) {
      if (medic?.alive) {
        medic.role = 'line';
        medic.t = 0;
      }
      G.hospitalRuns = G.hospitalRuns.filter(x => x !== r);
      continue;
    }
    if (r.phase === 'in') {
      r.progress += dt / r.duration;
      if (r.progress >= 1) {
        r.progress = 0;
        r.phase = 'care';
        patient.role = 'hospital';
        patient.recoverAt = G.adminSeconds + patient.recoveryEstimate;
        msg(`${label(patient)} reaches the hospital. Recovery estimate: ${patient.recoveryEstimate} seconds.`);
      }
    } else if (r.phase === 'care' && G.adminSeconds >= patient.recoverAt) {
      r.phase = 'out';
      r.progress = 0;
      msg(`${label(patient)} is cleared to return from the hospital. The orderly party is carrying him back to his trench.`);
    } else if (r.phase === 'out') {
      r.progress += dt / r.duration;
      if (r.progress >= 1) {
        patient.role = 'line';
        patient.t = Math.max(0, Math.min(G.F, r.from));
        patient.wounded = false;
        patient.severe = false;
        patient.injury = null;
        patient.heal = 0;
        patient.fat = Math.max(patient.fat, 25);
        if (medic?.alive) {
          medic.role = 'line';
          medic.t = 0;
          medic.fat = clamp(medic.fat + 8);
        }
        G.hospitalRuns = G.hospitalRuns.filter(x => x !== r);
        msg(`${label(patient)} returns from the hospital fit for light duty.`);
      }
    }
  }
  for (const patient of G.men.filter(s => s.alive && s.side === 0 && s.role === 'hospital' && !G.hospitalRuns.some(r => r.patient === s.id))) {
    if (patient.recoverAt && G.adminSeconds >= patient.recoverAt) {
      patient.role = 'line';
      patient.t = 0;
      patient.wounded = false;
      patient.severe = false;
      patient.injury = null;
      patient.heal = 0;
      patient.recoverAt = 0;
      msg(`${label(patient)} completes hospital recovery and returns fit for light duty.`);
    } else if (!patient.recoverAt) {
      const medic = inT(0, 0).find(s => s.id !== patient.id && !s.wounded && s.role === 'line');
      if (medic) {
        medic.role = 'medic';
        G.hospitalRuns.push({
          patient: patient.id,
          medic: medic.id,
          from: 0,
          phase: 'in',
          progress: 0,
          duration: 24
        });
        msg(`${label(medic)} is assigned to collect ${label(patient)} for hospital admission.`);
      }
    }
  }
}

export function casualty(s, x, y, cause) {
  if (!s || !s.alive) return;
  const side = s.side,
    gas = cause.includes('gas');
  if (gas) {
    const mask = clamp(G.sides[side].gasMasks || 0);
    if (Math.random() >= .24 - .215 * mask / 100) {
      if (!s.wounded) wound(s, x, y, cause, true);
      return;
    }
  }
  const witnessed = mwVisionWitnessed(s);
  if (witnessed) G.hit = {
    x,
    y,
    until: performance.now() + 240
  };
  if (!gas && side === 0 && !s.wounded && Math.random() < .42) {
    wound(s, x, y, cause, false);
    return;
  }
  s.alive = false;
  leaveParty(s);
  G.selection = G.selection.filter(id => id !== s.id);
  G.dead.push({
    x,
    y,
    side,
    witnessed
  });
  if (G.dead.length > 40) G.dead.shift();
  if (side === 0) {
    G.dayLosses++;
    G.campaignLosses++;
    if (G.week) {
      G.week.casualties++;
      G.week.confirmedDeaths = (G.week.confirmedDeaths || 0) + 1;
      updateWeeklyObjectives();
    }
  }
  G.sides[side].morale = clamp(G.sides[side].morale - difficultyMoraleLoss(side === 0 && s.xp === 2 ? 4 : 2, side));
  if (side === 0 && s.xp >= 1 && s.t >= 0 && s.t <= G.F && inT(s.t, 0).length && !sectionNco(s.t)) msg(`The ${tn(s.t)} has lost its last NCO. Without a corporal the men there will wear down faster.`);
  if (side === 0) {
    G.mail.unshift({
      day: G.dayCount,
      text: `You write to the family of ${label(s)}.${s.letter ? ' His last letter from home goes back with his effects.' : ''}`
    });
    G.fallen.push(`${label(s)} — ${cause}`);
    msg(`${label(s)}${s.xp ? ', a ' + XPN[s.xp] + ' soldier,' : ''} is killed ${cause}.`);
  }
}

export function sectionNco(t, exceptId = 0) {
  if (t < 0 || t > G.F) return null;
  return inT(t, 0).filter(s => s.id !== exceptId && !s.wounded && s.xp >= 1).sort((a, b) => b.xp - a.xp)[0] || null;
}

export function ncoEffect(soldier) {
  const leader = sectionNco(soldier.t, soldier.id);
  return !leader ? {
    drain: 1,
    rest: 1
  } : leader.xp >= 2 ? {
    drain: .7,
    rest: 1.2
  } : {
    drain: .85,
    rest: 1.1
  };
}

export function individualMoraleStep(step) {
  const worn = [];
  for (const soldier of G.men) {
    if (!soldier.alive || soldier.side !== 0) continue;
    const previous = soldierMorale(soldier);
    const atFront = soldier.role === 'assault' || soldier.t === G.F && !OFF_MAP.includes(soldier.role);
    if (soldier.role === 'sleep') {
      const wet = 1 - .6 * (G.trenches[soldier.t]?.water || 0) / 100;
      soldier.morale = clamp(previous + step * (soldier.rest?.shelter ? .08 : .045) * foodRecovery() * wet);
    } else if (atFront) {
      const experience = [1, .65, .4][soldier.xp] ?? 1;
      const pressure = G.assault.some(Boolean) ? 1.6 : 1;
      soldier.morale = clamp(previous - difficultyMoraleLoss(step * .03 * experience * pressure * ncoEffect(soldier).drain));
    } else if (soldier.t >= 0 && soldier.t < G.F && !OFF_MAP.includes(soldier.role) || soldier.role === 'hospital') {
      soldier.morale = clamp(previous + step * .055 * foodRecovery() * (soldier.role === 'hospital' ? 1 : ncoEffect(soldier).rest));
    } else soldier.morale = previous;
    if (previous >= 20 && soldier.morale < 20) worn.push(label(soldier));
  }
  if (worn.length) msg(worn.length === 1 ? `${worn[0]} is worn down by front-line duty. Relieve him before another assault.` : `${worn.length} men are worn down by front-line duty: ${worn.join(', ')}. Relieve them before another assault.`);
}

export function rotationRoute(start, end, from, to, lane = 0) {
  const points = [{
    x: start.x,
    y: start.y
  }];
  if (from === to) {
    for (const p of trenchRoutePoints(from, start.y, end.y, lane)) {
      const last = points.at(-1);
      if (Math.hypot(last.x - p.x, last.y - p.y) > .01) points.push(p);
    }
    const last = points.at(-1);
    if (Math.hypot(last.x - end.x, last.y - end.y) > .01) points.push({
      x: end.x,
      y: end.y
    });
  } else {
    let cursor = start;
    for (let line = from; line !== to;) {
      const next = line + Math.sign(to - from);
      const stop = next === to ? end : trenchBillet(next, end.y);
      const route = makeMoveRoute(cursor, stop, line, next, 0);
      const lanePoints = lane ? route.pts.map((point, i) => i === 0 || i === route.pts.length - 1 ? point : {
        x: point.x + lane,
        y: point.y
      }) : route.pts;
      points.push(...lanePoints.slice(1));
      cursor = stop;
      line = next;
    }
  }
  let total = 0;
  for (let i = 1; i < points.length; i++) total += Math.hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y);
  return {
    pts: points,
    total
  };
}

export function rotationPlan() {
  const pairs = [],
    from = clamp(G.ui.rotationFrom ?? G.F, 0, G.F);
  const neighbours = [from - 1, from + 1].filter(t => t >= 0 && t <= G.F);
  const to = neighbours.includes(G.ui.rotationTo) ? G.ui.rotationTo : neighbours[0];
  const result = (reason = '') => ({
    pairs,
    from,
    to,
    neighbours,
    remaining: Math.max(0, outgoing.length - pairs.length),
    reason
  });
  const outgoing = inT(from, 0).filter(s => (s.role === 'line' || mwRestRole(s)) && !s.wounded).sort((a, b) => a.rounds - b.rounds || soldierMorale(a) - soldierMorale(b) || b.fat - a.fat);
  if (G.rotation) return result('A rotation is already underway.');
  if (to === undefined) return result('There is no adjacent friendly line available.');
  if (G.attackPending || G.assault.some(Boolean) || G.raid) return result('Wait until the current attack or raid ends.');
  if (G.moves.some(move => move.side === 0)) return result('Wait for existing trench movements to finish.');
  if (linkState(Math.min(from, to)) === 'cut') return result('The connection is cut. Repair it before rotating.');
  const replacements = inT(to, 0).filter(s => (s.role === 'line' || mwRestRole(s)) && !s.wounded && s.rounds === 10 && s.fat < 70 && soldierMorale(s) >= 40).sort((a, b) => soldierMorale(b) - soldierMorale(a) || a.fat - b.fat);
  // Each pair vacates exactly the billets it reserves: only the net final count matters.
  if (inT(from, 0).length > CAP || inT(to, 0).length > CAP) return result('Resolve surplus men before rotating these lines.');
  for (let i = 0; i < Math.min(outgoing.length, replacements.length); i++) pairs.push({
    out: outgoing[i],
    incoming: replacements[i]
  });
  return result(pairs.length ? '' : !outgoing.length ? 'There are no available riflemen in this line to relieve.' : 'No fit replacements are ready in the other line. Replacements need 10 rounds, at least 40 morale and fatigue below 70.');
}

export function startRotation() {
  const plan = rotationPlan();
  if (!G.running || !plan.pairs.length) {
    toast(plan.reason || 'Resume the battle to order a rotation');
    return;
  }
  const trips = [];
  for (const pair of plan.pairs) {
    const front = ensureWaitingSpot(pair.out),
      rear = ensureWaitingSpot(pair.incoming);
    if (!front || !rear) continue;
    for (const [soldier, target] of [[pair.out, rear], [pair.incoming, front]]) {
      const start = posOf(soldier),
        from = soldier.t;
      const route = rotationRoute(start, target, from, target.t);
      const weather = (isRain() ? 1.5 : 1) * (1 + .6 * Math.max(G.trenches[from]?.water || 0, G.trenches[target.t]?.water || 0) / 100) * (soldier.wounded || soldier.fat >= 70 ? 1.7 : 1) * (soldier.wounded && soldier.severe ? 1.5 : 1);
      trips.push({
        id: soldier.id,
        from,
        to: target.t,
        home: {
          ...soldier.fixedSpot
        },
        target: {
          ...target
        },
        route,
        lane: 0,
        age: 0,
        duration: Math.max(16, route.total / 24 * (route.penalty || 1) * weather)
      });
      clearBilletMovement(soldier);
      soldier.moveTarget = {
        ...target
      };
      soldier.role = 'rotation';
    }
  }
  if (!trips.length) {
    toast('No billets are available for this exchange. The men remain in place.');
    return;
  }
  G.rotation = {
    trips,
    from: plan.from,
    to: plan.to,
    relieved: trips.length / 2,
    remaining: plan.remaining
  };
  G.deploymentAuto = false;
  G.selection = [];
  G.ui.rotationMenu = false;
  G.ui.radial = null;
  msg(`${trips.length / 2} men assigned relief between ${tn(plan.from)} and ${tn(plan.to)}; ${plan.remaining} remain in ${tn(plan.from)}. The parties exchange billets through the communication trench.`);
  draw();
}

export function advanceRotation(dt) {
  const rotation = G.rotation;
  if (!rotation) return;
  let interrupted = false;
  for (const trip of rotation.trips) {
    const soldier = byId(trip.id);
    if (!soldier?.alive || soldier.role !== 'rotation') continue;
    const lost = trip.from > G.F || trip.to > G.F;
    if (lost) {
      interrupted = true;
      break;
    }
  }
  if (interrupted) {
    // Retrace the part of each route already walked and return to its reserved billet.
    for (const trip of rotation.trips) {
      if (trip.returning) continue;
      const progress = clamp(trip.age / trip.duration, 0, 1),
        point = routePoint(trip.route.pts, progress);
      let length = trip.route.total * progress;
      const visited = [trip.route.pts[0]];
      for (let i = 1; i < trip.route.pts.length; i++) {
        const previous = trip.route.pts[i - 1],
          next = trip.route.pts[i];
        const segment = Math.hypot(next.x - previous.x, next.y - previous.y);
        if (length < segment) break;
        visited.push(next);
        length -= segment;
      }
      trip.route = {
        pts: [point, ...visited.reverse()],
        total: trip.route.total * progress
      };
      trip.duration = Math.max(1, trip.route.total / 24);
      trip.age = 0;
      trip.returning = true;
      trip.to = trip.from;
      trip.target = trip.home;
      const soldier = byId(trip.id);
      if (soldier?.role === 'rotation') soldier.moveTarget = {
        ...trip.home
      };
    }
    if (!rotation.interrupted) {
      rotation.interrupted = true;
      msg('The relief route was cut or a trench fell. The rotation party is returning to its departure billets.');
    }
  }
  if (rotation.trips.some(trip => trip.routeWaiting)) return;
  for (const trip of rotation.trips) trip.age = Math.min(trip.duration, trip.age + dt);
  if (rotation.trips.some(trip => byId(trip.id)?.alive && byId(trip.id)?.role === 'rotation' && trip.age < trip.duration)) return;
  for (const trip of rotation.trips) {
    const soldier = byId(trip.id);
    if (!soldier?.alive || soldier.role !== 'rotation') continue;
    soldier.role = 'line';
    soldier.t = trip.to;
    soldier.fixedSpot = {
      ...trip.target
    };
    soldier.moveTarget = null;
    soldier.idleNext = G.seconds + rnd(12, 30);
  }
  G.rotation = null;
  settleFriendlyBillets();
  msg(rotation.interrupted ? 'The relief party is back. Review the routes before ordering another rotation.' : `${rotation.relieved ?? rotation.trips.length / 2} men relieved, ${rotation.remaining ?? 0} remain in ${tn(rotation.from ?? G.F)}. The exchanged parties have reached their billets.`);
}

export function rotationMenuMarkup() {
  if (!G.ui.rotationMenu) return '';
  const plan = rotationPlan();
  const pairs = plan.pairs.map(pair => `<p><b>${label(pair.out)}</b> · ${pair.out.rounds}/10 rounds · ${Math.round(soldierMorale(pair.out))}% morale → ${tn(pair.incoming.t)}<br>
    Replacement ${label(pair.incoming)} · 10/10 rounds · ${Math.round(soldierMorale(pair.incoming))}% morale</p>`).join('');
  return `<section class="recon-screen" role="dialog" aria-modal="true" aria-label="Troop rotation"><article class="recon-card" style="max-height:90dvh;overflow:auto;position:relative">
    <button data-act="rotationClose" style="float:right;color:white;background:#57452f">ESC</button><small>RELIEF ORDER</small><h2>Rotate ${tn(plan.from)}</h2>
    <p>Exchange available riflemen with loaded, rested men in an adjacent line. Gun crews remain on duty. Both parties walk through the communication trench, even when both lines are full.</p>
    <div class="orders-secondary">${plan.neighbours.map(t => `<button data-act="rotationLine" data-arg="${t}" aria-pressed="${t === plan.to}">${t === plan.to ? '✓ ' : ''}${tn(t)}</button>`).join('')}</div>
    <p>${plan.pairs.length} men can be relieved; ${plan.remaining} remain in ${tn(plan.from)}. Travel takes at least 16 simulation seconds, increasing with distance, mud and route damage. Men rearm only on arrival at an ammunition stock.</p>
    ${pairs || `<p>${plan.reason}</p>`}
    <button data-act="rotationConfirm" ${!G.running || !plan.pairs.length ? 'disabled' : ''}>Order rotation · ${plan.pairs.length} pairs</button>
  </article></section>`;
}
// ---------- movement ----------

export function write_rearHospitalRoute(value) { return rearHospitalRoute = value; }
export function write_queueHospitalEvac(value) { return queueHospitalEvac = value; }
export function write_advanceHospitalRuns(value) { return advanceHospitalRuns = value; }
export function write_hospitalPath(value) { return hospitalPath = value; }
export function write_rotationRoute(value) { return rotationRoute = value; }
export function write_wound(value) { return wound = value; }
export function write_casualty(value) { return casualty = value; }
export function write_startRotation(value) { return startRotation = value; }

export function install_casualties_and_rotation() {
  
}
