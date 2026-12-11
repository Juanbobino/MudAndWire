// field book. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { bindingLabel } from './settings.js';
import { WORKS, XPN } from './configuration.js';
import { SHELL_INTERVAL, alive, foodRecovery, label, rationRate, soldierMorale, stockLine, stockRoute, tn, write_supplyJournal } from './supplies-and-calendar.js';
import { raidJournalMarkup } from './friendly-raids.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { captainIntelMarkup, write_companyMarkup } from './captain-intelligence.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { companyEventJournalMarkup } from './company-events.js';
import { nightWatchJournalMarkup } from './night-watch.js';
import { companyOverviewMarkup, journalDeliveryDescription } from './company-journal.js';
import { mwRouteState } from './routes-and-hospital.js';
import { mwRationLedgerMarkup, mwRationNumber } from './journal-guides.js';
import { mwGunCrew, mwGuns } from './emplacements-and-wire.js';
import { mwMemorialRoster } from './service-record-and-closing.js';

// Company field book: planning returns use live records, with archives folded away.
export function mwFieldFold(key, title, note, body, initial = false) {
  const opened = G.ui.journalFolds?.[key] ?? initial;
  return `<details class="field-fold" id="field-${key}" data-journal-fold="${key}" ${opened ? 'open' : ''}><summary><span>${title}</span><small>${note}</small></summary><div class="field-fold-body">${body}</div></details>`;
}

export function mwDutyNote(s) {
  const run = G.hospitalRuns.find(r => r.patient === s.id);
  if (run) {
    if (run.waiting) return run.waiting;
    if (run.phase === 'care') return `In hospital · ${Math.ceil(Math.max(0, (s.recoverAt || G.adminSeconds + (s.recoveryEstimate || 90)) - G.adminSeconds) / foodRecovery())}s care left`;
    return `${run.phase === 'in' ? run.walking ? 'Walking to hospital' : 'Stretcher to hospital' : 'Walking back to ' + tn(run.from)} · ${Math.ceil(Math.max(0, 1 - run.progress) * run.duration)}s travel`;
  }
  if (s.role === 'down') return 'Wounded in the open · stretcher party needed';
  if (s.wounded) return s.evacWaiting || 'Wounded · awaiting evacuation';
  if (s.role === 'mg') return `Gun ${1 + (s.mgGun || 0)} crew · ${tn(s.t)}`;
  if (s.role === 'gunRelief') return 'Machine-gun crew relief';
  if (s.role === 'rotation') return 'Exchanging trenches';
  if (s.role === 'move') return 'Moving through communication trench';
  if (s.role === 'work') return s.workTravel?.phase === 'back' ? 'Returning from works' : s.workTravel?.phase === 'out' ? 'Walking to work site' : WORKS[s.job?.workType]?.name || 'Trench working party';
  if (s.role === 'recon') return 'On reconnaissance · unavailable';
  if (s.role === 'assault') return 'Assault party';
  if (s.role === 'retreat') return 'Withdrawing to the line';
  if (s.role === 'medic' || s.role === 'rescue') return 'Assigned to wounded evacuation';
  if (s.role === 'reserve') return 'Awaiting the officers’ decision';
  if (s.role === 'line') return tn(s.t) + (s.detail ? ' · duty detail' : '');
  return s.role.replaceAll(/([A-Z])/g, ' $1');
}

export function mwMenTable(men) {
  return men.length ? `<div class="field-table-wrap"><table class="field-table"><thead><tr><th>Soldier & duty</th><th>Rounds</th><th>Morale</th><th>Fatigue</th></tr></thead><tbody>${men.map(s => `<tr><th scope="row">${tourEscape(label(s))}<small>${tourEscape(mwDutyNote(s))} · ${XPN[s.xp] || 'recruit'}</small></th><td>${s.role === 'mg' ? 'Gun belt' : `${s.rounds ?? 0}/10`}${s.role !== 'mg' && s.rounds <= 0 ? '<b class="field-bad">Empty</b>' : ''}</td><td>${Math.round(soldierMorale(s))}%<small class="${soldierMorale(s) < 20 ? 'field-bad' : ''}">${soldierMorale(s) < 20 ? 'Worn down' : soldierMorale(s) < 40 ? 'Low' : soldierMorale(s) < 65 ? 'Holding' : 'Steady'}</small></td><td>${Math.round(s.fat)}%<small class="${s.fat >= 70 ? 'field-bad' : ''}">${s.fat >= 70 ? 'Exhausted' : s.fat >= 35 ? 'Tired' : 'Rested'}</small></td></tr>`).join('')}</tbody></table></div>` : '<p>No men recorded here.</p>';
}

