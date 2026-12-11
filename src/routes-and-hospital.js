// routes and hospital. Installed by composition.js in the original registration order.
import { G, mwFrameLastStep } from './runtime.js';
import { CAP, clamp } from './configuration.js';
import { tLen } from './terrain-art.js';
import { byId, foodRecovery, inT, isRain, label, msg, tn } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { hospitalPath, hospitalRouteClear, queueHospitalEvac, rearHospitalRoute, rotationRoute, routePoint, write_advanceHospitalRuns, write_hospitalPath, write_queueHospitalEvac, write_rearHospitalRoute, write_rotationRoute } from './casualties-and-rotation.js';
import { assignWorkParty, chooseWaitingSpot, connectionTravelPoints, makeMoveRoute, movePos, posOf, reservedWaitingSpots, standingOverlap, trenchBillet, trenchRoutePoints, validTrenchBillet, workRoutePrefix, write_assignWorkParty, write_makeMoveRoute } from './movement-and-work.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { troopSvg, write_troopSvg } from './soldier-rendering.js';
import { baseTroopSvg, communicationDamageSites } from './trench-and-map-rendering.js';
import { trenchManagementOverlay, write_trenchManagementOverlay } from './aiming-and-tour-end.js';
import { draw, write_draw } from './scene-and-interface.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { battlefieldObjectPanelMarkup, write_battlefieldObjectPanelMarkup } from './selection-orders.js';

export let mwHospitalPathBase, mwHospitalTroopBase, mwAssignWorkBase, mwRouteManagementBase, mwHospitalPanelBase, mwRootActBase, mwRotationRouteBase, mwRootTickBase, mwRootDrawBase;

// Integrated startup below.

// Independent communication routes and physical hospital journeys.
export function mwEnsureRoutes() {
  if (!G?.links) return;
  for (const L of G.links) {
    const descriptor = Object.getOwnPropertyDescriptor(L, 'hp');
    if (descriptor?.get) continue;
    const hp = Number.isFinite(L.hp) ? L.hp : 100;
    L.routes ||= {
      top: {
        hp,
        dug: !!L.dug
      },
      bottom: {
        hp,
        dug: !!L.dug
      }
    };
    for (const kind of ['top', 'bottom']) L.routes[kind] ||= {
      hp,
      dug: !!L.dug
    };
    Object.defineProperty(L, 'hp', {
      enumerable: true,
      configurable: true,
      get() {
        return Math.min(this.routes.top.hp, this.routes.bottom.hp);
      },
      set(value) {
        for (const r of Object.values(this.routes)) r.hp = clamp(value);
      }
    });
  }
}

export function mwRouteHp(i, kind) {
  mwEnsureRoutes();
  return G.links[i]?.routes[kind]?.hp ?? 0;
}

export function mwRouteState(i, kind) {
  const h = mwRouteHp(i, kind);
  return h >= 70 ? 'ok' : h >= 30 ? 'damaged' : 'cut';
}

export function mwBestRoute(i) {
  return mwRouteHp(i, 'top') >= mwRouteHp(i, 'bottom') ? 'top' : 'bottom';
}

export function mwLinkState(i) {
  return mwRouteState(i, mwBestRoute(i));
}

export function mwDamageRoute(i, kind, amount) {
  mwEnsureRoutes();
  const r = G.links[i]?.routes[kind];
  if (!r) return;
  r.hp = clamp(r.hp - amount);
  if (r.hp < 30) r.dug = false;
}

export function mwRepairRoute(i, kind, amount) {
  mwEnsureRoutes();
  const r = G.links[i]?.routes[kind];
  if (!r) return;
  r.hp = clamp(r.hp + amount);
  if (r.hp >= 70) r.dug = true;
}

export function mwNearestRoute(i, x, y) {
  return communicationDamageSites(i).sort((a, b) => Math.hypot(a.x - x, a.y - y) - Math.hypot(b.x - x, b.y - y))[0]?.kind || 'bottom';
}

