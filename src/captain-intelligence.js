import { battlefieldBulletPoint } from './battlefield-depth.js';
// captain intelligence. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { isScriptedCampaign } from './configuration.js';
import { inT, isNight, isRain, label, msg, supplyContents, supplyJournal } from './supplies-and-calendar.js';
import { raidJournalMarkup } from './friendly-raids.js';
import { campaignDate, weeklyOrdersMarkup } from './aiming-and-tour-end.js';
import { TOUR_CHAPTERS, tourEscape, tourOrdersMarkup, tourUnread } from './scripted-campaign-and-saves.js';
import { companyEventCalendarText, companyEventJournalMarkup } from './company-events.js';
import { nightWatchJournalMarkup } from './night-watch.js';
import { companyOverviewMarkup } from './company-journal.js';
import { mwMemorialRoster } from './service-record-and-closing.js';

export let projectileVisualIds, nextProjectileVisualId;

// Captain-facing knowledge is separate from the simulation's private schedules.
// This state is part of G and therefore travels with campaign saves.
export function captainKnowledge() {
  if (!G.captainKnowledge) G.captainKnowledge = {
    seed: 0x19160601,
    serial: 0,
    reports: [],
    notes: [],
    forecasts: [],
    lastForecastDay: 0,
    nextObservationAt: 0,
    nextAircraftAt: 600,
    shells: [],
    lastWire: null
  };
  const k = G.captainKnowledge;
  k.reports ||= [];
  k.notes ||= [];
  k.forecasts ||= [];
  k.shells ||= [];
  if (!k.migrated) {
    k.migrated = true;
    for (const entry of G.calendarEvents || []) if (entry.type === 'suspectedAttack') {
      captainIntelligence({
        source: entry.raidId ? 'Night-raid scout' : 'Reconnaissance patrol',
        reliability: 'Rumour',
        text: 'An older patrol reported possible preparations. Its original timing was uncertain.',
        timing: entry.window || 'Timing unknown',
        minDays: 0,
        maxDays: 2,
        key: 'legacy:' + (entry.raidId || entry.day)
      });
    }
  }
  return k;
}

export function captainRandom() {
  const k = captainKnowledge();
  k.seed = Math.imul(k.seed || 0x19160601, 1664525) + 1013904223 >>> 0;
  return k.seed / 4294967296;
}

export function captainIntelligence({
  source,
  reliability = 'Rumour',
  text,
  timing = 'Timing unknown',
  minDays = 0,
  maxDays = 3,
  operationId = null,
  key = null
}) {
  const k = captainKnowledge();
  if (key) {
    const prior = k.reports.find(r => r.key === key);
    if (prior) return prior;
  }
  const report = {
    id: 'intel-' + ++k.serial,
    reportedDay: G.dayCount,
    source,
    reliability,
    text,
    timing,
    minDays,
    maxDays,
    expiresDay: G.dayCount + Math.max(1, maxDays) + 1,
    operationId,
    key
  };
  k.reports.push(report);
  if (k.reports.length > 60) k.reports.splice(0, k.reports.length - 60);
  msg(`${source} · ${reliability}: ${text} Estimated timing: ${timing}.`);
  return report;
}

export function captainEnemySituation() {
  const op = G.companyEvents?.operations.find(op => op.kind === 'enemy' && (op.status === 'active' || op.status === 'expected' && op.day >= G.dayCount && op.day <= G.dayCount + 3));
  const assembly = G.ai?.phase === 'warned',
    nearAttack = assembly || G.ai?.timer <= 300;
  return {
    op,
    assembly,
    nearAttack,
    signs: !!(op || nearAttack)
  };
}