export function mwReliefNotes() {
  const notes = [];
  if (G.rotation) notes.push(`Rifle relief · ${G.rotation.relieved ?? G.rotation.trips.length / 2} pairs · ${Math.ceil(Math.max(0, ...G.rotation.trips.map(q => q.duration - q.age)))}s remaining${G.rotation.interrupted ? ' · returning after interruption' : ''}`);
  for (const r of G.gunReliefs || []) {
    const to = r.trips.find(q => q.role === 'mg')?.to;
    notes.push(`Gun crew exchange${to !== undefined ? ' · ' + tn(to) : ''} · ${r.blocked ? 'halted by cut routes' : r.returning ? 'walking back' : Math.ceil(Math.max(0, ...r.trips.map(q => q.duration - q.age))) + 's remaining'}`);
  }
  for (const m of G.moves.filter(m => m.side === 0 && !m.done)) notes.push(`${m.ids.length} men · ${tn(m.from)} → ${tn(m.to)} · ${m.routeWaiting ? 'waiting for an open route' : Math.ceil(Math.max(0, m.dur - m.age)) + 's remaining'}${m.returning ? ' · returning' : ''}`);
  return notes.length ? `<ul class="field-notes">${notes.map(n => `<li>${tourEscape(n)}</li>`).join('')}</ul>` : '<p>No relief or transfer is underway.</p>';
}


