// planned recon. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { clamp } from './configuration.js';
import { tLen } from './terrain-art.js';
import { byId, inT, isNight, isRain, label, linkState, soldierMorale, tn } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { routePoint } from './casualties-and-rotation.js';
import { clearBilletMovement, ensureWaitingSpot, makeMoveRoute, posOf, startMove, workRoutePrefix } from './movement-and-work.js';
import { launch, write_launch } from './assaults.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { reconSetupOverlay, write_reconSetupOverlay } from './aiming-and-tour-end.js';
import { captainCalendarEntryKnown, write_captainCalendarEntryKnown } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { companyEventCalendarText, companyEventLog, write_companyEventCalendarText } from './company-events.js';
import { commandPanel, write_commandPanel } from './company-journal.js';
import { mwRationChange } from './journal-guides.js';
import { mwReconReturn } from './recon-reports.js';
import { mwRestDescription, mwRestRole, mwWakeSoldier } from './rest-and-dugouts.js';
import { mwSupportDate } from './support-negotiations.js';

export let mwPlannedReconAct, mwPlannedReconPanel, mwPlannedReconForm, mwPlannedReconTick, mwPlannedReconLaunch, mwPlannedReconKnown, mwPlannedReconEvent;

// Recon orders can be written in daylight; the existing patrol leaves only on a quiet night watch.
export function mwReconFit(s, relief = false) {
  return !!s?.alive && s.side === 0 && !s.wounded && (s.role === 'line' || mwRestRole(s)) && !s.sleepOrder && s.fat < 70 && soldierMorale(s) >= (relief ? 40 : 20) && (!relief || s.rounds === 10);
}

export function mwReconBusy() {
  return G.attackPending || G.assault.some(Boolean) || G.raid || G.eraid?.spotted;
}

export function mwReconWatch() {
  const now = G.dayMinute,
    night = isNight() && (now >= 1140 || now < 300);
  return {
    day: G.dayCount,
    minute: night ? now : 1140,
    ready: night
  };
}

export function mwReconPlanEvent(p) {
  return G.calendarEvents.find(e => e.type === 'reconDeparture' && e.planId === p.id);
}

export function mwReconReport(title, text) {
  companyEventLog(title, text);
}

export function mwReconStatus(p, text, report = false) {
  if (p.status === text) return;
  p.status = text;
  if (report) mwReconReport('Reconnaissance update', text);
}

export function mwReconCover(s) {
  if (s.t !== G.F) return null;
  const t = s.t - 1;
  if (t < 0 || linkState(t) === 'cut') return null;
  const selected = byId(G.reconPlan?.prepCoverId);
  if (selected?.t === t && mwReconFit(selected, true)) return selected;
  return inT(t, 0).filter(x => mwReconFit(x, true)).sort((a, b) => a.fat - b.fat || soldierMorale(b) - soldierMorale(a))[0] || null;
}

export function mwReconClearDuty() {
  for (const s of G.men) delete s.reconDuty;
}

export function mwReconReturnRelief() {
  const r = G.rotation;
  if (!r?.reconPlanId) return;
  for (const q of r.trips) {
    if (q.returning) continue;
    const point = routePoint(q.route.pts, clamp(q.age / q.duration, 0, 1));
    const visited = workRoutePrefix(q.route.pts, q.route.total * clamp(q.age / q.duration, 0, 1)).reverse(),
      pts = [point, ...visited];
    q.route = {
      pts,
      total: tLen(pts),
      links: [...(q.route.links || [])]
    };
    q.duration = Math.max(.2, q.route.total / 24 * (isRain() ? 1.5 : 1));
    q.age = 0;
    q.returning = true;
    q.to = q.from;
    q.target = {
      ...q.home
    };
    q.routeWaiting = false;
    const s = byId(q.id);
    if (s?.role === 'rotation') s.moveTarget = {
      ...q.home
    };
  }
  r.interrupted = true;
}

export function mwReconCancel(reason = 'Cancelled by the captain') {
  const p = G.reconPlan;
  if (!p) return;
  mwReconReturnRelief();
  mwReconClearDuty();
  const e = mwReconPlanEvent(p);
  if (e) {
    e.status = 'cancelled';
    e.title = 'Recon patrol cancelled · ' + p.soldierName;
    e.reason = reason;
  }
  G.reconPlan = null;
  mwReconReport('Reconnaissance cancelled', reason + '. No patrol provisions were spent.');
}