export function mwAvailableRoute(start, end, from, to) {
  const choices = ['top', 'bottom'].filter(kind => mwRouteState(Math.min(from, to), kind) !== 'cut').map(kind => {
    const c = connectionTravelPoints(from, to, kind),
      pts = [start, ...trenchRoutePoints(from, start.y, c[0].y), ...c, ...trenchRoutePoints(to, c.at(-1).y, end.y), end];
    return {
      pts,
      total: tLen(pts),
      connection: kind,
      links: [{
        index: Math.min(from, to),
        kind
      }],
      penalty: mwRouteState(Math.min(from, to), kind) === 'damaged' ? 1.8 : 1
    };
  });
  return choices.sort((a, b) => a.total * a.penalty - b.total * b.penalty)[0] || null;
}

export function mwMoveDuration(m) {
  const ids = m.routeIds || m.ids,
    men = (ids || []).map(byId).filter(Boolean),
    from = clamp(m.from, 0, 5),
    to = clamp(m.to, 0, 5),
    weather = (isRain() ? 1.5 : 1) * (1 + .6 * Math.max(G.trenches[from]?.water || 0, G.trenches[to]?.water || 0) / 100) * (men.some(s => s.wounded || s.fat >= 70) ? 1.7 : 1) * (men.some(s => s.wounded && s.severe) ? 1.5 : 1);
  return Math.max(16, ...(m.routes || []).map(route => route.total / 24 * (route.penalty || 1) * weather));
}
// Find the shortest usable sequence, including switching between top and bottom in a middle line.

export function mwHospitalDestination(patient, preferred) {
  const candidates = [Math.min(G.F, Math.max(0, preferred)), ...Array.from({
    length: G.F + 1
  }, (_, i) => i)].filter((t, i, a) => a.indexOf(t) === i);
  for (const t of candidates) {
    if (!hospitalRouteClear(t)) continue;
    const returning = G.hospitalRuns.filter(r => r.patient !== patient.id && r.phase === 'out' && r.from === t).length;
    if (inT(t, 0).length + returning >= CAP) continue;
    const spot = chooseWaitingSpot(t, patient.hospitalHome || {
      y: 258
    }, patient.id);
    if (spot) return {
      t,
      spot
    };
  }
  return null;
}

export function mwHospitalReturn(r, patient) {
  const dest = mwHospitalDestination(patient, r.from);
  if (!dest) {
    r.waiting = 'Recovered · waiting for an open billet';
    return false;
  }
  if (r.waitingAtTrench) {
    const start = r.waitSpot || routePoint(r.path, 0),
      route = makeMoveRoute(start, dest.spot, r.from, dest.t, 0);
    if (!route || route.blocked) return false;
    r.path = route.pts;
    r.links = route.links;
    r.directOut = true;
    r.duration = Math.max(16, (route.cost ?? route.total) / 24) * (isRain() ? 1.5 : 1);
  } else {
    const route = rearHospitalRoute(dest.t, dest.spot);
    if (!route) return false;
    r.path = route.pts;
    r.links = route.links;
    r.directOut = false;
    r.duration = Math.max(16, (route.cost ?? route.total) / 24) * (isRain() ? 1.5 : 1);
  }
  r.from = dest.t;
  r.destination = dest.spot;
  r.phase = 'out';
  r.progress = 0;
  r.waiting = '';
  r.waitingAtTrench = false;
  msg(`${label(patient)} has recovered and walks back to ${tn(dest.t)}. Travel: ${Math.ceil(r.duration)}s.`);
  return true;
}

export function mwRouteRepairOrder(index, kind) {
  if (!G.running) {
    toast('Resume the battle to order repairs.');
    return;
  }
  if (index < 0 || index >= G.F || !G.links[index]) return;
  if (mwRouteHp(index, kind) >= 100) {
    toast('This route is already serviceable.');
    return;
  }
  if (G.men.some(s => s.alive && s.role === 'work' && s.job?.type === 'link' && s.job.idx === index && s.job.route === kind)) {
    toast('A party is already repairing this route.');
    return;
  }
  const crew = [...inT(index, 0), ...inT(index + 1, 0)].filter(s => s.role === 'line' && !s.wounded && s.fat < 85).slice(0, 3);
  if (!crew.length) {
    toast('At least one fit soldier in either connected trench is needed.');
    return;
  }
  assignWorkParty(crew, {
    type: 'link',
    idx: index,
    route: kind
  });
  G.selection = G.selection.filter(id => !crew.some(s => s.id === id));
  msg(`${crew.length} men walk to repair the ${kind} route between ${tn(index)} and ${tn(index + 1)}. The other route is unaffected.`);
  draw();
}

