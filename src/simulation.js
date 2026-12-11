// simulation. Installed by composition.js in the original registration order.
import { G, write_mwFrameLastStep } from './runtime.js';
import { CAP, OFF_MAP, XS, clamp, difficultyMoraleLoss, isScriptedCampaign, pick, rnd } from './configuration.js';
import { advanceSupplyRuns, alive, byId, campaignDawn, campaignMorning, crewAll, dawnAndDusk, fogHit, foodRecovery, inT, isNight, isRain, isolated, label, later, linkState, mgActive, msg, owner, soldierMorale, stockLine, supplyReadinessStep, tn, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { finish } from './lighting-and-lifecycle.js';
import { advanceHospitalRuns, advanceRotation, casualty, hospitalRouteClear, individualMoraleStep, queueHospitalEvac, routePoint } from './casualties-and-rotation.js';
import { advanceWaitingSpotWalks, advanceWorkTravel, connectionTravelPoints, posOf, reservedWaitingSpots, returnFromWork, settleFriendlyBillets, standingOverlap, trenchRoutePoints, updateTrenchLife, validTrenchBillet, workReady } from './movement-and-work.js';
import { advanceRetreatWalks, beginTrenchFight, crossTime, endAssault, rescueWoundedOnRecall, sendHome, trenchFightStep } from './assaults.js';
import { gasTick, impact } from './artillery-and-gas.js';
import { processTrenchProjects } from './orders.js';
import { assaultWhy, raidStep, rescueStep, smoked, weatherGround } from './friendly-raids.js';
import { ai } from './enemy-actions.js';
import { finishTour, machineGunMuzzle, openMachineGunTarget } from './aiming-and-tour-end.js';
import { draw, updateScene } from './scene-and-interface.js';
import { dispatchPending, tourDispatchDelay } from './scripted-campaign-and-saves.js';
import { regionalPressure } from './company-events.js';
import { enemyRaidStep, enemyRaidVisible, flareStep } from './night-watch.js';
import { mwBestRoute, mwMoveDuration, mwRepairRoute, mwRouteHp } from './routes-and-hospital.js';
import { mwRationChange, mwRationNumber } from './journal-guides.js';
import { mwGunReliefsStep, mwGunnerReadiness, mwPrepareShell } from './emplacements-and-wire.js';
import { mwTargetDetected, mwGunCanSee, mwVisionGunFired } from './soldier-vision.js';

// ---------- simulation ----------
export function tick(dt) {
  G.seconds += dt;
  G.adminSeconds = (G.adminSeconds || 0) + dt;
  G.acc += dt;
  G.simAcc += dt;
  const busy = G.assault[0] || G.assault[1],
    previousDay = G.dayMinute;
  G.dayMinute = (G.dayMinute + dt * 1.5 * (busy ? .28 : 1)) % 1440;
  if (G.dayMinute < previousDay) campaignDawn();
  if (previousDay < 360 && G.dayMinute >= 360) campaignMorning();
  advanceWorkTravel();
  processTrenchProjects();
  dawnAndDusk(previousDay, dt);
  if (G.attackStage) G.attackStage.age = Math.min(G.attackStage.dur, G.attackStage.age + dt);
  const due = G.pending.filter(p => p.at <= G.seconds);
  G.pending = G.pending.filter(p => p.at > G.seconds);
  for (const p of due) dispatchPending(p);
  advanceHospitalRuns(dt);
  advanceSupplyRuns(dt);
  advanceRotation(dt);
  mwGunReliefsStep(dt);
  advanceWaitingSpotWalks(dt);
  advanceRetreatWalks(dt);
  G.weatherLeft = Math.max(0, G.weatherLeft - dt);
  if (isRain() && G.weatherLeft === 0) {
    G.weather = 'Clear';
    msg('The heavy rain eases; movement returns to normal.');
  }
  G.nextEvent -= dt;
  if (G.nextEvent <= 0) {
    const event = Math.random();
    if (event < .55) {
      G.weather = 'Heavy rain';
      G.weatherLeft = rnd(120, 240);
      msg('HEAVY RAIN settles over the sector. The approaches and communication trenches turn to mud; movement and recovery slow.');
    } else if (event < .88) {
      G.wind *= -1;
      msg(`The wind shifts ${G.wind === 1 ? 'toward the enemy' : 'back toward your trenches'}. Check it before ordering gas.`);
    } else if (G.tour) {/* Scripted tour rat infestation is scheduled on Day 9. */} else {
      const loss = Math.min(2, Math.floor(G.sides[0].rations));
      mwRationChange(-loss, 'Damp stores spoilage');
      G.sides[0].equipment = Math.max(0, G.sides[0].equipment - 2);
      msg(`A damp stores inspection finds spoiled rations and corroded fittings. ${mwRationNumber(loss)} rations and some equipment readiness are lost.`);
    }
    G.nextEvent = rnd(300, 600);
  }
  G.nextShell -= dt * regionalPressure();
  if (G.nextShell <= 0 && G.F >= 0) {
    G.nextShell = rnd(600, 900);
    const r = Math.random();
    if (r < .4 || G.F === 0) G.shells.push(mwPrepareShell({
      x: 1000,
      y: 240,
      tx: XS[G.F],
      side: 1,
      kind: 'trench',
      idx: G.F
    }));else if (r < .78) {
      const i = Math.random() < .6 ? G.F - 1 : Math.floor(Math.random() * G.F),
        route = Math.random() < .5 ? 'top' : 'bottom',
        target = routePoint(connectionTravelPoints(i, i + 1, route), .53);
      G.shells.push(mwPrepareShell({
        x: 1000,
        y: 240,
        tx: target.x,
        ty: target.y,
        side: 1,
        kind: 'link',
        idx: i,
        route
      }));
    } else G.shells.push(mwPrepareShell({
      x: 1000,
      y: 240,
      tx: XS[G.F - 1],
      side: 1,
      kind: 'trench',
      idx: G.F - 1
    }));
  }
  G.nextHQOrder -= dt;
  if (G.nextHQOrder <= 0 && !G.hqPending && !G.hqOrder) {
    G.hqPending = true;
    msg('A dispatch from battalion headquarters is on its way by telephone and runner.');
    const type = Math.random() < .5 ? 'hold' : 'patrol';
    later(rnd(45, 90) + tourDispatchDelay(), 'headquarters', {
      type
    });
    G.nextHQOrder = rnd(1200, 1800);
  }
  if (G.hqOrder && G.seconds >= G.hqOrder.deadline) {
    G.sides[0].morale = clamp(G.sides[0].morale - 4);
    msg('The battalion order went unanswered. Confidence in the company has suffered.');
    G.hqOrder = null;
  }
  for (let side = 0; side < 2; side++) {
    const a = G.assault[side];
    if (!a) continue;
    if (!a.ids.length) {
      if (side === 0) msg((a.engaged ? 'No fit attackers remain in the contested trench.' : 'No fit attackers remain in the open.') + ' ' + assaultWhy(a));else {
        msg(a.engaged ? 'The last enemy attacker is brought down inside your trench. The position is secure again.' : 'The enemy attack is cut down before it reaches your wire.');
        if (G.week && !a.repulseCounted) {
          G.week.repelled++;
          updateWeeklyObjectives();
        }
        if (G.tour && G.dayCount >= 7 && G.dayCount <= 13) G.tour.enemyRepelled = (G.tour.enemyRepelled || 0) + 1;
      }
      if (side === 1 && !a.repulseCounted) G.sides[0].morale = clamp(G.sides[0].morale + 6);
      endAssault(side, 10);
      continue;
    }
    a.oldPos = a.pos;
    a.elapsed = (a.elapsed || 0) + dt;
    if (!a.engaged) a.pos = clamp(a.pos + (a.returning ? -1 : 1) * dt / crossTime(a.from, a.to), 0, 1);
    rescueWoundedOnRecall(side, a, a.oldPos, a.pos);
    if (a.returning && a.pos <= 0) {
      sendHome(side, a, a.n - a.ids.length);
      msg(side === 0 ? 'The survivors of the assault are back in their trench.' : 'The enemy survivors disappear back into their own line.');
      endAssault(side, 6);
    } else if (!a.returning && a.pos >= 1) {
      a.pos = 1;
      beginTrenchFight(side, a);
    }
  }
  for (const sh of G.shells) {
    if (sh.flight) {
      sh.elapsed += dt;
      const p = clamp(sh.elapsed / sh.flight, 0, 1);
      sh.x = sh.ox + (sh.tx - sh.ox) * p;
      sh.y = sh.oy + (sh.ty - sh.oy) * p - Math.sin(p * Math.PI) * (sh.arc || 48);
      if (p >= 1) {
        sh.done = true;
        impact(sh);
      }
    } else {
      const d = sh.side === 0 ? 1 : -1;
      sh.x += d * 620 * dt;
      if (d * (sh.x - sh.tx) >= 0) {
        sh.done = true;
        impact(sh);
      }
    }
  }
  G.shells = G.shells.filter(x => !x.done);
  for (const b of G.bullets) {
    // A delayed round advances only for the part of this tick after its firing time.
    const travelFactor = b.machineGun && G.timeSpeed === 8 ? .5 : 1;
    const travelTime = (b.startAt === undefined ? dt : Math.min(dt, Math.max(0, G.seconds - b.startAt))) * travelFactor;
    if (travelTime <= 0) continue;
    const vy = b.vy || 0,
      speedSquared = b.vx * b.vx + vy * vy;
    const timeToTarget = ((b.tx - b.x) * b.vx + (b.ty - b.y) * vy) / speedSquared;
    if (timeToTarget > travelTime) {
      b.x += b.vx * travelTime;
      b.y += vy * travelTime;
      continue;
    }
    b.x = b.tx;
    b.y = b.ty;
    b.done = true;
    G.impacts.push({
      x: b.tx,
      y: b.ty,
      age: 0,
      kind: b.rifle ? 'rifle' : 'mg'
    });
    if (b.suppressId) {
      const target = byId(b.suppressId);
      if (target?.alive && (b.visionValidated || visibleCombatTarget(target.side === 0 ? 1 : 0, target)) && Math.hypot(posOf(target).x - b.tx, posOf(target).y - b.ty) < 46) target.shaken = Math.max(target.shaken || 0, 3);
    }
    if (!b.hit) continue;
    if (b.id) {
      const target = byId(b.id);
      if (target?.alive && (b.visionValidated || visibleCombatTarget(target.side === 0 ? 1 : 0, target)) && (!b.rifle || Math.hypot(posOf(target).x - b.tx, posOf(target).y - b.ty) < 14) && (b.rifle || openMachineGunTarget(target))) {
        if (!b.rifle && target.role === 'assault') {
          const a = G.assault[target.side];
          if (a) a.mgLoss++;
        }
        casualty(target, b.tx, b.ty, b.rifle ? 'by rifle fire' : 'by machine-gun fire in the open');
      }
    } else if (b.trench !== undefined) {/* concealed trench occupants cannot be hit by machine-gun fire */}
  }
  G.bullets = G.bullets.filter(x => !x.done);
  for (const b of G.blasts) b.age += dt;
  G.blasts = G.blasts.filter(b => b.age < .8);
  for (const p of G.impacts) p.age += dt;
  G.impacts = G.impacts.filter(p => p.age < .38);
  for (const c of G.gas) gasTick(c, dt);
  G.gas = G.gas.filter(c => c.age < 11);
  for (const c of G.smoke) {
    c.age += dt;
    c.x += c.wind * 12 * dt;
  }
  G.smoke = G.smoke.filter(c => c.age < 45);
  raidStep(dt);
  rescueStep(dt);
  flareStep(dt);
  enemyRaidStep(dt);
  for (const m of G.moves) {
    if (m.done) continue;
    if (m.routeWaiting) continue;
    m.age += dt;
    if (m.age < m.dur) continue;
    const party = m.ids.map(byId).filter(x => x?.alive),
      dest = m.side === 0 ? Math.min(m.to, G.F) : Math.max(m.to, G.F + 1),
      blocked = !m.returning && (dest !== m.to || inT(dest, m.side).length + party.length > CAP || party.some(x => {
        const j = (m.routeIds || m.ids).indexOf(x.id),
          spot = m.targetSpots?.[j];
        return !validTrenchBillet(spot, dest) || reservedWaitingSpots(dest, x.id).some(p => standingOverlap(p, spot));
      }));
    if (blocked) {
      m.returning = true;
      m.age = 0;
      const oldFrom = m.from,
        oldHomes = m.homeSpots,
        oldTargets = m.targetSpots;
      m.from = m.to;
      m.to = oldFrom;
      m.homeSpots = oldTargets.map(p => ({
        ...p
      }));
      m.targetSpots = oldHomes.map(p => ({
        ...p
      }));
      m.routes = m.routes.map((r, j) => {
        const pts = r.pts.slice().reverse(),
          last = pts.at(-1),
          home = oldHomes[j];
        pts.push(...trenchRoutePoints(m.to, last.y, home.y), {
          x: home.x,
          y: home.y
        });
        let total = 0;
        for (let i = 1; i < pts.length; i++) total += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y);
        return {
          ...r,
          pts,
          total
        };
      });
      m.dur = mwMoveDuration(m);
      for (const x of party) x.moveTarget = {
        ...x.fixedSpot
      };
      if (m.side === 0) msg('The destination no longer has room. The party is walking back to its original waiting spots.');
      continue;
    }
    m.done = true;
    for (const x of party) {
      const j = (m.routeIds || m.ids).indexOf(x.id);
      x.t = m.to;
      x.role = 'line';
      x.fixedSpot = {
        ...m.targetSpots[j],
        t: m.to
      };
      x.moveTarget = null;
      x.arrivalStand = null;
      x.resupplyTarget = stockLine(m.to, x.side) ? {
        ...x.fixedSpot
      } : null;
      x.idleNext = G.seconds + rnd(12, 30);
    }
    if (m.side === 0 && party.length && !m.auto) msg(m.returning ? 'The party is back at its original waiting spots.' : `${party.length} men reach the ${tn(m.to)}.`);
  }
  G.moves = G.moves.filter(m => !m.done);
  if (G.simAcc >= .2) {
    const step = G.simAcc;
    G.simAcc = 0;
    settleFriendlyBillets();
    simStep(step);
  }
  if (G.result) return;
  if (!G.attackPending && !G.assault.some(Boolean) && !G.raid) {
    if (isScriptedCampaign() && G.reliefPending) {
      finishTour();
      return;
    }
    if (G.ui.briefingPending) {
      G.ui.briefingPending = false;
      G.ui.briefing = true;
      draw();
    }
  }
}