export function mwReconHoldForAttack() {
  const p = G.reconPlan;
  if (!p || p.attackHeld) return;
  p.attackHeld = true;
  if (G.rotation?.reconPlanId === p.id) {
    p.reliefStarted = false;
    p.covered = false;
  }
  delete p.prepCoverId;
  mwReconReturnRelief();
  mwReconClearDuty();
  mwReconStatus(p, 'Patrol postponed by fighting. The assigned soldier stays with the company; any relief party is walking back to its original billets.', true);
  const e = mwReconPlanEvent(p);
  if (e) {
    e.status = 'postponed';
    e.reason = 'Fighting takes priority; departure waits for a quiet night watch';
  }
}

export function mwReconStartRelief(p, scout, cover) {
  if (G.rotation || G.moves.some(m => m.side === 0) || G.gunReliefs?.length) return false;
  const front = ensureWaitingSpot(scout),
    support = ensureWaitingSpot(cover);
  if (!front || !support) return false;
  const trips = [];
  for (const [s, target] of [[scout, support], [cover, front]]) {
    const start = posOf(s),
      route = makeMoveRoute(start, target, s.t, target.t, 0);
    if (route.blocked) return false;
    const weather = (isRain() ? 1.5 : 1) * (1 + .6 * Math.max(G.trenches[s.t].water || 0, G.trenches[target.t].water || 0) / 100);
    trips.push({
      id: s.id,
      from: s.t,
      to: target.t,
      home: {
        ...s.fixedSpot
      },
      target: {
        ...target
      },
      route,
      lane: 0,
      age: 0,
      duration: Math.max(16, route.total / 24 * (route.penalty || 1) * weather)
    });
  }
  for (const q of trips) {
    const s = byId(q.id);
    clearBilletMovement(s);
    s.moveTarget = {
      ...q.target
    };
    s.role = 'rotation';
    s.reconDuty = p.id;
  }
  p.coverId = cover.id;
  p.coverName = label(cover);
  p.front = scout.t;
  p.support = cover.t;
  p.reliefStarted = true;
  G.rotation = {
    trips,
    from: scout.t,
    to: cover.t,
    relieved: 1,
    remaining: Math.max(0, inT(scout.t, 0).length),
    reconPlanId: p.id
  };
  G.deploymentAuto = false;
  mwReconStatus(p, label(cover) + ' is relieving ' + label(scout) + ' in ' + tn(p.front) + '. Both men walk through the communication trench; the scout cannot depart until the relief arrives.', true);
  return true;
}

export function mwReconDispatchPlan(p, scout) {
  if (mwReconBusy() || !mwReconWatch().ready || !mwReconFit(scout) || scout.rest || G.sides[0].rations < 2) return false;
  const homeSpot = {
      ...scout.fixedSpot
    },
    home = scout.t;
  clearBilletMovement(scout);
  scout.fixedSpot = null;
  scout.rest = null;
  const due = mwReconReturn();
  G.reconMission = {
    soldierId: scout.id,
    soldierName: label(scout),
    sentDay: G.dayCount,
    home,
    homeSpot,
    returnDay: due.day,
    returnAtMinute: due.absolute,
    overnight: true,
    coverName: p.covered ? p.coverName : null
  };
  scout.role = 'recon';
  scout.job = null;
  scout.t = -1;
  mwRationChange(-2, 'Reconnaissance provisions');
  mwReconClearDuty();
  const e = mwReconPlanEvent(p);
  if (e) {
    e.status = 'departed';
    e.day = G.dayCount;
    e.title = 'Night recon departed · ' + label(scout);
    e.reason = 'Expected back ' + mwSupportDate(due.day) + ' at first light, 06:00';
  }
  G.calendarEvents.push({
    day: due.day,
    type: 'reconReturn',
    status: 'expected',
    soldierId: scout.id,
    soldierName: label(scout),
    overnight: true,
    title: 'Recon patrol · ' + label(scout) + ' · expected at first light (06:00)'
  });
  let backfill = '';
  if (p.covered && home > 0 && linkState(home - 1) !== 'cut') {
    const rear = inT(home - 1, 0),
      man = rear.length > 1 ? rear.filter(s => mwReconFit(s, true)).sort((a, b) => a.fat - b.fat)[0] : null;
    if (man) {
      const n = startMove([man.id], home - 1, home, 0);
      if (n || man.sleepOrder) backfill = ' ' + label(man) + ' ' + (n ? 'is walking' : 'will wake and walk') + ' from ' + tn(home - 1) + ' to fill the vacated support billet.';
    }
  }
  G.reconPlan = null;
  mwReconReport('Night reconnaissance dispatched', label(scout) + ' leaves on patrol. ' + (p.covered ? p.coverName + ' holds his front-line position. ' : '') + 'Expected ' + mwSupportDate(due.day) + ' at 06:00. Two rations issued.' + backfill);
  return true;
}

