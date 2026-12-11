// recon reports. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { TN, clamp, shuffle } from './configuration.js';
import { alive, byId, isNight, label, msg, owner, processCalendarEvents, resolveRecon, write_processCalendarEvents, write_resolveRecon } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { holdForOfficers, placeInFriendlyTrench, queueSurplus, trenchBillet } from './movement-and-work.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { campaignDate, write_reconSetupOverlay } from './aiming-and-tour-end.js';
import { captainNotes, reportCaptainPreparations } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { mwRationChange } from './journal-guides.js';
import { mwRestDescription, mwRestRole } from './rest-and-dugouts.js';

export let mwReconAct, mwProcessPatrolCalendar, mwResolveLegacyRecon, mwTickPatrol;

// A headquarters reconnaissance patrol leaves after dark and is due at the next first-light watch.
export function mwReconReturn() {
  const minute = 360,
    day = G.dayCount + (G.dayMinute >= minute ? 1 : 0);
  return {
    day,
    minute,
    absolute: day * 1440 + minute
  };
}


export function install_recon_reports() {
  mwReconAct = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'reconConfirm') {
      const s = byId(G.ui.reconSoldier),
        supplies = G.sides[0];
      if (!G.running || !isNight() || G.reconMission || !s?.alive || s.side !== 0 || s.role !== 'line' || s.wounded || supplies.rations < 2) {
        toast(!isNight() ? 'Recon patrols depart after dark and return at first light.' : 'Choose a fit soldier and retain 2 rations for the patrol.');
        return;
      }
      const due = mwReconReturn();
      G.reconMission = {
        soldierId: s.id,
        soldierName: label(s),
        sentDay: G.dayCount,
        home: s.t,
        returnDay: due.day,
        returnAtMinute: due.absolute,
        overnight: true
      };
      s.role = 'recon';
      s.job = null;
      s.t = -1;
      if (typeof mwRationChange === 'function') mwRationChange(-2, 'Reconnaissance provisions');else supplies.rations -= 2;
      G.calendarEvents.push({
        day: due.day,
        type: 'reconReturn',
        status: 'expected',
        soldierId: s.id,
        soldierName: label(s),
        overnight: true,
        title: 'Recon patrol · ' + label(s) + ' · expected at first light (06:00)'
      });
      G.ui.reconSetup = false;
      msg('Night reconnaissance patrol dispatched: ' + label(s) + '. Expected at first light, ' + campaignDate(due.day).toLocaleDateString('en-GB', {
        weekday: 'long',
        day: 'numeric',
        month: 'short'
      }) + ' at 06:00. Two rations issued.');
      draw();
      return;
    }
    if (action === 'raidFreeze') return; // Hold interaction is handled by pointer and keyboard state above.
    mwReconAct(action, arg, event);
  });
  write_reconSetupOverlay(function () {
    if (!G.ui.reconSetup) return '';
    const candidates = G.men.filter(s => s.alive && s.side === 0 && (s.role === 'line' || mwRestRole(s)) && !s.wounded),
      scout = byId(G.ui.reconSoldier),
      due = mwReconReturn();
    const reason = !G.running ? 'Resume the line first' : !isNight() ? 'Patrols depart after dark' : G.reconMission ? 'A patrol is already away' : !scout ? 'Select a fit soldier' : G.sides[0].rations < 2 ? 'Requires 2 rations' : '';
    return `<article class="recon-card"><small>OFFICERS’ TENT · NIGHT PATROL ORDER</small><h2>Send on Recon</h2><p>Assign one fit soldier for this night. He cannot work or fight while away; observations arrive if he returns at first light.</p><div class="recon-roster">${candidates.map(s => `<button data-act="reconSelect" data-arg="${s.id}" class="${s.id === scout?.id ? 'selected' : ''}">${label(s)} · ${TN[Math.max(0, s.t)]}${s.rest ? ' · ' + mwRestDescription(s) : ''}</button>`).join('')}</div><div class="recon-preview"><b>Assigned</b><span>${scout ? label(scout) : 'No soldier'}</span><b>Expected return</b><span>${campaignDate(due.day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'long'
    })} · first light, 06:00</span><b>Cost</b><span>2 rations · no ammunition</span></div><p class="recon-risk">10% complete intelligence · 30% one report missing · 40% two reports missing · 20% killed or captured. All observations are uncertain.</p><button data-act="reconConfirm" title="${reason || 'Dispatch this soldier until first light'}" ${reason ? 'disabled' : ''}>${reason || 'Confirm night patrol'}</button></article>`;
  });
  mwProcessPatrolCalendar = processCalendarEvents;
  write_processCalendarEvents(function (day) {
    const held = G.calendarEvents.filter(e => e.type === 'reconReturn' && e.overnight && e.status === 'expected');
    for (const e of held) e.status = 'away';
    mwProcessPatrolCalendar(day);
    for (const e of held) e.status = 'expected';
  });
  mwResolveLegacyRecon = resolveRecon;
  write_resolveRecon(function (event) {
    const m = G.reconMission;
    if (!m || !m.overnight) {
      mwResolveLegacyRecon(event);
      return;
    }
    const scout = byId(m.soldierId),
      roll = Math.random();
    event.status = 'returned';
    if (roll >= .8) {
      event.status = 'lost';
      if (scout) {
        scout.alive = false;
        scout.role = 'line';
      }
      G.dayLosses++;
      G.campaignLosses++;
      G.fallen.push(m.soldierName + ' — missing on night reconnaissance, presumed killed or captured');
      msg('First-light patrol report: ' + m.soldierName + ' has not returned. No observations were delivered.');
      G.reconMission = null;
      return;
    }
    const missing = roll < .1 ? 0 : roll < .4 ? 1 : 2,
      excluded = new Set(shuffle(['troops', 'supplies', 'attack']).slice(0, missing)),
      reports = [];
    if (!excluded.has('troops')) {
      const n = alive(1).length;
      reports.push('Enemy strength: signs suggest roughly ' + Math.max(1, Math.floor(n * .75)) + '–' + Math.ceil(n * 1.25) + ' men, not an exact count.');
    }
    if (!excluded.has('supplies')) {
      const stock = G.trenches.filter((_, t) => owner(t) === 1).reduce((n, T) => n + (T.rifleStock || 0) / 10 + (T.mgAmmo || 0) / 20, 0);
      reports.push('Enemy supplies appear ' + (stock < 25 ? 'strained' : stock < 55 ? 'serviceable' : 'well stocked') + ' from observed transport.');
    }
    if (!excluded.has('attack')) {
      const intel = reportCaptainPreparations('Night reconnaissance patrol', 'Probable', 'night-recon:' + G.dayCount + ':' + m.soldierId);
      reports.push(intel ? 'Attack preparations: ' + intel.text + ' ' + intel.reliability + ' · ' + intel.timing + '.' : 'No clear assembly observed. An attack remains possible.');
    }
    captainNotes('Night reconnaissance · ' + m.soldierName, reports);
    G.intel = G.seconds + 900;
    if (scout) {
      scout.role = 'line';
      scout.t = clamp(m.home ?? 0, 0, G.F);
      scout.job = null;
      scout.fat = clamp(scout.fat + 15);
      if (!placeInFriendlyTrench(scout, scout.t, scout.fixedSpot || m.homeSpot || trenchBillet(scout.t, 258))) {
        holdForOfficers(scout);
        queueSurplus([scout.id], 'The returning patrol needs an open billet');
      }
    }
    if (G.tour) G.tour.reconReturns.push({
      sent: m.sentDay,
      returned: G.dayCount,
      soldierId: m.soldierId
    });
    event.reports = reports;
    msg('First-light patrol report from ' + m.soldierName + ': ' + reports.join(' ') + ' ' + missing + ' report' + (missing === 1 ? '' : 's') + ' missing.');
    G.reconMission = null;
  });
  mwTickPatrol = tick;
  write_tick(function (dt) {
    mwTickPatrol(dt);
    const m = G.reconMission;
    if (m?.overnight && G.dayCount * 1440 + G.dayMinute >= m.returnAtMinute) {
      const e = G.calendarEvents.find(e => e.type === 'reconReturn' && e.soldierId === m.soldierId && e.status === 'expected');
      if (e) resolveRecon(e);
    }
  });
  for (const lesson of TUTORIAL_LESSONS) {
    if (lesson.id === 'patrols') lesson.text = 'Officers → Recon plans a one-soldier night patrol costing two rations, due at first light (06:00). He is unavailable while away and may not return. Reports remain estimates. For a visible night raid, select two to four fit men in the front line, then More → Night raid. Scout gathers reports; Cut wire opens a lasting gap; Bomb the machine gun throws a grenade and destroys an emplacement. Hold {raidGround} to lie flat; release it to move or work. Flare light makes moving raiders easier to spot. Wire cutting takes 42 seconds and can make noise. Abort recalls the party; first light exposes raiders still outside.';
  }
  
  // Keep live rendering smooth without rebuilding static effects at display refresh rate.
}
