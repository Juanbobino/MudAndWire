// company journal. Installed by composition.js in the original registration order.
import { G, app, mwFrameLastStep } from './runtime.js';
import { CAP, COMMAND_PAGES, WORKS, XS, clamp } from './configuration.js';
import { SHELL_INTERVAL, byId, dayClock, foodRecovery, inT, isolated, label, linkState, rationRate, soldierMorale, stockLine, tn } from './supplies-and-calendar.js';
import { sectionNco } from './casualties-and-rotation.js';
import { reservedWaitingSpots, validTrenchBillet } from './movement-and-work.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { campaignDate, reconSetupOverlay, trenchManagementOverlay } from './aiming-and-tour-end.js';
import { calendarOverlay } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { deploymentMarkup } from './deployment.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { mwAttentionText, mwJournalClose } from './journal-guides.js';
import { mwGunActive, mwGunCrew, mwGuns } from './emplacements-and-wire.js';

export let tickBeforeJournalHistory, actBeforeJournalOverview;

// Company returns are recorded against campaign dates, independently of watch speed.
export function journalCampaignMinute() {
  return (G.dayCount - 1) * 1440 + G.dayMinute;
}

export function journalMetrics() {
  const men = G.men.filter(s => s.alive && s.side === 0),
    side = G.sides[0];
  const held = G.trenches.slice(0, Math.max(0, G.F + 1));
  return {
    morale: side.morale,
    strength: men.length,
    rations: side.rations,
    masks: side.gasMasks,
    rifleStock: held.reduce((n, t) => n + (t.rifleStock || 0), 0),
    mgReserve: side.mgReserve,
    shells: side.shells,
    workAmmo: side.ammo,
    personalMorale: men.length ? men.reduce((n, s) => n + soldierMorale(s), 0) / men.length : 0,
    trenchCondition: held.length ? held.reduce((n, t) => n + t.cond, 0) / held.length : 0,
    front: G.F
  };
}

export function recordJournalSnapshot(force = false) {
  if (!G) return;
  G.journalHistory ??= [];
  const minute = journalCampaignMinute();
  let last = G.journalHistory.at(-1);
  if (last && last.minute > minute) {
    G.journalHistory = [];
    last = null;
  }
  if (!force && last && minute - last.minute < 60) return;
  G.journalHistory.push({
    minute,
    values: journalMetrics()
  });
  // Keep a sample on both sides of the seven-day comparison point.
  while (G.journalHistory.length > 1 && G.journalHistory[1].minute < minute - 8 * 1440) G.journalHistory.shift();
}

export function journalBaseline() {
  const history = G.journalHistory || [],
    target = journalCampaignMinute() - 7 * 1440;
  return history.findLast(point => point.minute <= target) || history[0] || null;
}

export function journalRecordDate(minute) {
  const day = Math.floor(minute / 1440) + 1,
    m = Math.floor(minute % 1440);
  return campaignDate(day).toLocaleDateString('en-GB', {
    weekday: 'short',
    day: 'numeric',
    month: 'short'
  }) + ' ' + String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0');
}

export function journalTrend(metric, value, unit = '', sameSectors = false) {
  const baseline = journalBaseline();
  if (!baseline || !Number.isFinite(baseline.values[metric])) return '<small class="overview-trend">Recording history</small>';
  if (sameSectors && baseline.values.front !== G.F) return '<small class="overview-trend">Held sectors changed since comparison</small>';
  const difference = value - baseline.values[metric];
  const rounded = Math.round(difference * 10) / 10;
  if (Math.abs(difference) < .000001) return '<small class="overview-trend">→ No change</small>';
  if (!rounded) return `<small class="overview-trend">${difference > 0 ? '↑' : '↓'} Less than 0.1${unit ? ' ' + unit : ''}</small>`;
  return `<small class="overview-trend">${rounded > 0 ? '↑' : '↓'} ${rounded > 0 ? '+' : '−'}${Math.abs(rounded)}${unit ? ' ' + unit : ''}</small>`;
}

export function journalFlag(level, label) {
  return `<span class="overview-flag ${level}">${level === 'urgent' ? '!' : level === 'warning' ? '△' : '✓'} ${label}</span>`;
}