export function enemySoldierVisible(s) {
  if (!s || !s.alive || s.role === 'recon' || s.role === 'reserve') return false;
  if (s.side === 0) return true;
  return mwTargetDetected(0, s);
}

export function visibleCombatTarget(shooterSide, target) {
  if (!target || !target.alive || target.side === shooterSide || target.role === 'recon' || target.role === 'reserve' || target.role === 'assaultAssembly') return false;
  return mwTargetDetected(shooterSide, target);
}

export function fireRifleRound(shooter, target) {
  if (shooter.rounds <= 0) return;
  shooter.rounds--;
  if (shooter.side === 0 && !shooter.rounds) msg(`${label(shooter)} has no rifle rounds left. Order him back to a rear stock to rearm.`);
  const from = posOf(shooter),
    to = posOf(target),
    dx = to.x - from.x,
    dy = to.y - from.y,
    len = Math.hypot(dx, dy) || 1,
    ux = dx / len,
    uy = dy / len,
    range = len,
    weather = isRain() ? .72 : 1,
    night = isNight() ? .68 : 1,
    accuracy = Math.max(.08, Math.min(.34, .32 * (1 - range / 720) * weather * night));
  G.bullets.push({
    x: from.x + ux * 7,
    y: from.y + uy * 4,
    tx: to.x,
    ty: to.y,
    vx: ux * 780,
    vy: uy * 780,
    ux,
    uy,
    side: shooter.side,
    id: target.id,
    rifle: true,
    hit: Math.random() < accuracy * (shooter.side === 0 ? .35 + .65 * soldierMorale(shooter) / 100 : 1) * (smoked(from.x, from.y, to.x, to.y) ? .3 : 1) * fogHit()
  });
}