export function mwRoutePairSignature(from, to) {
  const index = Math.min(from, to);
  return `${mwRouteState(index, 'top')}:${mwRouteState(index, 'bottom')}`;
}

export function mwAlignMoveArrays(m) {
  const ids = m.ids || [],
    oldIds = m.routeIds || ids,
    oldRoutes = m.routes || [],
    oldHomes = m.homeSpots || [],
    oldTargets = m.targetSpots || [];
  const aligned = ids.length === oldIds.length && ids.every((id, i) => oldIds[i] === id) && oldRoutes.length === ids.length && oldHomes.length === ids.length && oldTargets.length === ids.length;
  if (aligned) return;
  const routes = [],
    homes = [],
    targets = [];
  for (let i = 0; i < ids.length; i++) {
    const id = ids[i],
      found = oldIds.indexOf(id),
      j = found >= 0 ? found : i,
      soldier = byId(id),
      home = oldHomes[j] || soldier?.fixedSpot || trenchBillet(m.from, 258),
      target = oldTargets[j] || soldier?.moveTarget || trenchBillet(m.to, home.y);
    const route = oldRoutes[j]?.pts?.length ? oldRoutes[j] : mwAvailableRoute(home, target, m.from, m.to) || {
      pts: [{
        x: home.x,
        y: home.y
      }],
      total: 0,
      links: [{
        index: Math.min(m.from, m.to),
        kind: 'top'
      }, {
        index: Math.min(m.from, m.to),
        kind: 'bottom'
      }],
      penalty: 1,
      blocked: true
    };
    routes.push(route);
    homes.push({
      ...home
    });
    targets.push({
      ...target
    });
  }
  m.routeIds = ids.slice();
  m.routes = routes;
  m.homeSpots = homes;
  m.targetSpots = targets;
}

export function mwRefreshMovingRoutes() {
  for (const m of G.moves) {
    if (m.done) continue;
    mwAlignMoveArrays(m);
    const signature = mwRoutePairSignature(m.from, m.to),
      blocked = m.routes?.some(route => route.blocked || route.links?.some(link => mwRouteState(link.index, link.kind) === 'cut'));
    if (!blocked) {
      m.routeWaiting = false;
      m.routeWaitSignature = '';
      continue;
    }
    if (m.routeWaiting && m.routeWaitSignature === signature) continue;
    const plans = new Array(m.ids.length);
    let failed = false;
    for (let i = 0; i < m.ids.length; i++) {
      const id = m.ids[i],
        j = (m.routeIds || m.ids).indexOf(id),
        old = m.routes[j],
        home = m.homeSpots[j],
        dest = m.targetSpots[j],
        current = movePos(m, j),
        newRoute = mwAvailableRoute(home, dest, m.from, m.to);
      if (!old?.pts?.length || !newRoute) {
        failed = true;
        break;
      }
      const visited = workRoutePrefix(old.pts, old.total * clamp(m.age / m.dur, 0, 1)),
        pts = [current, ...visited.reverse(), ...newRoute.pts.slice(1)];
      plans[j] = {
        ...newRoute,
        pts,
        total: tLen(pts)
      };
    }
    if (failed) {
      m.routeWaiting = true;
      m.routeWaitSignature = signature;
      continue;
    }
    m.routes = plans;
    m.age = 0;
    m.dur = mwMoveDuration(m);
    m.routeWaiting = false;
    m.routeWaitSignature = '';
  }
  if (G.rotation) for (const trip of G.rotation.trips) {
    const signature = mwRoutePairSignature(trip.from, trip.to),
      blocked = trip.route.links?.some(link => mwRouteState(link.index, link.kind) === 'cut');
    if (trip.returning) {
      if (blocked) {
        trip.routeWaiting = true;
        trip.routeWaitSignature = signature;
      } else {
        trip.routeWaiting = false;
        trip.routeWaitSignature = '';
      }
      continue;
    }
    if (!blocked) {
      trip.routeWaiting = false;
      trip.routeWaitSignature = '';
      continue;
    }
    if (trip.routeWaiting && trip.routeWaitSignature === signature) continue;
    const current = routePoint(trip.route.pts, trip.age / trip.duration),
      visited = workRoutePrefix(trip.route.pts, trip.route.total * clamp(trip.age / trip.duration, 0, 1)),
      route = rotationRoute(trip.home, trip.target, trip.from, trip.to, trip.lane || 0);
    if (route.blocked) {
      trip.routeWaiting = true;
      trip.routeWaitSignature = signature;
      continue;
    }
    route.pts = [current, ...visited.reverse(), ...route.pts.slice(1)];
    route.total = tLen(route.pts);
    trip.route = route;
    trip.age = 0;
    trip.duration = Math.max(16, route.total / 24 * (route.penalty || 1) * (isRain() ? 1.5 : 1));
    trip.routeWaiting = false;
    trip.routeWaitSignature = '';
  }
}