export function reportCaptainPreparations(source, reliability = 'Probable', key = null, allowUncertain = false) {
  const situation = captainEnemySituation();
  if (!situation.signs && !allowUncertain) return null;
  const near = situation.nearAttack;
  return captainIntelligence({
    source,
    reliability: !situation.signs ? 'Rumour' : situation.assembly && reliability === 'Confirmed' ? 'Confirmed' : reliability,
    text: situation.op ? 'Observed concentrations and transport suggest a larger enemy operation near this sector. Its strength and plans remain uncertain.' : situation.signs ? 'Assembly and movement have been observed beyond the enemy parapet. An assault may be preparing.' : 'The patrol heard talk of preparations, but could not verify it.',
    timing: near ? 'during the next watch' : situation.op ? 'within 2–3 days' : 'within 1–3 days',
    minDays: near ? 0 : 1,
    maxDays: near ? 1 : 3,
    operationId: situation.op?.id || null,
    key
  });
}

export function captainNotes(source, reports) {
  if (!reports?.length) return;
  const k = captainKnowledge();
  k.notes.push({
    day: G.dayCount,
    source,
    text: reports.join(' ')
  });
  k.notes = k.notes.slice(-30);
}

export function captainForecasts() {
  const k = captainKnowledge();
  if (k.lastForecastDay === G.dayCount) return k.forecasts;
  k.lastForecastDay = G.dayCount;
  k.forecasts = [];
  for (let offset = 1; offset <= 2; offset++) {
    const day = G.dayCount + offset,
      scripted = typeof isScriptedCampaign === 'function' ? isScriptedCampaign() : !!G.tour;
    const weatherSignal = scripted && day >= 21 && day <= 27 ? true : scripted && day === 28 ? false : isRain() ? captainRandom() < .68 : captainRandom() < .34;
    // The longer forecast is deliberately less reliable; it never controls actual weather.
    const rain = captainRandom() < (offset === 1 ? .22 : .42) ? !weatherSignal : weatherSignal;
    k.forecasts.push({
      day,
      issuedDay: G.dayCount,
      text: (offset === 1 ? 'Likely ' : 'Possible ') + (rain ? 'rain' : 'dry intervals'),
      confidence: offset === 1 ? 'Short-range estimate; may be wrong' : 'Low confidence; may be wrong'
    });
  }
  return k.forecasts;
}

export function captainForecastMarkup(day) {
  if (day <= G.dayCount || day > G.dayCount + 2) return '';
  const entry = captainForecasts().find(entry => entry.day === day);
  if (!entry) return '';
  return `<small class="calendar-event weather-forecast" title="${tourEscape(entry.confidence)}">${tourEscape(entry.text)} · uncertain</small>`;
}

export function captainCalendarEntryKnown(entry) {
  if (entry.type === 'wind' || entry.type === 'suspectedAttack' || entry.type === 'intelligenceReport' || entry.type === 'companyOperation' && entry.kind === 'enemy') return false;
  if (entry.day < G.dayCount) return true;
  if (entry.type === 'companyOperation') return entry.kind === 'friendly';
  if (entry.type === 'tourEntry') {
    // A written order/review is known to the captain. Authored private events are not.
    if (entry.chapter !== undefined || entry.review !== undefined) {
      const chapter = TOUR_CHAPTERS[entry.chapter ?? entry.review];
      if (chapter && chapter.start > G.dayCount) return false;
      return true;
    }
    const title = String(entry.title || '').toLowerCase();
    if (/rain|weather|flood|rats|enemy pressure|enemy offensive|bombardment reported/.test(title)) return entry.day === G.dayCount && /reported|cut|repair required|resolved|answered/i.test(entry.status || '');
    return entry.day <= G.dayCount || /battalion offensive|daily battalion assault|handover|relief/.test(title);
  }
  return ['arrival', 'reinforcements', 'ammunition', 'relief', 'reconReturn', 'assaultOrder', 'patrolDue', 'hqOrder', 'plannedAttack', 'battleObserved', 'trenchWork', 'workComplete', 'weatherObserved'].includes(entry.type);
}

export function captainKnownEventText(entry) {
  const title = String(entry.title || '');
  if (entry.chapter === undefined && entry.review === undefined && /heavy rain|rain expected|weather/i.test(title)) return /ease/i.test(title) ? 'Rain eased · observed' : 'Rainfall reported · observed';
  return title + ' · ' + (entry.status || 'Reported');
}