export function mwReconPlanStep() {
  const p = G.reconPlan;
  if (!p || !G.running || G.result) return;
  const scout = byId(p.soldierId);
  if (!scout?.alive || scout.wounded || scout.side !== 0) {
    mwReconCancel('The assigned scout is no longer fit for patrol');
    return;
  }
  if (mwReconBusy()) {
    mwReconHoldForAttack();
    return;
  }
  if (p.attackHeld) {
    p.attackHeld = false;
    mwReconStatus(p, 'Fighting has ended. Departure waits for a quiet night watch and completed relief.', true);
  }
  const watch = mwReconWatch(),
    e = mwReconPlanEvent(p);
  if (e && e.day !== watch.day) {
    e.day = watch.day;
    e.reason = 'Patrol held for the next quiet night watch';
    mwReconReport('Reconnaissance rescheduled', p.soldierName + ' is still with the company. Departure is now planned for ' + mwSupportDate(watch.day) + ' after dark.');
  }
  if (!watch.ready) {
    mwReconClearDuty();
    if (!G.rotation?.reconPlanId) mwReconStatus(p, 'Assigned for tonight. The soldier remains on normal duties until the night watch.');
    return;
  }
  if (G.rotation) {
    if (G.rotation.reconPlanId !== p.id) mwReconStatus(p, 'Waiting for the current relief to finish.');
    return;
  }
  if (p.reliefStarted) {
    const cover = byId(p.coverId);
    p.reliefStarted = false;
    if (scout.t === p.support && cover?.alive && !cover.wounded && cover.t === p.front && cover.role === 'line' && p.front <= G.F) {
      p.covered = true;
      mwReconStatus(p, p.coverName + ' has reached the front-line billet. The scout is ready in ' + tn(scout.t) + '.', true);
    } else {
      p.covered = false;
      mwReconStatus(p, 'The relief did not complete. Patrol remains with the company.', true);
    }
  }
  if (!mwReconFit(scout)) {
    mwReconStatus(p, 'Waiting: the assigned scout must be fit and free from other duties.');
    return;
  }
  if (G.moves.some(m => m.side === 0) || G.gunReliefs?.length) {
    mwReconStatus(p, 'Waiting for other trench journeys to finish.');
    return;
  }
  if (G.sides[0].rations < 2) {
    mwReconStatus(p, 'Patrol held: retain two rations for provisions. Nothing has been spent.');
    return;
  }
  if (p.covered && p.front === G.F) {
    const cover = byId(p.coverId);
    if (!cover || cover.t !== p.front || !mwReconFit(cover, true)) {
      mwReconStatus(p, 'Patrol held: ' + p.coverName + ' is no longer available to hold the front-line position. Restore the relief, or cancel and reassign the patrol.');
      return;
    }
    if (cover.rest) {
      cover.reconDuty = p.id;
      mwWakeSoldier(cover, 'taking watch for the night patrol');
      mwReconStatus(p, 'Waiting for ' + p.coverName + ' to wake and take watch before the scout leaves.');
      return;
    }
  }
  if (scout.t === G.F) {
    const cover = mwReconCover(scout);
    if (!cover) {
      mwReconStatus(p, linkState(Math.max(0, G.F - 1)) === 'cut' ? 'Patrol held: both routes from the support line are cut. Repair a route before relief can reach the front.' : 'Patrol held: a fit support rifleman with 10 rounds, morale at least 40 and fatigue below 70 is needed to cover the front.');
      return;
    }
    p.prepCoverId = cover.id;
    scout.reconDuty = p.id;
    cover.reconDuty = p.id;
    if (scout.rest || cover.rest) {
      if (scout.rest) mwWakeSoldier(scout, 'the night patrol relief');
      if (cover.rest) mwWakeSoldier(cover, 'the night patrol relief');
      mwReconStatus(p, 'Waking ' + [scout.rest ? label(scout) : '', cover.rest ? label(cover) : ''].filter(Boolean).join(' and ') + ' for the relief.');
      return;
    }
    mwReconStartRelief(p, scout, cover);
    return;
  }
  if (scout.rest) {
    scout.reconDuty = p.id;
    mwWakeSoldier(scout, 'the night patrol order');
    mwReconStatus(p, 'The scout is waking and leaving shelter before departure.');
    return;
  }
  if (G.sides[0].rations < 2) {
    mwReconStatus(p, 'Patrol held: retain two rations for provisions. Nothing has been spent.');
    return;
  }
  mwReconDispatchPlan(p, scout);
}