export function journalDeliveryDescription(event) {
  if (event.type !== 'ammunition') return (event.count || 0) + ' soldiers';
  const contents = [[event.rations, 'rations'], [event.ammo, 'work munitions'], [event.rifleRounds, 'rifle rounds'], [event.mgReserve, 'MG rounds'], [event.grenades, 'hand grenades'], [event.maskFilters, 'percentage points of mask serviceability']].filter(([quantity]) => quantity > 0);
  return contents.map(([quantity, item]) => quantity + ' ' + item).join(' · ') || 'Supply wagon';
}

export function journalSectorStatus(t) {
  const trench = G.trenches[t],
    men = inT(t, 0),
    front = t === G.F;
  const riflemen = men.filter(s => !s.wounded && s.role === 'line');
  const empty = riflemen.filter(s => s.rounds <= 0).length,
    low = riflemen.filter(s => s.rounds > 0 && s.rounds <= 2).length;
  const discouraged = riflemen.filter(s => soldierMorale(s) < 20).length;
  const exhausted = men.filter(s => !s.wounded && s.fat >= 70).length;
  const tired = men.filter(s => !s.wounded && s.fat >= 35 && s.fat < 70).length;
  const average = men.length ? men.reduce((n, s) => n + soldierMorale(s), 0) / men.length : 0;
  const issues = [],
    add = (level, text) => issues.push({
      level,
      text
    });
  const leader = sectionNco(t);
  if (G.eraid?.spotted && G.eraid.to === t) add('urgent', 'Enemy raiders spotted. Check the front-line garrison and gun ammunition.');
  if (G.assault.some(assault => assault?.engaged && assault.to === t)) add('urgent', 'Contested · fighting is still underway.');
  if (!men.some(s => !s.wounded)) add(front ? 'urgent' : 'warning', 'No unwounded garrison. Send fit men through an open connection.');
  if (front && empty) add('urgent', `${empty} riflemen have empty rifles and cannot shoot. Rotate them to a rear ammunition stock.`);
  if (front && low) add('warning', `${low} riflemen have only 1–2 rounds left. Prepare relief.`);
  if (!front && stockLine(t) && trench.rifleStock <= 0) add('warning', 'Rifle stock is empty. Request ammunition from the officers.');
  if (discouraged) add(front ? 'urgent' : 'warning', `${discouraged} riflemen are below 20 morale and cannot join an assault. Rear rest restores morale.`);
  if (exhausted) add('warning', `${exhausted} men have fatigue of 70 or higher. Rotate them for rest.`);
  if (tired) add('warning', `${tired} men have fatigue of 35–69 and reduced fighting strength. Plan their relief.`);
  if (trench.cond < 60) add(trench.cond < 30 ? 'urgent' : 'warning', `Parapet ${Math.round(trench.cond)}% · ${trench.consol < 100 ? 'finish consolidation before repairing.' : 'repair this friendly position.'}`);
  if (trench.consol < 100) add('warning', `Consolidation ${Math.floor(trench.consol)}% · another assault must wait until 100%.`);
  if (trench.water >= 30) add(trench.water >= 65 ? 'urgent' : 'warning', trench.water >= 65 ? 'Flooded · movement and rest are slower; flooding damages the parapet.' : 'Waterlogged · movement and recovery are slower.');
  if (trench.supp > 0) add('warning', `Suppressed for ${Math.ceil(trench.supp)}s · the machine gun cannot fire.`);
  const guns = mwGuns(t),
    crew = guns.reduce((n, g) => n + mwGunCrew(t, g.index).length, 0);
  if (front && !riflemen.length && men.some(s => !s.wounded)) add('warning', G.rotation ? 'Rifle relief is travelling. Gun crews and other assigned men currently hold the position.' : 'No available riflemen in the forward garrison. Review assignments or send relief.');
  for (const gun of guns) {
    const name = 'Machine gun ' + (gun.index + 1),
      gunners = mwGunCrew(t, gun.index).length;
    if (gun.mgDestroyed) {
      add('warning', name + ' destroyed. Rebuild through trench works.');
      continue;
    }
    if (!gunners) add(front ? 'urgent' : 'warning', name + ' unmanned. Select riflemen and assign a crew.');
    if (gunners && gun.mgAmmo < 5) add(front ? 'urgent' : 'warning', name + ' has fewer than five rounds and cannot fire.');
    if (G.seconds < (gun.mgJam || 0)) add('urgent', `${name} out of action for ${Math.ceil(gun.mgJam - G.seconds)}s.`);
  }
  if (t > 0) {
    const route = linkState(t - 1);
    if (isolated(t)) add('urgent', 'Rear supply route cut. Ammunition, relief and wounded evacuation are obstructed.');else if (route === 'damaged') add('warning', 'Rear connection damaged. Repair it to restore normal travel and supply flow.');
  }
  const exposed = G.gas.some(cloud => Math.abs(cloud.x - XS[t]) < 105);
  if (exposed && G.sides[0].gasMasks < 100) add('urgent', 'Gas near this sector with degraded company mask serviceability. Service masks at the hospital.');
  const level = issues.some(issue => issue.level === 'urgent') || G.sides[0].gasMasks <= 0 ? 'urgent' : issues.length || G.sides[0].gasMasks < 100 ? 'warning' : 'healthy';
  return {
    t,
    trench,
    men,
    riflemen,
    front,
    empty,
    low,
    average,
    crew,
    leader,
    issues,
    level,
    exposed
  };
}