export function captainIntelMarkup(journal = false) {
  const k = captainKnowledge(),
    reports = k.reports.slice(-12).reverse();
  const cards = reports.map(report => {
    const stale = G.dayCount > report.expiresDay;
    return `<article class="captain-intel-entry ${stale ? 'outdated' : ''}" data-intel-id="${report.id}"><b>${tourEscape(stale ? 'Outdated · ' + report.reliability : report.reliability)}</b><span>${tourEscape(report.source)} · reported ${campaignDate(report.reportedDay).toLocaleDateString('en-GB', {
      day: 'numeric',
      month: 'short'
    })}</span><p>${tourEscape(report.text)}</p><p><strong>Estimated timing:</strong> ${tourEscape(stale ? 'Original window has passed; obtain a fresh report.' : report.timing)}</p></article>`;
  }).join('');
  const notes = journal ? k.notes.slice(-8).reverse().map(note => `<p><b>${tourEscape(note.source)} · Day ${note.day}</b> — ${tourEscape(note.text)}</p>`).join('') : '';
  return `<section class="captain-intelligence ${journal ? 'casualty-register sector-log' : ''}"><h3>Reported intelligence</h3><p>Reports describe what was observed. They do not reveal exact enemy schedules or guarantee an attack.</p>${cards || '<p>No enemy preparations have been reported. Keep watches and gather reconnaissance.</p>'}${notes}</section>`;
}

export function captainObserveWeather() {
  const k = captainKnowledge(),
    weather = isRain() ? 'Heavy rain observed' : 'Clear intervals observed';
  if (k.lastWeatherDay === G.dayCount && k.lastWeather === weather) return;
  k.lastWeatherDay = G.dayCount;
  k.lastWeather = weather;
  const existing = G.calendarEvents.find(entry => entry.type === 'weatherObserved' && entry.day === G.dayCount);
  if (existing) {
    existing.title = weather;
    existing.status = 'Observed';
  } else G.calendarEvents.push({
    type: 'weatherObserved',
    day: G.dayCount,
    title: weather,
    status: 'Observed'
  });
}

export function captainIntelStep() {
  if (!G || G.result) return;
  const k = captainKnowledge();
  captainObserveWeather();
  captainForecasts();
  if (G.seconds < k.nextObservationAt) return;
  k.nextObservationAt = G.seconds + 90;
  if (!G.attackPending && !G.pending.some(order => order.kind === 'assault')) for (const entry of G.calendarEvents) if (entry.type === 'plannedAttack' && String(entry.status).startsWith('Preparing')) entry.status = 'Stood down before launch';
  const front = G.trenches[G.F],
    watch = inT(G.F, 0).some(s => !s.wounded && ['line', 'mg'].includes(s.role));
  if (front?.op && watch && captainEnemySituation().signs && captainRandom() < .48) reportCaptainPreparations('Observation post', G.ai.phase === 'warned' ? 'Confirmed' : 'Probable', 'op:' + G.dayCount);
  const wire = front?.wire || 0;
  if (k.lastWire !== null && k.lastFront === G.F && wire < k.lastWire - 1) captainIntelligence({
    source: 'Sentry inspection',
    reliability: 'Rumour',
    text: 'Fresh gaps were found in the wire. Enemy patrols may have been preparing an approach.',
    timing: 'during an upcoming night watch',
    minDays: 0,
    maxDays: 2,
    key: 'wire:' + G.dayCount
  });
  k.lastWire = wire;
  k.lastFront = G.F;
  // Aerial reports remain a simulation event when decorative aircraft are switched off.
  if (G.seconds >= k.nextAircraftAt) {
    k.nextAircraftAt = G.seconds + 600 + captainRandom() * 900;
    if (!isNight() && !isRain() && (G.fog || 0) < .3 && captainEnemySituation().signs && captainRandom() < .42) reportCaptainPreparations('Friendly aerial observer', 'Probable', 'aircraft:' + G.dayCount);
  }
}