export function install_routes_and_hospital() {
  write_makeMoveRoute(function (start, end, from, to, slot) {
    return mwAvailableRoute(start, end, from, to) || {
      pts: [start],
      total: 0,
      blocked: true,
      links: [],
      penalty: 1
    };
  });
  // Find the shortest usable sequence, including switching between top and bottom in a middle line.
  write_rearHospitalRoute(function (from, start) {
    let paths = [{
      pts: [start],
      point: start,
      cost: 0,
      links: []
    }];
    for (let t = from; t > 0; t--) {
      const next = [];
      for (const kind of ['top', 'bottom']) {
        if (mwRouteState(t - 1, kind) === 'cut') continue;
        const c = connectionTravelPoints(t, t - 1, kind);
        for (const path of paths) {
          const part = [...trenchRoutePoints(t, path.point.y, c[0].y), ...c],
            pts = [...path.pts, ...part];
          next.push({
            pts,
            point: c.at(-1),
            cost: path.cost + tLen([path.point, ...part]) * (mwRouteState(t - 1, kind) === 'damaged' ? 1.8 : 1),
            links: [...path.links, {
              index: t - 1,
              kind
            }]
          });
        }
      }
      paths = next.sort((a, b) => a.cost - b.cost).slice(0, 4);
      if (!paths.length) return null;
    }
    const all = [];
    for (const path of paths) for (const side of ['top', 'bottom']) {
      const top = side === 'top',
        y = top ? 80 : 470,
        tail = [...trenchRoutePoints(0, path.point.y, y), ...(top ? [[22, 80], [0, 90], [-36, 90], [-60, 80], [-82, 80], [-105, 95], [-105, 425], [-82, 425]] : [[22, 470], [0, 480], [-36, 480], [-60, 470], [-82, 470], [-105, 455], [-105, 425], [-82, 425]]).map(([x, y]) => ({
          x,
          y
        }))];
      const pts = [...path.pts, ...tail];
      all.push({
        pts,
        total: tLen(pts),
        cost: path.cost + tLen([path.point, ...tail]),
        side,
        links: path.links
      });
    }
    return all.sort((a, b) => a.cost - b.cost)[0];
  });
  write_queueHospitalEvac(function (patient) {
    if (!patient?.alive || patient.side !== 0 || !patient.wounded || ['down', 'retreat', 'hospital'].includes(patient.role) || G.hospitalRuns.some(r => r.patient === patient.id)) return;
    const from = clamp(patient.t, 0, G.F);
    if (!hospitalRouteClear(from)) return;
    const start = {
        ...posOf(patient)
      },
      route = rearHospitalRoute(from, start);
    if (!route) return;
    const medic = patient.severe ? inT(from, 0).find(s => s.id !== patient.id && !s.wounded && s.role === 'line') || inT(0, 0).find(s => !s.wounded && s.role === 'line') : null;
    if (patient.severe && !medic) {
      patient.evacWaiting = 'No fit stretcher bearer is available';
      return;
    }
    patient.hospitalHome = {
      ...(patient.fixedSpot || start),
      t: from
    };
    patient.recoveryEstimate = patient.severe ? 180 : 90;
    patient.recoverAt = 0;
    patient.evacWaiting = '';
    for (const m of G.moves) {
      const oldIds = (m.routeIds || m.ids).slice(),
        routeIndex = oldIds.indexOf(patient.id),
        idIndex = m.ids.indexOf(patient.id),
        j = routeIndex >= 0 ? routeIndex : idIndex;
      m.routeIds = oldIds;
      if (idIndex >= 0) m.ids.splice(idIndex, 1);
      if (routeIndex >= 0) m.routeIds.splice(routeIndex, 1);else m.routeIds = m.routeIds.filter(id => id !== patient.id);
      for (const key of ['routes', 'homeSpots', 'targetSpots']) if (j >= 0 && Array.isArray(m[key])) m[key].splice(j, 1);
      if (!m.ids.length) m.done = true;
    }
    patient.role = 'hospital';
    patient.t = -1;
    patient.injury = null;
    if (medic) {
      medic.hospitalHome = {
        ...(medic.fixedSpot || posOf(medic)),
        t: medic.t
      };
      medic.role = 'medic';
    }
    G.hospitalRuns.push({
      patient: patient.id,
      medic: medic?.id ?? null,
      walking: !patient.severe,
      from,
      phase: 'in',
      progress: 0,
      duration: Math.max(24, (route.cost ?? route.total) / (patient.severe ? 12 : 9)) * (isRain() ? 1.5 : 1),
      path: route.pts,
      links: route.links,
      route: route.side
    });
    msg(`${label(patient)} ${patient.severe ? 'is carried by ' + label(medic) : 'walks slowly'} to the hospital. Treatment takes ${patient.recoveryEstimate}s after arrival; hunger can slow recovery.`);
  });
  write_advanceHospitalRuns(function (dt) {
    // Migrate older patients without sending them instantly back to a trench.
    for (const patient of G.men.filter(s => s.alive && s.side === 0 && s.role === 'hospital' && !G.hospitalRuns.some(r => r.patient === s.id))) G.hospitalRuns.push({
      patient: patient.id,
      medic: null,
      walking: !patient.severe,
      from: patient.hospitalHome?.t ?? 0,
      phase: 'care',
      progress: 0,
      duration: 24
    });
    for (const r of G.hospitalRuns.slice()) {
      const patient = byId(r.patient),
        medic = byId(r.medic);
      if (!patient?.alive) {
        if (medic?.alive) {
          medic.role = 'line';
          medic.t = medic.hospitalHome?.t ?? 0;
        }
        G.hospitalRuns = G.hospitalRuns.filter(x => x !== r);
        continue;
      }
      if (r.phase === 'care') {
        patient.recoverAt ||= G.adminSeconds + (patient.recoveryEstimate || 90);
        if (patient.recoverAt > G.adminSeconds - dt) patient.recoverAt += dt * (1 - foodRecovery());
        if (G.adminSeconds >= patient.recoverAt) mwHospitalReturn(r, patient);
        continue;
      }
      if (r.phase === 'out' && r.waitingAtTrench && !r.destination) {
        mwHospitalReturn(r, patient);
        if (!r.destination) continue;
      }
      if (r.links?.some(l => mwRouteState(l.index, l.kind) === 'cut')) {
        if (r.directOut) {
          r.waiting = 'Return route cut · waiting at the last safe point';
          continue;
        }
        // Retrace already walked ground, then take the other usable route; never jump across a collapse.
        if (!r.detouring) {
          const oriented = r.phase === 'out' ? r.path.slice().reverse() : r.path;
          const visited = workRoutePrefix(oriented, tLen(oriented) * clamp(r.progress, 0, 1));
          const current = hospitalPath(r, r.progress);
          r.detouring = {
            phase: r.phase,
            originPath: r.path,
            originDuration: r.duration,
            originLinks: r.links
          };
          r.path = [current, ...visited.slice().reverse()];
          r.detourAge = 0;
          r.detourDuration = Math.max(1, tLen(r.path) / 12);
        }
        r.waiting = 'Route collapsed · returning to a safe junction';
      }
      if (r.detouring) {
        r.detourAge += dt;
        if (r.detourAge < r.detourDuration) continue;
        const old = r.detouring;
        r.detouring = null;
        r.progress = 0;
        r.phase = old.phase;
        if (r.phase === 'in') {
          const home = patient.hospitalHome || trenchBillet(r.from, 258),
            route = rearHospitalRoute(r.from, home);
          if (!route) {
            r.path = old.originPath;
            r.links = old.originLinks;
            r.duration = old.originDuration;
            r.waiting = 'Both routes cut · awaiting repair';
            continue;
          }
          r.path = route.pts;
          r.links = route.links;
          r.duration = Math.max(24, route.total / (r.walking ? 9 : 12));
        } else if (!mwHospitalReturn(r, patient)) {
          r.waiting = 'Return route blocked · waiting for a usable route';
          continue;
        }
        r.waiting = '';
      }
      if (!hospitalRouteClear(r.from)) {
        r.waiting = 'Both routes cut · awaiting repair';
        continue;
      }
      r.waiting = '';
      r.progress += dt / r.duration;
      if (r.progress < 1) continue;
      if (r.phase === 'in') {
        r.phase = 'care';
        r.progress = 0;
        patient.recoverAt = G.adminSeconds + (patient.recoveryEstimate || 90);
        msg(`${label(patient)} is admitted inside the hospital. Treatment: ${patient.recoveryEstimate || 90}s at normal food readiness.`);
      } else {
        const dest = r.destination;
        if (!dest || !validTrenchBillet(dest, r.from) || reservedWaitingSpots(r.from, patient.id).some(spot => standingOverlap(spot, dest)) || inT(r.from, 0).length >= CAP) {
          r.destination = null;
          r.progress = 1;
          r.waitingAtTrench = true;
          r.waitSpot = routePoint(r.path, 0);
          r.waiting = 'Recovered · waiting at the trench for an open billet';
          continue;
        }
        patient.role = 'line';
        patient.t = r.from;
        patient.fixedSpot = {
          ...dest,
          t: r.from
        };
        patient.wounded = false;
        patient.severe = false;
        patient.injury = null;
        patient.heal = 0;
        patient.recoverAt = 0;
        patient.fat = Math.max(25, patient.fat);
        patient.idleNext = G.seconds + 15;
        if (medic?.alive) {
          medic.role = 'line';
          medic.t = medic.hospitalHome?.t ?? 0;
          medic.fixedSpot = medic.hospitalHome;
          medic.fat = clamp(medic.fat + 8);
        }
        G.hospitalRuns = G.hospitalRuns.filter(x => x !== r);
        msg(`${label(patient)} returns to ${tn(patient.t)} fit for light duty.`);
      }
    }
  });
  mwHospitalPathBase = hospitalPath;
  write_hospitalPath(function (r, p) {
    if (r.detouring) return routePoint(r.path, r.detourAge / r.detourDuration);
    if (r.directOut && r.path?.length) return routePoint(r.path, p);
    return mwHospitalPathBase(r, p);
  });
  mwHospitalTroopBase = troopSvg;
  write_troopSvg(function (s) {
    const r = G.hospitalRuns.find(r => r.patient === s.id);
    if (!r || !r.walking && r.phase !== 'out') return mwHospitalTroopBase(s);
    const html = baseTroopSvg(s);
    return r.phase === 'in' ? html.replace('<title>', '<rect x="-1" y="-12" width="4" height="2" fill="#e5dbc1"/><title>') : html;
  });
  // Each repair party is assigned to one route and walks to that bank's work site.
  mwAssignWorkBase = assignWorkParty;
  write_assignWorkParty(function (crew, job) {
    if (job.type === 'link' && !job.route) job = {
      ...job,
      route: mwRouteHp(job.idx, 'top') <= mwRouteHp(job.idx, 'bottom') ? 'top' : 'bottom'
    };
    return mwAssignWorkBase(crew, job);
  });
  mwRouteManagementBase = trenchManagementOverlay;
  write_trenchManagementOverlay(function () {
    let html = mwRouteManagementBase();
    if (!html) return html;
    const t = clamp(G.ui.trenchPick || 0, 0, G.F),
      links = [t - 1, t].filter(i => i >= 0 && i < G.F);
    const rows = links.map(i => `<h4>${tn(i)} ↔ ${tn(i + 1)}</h4>${['top', 'bottom'].map(kind => {
      const crew = G.men.filter(s => s.alive && s.role === 'work' && s.job?.type === 'link' && s.job.idx === i && s.job.route === kind),
        hp = mwRouteHp(i, kind);
      return `<p>${kind === 'top' ? 'Top' : 'Bottom'} · ${hp.toFixed(0)}% · ${mwRouteState(i, kind)} <button data-act="routeRepair" data-arg="${i}:${kind}" ${!G.running || hp >= 100 || crew.length ? 'disabled' : ''} title="${crew.length ? 'Repair party assigned' : hp >= 100 ? 'Already serviceable' : 'No stores cost; working party restores 0.25 condition per second per fit worker, plus travel time'}">${crew.length ? 'Repairing · ' + Math.ceil((100 - hp) / (.25 * crew.length)) + 's work left' : 'Repair route'}</button></p>`;
    }).join('')}`).join('');
    return html.replace('<footer>', `<section class="route-repair-list"><h3>Communication routes</h3>${rows || '<p>No friendly connection at this trench.</p>'}</section><footer>`);
  });
  mwHospitalPanelBase = battlefieldObjectPanelMarkup;
  write_battlefieldObjectPanelMarkup(function () {
    let html = mwHospitalPanelBase();
    if (G.ui.radial?.type !== 'hospital') return html;
    html = html.replace(/incoming stretcher parties/g, 'incoming patients');
    if (G.ui.ordersTab === 'care') {
      const list = G.hospitalRuns.map(r => {
        const s = byId(r.patient);
        if (!s?.alive) return '';
        const phase = r.waiting || r.phase === 'care' && `In hospital · ${Math.ceil(Math.max(0, (s.recoverAt || G.adminSeconds + (s.recoveryEstimate || 90)) - G.adminSeconds) / foodRecovery())}s care remaining` || `${r.phase === 'in' ? r.walking ? 'Walking to hospital' : 'Stretcher to hospital' : 'Walking back to ' + tn(r.from)} · ${Math.ceil((1 - r.progress) * r.duration)}s travel`;
        return `<li><b>${tourEscape(label(s))}</b> · ${phase}</li>`;
      }).join('');
      const why = !G.running ? 'Resume the battle to coordinate care.' : 'Recovery is automatic after arrival. Light wounds: 90s; serious wounds: 180s. Hunger slows treatment. Recovered men walk to their assigned trench, or wait for a free billet and route. Treatment has no extra stores cost.';
      html = html.replace(/<ul class="orders-report-list">[\s\S]*?<\/ul>/, `<ul class="orders-report-list">${list || '<li>No admitted patients.</li>'}</ul>`);
      html = html.replace('</section>', `<p title="${why}">${why}</p></section>`);
    }
    return html;
  });
  mwRootActBase = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'routeRepair') {
      const [i, kind] = String(arg).split(':');
      mwRouteRepairOrder(+i, kind);
      return;
    }
    if (action === 'objectCare' && G.ui.radial?.type === 'hospital') {
      G.ui.ordersTab = 'care';
      for (const s of G.men.filter(s => s.alive && s.side === 0 && s.wounded && s.role === 'line')) queueHospitalEvac(s);
      toast('Recovery register opened. Treatment begins after arrival; no additional stores cost.');
      draw();
      return;
    }
    mwRootActBase(action, arg, event);
  });
  mwRotationRouteBase = rotationRoute;
  write_rotationRoute(function (start, end, from, to, lane = 0) {
    const r = mwRotationRouteBase(start, end, from, to, lane);
    r.links = [];
    r.penalty = 1;
    for (let t = from; t !== to;) {
      const next = t + Math.sign(to - from),
        route = mwAvailableRoute(t === from ? start : trenchBillet(t, end.y), next === to ? end : trenchBillet(next, end.y), t, next);
      if (!route) {
        r.blocked = true;
        break;
      }
      r.links.push(...route.links);
      r.penalty *= route.penalty || 1;
      t = next;
    }
    return r;
  });
  mwRootTickBase = tick;
  write_tick(function (dt) {
    mwEnsureRoutes();
    if (mwFrameLastStep) mwRefreshMovingRoutes();
    mwRootTickBase(dt);
  });
  mwRootDrawBase = draw;
  write_draw(function () {
    mwEnsureRoutes();
    mwRootDrawBase();
  });
  mwEnsureRoutes();
  draw();
  
  // Captain's reference notes, stores ledger and temporary attention highlights.
}