export function rifleCombatStep(step) {
  for (let side = 0; side < 2; side++) {
    G.rifleClock[side] = Math.max(0, G.rifleClock[side] - step);
    if (G.rifleClock[side] > 0) continue;
    const targets = [];
    for (const a of G.assault) {
      if (!a) continue;
      for (const id of a.ids) {
        const x = byId(id);
        if (x && x.alive && visibleCombatTarget(side, x)) targets.push(x);
      }
    }
    const defenders = G.men.filter(x => x.alive && x.side !== side && visibleCombatTarget(side, x) && x.role === 'line');
    targets.push(...defenders);
    const shooters = [];
    const assault = G.assault[side];
    if (assault) for (const id of assault.ids) {
      const x = byId(id);
      if (x && x.alive && !x.wounded) shooters.push(x);
    }
    for (const a of G.assault) if (a) {
      const trench = inT(a.to, side);
      for (const x of trench) if (x.role === 'line' && !x.wounded) shooters.push(x);
    }
    if (!shooters.length || !targets.length) {
      G.rifleClock[side] = .45;
      continue;
    }
    const armed = shooters.filter(x => x.rounds > 0);
    if (!armed.length) {
      G.rifleClock[side] = 1;
      continue;
    }
    const shooter = pick(armed),
      from = posOf(shooter),
      visible = targets.filter(x => Math.hypot(posOf(x).x - from.x, posOf(x).y - from.y) < 520);
    if (visible.length) {
      fireRifleRound(shooter, pick(visible));
      G.rifleClock[side] = rnd(2.2, 3.2);
    } else G.rifleClock[side] = .7;
  }
}