export function captainObserveEnemyShell(shell) {
  if (shell.side !== 1 || shell.gas) return;
  const k = captainKnowledge();
  k.shells.push(G.seconds);
  k.shells = k.shells.filter(at => at >= G.seconds - 450);
  if (k.shells.length >= 3 && captainRandom() < .55) reportCaptainPreparations('Sentries: heavier shelling', 'Rumour', 'shelling:' + G.dayCount, true);
}

export function captainKnownOrdersMarkup() {
  return tourOrdersMarkup().replace('A week of heavy rain is forecast. The ground will stay soaked; routes slow, trenches flood and men tire. Protect stores, improve drainage and keep the line supplied.', 'Maintain drainage, protect stores and keep the line supplied. Weather beyond the short forecast remains uncertain.');
}

export function calendarOverlay() {
  if (!G.ui.calendar) return '';
  const eventsByDay = new Map();
  for (const event of G.calendarEvents) {
    const list = eventsByDay.get(event.day) || [];
    list.push(event);
    eventsByDay.set(event.day, list);
  }
  const today = campaignDate(),
    month = new Date(today.getFullYear(), today.getMonth() + G.ui.calendarShift, 1),
    first = (month.getDay() + 6) % 7,
    start = new Date(month.getFullYear(), month.getMonth(), 1 - first),
    base = new Date(1916, 5, 1),
    monthName = month.toLocaleDateString('en-GB', {
      month: 'long',
      year: 'numeric'
    }),
    weekday = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'],
    heads = weekday.map(x => `<div class="month-weekday">${x}</div>`).join(''),
    cells = Array.from({
      length: 42
    }, (_, i) => {
      const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i),
        same = d.getFullYear() === today.getFullYear() && d.getMonth() === today.getMonth() && d.getDate() === today.getDate(),
        inMonth = d.getMonth() === month.getMonth(),
        campaignDay = Math.floor((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) - Date.UTC(base.getFullYear(), base.getMonth(), base.getDate())) / 86400000) + 1,
        events = (eventsByDay.get(campaignDay) || []).filter(captainCalendarEntryKnown).map(e => ['weatherObserved', 'plannedAttack', 'battleObserved'].includes(e.type) ? `<small class="calendar-event">${tourEscape(e.title)}${e.type === 'weatherObserved' ? '' : ' · ' + tourEscape(e.status)}</small>` : companyEventCalendarText(e) !== null ? `<small class="calendar-event warning">${tourEscape(companyEventCalendarText(e))}</small>` : e.type === 'tourEntry' ? `<small class="calendar-event warning">${tourEscape(captainKnownEventText(e))}</small>` : e.type === 'assaultOrder' ? `<small class="calendar-event warning">Daily assault order · ${tourEscape(e.status)}</small>` : e.type === 'patrolDue' ? `<small class="calendar-event warning">${e.status === 'done' ? 'Ordered raid carried out' : e.status === 'missed' ? 'Ordered raid not sent' : 'Raid ordered by battalion · due before dawn'}</small>` : e.type === 'relief' ? `<small class="calendar-event warning">Relief due · the company leaves the line</small>` : e.type === 'suspectedAttack' ? `<small class="calendar-event warning" title="Reported intelligence · unconfirmed">⚠ Suspected attack · reported, unconfirmed (${e.window})</small>` : e.type === 'reconReturn' ? `<small class="calendar-event arrival" title="Recon patrol status">🕵️ ${e.status === 'expected' ? 'Expected recon return' : e.status === 'lost' ? 'Recon patrol missing' : 'Recon report received'} · ${e.soldierName || 'patrol'}</small>` : e.type === 'ammunition' ? `<small class="calendar-event arrival" title="Supply wagon ${e.status}${e.reason ? ': ' + e.reason : ''}">📦 ${e.status === 'arrived' ? 'Arrived' : e.status === 'inTransit' ? 'In transit' : 'Expected'}: ${supplyContents(e)}</small>` : `<small class="calendar-event arrival" title="${e.count} replacement soldiers ${e.status}${e.reason ? ': ' + e.reason : ''}">🪖 ${e.status === 'arrived' ? 'Arrived' : e.status === 'inTransit' ? 'In transit' : 'Expected'}: ${e.count} soldiers</small>`).join('') + captainForecastMarkup(campaignDay);
      return `<div class="month-cell ${inMonth ? '' : 'outside'} ${same ? 'current-day' : ''}"><span>${d.getDate()}</span>${campaignDay > 0 ? `<small class="campaign-day-num">DAY ${campaignDay}</small>` : ''}${events}${same ? '<i>TODAY</i>' : ''}</div>`;
    }).join('');
  return `<article class="month-card"><header class="month-heading"><div><small>CAMPAIGN DATE</small><h2>DAY ${G.dayCount} · ${today.toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long',
    year: 'numeric'
  })}</h2></div></header>${weeklyOrdersMarkup()}${G.tour ? `<div class="tour-calendar-link"><button data-act="tourOpen">Campaign dispatches${tourUnread() ? ' · ' + tourUnread() + ' unread' : ''}</button></div>${captainKnownOrdersMarkup()}` : ''}${captainIntelMarkup()}<div class="month-nav"><button data-act="calendarPrev" aria-label="Previous month">‹</button><b>${monthName}</b><button data-act="calendarNext" aria-label="Next month">›</button></div><div class="month-grid">${heads}${cells}</div><footer><span><i class="calendar-key"></i> Current campaign day · 🪖 reinforcements</span><span>Campaign began 1 June 1916</span></footer></article>`;
}