export function mwReconPlanMarkup() {
  const p = G.reconPlan,
    s = byId(p.soldierId),
    cover = byId(p.coverId) || s && mwReconCover(s),
    date = mwReconWatch(),
    returnDay = date.day + (date.minute >= 360 ? 1 : 0);
  return `<article class="recon-card"><small>OFFICERS’ TENT · PLANNED NIGHT PATROL</small><h2>Reconnaissance assigned</h2><p><b>${tourEscape(p.soldierName)}</b> remains with the company until departure.</p><div class="recon-preview"><b>Departure</b><span>${mwSupportDate(date.day)} · ${date.ready ? 'night watch, once preparations are complete' : 'after 19:00'}</span><b>Expected return</b><span>${mwSupportDate(returnDay)} · first light, 06:00, if dispatched this watch</span><b>Provisions</b><span>2 rations issued only on actual departure</span><b>Front-line cover</b><span>${p.covered ? tourEscape(p.coverName) + ' is in position' : cover ? tourEscape(label(cover)) + ' from ' + tn(cover.t) : s?.t === G.F ? 'Waiting for an available support rifleman' : 'Not required; scout is behind the front'}</span></div><p role="status">${tourEscape(p.status)}</p><p>Attacks take priority. If relief cannot arrive by a usable route, the scout stays with the company. A rear rifleman fills the freed support billet after departure when available; the last rear watchman is retained.</p><button data-act="reconPlanCancel">Cancel planned patrol</button></article>`;
}