export function simStep(step) {
  const p = G.sides[0],
    e = G.sides[1],
    F = G.F;
  for (const k of Object.keys(p.cool)) p.cool[k] = Math.max(0, p.cool[k] - step);
  for (const T of G.trenches) {
    T.supp = Math.max(0, T.supp - step);
    T.mgClock = Math.max(0, T.mgClock - step);
    T.cover = Math.max(0, T.cover - step);
  }
  // machine guns: defensive fire on a wave in the open, and covering fire from the attackers' own gun
  for (let side = 0; side < 2; side++) {
    const a = G.assault[side];
    if (!a || !a.ids.length) continue;
    const d = a.to,
      T = G.trenches[d];
    if (mgActive(d) && T.mgClock <= 0 && a.pos > .08 && a.pos < .97) {
      const c = crewAll(d),
        defs = inT(d, 1 - side).length,
        target = pick(a.ids.map(byId).filter(s => s?.alive && openMachineGunTarget(s) && mwGunCanSee(d, 0, s)));
      if (target) {
        const tp = posOf(target),
          vet = c.some(s => s.xp === 2) ? 1.15 : 1;
        T.mgAmmo = Math.max(0, T.mgAmmo - 5);
        mwVisionGunFired(d, 0);
        T.mgClock = Math.max(4, 18 / Math.sqrt(Math.max(1, defs) * c.length)) / vet / mwGunnerReadiness(d);
        const muzzle = machineGunMuzzle(d),
          flight = Math.hypot(tp.x - muzzle.x, tp.y - muzzle.y) || 1,
          ux = (tp.x - muzzle.x) / flight,
          uy = (tp.y - muzzle.y) / flight;
        G.bullets.push({
          x: muzzle.x,
          y: muzzle.y,
          originX: muzzle.x,
          originY: muzzle.y,
          machineGun: true,
          side: 1 - side,
          tx: tp.x,
          ty: tp.y,
          ux,
          uy,
          vx: ux * 1300,
          vy: uy * 1300,
          id: target.id,
          visionValidated: true,
          hit: Math.random() < .8 * mwGunnerReadiness(d) * (isNight() ? .6 : 1) * (isRain() ? .85 : 1) * (smoked(muzzle.x, muzzle.y, tp.x, tp.y) ? .25 : 1) * fogHit()
        });
      }
    }
    const O = G.trenches[a.from];
    if (!a.returning && mgActive(a.from) && O.cover <= 0) {
      O.cover = 12;
      O.mgAmmo = Math.max(0, O.mgAmmo - 5);
      mwVisionGunFired(a.from, 0);
      T.supp = Math.max(T.supp, 1);
      const y = rnd(120, 400),
        muzzle = machineGunMuzzle(a.from),
        flight = Math.hypot(XS[d] - muzzle.x, y - muzzle.y) || 1,
        ux = (XS[d] - muzzle.x) / flight,
        uy = (y - muzzle.y) / flight;
      G.bullets.push({
        x: muzzle.x,
        y: muzzle.y,
        originX: muzzle.x,
        originY: muzzle.y,
        machineGun: true,
        side,
        tx: XS[d],
        ty: y,
        ux,
        uy,
        vx: ux * 1300,
        vy: uy * 1300,
        hit: false
      });
    }
    if (a.engaged) trenchFightStep(side, a, step);
  }
  if (G.result) return;
  supplyReadinessStep(step);
  rifleCombatStep(step);
  updateTrenchLife(step);
  // supply: ammunition is carried forward one trench at a time, through the communication trenches
  G.flow += step;
  if (G.flow >= 18) {
    G.flow = 0;
    G.flowN++;
    const T = G.trenches;
    if (stockLine(1) && linkState(0) !== 'cut' && T[0].rifleStock > 0 && T[1].rifleStock < 100 && (linkState(0) === 'ok' || G.flowN % 2 === 0)) {
      const n = Math.min(5, T[0].rifleStock, 100 - T[1].rifleStock);
      T[0].rifleStock -= n;
      T[1].rifleStock += n;
    }
    if (stockLine(5, 1)) T[5].rifleStock = Math.min(100, T[5].rifleStock + 5);
    if (stockLine(4, 1) && linkState(4) !== 'cut' && T[5].rifleStock > 0 && T[4].rifleStock < 100) {
      const n = Math.min(5, T[5].rifleStock, 100 - T[4].rifleStock);
      T[5].rifleStock -= n;
      T[4].rifleStock += n;
    }
    if (F >= 0) {
      if (T[0].mgAmmo < 120 && p.mgReserve > 0) {
        const n = Math.min(10, 120 - T[0].mgAmmo, p.mgReserve);
        T[0].mgAmmo += n;
        p.mgReserve -= n;
      }
      for (let t = F; t >= 1; t--) {
        const st = linkState(t - 1);
        if (st !== 'cut' && T[t].mgAmmo <= 115 && T[t - 1].mgAmmo >= 5 && (st === 'ok' || G.flowN % 2 === 0)) {
          T[t - 1].mgAmmo -= 5;
          T[t].mgAmmo += 5;
        }
      }
    }
    if (F < 5) {
      if (T[5].mgAmmo < 120 && e.mgReserve > 0) {
        const n = Math.min(10, 120 - T[5].mgAmmo, e.mgReserve);
        T[5].mgAmmo += n;
        e.mgReserve -= n;
      }
      for (let t = F + 1; t < 5; t++) {
        const st = linkState(t);
        if (st !== 'cut' && T[t].mgAmmo <= 115 && T[t + 1].mgAmmo >= 5 && (st === 'ok' || G.flowN % 2 === 0)) {
          T[t + 1].mgAmmo -= 5;
          T[t].mgAmmo += 5;
        }
      }
    }
  }
  // soldiers: fatigue, shock, wounds
  const slowRest = foodRecovery() * (isRain() ? .7 : 1),
    evac = {};
  individualMoraleStep(step);
  for (const s of G.men) {
    if (!s.alive || s.side !== 0) continue;
    if (s.role === 'sleep') s.fat -= (s.rest?.shelter ? .3 : .18) * foodRecovery() * (isRain() ? s.rest?.shelter ? .85 : .7 : 1) * (1 - .6 * (G.trenches[s.t]?.water || 0) / 100) * step;else if (s.role === 'restTravel') s.fat += .035 * step;else if (s.role === 'waking') s.fat += .02 * step;else if (s.role === 'assault') s.fat += .7 * step;else if (s.role === 'rotation') s.fat += .1 * step;else if (s.role === 'work') s.fat += .15 * step;else if (s.role === 'move') s.fat += .1 * step;else if (s.t >= F) s.fat += (.06 + (isolated(F) ? .035 : 0) + (G.standTo ? .03 : 0)) * (G.trenches[s.t]?.dugout ? .7 : 1) * (1 + (G.trenches[s.t]?.water || 0) / 100) * step;else s.fat -= (s.t === F - 1 ? .025 : .04) * slowRest * (G.trenches[s.t]?.dugout ? 1.3 : 1) * (1 - .6 * (G.trenches[s.t]?.water || 0) / 100) * step;
    s.fat = clamp(s.fat);
    if (s.role === 'down' && !s.rescuedBy && s.injury) {
      s.bleed = (s.bleed || 0) + step;
      if (s.bleed >= 420) {
        casualty(s, s.injury.x, s.injury.y, 'by his wounds, lying out between the lines');
        continue;
      }
    }
    if (s.shaken > 0) s.shaken = Math.max(0, s.shaken - step * (s.t < F ? .2 : .08));
    if (s.wounded && s.role === 'line') {
      if (hospitalRouteClear(s.t)) queueHospitalEvac(s);else (evac[s.t] = evac[s.t] || []).push(s.id);
    }
  }
  for (const s of G.men) {
    if (!s.alive || s.side !== 1 || s.wounded) continue;
    const front = s.t === G.F + 1 || s.role === 'assault';
    if (s.role === 'assault') s.fat += .7 * step;else if (s.role === 'rotation') s.fat += .1 * step;else if (front) s.fat += .045 * step;else s.fat -= .035 * step;
    s.fat = clamp(s.fat);
    s.morale = clamp(soldierMorale(s) + (front ? -.003 : .004) * step);
  }
  for (const k of Object.keys(evac)) {
    const t = +k,
      T = G.trenches[t];
    if (!T.stranded) {
      T.stranded = true;
      msg(`${evac[k].length} wounded await evacuation in the ${tn(t)}: the route to the hospital is cut.`);
    }
  }
  for (let t = 0; t <= F; t++) if (!evac[t] && G.trenches[t].stranded && hospitalRouteClear(t)) G.trenches[t].stranded = false;
  // engineering work
  const jobs = {};
  for (const s of G.men) if (workReady(s) && s.job && ['parapet', 'link'].includes(s.job.type)) {
    const key = s.job.type + s.job.idx + (s.job.route || '');
    (jobs[key] = jobs[key] || {
      job: s.job,
      men: []
    }).men.push(s);
  }
  for (const j of Object.values(jobs)) {
    const eff = j.men.reduce((a, s) => a + (s.fat < 70 ? 1 : .6), 0);
    let done = false;
    if (j.job.type === 'parapet') {
      const T = G.trenches[j.job.idx];
      T.cond = Math.min(100, T.cond + .15 * eff * step);
      done = T.cond >= 100;
    } else {
      const kind = j.job.route || mwBestRoute(j.job.idx);
      mwRepairRoute(j.job.idx, kind, .25 * eff * step);
      if (G.tour?.rainDamageApplied && j.job.idx === 0 && mwRouteHp(0, 'bottom') >= 70) G.tour.rainRouteRepaired = true;
      done = mwRouteHp(j.job.idx, kind) >= 100;
    }
    if (done) {
      G.men.filter(s => s.alive && s.role === 'work' && s.job?.type === j.job.type && s.job.idx === j.job.idx && (s.job.route || '') === (j.job.route || '')).forEach(returnFromWork);
      msg(j.job.type === 'parapet' ? `The parapet of the ${tn(j.job.idx)} is rebuilt.` : 'The communication trench is open again. Supply and movement resume.');
    }
  }
  // consolidation of captured trenches
  for (let t = 0; t < 6; t++) {
    const T = G.trenches[t];
    if (T.consol >= 100) continue;
    const o = owner(t),
      n = inT(t, o).filter(s => !s.wounded && s.role !== 'work').length;
    const dig = Math.min(n, 6) * .08 * step;
    T.consol = Math.min(100, T.consol + dig);
    const li = o === 0 ? t - 1 : t;
    if (li >= 0 && li < 5 && G.links[li].hp < 100) {
      for (const kind of ['top', 'bottom']) mwRepairRoute(li, kind, dig);
    }
    if (T.consol >= 100) {
      T.cond = Math.max(T.cond, 55);
      if (o === 0) msg(`The ${tn(t)} is consolidated: parapet reversed, route to the rear dug.`);
    }
  }
  // enemy engineers work on their own
  for (let i = F + 1; i < 5; i++) for (const kind of ['top', 'bottom']) mwRepairRoute(i, kind, .08 * step);
  for (let t = F + 1; t < 6; t++) if (G.trenches[t].supp <= 0) G.trenches[t].cond = Math.min(100, G.trenches[t].cond + .03 * step);
  if (F < 5 && F >= 0 && G.trenches[F + 1].supp <= 0) G.trenches[F + 1].wire = Math.min(100, (G.trenches[F + 1].wire || 0) + .02 * step);
  G.snipe -= step;
  if (G.snipe <= 0) {
    G.snipe = rnd(5, 9);
    if (F < 5 && F >= 0 && G.rescues.length && (!isNight() || G.flare && G.flare.lit) && G.trenches[F + 1].supp <= 0) {
      const sh = inT(F + 1, 1).filter(x => x.role === 'line' && !x.wounded),
        ex = G.rescues.map(r => byId(r.bearer)).filter(x => x && x.alive);
      if (sh.length && ex.length) fireRifleRound(pick(sh), pick(ex));
    }
  }
  weatherGround(step);
  // isolation, rations, morale
  if (F > 0 && isolated(F)) {
    G.iso += step;
    if (!G.isoWarned) {
      G.isoWarned = true;
      msg(`Your ${tn(F)} is cut off from the rear. No ammunition or rations are getting through.`);
    }
    if (G.iso >= 180) {
      G.iso = 0;
      p.morale = clamp(p.morale - difficultyMoraleLoss(1));
    }
  } else G.isoWarned = false;
  // Rations and gradual hunger are handled by supplyReadinessStep.
  G.regen += step;
  if (G.regen >= 180) {
    G.regen = 0;
    if (p.rations > 0 && !G.hunger && p.morale < 75 && !G.assault[1]) p.morale++;
    if (e.morale < 75) e.morale++;
  }
  ai(step);
  if (G.men.some(s => !s.alive)) G.men = G.men.filter(s => s.alive);
  if (G.result || G.assault.some(a => a?.engaged)) return;
  if (p.morale <= 0) finish('Morale collapses. Your company will not hold the line any longer.', false);else if (!alive(0).some(s => !s.wounded) && p.reserve < 6) finish('There is no one left fit to hold the line.', false);else if (isScriptedCampaign() && e.morale <= 0) finish('The enemy company breaks and abandons its trenches. The sector is yours.', true);else if (isScriptedCampaign() && !alive(1).length && e.reserve <= 0) finish('The enemy has no one left to hold the line. The sector is yours.', true);
}