export function companyMarkup() {
  if (!G.ui.status) return '';
  const s = G.sides[0],
    injured = G.men.filter(x => x.side === 0 && x.alive && x.wounded),
    deaths = mwMemorialRoster().filter(x => x.fate === 'dead'),
    missing = mwMemorialRoster().filter(x => x.fate !== 'dead');
  return `<section class="company-overlay"><button class="order close" data-act="status">Close · Tab</button><header class="journal-heading"><small>FIELD NOTES · DAY ${G.dayCount}</small><h2>Company Journal</h2><p>${campaignDate().toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long'
  })} · Sector log</p></header>${companyOverviewMarkup()}${supplyJournal()}${raidJournalMarkup()}${nightWatchJournalMarkup()}${companyEventJournalMarkup()}${captainIntelMarkup(true)}<section class="casualty-register"><h3>Men accounted for</h3><div class="casualty-columns"><article><h4>Wounded · ${injured.length}</h4>${injured.length ? injured.map(x => `<p>✚ ${label(x)} — ${x.role === 'down' ? 'lying out in no man’s land' : x.severe ? 'serious, stretcher case' : 'light, walking'}</p>`).join('') : '<p>None reported</p>'}</article><article><h4>Confirmed dead · ${deaths.length}</h4>${deaths.length ? deaths.slice().reverse().map(x => `<p>† ${x.name} — ${x.cause}</p>`).join('') : '<p>None reported</p>'}</article><article><h4>Missing or captured · ${missing.length}</h4>${missing.length ? missing.slice().reverse().map(x => `<p>? ${x.name} — ${x.cause}</p>`).join('') : '<p>No men currently unaccounted for</p>'}</article></div></section><section class="casualty-register sector-log"><h3>News from other fronts</h3>${G.news.length ? G.news.map(x => `<p><b>${campaignDate(x.day).toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'long'
  })}</b> · ${x.text}</p>`).join('') : '<p>No news has come up the line yet.</p>'}<p><i>${isScriptedCampaign() ? 'News items are historical events of June 1916. The company, its men and their letters are invented.' : 'Local reports are recorded as received; Classic has no fixed story or relief date.'}</i></p></section><section class="casualty-register sector-log"><h3>Post</h3>${G.mail.length ? G.mail.slice(0, 12).map(x => `<p><b>Day ${x.day}</b> · ${x.text}</p>`).join('') : '<p>No post yet. It comes up with the rations every third day.</p>'}</section><section class="casualty-register sector-log"><h3>Sector log</h3>${G.feed.length ? G.feed.map(x => `<p>${x}</p>`).join('') : '<p>Nothing to report.</p>'}</section></section>`;
}