export function install_field_book() {
  app.addEventListener('toggle', event => {
    const key = event.target.dataset?.journalFold;
    if (key && G) {
      G.ui.journalFolds ||= {};
      G.ui.journalFolds[key] = event.target.open;
    }
  }, true);
  write_supplyJournal(function () {
    const p = G.sides[0],
      men = alive(0),
      fit = men.filter(s => !s.wounded),
      front = fit.filter(s => s.t === G.F && s.role === 'line'),
      need = front.filter(s => s.rounds <= 2 || s.fat >= 35 || soldierMorale(s) < 40).sort((a, b) => a.rounds - b.rounds || soldierMorale(a) - soldierMorale(b)),
      rate = rationRate(),
      days = rate ? p.rations / (rate * 960) : Infinity;
    const card = (title, value, note) => `<article><h4>${title}</h4><strong>${value}</strong><p>${note}</p></article>`;
    const deliveries = G.calendarEvents.filter(e => ['ammunition', 'reinforcements', 'arrival'].includes(e.type) && e.status === 'expected').sort((a, b) => a.day - b.day);
    const date = e => campaignDate(e.day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'short'
    });
    const stocks = [0, 1].filter(t => t <= G.F).map(t => `<p><b>${tn(t)}</b> · ${G.trenches[t].rifleStock || 0} stored rounds · ${stockLine(t) ? 'Stock available' : 'Exposed position; rearming suspended'}</p>`).join('');
    const guns = Array.from({
      length: Math.max(0, G.F + 1)
    }, (_, t) => mwGuns(t).map(g => `<tr><th scope="row">${tn(t)} · gun ${g.index + 1}</th><td>${mwGunCrew(t, g.index).length}/2</td><td>${g.mgAmmo || 0}</td><td>${g.mgDestroyed ? 'Destroyed · rebuild needed' : G.seconds < (g.mgJam || 0) ? 'Disabled · ' + Math.ceil(g.mgJam - G.seconds) + 's' : g.mgClock > 0 ? 'Reload · ' + Math.ceil(g.mgClock) + 's' : mwGunCrew(t, g.index).length ? g.mgAmmo >= 5 ? 'Ready' : 'No full burst left' : 'Unmanned'}</td></tr>`).join('')).join('');
    const routes = Array.from({
      length: Math.max(0, G.F)
    }, (_, i) => `<li><b>${tn(i)} ↔ ${tn(i + 1)}</b><span>Top: ${mwRouteState(i, 'top')} · Bottom: ${mwRouteState(i, 'bottom')}</span></li>`).join('');
    return `<section class="field-planning"><div class="field-section-heading"><small>CAPTAIN’S WORKING NOTES</small><h3>Stores & relief plan</h3><p>Readiness now; journeys and work take simulation time.</p></div><div class="field-supply-grid">${card('Meals', mwRationNumber(p.rations) + ' rations', `${Number.isFinite(days) ? days.toFixed(1) + ' quiet days' : 'No current demand'} · ${(rate * 960).toFixed(1)} rations per quiet day.${G.hunger > 0 ? ' Hunger persists; recovery ' + Math.round(foodRecovery() * 100) + '% of normal.' : ' Regular meals; normal recovery.'}`)}${card('Artillery', p.shells + '/' + p.shellCapacity + ' shells', `${p.gunReload > 0 ? 'Reloading · ' + Math.ceil(p.gunReload) + 's' : 'Gun ready'} · next automatic shell wagon in ${Math.ceil(Math.max(0, SHELL_INTERVAL - G.shellSupply))}s.`)}${card('Machine guns', p.mgReserve + ' reserve rounds', 'Belts are issued to each gun. Five rounds per burst; see the equipment return below.')}${card('Working stores', Math.floor(p.ammo) + ' work munitions', `Gas masks ${Math.round(p.gasMasks)}% serviceable · equipment ${Math.round(p.equipment)}%. Requests go through Officers.`)}</div><div class="field-plan-columns"><article class="field-note-card"><h4>Front-line relief</h4><p><b>${need.length} of ${front.length} available riflemen need attention.</b> ${need.length ? 'Check empty rifles, fatigue and low spirits before another assault.' : 'No empty rifles, fatigue above 35 or morale below 40 among available front-line riflemen.'}</p>${need.length ? mwMenTable(need) : ''}<p>${tourEscape(stockRoute(G.F))}. Men only rearm at a safe stock; send them there yourself.</p><div class="field-actions"><button data-act="journalCommand" data-arg="sector:${G.F}">Front-line orders</button><button data-act="journalCommand" data-arg="calendar">Calendar</button></div></article><article class="field-note-card"><h4>Movements & expected arrivals</h4>${mwReliefNotes()}<h5>Higher command’s current schedule</h5>${deliveries.length ? `<ul class="field-notes">${deliveries.map(e => `<li><b>${tourEscape(journalDeliveryDescription(e))}</b><span>Expected ${date(e)} · dawn</span>${e.reason ? `<small>${tourEscape(e.reason)}</small>` : ''}</li>`).join('')}</ul>` : '<p>No stores or reinforcement delivery is scheduled.</p>'}<div class="field-actions"><button data-act="journalCommand" data-arg="officers">Requests & reports</button></div></article></div>${mwFieldFold('equipment', 'Ammunition & communication routes', 'Stocks, gun belts and usable paths', stocks + '<p>At a safe stock, one rifle round is issued every 2s, up to 10. Artillery shells, rifle rounds, gun belts and work munitions are separate.</p><div class="field-table-wrap"><table class="field-table"><thead><tr><th>Emplacement</th><th>Crew</th><th>Rounds</th><th>State</th></tr></thead><tbody>' + guns + '</tbody></table></div><ul class="field-notes">' + routes + '</ul>')}${mwFieldFold('roll', 'Company duty & condition return', men.length + ' men · ' + fit.filter(s => s.fat >= 70).length + ' exhausted · ' + fit.filter(s => soldierMorale(s) < 20).length + ' below 20 morale', mwMenTable(men))}</section>`;
  });
  write_companyMarkup(function () {
    if (!G.ui.status) return '';
    const records = (entries, render) => entries.length ? `<ol class="field-records">${entries.map(e => `<li>${render(e)}</li>`).join('')}</ol>` : '<p>No entry received.</p>';
    const roster = mwMemorialRoster(),
      dead = roster.filter(x => x.fate === 'dead'),
      missing = roster.filter(x => x.fate !== 'dead'),
      wounded = G.men.filter(x => x.alive && x.side === 0 && x.wounded);
    const casualtySection = '<section class="casualty-register"><h3>Company casualties</h3><div class="casualty-columns"><article><h4>Wounded · ' + wounded.length + '</h4>' + (wounded.length ? wounded.map(x => '<p>✚ ' + tourEscape(label(x)) + ' — ' + (x.role === 'hospital' ? 'at the hospital' : x.role === 'down' ? 'lying out in no man’s land' : x.severe ? 'serious wound' : 'light wound') + '</p>').join('') : '<p>None reported</p>') + '</article><article><h4>Confirmed dead · ' + dead.length + '</h4>' + (dead.length ? dead.slice().reverse().map(x => '<p>† ' + tourEscape(x.name) + ' — ' + tourEscape(x.cause) + '</p>').join('') : '<p>None reported</p>') + '</article><article><h4>Missing or captured · ' + missing.length + '</h4>' + (missing.length ? missing.slice().reverse().map(x => '<p>? ' + tourEscape(x.name) + ' — ' + tourEscape(x.cause) + '</p>').join('') : '<p>No men currently unaccounted for</p>') + '</article></div></section>';
    return `<section class="company-overlay"><button class="order close" data-act="status">${bindingLabel('close')}</button><header class="journal-heading"><small>FIELD NOTES · DAY ${G.dayCount}</small><h2>Company Journal</h2><p>${campaignDate().toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'long'
    })} · Company return</p></header>${companyOverviewMarkup()}${casualtySection}<div class="field-book journal-correspondence"><section class="field-record-section"><h3>Reports & correspondence</h3>${mwFieldFold('patrols', 'Patrols & night watch', 'Returned observations; no hidden garrison counts', raidJournalMarkup() + nightWatchJournalMarkup() + captainIntelMarkup(true))}${mwFieldFold('battalion', 'Battalion & stores reports', 'Orders, infestations and revised schedules', companyEventJournalMarkup())}${mwFieldFold('news', 'News from other fronts', G.news.length + ' recorded entries', records(G.news.slice().reverse(), e => `<b>${campaignDate(e.day).toLocaleDateString('en-GB', {
      day: 'numeric',
      month: 'long'
    })}</b><p>${tourEscape(e.text)}</p>`))}${mwFieldFold('post', 'Letters & company post', G.mail.length + ' entries', records(G.mail, e => `<b>Day ${e.day}</b><p>${tourEscape(e.text)}</p>`))}${mwFieldFold('log', 'Sector log', 'Latest ' + G.feed.length + ' reports', records(G.feed, e => tourEscape(e)))}${mwFieldFold('ledger', 'Daily ration ledger', 'Received, consumed and spent', mwRationLedgerMarkup())}</section></div></section>`;
  });
  
  // Quiet company remarks live in the existing selection panel, with no voice playback.
}