export function install_planned_recon() {
  mwPlannedReconAct = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'reconPlanCancel') {
      mwReconCancel();
      draw();
      return;
    }
    if (action === 'reconConfirm') {
      const s = byId(G.ui.reconSoldier);
      if (!G.running || G.reconMission || G.reconPlan || !mwReconFit(s) || G.sides[0].rations < 2) {
        toast('Choose an available fit soldier and retain two rations. Only one patrol can be planned or away.');
        return;
      }
      const id = (G.reconPlanSerial || 0) + 1;
      G.reconPlanSerial = id;
      G.reconPlan = {
        id,
        soldierId: s.id,
        soldierName: label(s),
        assignedDay: G.dayCount,
        status: 'Assigned for the night watch. Normal duties continue until departure.'
      };
      const watch = mwReconWatch();
      G.calendarEvents.push({
        type: 'reconDeparture',
        planId: id,
        day: watch.day,
        status: 'planned',
        title: 'Night recon planned · ' + label(s),
        reason: 'Departure after dark; two rations issued only when he leaves'
      });
      mwReconReport('Night patrol assigned', label(s) + ' assigned for ' + mwSupportDate(watch.day) + '. ' + (s.t === G.F ? 'A support rifleman must reach his front-line billet before departure. ' : '') + 'He remains with the company until night; attacks postpone the patrol.');
      draw();
      return;
    }
    return mwPlannedReconAct(action, arg, event);
  });
  mwPlannedReconPanel = commandPanel;
  write_commandPanel(function (page) {
    if (page === 'recon' && G.reconPlan) return mwReconPlanMarkup();
    return mwPlannedReconPanel(page);
  });
  mwPlannedReconForm = reconSetupOverlay;
  write_reconSetupOverlay(function () {
    if (!G.ui.reconSetup) return '';
    if (G.reconPlan) return mwReconPlanMarkup();
    const candidates = G.men.filter(s => mwReconFit(s)),
      scout = byId(G.ui.reconSoldier),
      watch = mwReconWatch(),
      due = watch.day + (watch.minute >= 360 ? 1 : 0),
      cover = scout && mwReconCover(scout);
    const reason = !G.running ? 'Resume the line first' : G.reconMission ? 'A patrol is already away' : !mwReconFit(scout) ? 'Select a fit soldier' : G.sides[0].rations < 2 ? 'Requires two rations on departure' : '';
    return `<article class="recon-card"><small>OFFICERS’ TENT · NIGHT PATROL ORDER</small><h2>Assign reconnaissance</h2><p>Write the order at any hour. The soldier stays on duty until the night watch; attacks postpone departure.</p><div class="recon-roster">${candidates.map(s => `<button data-act="reconSelect" data-arg="${s.id}" class="${s.id === scout?.id ? 'selected' : ''}">${tourEscape(label(s))} · ${tn(s.t)}${s.rest ? ' · ' + mwRestDescription(s) : ''}</button>`).join('')}</div><div class="recon-preview"><b>Assigned</b><span>${scout ? tourEscape(label(scout)) : 'Select a soldier'}</span><b>Planned departure</b><span>${mwSupportDate(watch.day)} · ${watch.ready ? 'this night watch' : 'after 19:00'}</span><b>Expected return</b><span>${mwSupportDate(due)} · first light, 06:00, subject to departure</span><b>Cost</b><span>Two rations on departure · no ammunition</span><b>Relief</b><span>${scout?.t === G.F ? cover ? tourEscape(label(cover)) + ' from ' + tn(cover.t) + ' walks forward; the scout exchanges billets before leaving.' : 'No fit relief ready. The patrol will wait for cover and a usable route.' : 'Scout is behind the front; no front-line relief required.'}</span></div><p>A fit rear rifleman can fill the freed support billet after departure. All relief uses the communication trenches, including damaged-route travel delays. No one is moved during daylight for this order.</p><p class="recon-risk">10% complete intelligence · 30% one report missing · 40% two reports missing · 20% killed or captured. Reports remain uncertain.</p><button data-act="reconConfirm" ${reason ? 'disabled' : ''}>${reason || 'Assign night patrol'}</button></article>`;
  });
  mwPlannedReconTick = tick;
  write_tick(function (dt) {
    mwPlannedReconTick(dt);
    mwReconPlanStep();
  });
  mwPlannedReconLaunch = launch;
  write_launch(function (side, ids, stage) {
    mwReconHoldForAttack();
    return mwPlannedReconLaunch(side, ids, stage);
  });
  mwPlannedReconKnown = captainCalendarEntryKnown;
  write_captainCalendarEntryKnown(function (e) {
    return e.type === 'reconDeparture' || mwPlannedReconKnown(e);
  });
  mwPlannedReconEvent = companyEventCalendarText;
  write_companyEventCalendarText(function (e) {
    if (e.type === 'reconDeparture') return e.title + ' · ' + e.status + (e.reason ? ' · ' + e.reason : '');
    return mwPlannedReconEvent(e);
  });
  for (const lesson of TUTORIAL_LESSONS) if (lesson.id === 'patrols') lesson.text = lesson.text.replace('Officers → Recon plans a one-soldier night patrol costing two rations, due at first light (06:00). He is unavailable while away and may not return.', 'Officers → Recon accepts a one-soldier patrol order by day or night. Departure waits for a quiet night watch (19:00 onward); two rations are issued only when he leaves. A front-line scout first exchanges billets with a fit support rifleman, walking through usable communication trenches. Attacks postpone departure. Expected return is first light (06:00); he is unavailable only while away and may not return.');
  
  // Hand grenades are close-assault stores. They have their own carried and trench
  // stock counts; no infantryman is moved to fetch one without an order.
}