export function companyOverviewMarkup() {
  if (!G.journalHistory?.length) recordJournalSnapshot(true);
  const side = G.sides[0],
    metrics = journalMetrics();
  const men = G.men.filter(s => s.alive && s.side === 0),
    wounded = men.filter(s => s.wounded);
  const recovering = wounded.filter(s => s.role === 'hospital' && s.recoverAt && !G.hospitalRuns.some(run => run.patient === s.id && run.phase !== 'care')).length;
  const returning = G.hospitalRuns.filter(run => run.phase === 'out' && byId(run.patient)?.alive).length;
  const sectors = Array.from({
    length: Math.max(0, G.F + 1)
  }, (_, t) => journalSectorStatus(t));
  const front = sectors.at(-1),
    warnings = sectors.flatMap(sector => sector.issues.map(issue => ({
      ...issue,
      sector: sector.t
    })));
  const rate = rationRate(),
    foodDays = rate ? side.rations / (rate * 960) : Infinity;
  if (side.morale <= 0) warnings.push({
    level: 'urgent',
    text: 'Company morale has collapsed. The company cannot hold the line.'
  });else if (side.morale < 45) warnings.push({
    level: 'warning',
    text: 'Company morale is below 45. Reinforcement requests cannot be approved.'
  });
  if (side.rations <= 0) warnings.push({
    level: 'urgent',
    text: 'Rations exhausted. Recovery is slower; prolonged hunger raises fatigue and damages morale.'
  });else if (foodDays <= 2) warnings.push({
    level: 'warning',
    text: 'Rations cover two quiet days or less. A supply request normally takes two days.'
  });
  if (side.rations > 0 && G.hunger > 0) warnings.push({
    level: 'warning',
    text: `Food is available again, but hunger effects persist. Food-related recovery is ${Math.round(foodRecovery() * 100)}% of normal${G.hunger >= 240 ? '; fatigue is still rising' : ''}.`
  });
  if (side.gasMasks < 100) warnings.push({
    level: side.gasMasks <= 0 ? 'urgent' : 'warning',
    text: `Gas-mask serviceability is ${Math.round(side.gasMasks)}%. Hospital service costs two work munitions and takes 90s.`
  });
  if (!side.shells) warnings.push({
    level: 'warning',
    text: `No artillery shells. An automatic shell wagon is due in ${Math.ceil(SHELL_INTERVAL - G.shellSupply)}s.`
  });
  const sorted = warnings.sort((a, b) => (a.level === 'urgent' ? 0 : 1) - (b.level === 'urgent' ? 0 : 1) || (a.sector === undefined ? 0 : 1) - (b.sector === undefined ? 0 : 1));
  const urgent = warnings.filter(warning => warning.level === 'urgent').length;
  const baseline = journalBaseline();
  const flag = (level, label) => journalFlag(level, label);
  const card = (title, value, level, detail, trend = '') => `<article class="overview-card ${level}">
    <h4>${title}</h4><strong>${value}</strong>${trend}<p>${detail}</p></article>`;
  const billets = sectors.reduce((n, sector) => n + new Set(reservedWaitingSpots(sector.t).filter(spot => validTrenchBillet(spot, sector.t)).map(spot => spot.y)).size, 0);
  const infantryLevel = front?.empty ? 'urgent' : front?.low || metrics.rifleStock <= 0 ? 'warning' : 'healthy';
  const poorest = sectors.slice().sort((a, b) => a.trench.cond - b.trench.cond)[0];
  const conditionLevel = !poorest ? 'warning' : poorest.trench.cond < 30 ? 'urgent' : poorest.trench.cond < 60 ? 'warning' : 'healthy';
  const condition = !poorest ? 'No friendly trench' : conditionLevel === 'urgent' ? 'Poor' : conditionLevel === 'warning' ? 'Fair' : 'Sound';
  const pending = G.calendarEvents.filter(event => event.status === 'expected' && ['arrival', 'reinforcements', 'ammunition'].includes(event.type)).sort((a, b) => a.day - b.day);
  const next = pending[0],
    date = event => campaignDate(event.day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'short'
    });
  const cards = [card('Company morale', Math.round(side.morale) + '%', side.morale <= 0 ? 'urgent' : side.morale < 45 ? 'warning' : 'healthy', `${side.morale < 45 ? 'Below 45 · reinforcement requests blocked.' : 'Reinforcement morale requirement met.'} Individual average ${Math.round(metrics.personalMorale)}% · ${men.filter(s => soldierMorale(s) < 20).length} below 20 · ${men.filter(s => !s.wounded && s.fat >= 70).length} exhausted. At zero company morale, the company mutinies.`, journalTrend('morale', side.morale, 'percentage points')), card('Company strength', men.length + ' men', !men.some(s => !s.wounded) ? 'urgent' : wounded.length ? 'warning' : 'healthy', `${wounded.length} wounded, including ${recovering} recovering in care · ${returning} returning from hospital. ${billets}/${sectors.length * CAP} billets occupied or reserved. ${men.filter(s => s.role === 'reserve').length} held for an officers’ decision.`, journalTrend('strength', men.length, 'men')), card('Infantry ammunition', infantryLevel === 'urgent' ? 'Empty front-line rifles' : infantryLevel === 'warning' ? 'Low' : 'Available', infantryLevel, `${metrics.rifleStock} stored rifle rounds across held trenches. ${front ? front.riflemen.reduce((n, s) => n + s.rounds, 0) : 0}/${(front?.riflemen.length || 0) * 10} carried by front-line riflemen. ${front?.empty || 0} empty · ${front?.low || 0} low.`, journalTrend('rifleStock', metrics.rifleStock, 'stored rounds')), card('Hand grenades', sectors.reduce((n, sector) => n + (sector.trench.grenadeStock || 0), 0) + ' in stock', front?.riflemen.length && !front.riflemen.some(s => s.grenades > 0) ? 'warning' : 'healthy', `${men.reduce((n, s) => n + (s.grenades || 0), 0)} carried across the company · ${front?.riflemen.reduce((n, s) => n + (s.grenades || 0), 0) || 0} with front-line riflemen. A soldier carries at most two and is issued one every nine seconds only while at a safe stock. In attack or defence, fit men throw automatically when they judge their own side clear; a throw can still land short. A cut rear route stops transfer to the second line.`), card('Machine-gun ammunition', metrics.mgReserve + ' reserve rounds', sectors.some(sector => mwGuns(sector.t).some(g => mwGunCrew(sector.t, g.index).length && g.mgAmmo < 5)) ? 'urgent' : side.mgReserve <= 0 ? 'warning' : 'healthy', `${sectors.reduce((n, sector) => n + mwGuns(sector.t).reduce((sum, g) => sum + g.mgAmmo, 0), 0)} rounds loaded at friendly guns. Five rounds per burst; each gun needs its own ammunition.`, journalTrend('mgReserve', metrics.mgReserve, 'reserve rounds')), card('Artillery', side.shells + '/' + side.shellCapacity + ' shells', side.shells ? 'healthy' : 'warning', `${side.gunReload > 0 ? 'Reloading · ' + Math.ceil(side.gunReload) + 's' : 'Gun ready'}. Automatic shell wagon in ${Math.ceil(SHELL_INTERVAL - G.shellSupply)}s. Work munitions held separately · ${Math.floor(side.ammo)}. Equipment ${Math.round(side.equipment)}% · degraded equipment widens shell dispersion.`, journalTrend('shells', side.shells, 'shells')), card('Gas-mask readiness', Math.round(side.gasMasks) + '% serviceable', side.gasMasks <= 0 ? 'urgent' : side.gasMasks < 100 ? 'warning' : 'healthy', 'Shared company issue. Serviceable masks can prevent gas exposure from causing casualties. Hospital inspection restores condition, and supply requests include replacement filters.', journalTrend('masks', side.gasMasks, 'percentage points')), card('Rations', Number.isFinite(foodDays) ? foodDays.toFixed(1) + ' quiet days' : 'No ration demand', side.rations <= 0 ? 'urgent' : foodDays <= 2 || G.hunger > 0 ? 'warning' : 'healthy', `${side.rations <= 0 ? 'Rations exhausted. ' : ''}${side.rations.toFixed(1)} rations · ${(rate * 960).toFixed(1)} per quiet day at current strength. Food-related recovery ${Math.round(foodRecovery() * 100)}% of normal${G.hunger > 0 ? ' while hunger effects persist' : ''}. The campaign clock slows during assaults while food use continues.`, journalTrend('rations', side.rations, 'rations')), card('Trench condition', condition, conditionLevel, poorest ? `Lowest condition · ${tn(poorest.t)} ${Math.round(poorest.trench.cond)}%. Average ${Math.round(metrics.trenchCondition)}% across held sectors.` : 'No friendly sector remains.', journalTrend('trenchCondition', metrics.trenchCondition, 'average points', true)), card('Pending deliveries', pending.length + ' expected', pending.some(event => event.reason) ? 'warning' : 'healthy', next ? `Next · ${journalDeliveryDescription(next)} · expected ${date(next)}.` : 'No troop or stores delivery is currently scheduled.')].join('');
  const alerts = sorted.length ? `<div class="overview-alerts"><h4>${urgent} urgent · ${sorted.length - urgent} warning${sorted.length - urgent === 1 ? '' : 's'}</h4>
    <ul>${sorted.slice(0, 4).map(warning => `<li>${flag(warning.level, warning.level === 'urgent' ? 'Urgent' : 'Warning')} ${warning.sector !== undefined ? '<b>' + tn(warning.sector) + '</b> · ' : ''}${mwAttentionText(warning.text, warning.sector)}</li>`).join('')}</ul>
    ${sorted.length > 4 ? `<p class="overview-context">${sorted.length - 4} further issues are detailed in the status cards and sector returns below.</p>` : ''}</div>` : `<p class="overview-clear">${flag('healthy', 'Ready')} No supply or sector warning is currently active.</p>`;
  const returns = sectors.map(sector => {
    const trench = sector.trench,
      project = trench.project;
    const projectNote = project ? `Work · ${WORKS[project.type]?.name || project.type} · ${Math.ceil(Math.max(0, project.endsAt - G.adminSeconds))}s remaining` : 'No trench work underway';
    const gasLevel = side.gasMasks <= 0 || sector.exposed && side.gasMasks < 100 ? 'urgent' : side.gasMasks < 100 ? 'warning' : 'healthy';
    return `<article class="overview-sector ${sector.level}"><header><h4>${tn(sector.t)}${sector.front ? ' · FRONT LINE' : ''}</h4>
      ${flag(sector.level, sector.level === 'urgent' ? 'Attention required' : sector.level === 'warning' ? 'Watch' : 'Serviceable')}</header>
      <dl><div><dt>Garrison</dt><dd>${sector.men.length}/${CAP} present · ${sector.men.filter(s => s.wounded).length} wounded</dd></div>
      <div><dt>Rifles</dt><dd>${sector.riflemen.reduce((n, s) => n + s.rounds, 0)}/${sector.riflemen.length * 10} carried rounds · ${sector.empty} empty · ${sector.low} low</dd></div>
      <div><dt>Stocks</dt><dd>${trench.rifleStock || 0} rifle rounds · ${stockLine(sector.t) ? 'rearming available' : 'rearming unavailable here'}</dd></div>
      <div><dt>Grenades</dt><dd>${trench.grenadeStock || 0} in stock · ${sector.men.reduce((n, s) => n + (s.grenades || 0), 0)} carried · ${stockLine(sector.t) ? 'issue available' : 'no issue at this line'}</dd></div>
      <div><dt>Morale</dt><dd>${sector.men.length ? Math.round(sector.average) + '% average' : 'No garrison'} · ${sector.men.filter(s => soldierMorale(s) < 20).length} below 20</dd></div>
      <div><dt>Section NCO</dt><dd>${sector.leader ? tourEscape(label(sector.leader)) + ' · supports morale and recovery' : 'None present'}</dd></div>
      <div><dt>Fatigue</dt><dd>${sector.men.filter(s => !s.wounded && s.fat >= 35 && s.fat < 70).length} tired (35–69) · ${sector.men.filter(s => !s.wounded && s.fat >= 70).length} exhausted (70+)</dd></div>
      <div><dt>Machine guns</dt><dd>${mwGuns(sector.t).map(g => `<span class="journal-gun-return">Gun ${g.index + 1} · ${mwGunCrew(sector.t, g.index).length}/2 crew · ${g.mgAmmo} rounds · ${g.mgDestroyed ? 'destroyed' : mwGunActive(sector.t, g.index) ? 'operational' : 'not operational'}</span>`).join('')}</dd></div>
      <div><dt>Position</dt><dd>${Math.round(trench.cond)}% parapet · upgrade ${trench.upgrade || 0} · ${Math.floor(trench.consol)}% consolidated</dd></div>
      <div><dt>Gas masks</dt><dd>${flag(gasLevel, Math.round(side.gasMasks) + '% shared company serviceability')}</dd></div>
      <div><dt>Rear route</dt><dd>${sector.t === 0 ? 'Rear entry' : isolated(sector.t) ? 'Cut' : linkState(sector.t - 1) === 'damaged' ? 'Damaged' : 'Open'}</dd></div></dl>
      <p class="overview-context">${projectNote}</p>
      ${sector.issues.length ? '<ul>' + sector.issues.map(issue => `<li>${flag(issue.level, issue.level === 'urgent' ? 'Urgent' : 'Warning')} ${mwAttentionText(issue.text, sector.t)}</li>`).join('') + '</ul>' : ''}
      <div class="overview-actions"><button data-act="journalCommand" data-arg="sector:${sector.t}">Sector orders</button><button data-act="journalCommand" data-arg="works:${sector.t}">Trench works</button></div>
    </article>`;
  }).join('');
  const deliveries = pending.length ? '<ul class="overview-deliveries">' + pending.map(event => `<li><b>${journalDeliveryDescription(event)}</b><span>Expected ${date(event)} · at dawn${event.reason ? ' · ' + tourEscape(event.reason) : ''}</span></li>`).join('') + '</ul>' : '<p>No pending soldier or supply deliveries.</p>';
  return `<section class="company-overview" aria-label="Company Overview">
    <header class="overview-heading"><div><small>CAPTAIN’S RETURN</small><h3>Company Overview</h3>
      <p>Live figures · ${baseline ? 'changes since ' + journalRecordDate(baseline.minute) : 'history begins now'}. Percentage changes are shown in percentage points.</p></div></header>
    ${G.standTo || (G.fog || 0) > .2 ? `<p class="overview-context">${G.standTo ? 'Stand-to in effect. Front-line defence improves and fatigue rises faster. ' : ''}${(G.fog || 0) > .2 ? 'Mist reduces the accuracy of small-arms fire.' : ''}</p>` : ''}
    ${alerts}<div class="overview-grid">${cards}</div>
    <div class="overview-actions"><button data-act="journalCommand" data-arg="officers">Officers’ reports and support</button>
      <button data-act="journalCommand" data-arg="masks">Hospital and masks</button><button data-act="journalCommand" data-arg="calendar">Company calendar</button></div>
    <h3>Friendly sector returns</h3><div class="overview-sectors">${returns}</div>
    <h3>Expected arrivals</h3>${deliveries}
  </section>`;
}

