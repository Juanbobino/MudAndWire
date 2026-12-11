// assaults. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { OFF_MAP, TN, XS, clamp, difficultyMoraleLoss, pick, rnd } from './configuration.js';
import { byId, inT, isNight, isRain, label, linkState, msg, soldierMorale, sumW, tn, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { finish, toast } from './lighting-and-lifecycle.js';
import { casualty } from './casualties-and-rotation.js';
import { BILLET_ROWS, chooseWaitingSpot, clearBilletMovement, makeMoveRoute, posOf, returnFromWork, settleFriendlyBillets, trenchBillet, trenchXAt } from './movement-and-work.js';
import { assaultWhy, finishRaid, smoked } from './friendly-raids.js';
import { endEnemyRaid } from './night-watch.js';
import { mwVisionInvalidate } from './soldier-vision.js';

export let crossTime;

export function assaultX(a, p) {
  const distance = XS[a.to] - XS[a.from],
    edge = Math.sign(distance) * 24;
  return XS[a.from] + edge + (distance - 2 * edge) * p;
}

export function assaultEdgeX(t, start, direction) {
  const edge = trenchXAt(t, start.y) + direction * 12;
  return direction > 0 ? Math.max(start.x, edge) : Math.min(start.x, edge);
}

export function assaultSoldierPosition(assault, soldier) {
  const lane = assault.lanes?.[soldier.id];
  if (!lane) return {
    x: assaultX(assault, assault.pos),
    y: 85 + (assault.slot[soldier.id] || 0) % 10 * 40
  };
  if (assault.engaged) {
    const phase = assault.engageTime * 1.2 + soldier.id * .7,
      stepPhase = (assault.engageTime + soldier.id * .83) % 5.8;
    const direction = assault.side === 0 ? 1 : -1;
    const step = stepPhase < 1.8 ? Math.sin(stepPhase / 1.8 * Math.PI) : 0,
      y = lane.y + Math.sin(phase) * 2 + step * 4;
    return {
      x: trenchXAt(assault.to, y) - direction * 7 + step * direction * 3,
      y,
      walk: stepPhase < 1.8
    };
  }
  return {
    x: lane.x + (lane.targetX - lane.x) * assault.pos,
    y: lane.y
  };
}

export function beginRetreatWalk(s, to, start, target, viaTrench = true) {
  if (!s?.alive || to < 0 || to >= XS.length) return;
  const route = viaTrench ? makeMoveRoute(start, target, s.t, to, 0) : {
    pts: [start, target],
    total: Math.hypot(target.x - start.x, target.y - start.y)
  };
  clearBilletMovement(s);
  s.fixedSpot = null;
  s.role = 'retreat';
  s.job = null;
  s.moveTarget = {
    ...target,
    t: to
  };
  (G.retreats ??= []).push({
    id: s.id,
    to,
    target: {
      ...target,
      t: to
    },
    path: route.pts,
    age: 0,
    duration: Math.max(viaTrench ? 12 : 3, route.total / (viaTrench ? 32 : 9)) * (isRain() ? 1.3 : 1)
  });
}

export function advanceRetreatWalks(dt) {
  if (!G.retreats?.length) return;
  let friendArrived = false;
  for (const r of G.retreats) {
    const s = byId(r.id);
    if (!s?.alive) {
      r.done = true;
      continue;
    }
    r.age += dt;
    if (r.age < r.duration) continue;
    s.t = r.to;
    s.role = 'line';
    s.fixedSpot = {
      ...r.target
    };
    s.moveTarget = null;
    s.idleNext = G.seconds + rnd(12, 30);
    if (s.side === 0) friendArrived = true;
    r.done = true;
  }
  G.retreats = G.retreats.filter(r => !r.done);
  if (friendArrived) settleFriendlyBillets('Retreating survivors exceed the available trench billets');
}

export function launch(side, ids, stage = null) {
  G.timeSpeed = 1;
  if (G.eraid) endEnemyRaid(G.eraid, 'abort');
  if (G.raid && G.raid.phase !== 'back') {
    G.raid.phase = 'back';
    G.raid.frozen = false;
    G.raid.fast = true;
  }
  const from = side === 0 ? G.F : G.F + 1,
    to = side === 0 ? G.F + 1 : G.F,
    direction = side === 0 ? 1 : -1;
  const slot = {},
    lanes = {};
  for (const [i, id] of ids.entries()) {
    const soldier = byId(id),
      start = stage?.starts[id] || posOf(soldier);
    slot[id] = i;
    lanes[id] = {
      x: stage ? assaultEdgeX(from, start, direction) : start.x,
      y: start.y,
      targetX: trenchXAt(to, start.y) - direction * 12
    };
    clearBilletMovement(soldier);
    soldier.role = 'assault';
    soldier.job = null;
  }
  G.assault[side] = {
    ids: ids.slice(),
    slot,
    lanes,
    side,
    from,
    to,
    pos: 0,
    elapsed: 0,
    returning: false,
    engaged: false,
    engageTime: 0,
    resolveClock: 0,
    clash: 0,
    contactAttackers: 0,
    contactDefenders: 0,
    n: ids.length,
    n0: ids.length,
    mgLoss: 0,
    cond0: G.trenches[to].cond
  };
}

export function rescueWoundedOnRecall(side, a, oldPos, newPos) {
  if (side !== 0 || !a.returning) return;
  const x0 = assaultX(a, oldPos),
    x1 = assaultX(a, newPos),
    lo = Math.min(x0, x1) - 18,
    hi = Math.max(x0, x1) + 18;
  for (const w of G.men) {
    if (!w.alive || !w.wounded || !w.injury || w.rescuedBy || w.side !== side || G.rescues.some(r => r.target === w.id)) continue;
    if (w.injury.x < lo || w.injury.x > hi) continue;
    const near = a.ids.map(id => byId(id)).filter(Boolean).some(s => Math.abs(w.injury.y - assaultSoldierPosition(a, s).y) < 46);
    if (!near) continue;
    const carrier = a.ids.map(byId).find(s => s?.alive && !s.wounded && !a.ids.some(id => byId(id)?.rescuedBy === s.id));
    if (!carrier) continue;
    w.rescuedBy = carrier.id;
    w.injury = null;
    w.role = 'assault';
    w.t = a.from;
    a.slot[w.id] = a.ids.length % 10;
    a.ids.push(w.id);
    a.n++;
    msg(`${label(carrier)} stops to carry wounded ${label(w)} back to the trench.`);
  }
}

export function forecast(men) {
  const to = G.F + 1,
    T = G.trenches[to],
    n = men.length,
    fit = men.filter(s => s.alive && !s.wounded),
    averageMorale = fit.length ? fit.reduce((a, s) => a + soldierMorale(s), 0) / fit.length : 0,
    averageFatigue = fit.length ? fit.reduce((a, s) => a + s.fat, 0) / fit.length : 100,
    ammoReady = fit.length ? fit.filter(s => s.rounds > 0).length / fit.length : 0,
    cross = crossTime(G.F, to),
    wire = clamp(T.wire || 0),
    knownIntel = (G.captainKnowledge?.reports || []).some(r => r.expiresDay >= G.dayCount && /strength|preparation|attack/i.test(r.text + ' ' + r.source)),
    readiness = (Math.min(1, n / 6) * .34 + averageMorale / 100 * .28 + (1 - averageFatigue / 100) * .2 + ammoReady * .18) * (1 - .28 * wire / 100) * (isRain() ? .9 : 1) * (isNight() ? .95 : 1),
    risk = clamp(cross / 15 * (.72 + .3 * wire / 100), .35, 2.4);
  const why = [`${n} selected · ${fit.length} fit to cross`, `morale ${Math.round(averageMorale)}% · fatigue ${Math.round(averageFatigue)}%`, `${Math.round(ammoReady * 100)}% have rifle rounds`, wire > 0 ? `visible wire remains at ${Math.round(wire)}%` : 'no visible wire on the approach', knownIntel ? 'recent enemy report available' : 'enemy strength and gun crews are unconfirmed', risk > 1.25 ? 'long, exposed crossing' : 'crossing length considered'];
  if (isRain() || G.mud > 40) why.push('mud slows the crossing');
  if (smoked(XS[G.F], 260, XS[to], 260)) why.push('smoke screens the crossing');
  return {
    rating: readiness >= .76 ? 'FAVOURABLE' : readiness >= .5 ? 'UNCERTAIN' : 'POOR',
    cls: readiness >= .76 ? 'good' : readiness >= .5 ? 'mid' : 'bad',
    why: why.join(' · ')
  };
}

export function endAssault(side, cool) {
  G.assault[side] = null;
  if (side === 0) G.sides[0].cool.attack = Math.max(600, cool);else {
    G.ai.timer = rnd(1200, 1800);
    G.ai.phase = 'wait';
  }
}

export function sendHome(side, a, lost) {
  for (const id of a.ids) {
    const soldier = byId(id);
    if (!soldier?.alive) continue;
    const start = assaultSoldierPosition(a, soldier),
      preferred = soldier.fixedSpot || {
        y: start.y
      };
    const target = chooseWaitingSpot(a.from, preferred, soldier.id) || trenchBillet(a.from, preferred.y);
    beginRetreatWalk(soldier, a.from, start, target, false);
    soldier.rescuedBy = null;
    soldier.injury = null;
    if (side === 0) {
      soldier.fat = clamp(soldier.fat + 10);
      if (lost >= a.n / 2) soldier.shaken = 30;
    }
  }
}

export function beginTrenchFight(side, a) {
  if (a.engaged) return;
  a.engaged = true;
  mwVisionInvalidate();
  a.engageTime = 0;
  a.resolveClock = 0;
  a.clash = 0;
  a.contactAttackers = a.ids.map(byId).filter(s => s && s.alive).length;
  a.contactDefenders = inT(a.to, 1 - side).filter(s => !s.wounded).length;
  a.wire0 = G.trenches[a.to].wire || 0;
  a.wirePen = .3 * a.wire0 / 100;
  if (a.wire0 > 50 && a.contactDefenders) msg(side === 0 ? 'The wave is hung up in uncut wire at the parapet and gets into the trench piecemeal.' : 'The enemy wave is caught in your wire as it reaches the parapet.');
  if (!a.contactDefenders) {
    msg(`The wave reaches the ${tn(a.to)} and checks the position.`);
    return;
  }
  if (side === 0) {
    msg(`Your men reach the ${tn(a.to)}. Enemy defenders rise from cover: the trench is now contested.`);
    toast('Trench contested — close fighting underway');
  } else {
    msg(`Enemy troops get into your ${tn(a.to)}. Both sides are fighting inside the trench.`);
    toast('Your trench is contested');
  }
}

export function withdrawFromTrench(side, a, reason) {
  if (a.returning) return;
  for (const id of a.ids) {
    const s = byId(id),
      lane = a.lanes?.[id];
    if (s && lane) {
      const p = assaultSoldierPosition(a, s);
      lane.targetX = p.x;
      lane.y = p.y;
    }
  }
  a.engaged = false;
  a.returning = true;
  const lost = a.n - a.ids.length;
  if (side === 0) {
    msg(`The assault is forced out of the ${tn(a.to)} after ${reason}. The survivors withdraw under fire. ${assaultWhy(a)}`);
    toast('Assault withdrawing after losses');
  } else {
    msg(`The enemy breaks off the fight in your ${tn(a.to)} after ${reason}. Their survivors retreat.`);
    if (G.week) {
      G.week.repelled++;
      updateWeeklyObjectives();
    }
    if (G.tour && G.dayCount >= 7 && G.dayCount <= 13) G.tour.enemyRepelled = (G.tour.enemyRepelled || 0) + 1;
    a.repulseCounted = true;
    G.sides[0].morale = clamp(G.sides[0].morale + 6);
  }
  G.sides[1 - side].morale = clamp(G.sides[1 - side].morale + 3);
  for (const id of a.ids) {
    const s = byId(id);
    if (s && s.alive && side === 0 && lost >= a.n / 2) s.shaken = 30;
  }
}

export function trenchFightStep(side, a, step) {
  if (!a.engaged || a.returning) return;
  const def = 1 - side,
    T = G.trenches[a.to];
  let att = a.ids.map(byId).filter(s => s && s.alive && !s.wounded),
    defs = inT(a.to, def).filter(s => !s.wounded);
  if (!att.length) {
    withdrawFromTrench(side, a, 'the attackers could no longer continue');
    return;
  }
  a.engageTime += step;
  if (!defs.length) {
    a.resolveClock += step;
    if (a.resolveClock >= 2.2 && G.assault[side] === a) {
      msg(side === 0 ? `The last fit defenders are down or fleeing. Your men secure the ${tn(a.to)}.` : `Your defenders are overcome in the ${tn(a.to)}; the enemy takes the position.`);
      capture(side, a, att);
    }
    return;
  } else a.resolveClock = 0;
  let attPower = Math.max(.1, sumW(att) * (.65 + G.sides[side].morale / 200) * (1 - (a.wirePen || 0))),
    defPower = Math.max(.1, sumW(defs) * (.65 + G.sides[def].morale / 200) * (.7 + .3 * T.cond / 100) * (.6 + .4 * T.consol / 100) * (def === 0 && G.standTo ? 1.2 : 1));
  a.clash += step;
  if (a.clash >= 4.2) {
    a.clash = 0;
    const total = attPower + defPower,
      hitAtt = defPower / total,
      shot = Math.random();
    if (shot < hitAtt && att.length) {
      const v = pick(att),
        p = posOf(v);
      casualty(v, p.x, p.y, 'in the trench fighting');
    } else if (defs.length) {
      const v = pick(defs),
        p = posOf(v);
      casualty(v, p.x, p.y, 'in the trench fighting');
    }
    T.cond = Math.max(0, T.cond - rnd(.8, 2.2));
    att = a.ids.map(byId).filter(s => s && s.alive && !s.wounded);
    defs = inT(a.to, def).filter(s => !s.wounded);
    if (!att.length) {
      withdrawFromTrench(side, a, 'the attackers could no longer continue');
      return;
    }
    if (!defs.length) {
      a.resolveClock = 0;
      return;
    }
    attPower = Math.max(.1, sumW(att) * (.65 + G.sides[side].morale / 200) * (1 - (a.wirePen || 0)));
    defPower = Math.max(.1, sumW(defs) * (.65 + G.sides[def].morale / 200) * (.7 + .3 * T.cond / 100) * (.6 + .4 * T.consol / 100) * (def === 0 && G.standTo ? 1.2 : 1));
  }
  if (a.engageTime >= 14 && defs.length <= Math.max(1, Math.floor(a.contactDefenders * .35)) && attPower > defPower * 1.45) {
    msg(side === 0 ? `The remaining defenders break and retreat from the ${tn(a.to)} under the pressure of your assault.` : `Your line gives way after sustained close fighting; the defenders fall back.`);
    capture(side, a, att);
    return;
  }
  if (a.engageTime >= 16 && att.length <= Math.max(1, Math.floor(a.contactAttackers * .35)) && defPower > attPower * 1.12) {
    withdrawFromTrench(side, a, 'sustained casualties');
    return;
  }
  if (a.engageTime >= 70) {
    if (attPower > defPower * 1.2) {
      msg(side === 0 ? `After a prolonged fight, the enemy defenders abandon the ${tn(a.to)}.` : `After a prolonged fight, your exhausted defenders are driven from the ${tn(a.to)}.`);
      capture(side, a, att);
    } else withdrawFromTrench(side, a, 'an exhausting, unsuccessful close fight');
  }
}

export function capture(side, a, att) {
  if (G.eraid) endEnemyRaid(G.eraid, 'abort');
  const def = 1 - side,
    t = a.to,
    T = G.trenches[t],
    losers = G.men.filter(s => s.alive && s.side === def && s.t === t && !OFF_MAP.includes(s.role));
  if (side === 0) {
    const next = t + 1;
    for (const s of losers) {
      if (next > 5) {
        s.alive = false;
        continue;
      }
      const start = posOf(s),
        target = chooseWaitingSpot(next, s.fixedSpot || start, s.id) || trenchBillet(next, BILLET_ROWS[(s.id + 3) % BILLET_ROWS.length]);
      beginRetreatWalk(s, next, start, target);
    }
  } else {
    const back = t - 1,
      cut = back >= 0 && linkState(back) === 'cut';
    let left = 0;
    for (const s of losers) {
      G.selection = G.selection.filter(id => id !== s.id);
      if (back < 0) {
        s.alive = false;
        continue;
      }
      if (s.wounded && cut) {
        s.alive = false;
        left++;
        G.fallen.push(`${label(s)} — wounded, left behind when the ${TN[t]} fell`);
        continue;
      }
      const start = posOf(s);
      if (cut && Math.random() < .3) casualty(s, XS[t] - 60, rnd(140, 380), 'retreating over open ground');
      if (!s.alive || s.role === 'hospital' || s.role === 'down') continue;
      const target = chooseWaitingSpot(back, s.fixedSpot || start, s.id) || trenchBillet(back, BILLET_ROWS[(s.id + 3) % BILLET_ROWS.length]);
      beginRetreatWalk(s, back, start, target, !cut);
    }
    if (left) msg(`${left} wounded could not be carried back: the route was cut.`);
  }
  if (side === 0) T.captured = true;
  G.F += side === 0 ? 1 : -1;
  if (G.raid) finishRaid(G.raid, 'The frontline changed during the raid');
  for (const r of G.rescues) {
    const b = byId(r.bearer);
    if (b && b.alive) {
      b.role = 'line';
      b.t = Math.max(0, G.F);
    }
  }
  G.rescues = [];
  for (const s of G.men) if (s.alive && s.role === 'down') {
    s.rescuedBy = null;
    if (side === 0) {
      s.role = 'line';
      s.t = t;
      s.injury = null;
    } else {
      s.alive = false;
      G.dayLosses++;
      G.campaignLosses++;
      G.fallen.push(`${label(s)} — wounded, left between the lines when the ${TN[t]} fell`);
    }
  }
  if (side === 0 && G.week) updateWeeklyObjectives();
  for (const s of att) {
    s.t = t;
    s.role = 'line';
    if (side === 0) {
      s.fat = clamp(s.fat + 10);
      if (s.xp < 2) s.xp++;
    }
  }
  for (const id of a.ids) {
    const s = byId(id);
    if (s && s.alive && s.role === 'assault') {
      s.t = t;
      s.role = 'line';
      s.rescuedBy = null;
    }
  }
  for (const s of G.men) if (s.alive && s.role === 'work' && s.side === 0 && (s.t > G.F || s.job && s.job.type === 'link' && s.job.idx >= G.F)) returnFromWork(s);
  T.consol = 0;
  T.supp = 0;
  T.stranded = false;
  T.wire = 0;
  T.op = false;
  T.project = null;
  T.rifleStock = Math.floor(T.rifleStock * .25);
  G.sides[side].morale = clamp(G.sides[side].morale + 10);
  G.sides[def].morale = clamp(G.sides[def].morale - difficultyMoraleLoss(12, def));
  G.selection = [];
  endAssault(side, 600);
  G.sides[0].cool.attack = 600;
  settleFriendlyBillets('Assault survivors exceed the open trench billets');
  if (side === 0) {
    G.ai.timer = rnd(600, 900);
    G.ai.phase = 'wait';
    if (G.F >= 5) {
      finish('Victory. Your survivors hold the final enemy trench.', true);
      return;
    }
    msg(`${TN[t][0].toUpperCase() + TN[t].slice(1)} captured by ${att.length} men. It is not secure: dig in, bring ammunition and men forward, crew the gun. A counterattack will come.`);
    toast('Trench captured — consolidate before the counterattack');
  } else {
    G.ai.timer = rnd(600, 900);
    if (G.F < 0) {
      finish('The enemy has overrun your supply line. The sector is lost.', false);
      return;
    }
    msg(`The enemy takes your ${TN[t]}. Your men fall back one line.`);
    toast('Trench lost');
  }
}

// ---------- artillery, gas ----------

export function write_launch(value) { return launch = value; }
export function write_endAssault(value) { return endAssault = value; }
export function write_capture(value) { return capture = value; }

export function install_assaults() {
  crossTime = (a, b) => Math.max(28, Math.abs(XS[b] - XS[a]) / 16) / (isRain() ? .65 : 1) * (1 + .5 * (G.trenches[b].wire || 0) / 100) * (1 + .4 * (G.mud || 0) / 100);
}