export function projectileVisualId(projectile) {
  if (!projectileVisualIds.has(projectile)) projectileVisualIds.set(projectile, ++nextProjectileVisualId);
  return String(projectileVisualIds.get(projectile));
}

export function syncProjectileVisuals() {
  const bulletLayer = document.querySelector('.bullet-layer'),
    impactLayer = document.querySelector('.bullet-impact-layer');
  if (!bulletLayer || !impactLayer) return;
  const namespace = 'http://www.w3.org/2000/svg';
  const currentBullets = new Map([...bulletLayer.children].map(node => [node.dataset.bullet, node]));
  const visibleBullets = new Set();
  for (const bullet of G.bullets) {
    if (bullet.startAt !== undefined && G.seconds < bullet.startAt) continue;
    const id = projectileVisualId(bullet),
      ux = bullet.ux ?? Math.sign(bullet.vx || 1),
      uy = bullet.uy ?? 0;
    const travelled = bullet.originX === undefined ? 18 : Math.hypot(bullet.x - bullet.originX, bullet.y - bullet.originY);
    const tail = Math.max(0, travelled - 18),
      tailX = bullet.originX === undefined ? bullet.x - ux * 18 : bullet.originX + ux * tail,
      tailY = bullet.originY === undefined ? bullet.y - uy * 18 : bullet.originY + uy * tail;
    let path = currentBullets.get(id);
    if (!path) {
      path = document.createElementNS(namespace, 'path');
      path.setAttribute('class', 'tracer');
      path.dataset.bullet = id;
      bulletLayer.appendChild(path);
    }
    path.classList.toggle('enemy-tracer', bullet.side === 1);
    path.dataset.side = bullet.side ?? 0;
    const visualTail=battlefieldBulletPoint(bullet,tailX,tailY),visualHead=battlefieldBulletPoint(bullet,bullet.x,bullet.y);
    path.setAttribute('d', `M${visualTail.x.toFixed(1)} ${visualTail.y.toFixed(1)}L${visualHead.x.toFixed(1)} ${visualHead.y.toFixed(1)}`);
    visibleBullets.add(id);
  }
  for (const [id, node] of currentBullets) if (!visibleBullets.has(id)) node.remove();
  const currentImpacts = new Map([...impactLayer.children].map(node => [node.dataset.impact, node]));
  const visibleImpacts = new Set();
  for (const impact of G.impacts) {
    const id = projectileVisualId(impact);
    let node = currentImpacts.get(id);
    if (!node) {
      node = document.createElementNS(namespace, 'g');
      node.setAttribute('class', 'bullet-impact');
      node.dataset.impact = id;
      node.innerHTML = '<circle r="2.2"/><path d="M-5 -2L-2 -4M3 2L5 0M-1 5L1 3"/>';
      impactLayer.appendChild(node);
    }
    node.setAttribute('transform', `translate(${impact.x.toFixed(1)} ${impact.y.toFixed(1)})`);
    node.setAttribute('opacity', Math.max(0, 1 - impact.age / .38).toFixed(2));
    visibleImpacts.add(id);
  }
  for (const [id, node] of currentImpacts) if (!visibleImpacts.has(id)) node.remove();
}

export function write_companyMarkup(value) { return companyMarkup = value; }
export function write_reportCaptainPreparations(value) { return reportCaptainPreparations = value; }
export function write_captainCalendarEntryKnown(value) { return captainCalendarEntryKnown = value; }

export function install_captain_intelligence() {
  projectileVisualIds = new WeakMap();
  nextProjectileVisualId = 0;
}