export function commandSection() {
  if (!G || G.ui.status || G.ui.briefing || G.ui.tourPanel || G.ui.rotationMenu || G.ui.surplusPanel || G.result) return '';
  return Object.keys(COMMAND_PAGES).find(page => G.ui[COMMAND_PAGES[page].flag]) || '';
}

export function closeCommandPages() {
  for (const page of Object.values(COMMAND_PAGES)) G.ui[page.flag] = false;
}

export function openCommandPage(page) {
  if (!Object.hasOwn(COMMAND_PAGES, page) || G.ui.briefing || G.ui.surplusPanel || G.ui.tourPanel || G.ui.rotationMenu || G.result) return;
  if (G.ui.status && G.ui.journalPause) mwJournalClose(false);
  if (page === 'deployment') {
    doAct('deploymentOpen');
    return;
  }
  closeCommandPages();
  G.ui.status = false;
  G.ui.watch = false;
  G.ui.radial = null;
  G.ui.ordersTab = null;
  G.ui.aiming = '';
  G.ui.pointer = null;
  if (page === 'calendar') G.ui.calendarShift = 0;
  if (page === 'works') G.ui.trenchPick = clamp(G.ui.trenchPick ?? G.F, 0, G.F);
  if (page === 'recon' && !G.reconMission) {
    const scout = byId(G.ui.reconSoldier);
    if (!scout?.alive || scout.side !== 0 || scout.role !== 'line' || scout.wounded) G.ui.reconSoldier = G.men.find(s => s.alive && s.side === 0 && s.role === 'line' && !s.wounded)?.id || 0;
  }
  G.ui[COMMAND_PAGES[page].flag] = true;
  draw();
}

