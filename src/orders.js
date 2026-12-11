// orders. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { multiSelectHeld } from './settings.js';
import { CAP, WORKS, XS, clamp, difficultyRationOrder, rnd } from './configuration.js';
import { init } from './initial-state.js';
import { byId, inT, isNight, label, later, linkState, msg, rearDelay, soldierMorale, tn, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { pause, playAttackWhistle, start, toast } from './lighting-and-lifecycle.js';
import { assignWorkParty, clearBilletMovement, posOf, returnFromWork, startMove } from './movement-and-work.js';
import { startRaid } from './friendly-raids.js';
import { openObject } from './trench-and-map-rendering.js';
import { attackStateText, campaignDate, startAim } from './aiming-and-tour-end.js';
import { draw } from './scene-and-interface.js';
import { tourDispatchDelay } from './scripted-campaign-and-saves.js';
import { mwRationChange, mwRationNumber } from './journal-guides.js';
import { mwAssignGunCrew, mwNearestUnmannedGun } from './emplacements-and-wire.js';
import { mwRestRole } from './rest-and-dugouts.js';

export let dispatchGameAct;

// ---------- player orders ----------
export function sel() {
  G.selection = G.selection.filter(id => {
    const s = byId(id);
    return s && s.alive && s.side === 0 && ['line', 'mg', 'work', 'sleep', 'waking', 'restTravel'].includes(s.role);
  });
  const men = G.selection.map(byId),
    ts = [...new Set(men.map(s => s.t))];
  return {
    men,
    t: ts.length === 1 ? ts[0] : -1,
    line: men.length > 0 && men.every(s => s.role === 'line' || mwRestRole(s)),
    fit: men.filter(s => !s.wounded && (s.role === 'line' || mwRestRole(s)) && soldierMorale(s) >= 20)
  };
}

export function selectTroop(id, additive = false) {
  const s = byId(id);
  if (!s || s.side !== 0 || !s.alive || !['line', 'mg', 'work', 'sleep', 'waking', 'restTravel'].includes(s.role)) return;
  const at = G.selection.indexOf(id);
  if (!additive) G.selection = at >= 0 ? [] : [id];else if (at >= 0) G.selection.splice(at, 1);else G.selection.push(id);
  draw();
}

export function selectTrench(t) {
  if (t > G.F) return;
  const ids = inT(t, 0).filter(s => (s.role === 'line' || mwRestRole(s)) && !s.wounded).map(s => s.id);
  G.selection = ids.length && ids.every(id => G.selection.includes(id)) ? [] : ids;
  draw();
}

export function order(k) {
  if (!G.running) return;
  const s = G.sides[0],
    S = sel(),
    F = G.F,
    tgt = F + 1,
    T = S.t >= 0 ? G.trenches[S.t] : null;
  if (k === 'attack') {
    if (S.t !== F || !S.line || !S.fit.length || s.cool.attack > 0 || G.attackPending || G.raid || G.reliefPending || G.assault[0] || G.assault[1] || G.trenches[F].consol < 100 || tgt > 5) return;
    const ids = S.fit.map(x => x.id),
      from = F,
      to = tgt,
      starts = {};
    for (const id of ids) {
      const soldier = byId(id);
      starts[id] = posOf(soldier);
      clearBilletMovement(soldier);
    }
    G.selection = [];
    G.attackStage = {
      ids: ids.slice(),
      starts,
      from,
      age: 0,
      dur: 1.8
    };
    G.attackPending = true;
    G.timeSpeed = 1;
    playAttackWhistle();
    msg(`Whistle sounded. The assault party forms along the forward parapet; the attack will go over when the runners return.`);
    toast('Attack forming at the parapet');
    const delay = rnd(8, 14) + rearDelay() * 2 + tourDispatchDelay();
    later(delay, 'assault', {
      ids,
      from,
      to
    });
    G.calendarEvents.push({
      type: 'plannedAttack',
      day: G.dayCount + Math.floor((G.dayMinute + delay * 1.5) / 1440),
      title: 'Friendly assault ordered against ' + tn(to),
      status: 'Preparing · expected after runner returns',
      orderAt: G.seconds
    });
  } else if (k === 'recall') {
    const a = G.assault[0];
    if (!a || a.returning || a.pos >= .84) return;
    a.returning = true;
    msg('Recall sounded. The wave turns back toward its own trench.');
  } else if (k === 'fwd' || k === 'back') {
    const to = S.t + (k === 'fwd' ? 1 : -1);
    if (S.t < 0 || !S.line || to < 0 || to > F) return;
    if (linkState(Math.min(S.t, to)) === 'cut') {
      toast('That route is cut — repair it first');
      return;
    }
    const room = CAP - inT(to, 0).length - G.moves.filter(m => m.side === 0 && m.to === to).reduce((a, m) => a + m.ids.length, 0);
    if (room < 1) {
      toast('That trench is full — a crowded trench is a shell trap');
      return;
    }
    if (G.selection.length > room) G.selection = G.selection.slice(0, room);
    const requested = S.men.length,
      n = startMove(G.selection.slice(), S.t, to, 0);
    if (!n) return;
    G.selection = [];
    msg(`${n} men move through the communication trench to the ${tn(to)}.${n < requested ? ` ${requested - n} remain in ${tn(S.t)} because the destination has no more room.` : ''}`);
  } else if (k === 'mg') {
    if (!T) return;
    const gun = mwNearestUnmannedGun(S.t, S.fit);
    if (!gun) {
      toast('Every serviceable machine gun in this trench is already manned.');
      return;
    }
    mwAssignGunCrew(S.t, gun.index, S.fit);
  } else if (k === 'line') {
    S.men.forEach(x => {
      if (x.role === 'work') returnFromWork(x);else if (x.role === 'mg') {
        x.role = 'line';
        x.job = null;
      }
    });
    G.selection = [];
  } else if (k === 'parapet' || k === 'linkRear' || k === 'linkFwd') {
    if (!T || !S.fit.length) return;
    const job = k === 'parapet' ? {
      type: 'parapet',
      idx: S.t
    } : {
      type: 'link',
      idx: k === 'linkRear' ? S.t - 1 : S.t
    };
    if (job.type === 'link' && (job.idx < 0 || job.idx >= F)) return;
    assignWorkParty(S.fit, job);
    msg(`${S.fit.length} men set to work ${k === 'parapet' ? 'rebuilding the parapet' : 'repairing the communication trench'}. They are out of the firing line while they dig.`);
    G.selection = [];
  } else if (k === 'stretcher') {
    const down = G.men.filter(x => x.alive && x.role === 'down' && !x.rescuedBy && !G.rescues.some(r => r.target === x.id));
    if (S.t !== F || !S.fit.length || !down.length || F >= 5) return;
    let n = 0;
    for (const b of S.fit) {
      const w = down.shift();
      if (!w) break;
      const p = posOf(b);
      b.role = 'rescue';
      b.job = null;
      G.rescues.push({
        bearer: b.id,
        target: w.id,
        phase: 'out',
        x: XS[F] + 12,
        y: p.y,
        home: F
      });
      n++;
    }
    G.selection = [];
    G.nextFlare = rnd(6, 12);
    msg(`${n} stretcher-bearer${n === 1 ? '' : 's'} climb${n === 1 ? 's' : ''} out to bring in the wounded.${isNight() ? ' The dark gives them some cover.' : ' In daylight they will be shot at unless the enemy trench is pinned.'}`);
  } else if (k === 'reinforce') {
    if (!G.ui.atHQ || s.cool.reinforce > 0 || s.morale < 45 || s.reserve < 6) return;
    s.reserve -= 6;
    s.cool.reinforce = 900;
    const day = G.dayCount + 2;
    G.calendarEvents.push({
      day,
      type: 'reinforcements',
      count: 6,
      status: 'expected'
    });
    msg(`Reinforcement request approved for dispatch. Six replacements are expected on ${campaignDate(day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'short'
    })}.`);
  } else if (k === 'supply') {
    if (!G.ui.atHQ || s.cool.supply > 0) return;
    s.cool.supply = 600;
    const day = G.dayCount + 2,
      event = difficultyRationOrder({
        day,
        type: 'ammunition',
        rations: 7,
        ammo: 6,
        rifleRounds: 120,
        mgReserve: 120,
        grenades: 12,
        maskFilters: 25,
        status: 'expected'
      });
    G.calendarEvents.push(event);
    msg(`Supply requisition sent to High Command. ${mwRationNumber(event.rations)} rations, 6 work munitions, 120 rifle rounds, 120 MG rounds, 12 hand grenades and 25 gas-mask filters are expected on ${campaignDate(day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'short'
    })}.`);
  }
  draw();
}

export function workBlock(type, idx) {
  const T = G.trenches[idx],
    W = WORKS[type],
    s = G.sides[0],
    crew = inT(idx, 0).filter(x => (x.role === 'line' || mwRestRole(x)) && !x.wounded);
  if (!G.running) return 'Game paused';
  if (T.project) return 'Work already underway here';
  if (T.consol < 100) return 'Not consolidated yet';
  if (type === 'repair' && T.cond >= 100) return 'Already serviceable';
  if (type === 'upgrade' && (T.upgrade || 0) >= 3) return 'Maximum level reached';
  if (type === 'wire' && (T.wire || 0) >= 100) return 'Wire already complete';
  if (type === 'wire' && idx === G.F && !isNight()) return 'Front-line wiring only after dark';
  if (type === 'dugout' && T.dugout) return 'Dugout already dug';
  if (type === 'op' && T.op) return 'Post already built';
  if (type === 'op' && idx !== G.F) return 'Only in the forward trench';
  if (type === 'drain' && T.drain) return 'Drainage already dug';
  if (crew.length < W.men) return `Requires ${W.men} fit soldiers here`;
  if (s.ammo < W.ammo || s.rations < W.rations) return 'Not enough stores';
  return '';
}

export function startTrenchWork(type) {
  const idx = Math.max(0, Math.min(G.F, G.ui.trenchPick || 0)),
    T = G.trenches[idx],
    W = WORKS[type],
    s = G.sides[0];
  if (!W) return;
  const why = workBlock(type, idx);
  if (why) {
    toast(why);
    return;
  }
  const crew = inT(idx, 0).filter(x => x.role === 'line' && !x.wounded).slice(0, W.men),
    arrivesAt = assignWorkParty(crew, {
      type: 'trenchWork',
      idx
    });
  s.ammo -= W.ammo;
  mwRationChange(-W.rations, 'Trench work: ' + W.name);
  G.selection = G.selection.filter(id => !crew.some(x => x.id === id));
  T.project = {
    type,
    arrivesAt,
    endsAt: arrivesAt + W.dur,
    workerIds: crew.map(x => x.id),
    level: (T.upgrade || 0) + 1
  };
  msg(`A working party of ${W.men} walks to the work site in the ${tn(idx)}. ${W.name} takes ${W.dur} seconds after arrival. The party will walk back when finished.`);
  draw();
}

export function processTrenchProjects() {
  for (let idx = 0; idx < G.trenches.length; idx++) {
    const T = G.trenches[idx],
      p = T.project;
    if (!p) continue;
    const crew = p.workerIds.map(byId).filter(s => s?.alive && !s.wounded && s.role === 'work' && s.job?.type === 'trenchWork' && s.job.idx === idx);
    if (crew.length < WORKS[p.type].men) {
      for (const s of crew) returnFromWork(s);
      T.project = null;
      msg(`Work stopped at the ${tn(idx)}: the assigned party is no longer available.`);
      continue;
    }
    if (G.adminSeconds < p.endsAt) continue;
    let note = '';
    if (p.type === 'upgrade') {
      T.upgrade = p.level;
      T.cond = Math.min(100, T.cond + 10);
      note = `upgraded to level ${p.level}: shell damage reduced by ${p.level * 12}%`;
    } else if (p.type === 'repair') {
      T.cond = Math.min(100, T.cond + 40);
      note = `repaired to ${Math.round(T.cond)}%`;
    } else if (p.type === 'wire') {
      T.wire = Math.min(100, (T.wire || 0) + 50);
      note = `wired: entanglement at ${Math.round(T.wire)}%`;
    } else if (p.type === 'dugout') {
      T.dugout = true;
      note = 'given a dugout: shelter from shellfire and somewhere to rest';
    } else if (p.type === 'drain') {
      T.drain = true;
      note = 'drained: a sump and channels now carry the water off';
    } else if (p.type === 'op') {
      T.op = true;
      note = 'given an observation post: the sentries can warn sooner of an enemy assault';
    }
    for (const id of p.workerIds) {
      const x = byId(id);
      if (x && x.alive && x.role === 'work') returnFromWork(x);
    }
    T.project = null;
    msg(`Works complete. The ${tn(idx)} is ${note}.`);
    if (p.type === 'upgrade') updateWeeklyObjectives();
    draw();
  }
}

export function doAct(a, arg, ev) {
  if (!G) return;
  switch (a) {
    case 'start':
      start();
      break;
    case 'pause':
      pause();
      break;
    case 'new':
      init();
      break;
    case 'sel':
      if (byId(+arg)?.role === 'mg' && !multiSelectHeld(ev) && ev) {
        openObject(`mg:${byId(+arg).t}`, ev);
        break;
      }
      selectTroop(+arg, multiSelectHeld(ev));
      if (G.selection.includes(+arg) && ev) openObject(`troop:${arg}`, ev);else {
        G.ui.radial = null;
        draw();
      }
      break;
    case 'assaultPick':
      if (ev) openObject('assault', ev);
      break;
    case 'selT':
      selectTrench(+arg);
      if (ev) openObject(`trench:${arg}`, ev);
      break;
    case 'object':
      openObject(arg, ev);
      break;
    case 'aimShell':
      startAim('shell');
      break;
    case 'aimGas':
      startAim('gas');
      break;
    case 'aimSmoke':
      startAim('smoke');
      break;
    case 'aimCancel':
      G.ui.aiming = '';
      G.ui.pointer = null;
      draw();
      break;
    case 'reconSetup':
      {
        const candidates = G.men.filter(x => x.alive && x.side === 0 && x.role === 'line' && !x.wounded);
        if (!candidates.length || G.reconMission) {
          toast('No available soldier for reconnaissance');
          break;
        }
        G.ui.reconSoldier = candidates[0].id;
        G.ui.reconSetup = true;
        G.ui.radial = null;
        draw();
        break;
      }
    case 'reconSelect':
      G.ui.reconSoldier = +arg;
      draw();
      break;
    case 'reconCancel':
      G.ui.reconSetup = false;
      draw();
      break;
    case 'reconConfirm':
      {
        const scout = byId(G.ui.reconSoldier),
          s = G.sides[0];
        if (!G.running || G.reconMission || !scout || !scout.alive || scout.side !== 0 || scout.role !== 'line' || scout.wounded || s.rations < 2) {
          toast('Reconnaissance cannot be dispatched');
          break;
        }
        const returnDay = G.dayCount + 3;
        G.reconMission = {
          soldierId: scout.id,
          soldierName: label(scout),
          sentDay: G.dayCount,
          returnDay
        };
        scout.role = 'recon';
        scout.t = -1;
        scout.job = null;
        mwRationChange(-2, 'Reconnaissance provisions');
        G.calendarEvents.push({
          day: returnDay,
          type: 'reconReturn',
          status: 'expected',
          soldierId: scout.id,
          soldierName: label(scout)
        });
        G.ui.reconSetup = false;
        msg(`Recon patrol sent with ${label(scout)}. Expected return: ${campaignDate(returnDay).toLocaleDateString('en-GB', {
          weekday: 'long',
          day: 'numeric',
          month: 'short'
        })}. Two rations issued for the patrol.`);
        draw();
        break;
      }
    case 'trenchMenuClose':
      G.ui.trenchMenu = false;
      draw();
      break;
    case 'trenchPick':
      G.ui.trenchPick = +arg;
      draw();
      break;
    case 'trenchRepair':
      startTrenchWork('repair');
      break;
    case 'trenchUpgrade':
      startTrenchWork('upgrade');
      break;
    case 'status':
      G.ui.status = !G.ui.status;
      G.ui.radial = null;
      draw();
      break;
    case 'calendarPrev':
      G.ui.calendarShift--;
      draw();
      break;
    case 'calendarNext':
      G.ui.calendarShift++;
      draw();
      break;
    case 'calendarClose':
      G.ui.calendar = false;
      draw();
      break;
    case 'closeRadial':
      G.ui.radial = null;
      draw();
      break;
    case 'attackNotice':
      toast(attackStateText());
      break;
    case 'clear':
      G.selection = [];
      G.ui.radial = null;
      draw();
      break;
    default:
      {
        const fromHQ = G.ui.radial?.type === 'hq';
        G.ui.radial = null;
        G.ui.atHQ = fromHQ;
        order(a);
        G.ui.atHQ = false;
      }
  }
}

export function write_doAct(value) { return doAct = value; }
export function write_workBlock(value) { return workBlock = value; }
export function write_processTrenchProjects(value) { return processTrenchProjects = value; }
export function write_startTrenchWork(value) { return startTrenchWork = value; }
export function write_order(value) { return order = value; }

export function install_orders() {
  dispatchGameAct = doAct;
  doAct = function (a, arg, ev) {
    if (a === 'trenchWork') {
      startTrenchWork(arg);
      return;
    }
    if (a === 'raidMenu') {
      if (G.ui.radial) {
        G.ui.radial.type = 'raid';
        draw();
      }
      return;
    }
    if (a === 'raidGo') {
      startRaid(arg);
      return;
    }
    if (a === 'raidFreeze') {
      if (G.running && G.raid && !G.raid.fast) {
        G.raid.frozen = !G.raid.frozen;
        draw();
      }
      return;
    }
    if (a === 'raidAbort') {
      if (G.raid && G.raid.phase !== 'back') {
        G.raid.phase = 'back';
        G.raid.frozen = false;
        G.raid.aborted = true;
        G.raid.reason = 'Recalled by the captain';
        msg('The raid is called off. The party turns for home.');
        draw();
      }
      return;
    }
    if (a === 'start' && !G.started && !G.seconds) {
      dispatchGameAct(a, arg, ev);
      G.ui.briefing = true;
      draw();
      return;
    }
    if (a === 'briefingClose') {
      G.ui.briefing = false;
      G.ui.briefingPending = false;
      draw();
      return;
    }
    if (a === 'timeSpeed') {
      const v = +arg;
      if ([1, 2, 4, 8].includes(v) && !G.assault[0] && !G.assault[1] && !G.raid && !G.attackPending) G.timeSpeed = v;
      draw();
      return;
    }
    if (a === 'watchToggle') {
      G.ui.watch = !G.ui.watch;
      draw();
      return;
    }
    if (a === 'maskService') {
      const s = G.sides[0];
      if (!G.running || G.ui.radial?.type !== 'hospital' || s.gasMasks >= 100 || s.cool.maskService > 0 || s.ammo < 2) return;
      s.ammo -= 2;
      s.cool.maskService = 600;
      G.ui.radial = null;
      msg('The hospital orderly has begun inspecting and servicing the company gas masks.');
      later(90, 'serviceMasks');
      draw();
      return;
    }
    if (a === 'ackHQ' && G.hqOrder) {
      const o = G.hqOrder;
      G.hqOrder = null;
      if (o.type === 'hold') {
        G.sides[0].morale = clamp(G.sides[0].morale + 4);
        msg('You acknowledge the order to hold. The company settles into its positions.');
      } else {
        const day = G.dayCount + 2;
        G.patrolDue = {
          day
        };
        G.calendarEvents.push({
          day: day + 1,
          type: 'patrolDue',
          status: 'ordered'
        });
        msg(`You acknowledge the patrol order. Battalion expects a night raid, any objective, before dawn on ${campaignDate(day + 1).toLocaleDateString('en-GB', {
          weekday: 'long',
          day: 'numeric',
          month: 'short'
        })}.`);
      }
      G.ui.radial = null;
      draw();
      return;
    }
    dispatchGameAct(a, arg, ev);
  };
  
  // ---------- night raids, stretcher parties, flares ----------
}