export function loop(now) {
  if (!G?.running) return;
  if (G.ui.tourPanel || G.ui.surplusPanel || G.ui.rotationMenu || G.ui.supportNegotiation) {
    G.lastFrame = now;
    G.frameId = requestAnimationFrame(loop);
    return;
  }
  const dt = Math.max(0, Math.min(.06, (now - G.lastFrame) / 1000 || 0));
  G.lastFrame = now;
  G.renderAcc = (G.renderAcc || 0) + dt;
  const calm = !(G.assault[0] || G.assault[1] || G.raid || G.eraid?.spotted || G.attackPending || G.rescues.length),
    sp = calm ? G.timeSpeed || 1 : 1,
    closeFight = G.assault.some(a => a?.engaged),
    redrawEvery = closeFight ? 0.8 : 0.35;
  for (let i = 0; i < sp && G.running; i++) {
    write_mwFrameLastStep(i === sp - 1);
    tick(dt);
  }
  write_mwFrameLastStep(true);
  if (G.renderAcc >= redrawEvery || !G.running) {
    G.renderAcc = 0;
    draw();
  } else updateScene();
  if (G.running) G.frameId = requestAnimationFrame(loop);
}

// ---------- rendering ----------

export function write_tick(value) { return tick = value; }
export function write_fireRifleRound(value) { return fireRifleRound = value; }
export function write_simStep(value) { return simStep = value; }
export function write_rifleCombatStep(value) { return rifleCombatStep = value; }
export function write_visibleCombatTarget(value) { return visibleCombatTarget = value; }

export function install_simulation() {
  
}