export function commandPanel(page) {
  switch (page) {
    case 'works':
      return trenchManagementOverlay();
    case 'deployment':
      return deploymentMarkup();
    case 'calendar':
      return calendarOverlay();
    case 'recon':
      {
        if (!G.reconMission) return reconSetupOverlay();
        const patrol = G.reconMission;
        return `<article class="command-sheet"><h2>Reconnaissance</h2><p>${tourEscape(patrol.soldierName)} is on patrol. Expected return ${campaignDate(patrol.returnDay).toLocaleDateString('en-GB', {
          weekday: 'long',
          day: 'numeric',
          month: 'long'
        })} at dawn.</p><p>Observations will arrive with the returning patrol’s report.</p></article>`;
      }
  }
}

export function commandMenuMarkup() {
  const page = commandSection();
  if (!page) return '';
  return `<section class="command-menu" data-page="${page}" role="dialog" aria-modal="true" aria-label="Company Command">
    <header class="command-header"><div><small>DAY ${G.dayCount} · ${dayClock()} · ${G.running ? 'LINE LIVE' : 'PAUSED'}</small><h1>Company Command</h1></div>
      <button type="button" class="command-close" data-act="commandClose">Return to battlefield <kbd>Esc</kbd></button></header>
    <div class="command-layout"><aside class="command-sidebar"><nav class="command-nav" aria-label="Command sections">
      ${Object.entries(COMMAND_PAGES).map(([key, item]) => `<button type="button" data-act="commandPage" data-arg="${key}" ${key === page ? 'aria-current="page"' : ''}>
        <b>${item.label}</b>${item.key ? `<kbd>${item.key}</kbd>` : ''}<small>${item.note}</small></button>`).join('')}
      </nav></aside><div class="command-content" data-ui-view="${page}" role="region" aria-label="${COMMAND_PAGES[page].label}">${commandPanel(page)}</div>
    </div><div class="toast command-toast" role="status"></div></section>`;
}

export function write_companyOverviewMarkup(value) { return companyOverviewMarkup = value; }
export function write_commandPanel(value) { return commandPanel = value; }

export function install_company_journal() {
  tickBeforeJournalHistory = tick;
  write_tick(function (dt) {
    tickBeforeJournalHistory(dt);
    if (mwFrameLastStep) recordJournalSnapshot();
  });
  actBeforeJournalOverview = doAct;
  write_doAct(function (action, arg, event) {
    if (action !== 'journalCommand') {
      actBeforeJournalOverview(action, arg, event);
      return;
    }
    G.ui.status = false;
    G.ui.radial = null;
    G.ui.ordersTab = null;
    const [target, value] = String(arg).split(':');
    if (target === 'calendar') {
      G.ui.calendar = true;
      G.ui.calendarShift = 0;
    } else if (target === 'works') {
      G.ui.trenchMenu = true;
      G.ui.trenchPick = clamp(Number(value), 0, G.F);
    } else if (target === 'sector') {
      const t = clamp(Number(value), 0, G.F);
      G.selection = inT(t, 0).filter(s => s.role === 'line' && !s.wounded).map(s => s.id);
      G.ui.radial = {
        type: 'trench',
        arg: t,
        x: 0,
        y: 0
      };
    } else {
      G.ui.radial = {
        type: target === 'masks' ? 'hospital' : 'hq',
        arg: undefined,
        x: 0,
        y: 0
      };
      G.ui.ordersTab = target === 'masks' ? 'masks' : 'reports';
    }
    draw();
  });
  app.addEventListener('keydown', event => {
    const button = event.target.closest?.('.company-overview button[data-act]');
    if (button && !button.disabled && ['Enter', ' '].includes(event.key)) {
      event.preventDefault();
      doAct(button.dataset.act, button.dataset.arg, event);
    }
  });
}
