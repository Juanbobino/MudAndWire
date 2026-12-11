// service record and closing. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { MW_SETTINGS, MW_SETTINGS_UI, mwCaptureKeyHook, normalBinding, write_mwCaptureKeyHook } from './settings.js';
import { NEW_GAME_OPTIONS, TN, TOUR_DAYS, difficultyConfig } from './configuration.js';
import { init, write_init } from './initial-state.js';
import { alive, clock, label, msg, soldierMorale, write_msg } from './supplies-and-calendar.js';
import { finish, write_finish } from './lighting-and-lifecycle.js';
import { casualty, wound, write_casualty, write_wound } from './casualties-and-rotation.js';
import { capture, write_capture } from './assaults.js';
import { doAct, write_doAct } from './orders.js';
import { soldierSpriteMarkup } from './soldier-rendering.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { draw } from './scene-and-interface.js';
import { tutorial } from './tutorial.js';
import { TOUR_CHAPTERS, dispatchPending, tourEscape, tourLoad, write_dispatchPending, write_tourLoad } from './scripted-campaign-and-saves.js';
import { mwGunCrew, mwGuns } from './emplacements-and-wire.js';

export let mwInitBeforeServiceRecord, mwLoadBeforeServiceRecord, mwWoundBeforeServiceRecord, mwCasualtyBeforeServiceRecord, mwCaptureBeforeServiceRecord, mwDispatchBeforeServiceRecord, mwFinishBeforeClosing, mwActBeforeClosing, mwKeyBeforeClosing, mwOriginalMessage;

// A saved company return supplements existing calendar, stores and casualty records.
// These hooks only record events; they do not resolve combat or spend resources.
export function mwServiceRecord() {
  if (G.serviceRecord) return G.serviceRecord;
  const full = G.seconds === 0 && !G.started;
  return G.serviceRecord = {
    version: 1,
    fullHistory: full,
    sinceDay: G.dayCount,
    sinceMinute: G.dayMinute,
    startingStrength: full ? alive(0).length : null,
    losses: [],
    wounds: 0,
    shells: {
      shell: 0,
      gas: 0,
      smoke: 0
    },
    positionsTaken: 0,
    positionsLost: 0
  };
}

export function mwRecordLoss(s, cause, fate = 'dead') {
  const record = mwServiceRecord();
  if (record.losses.some(r => r.id === s.id)) return;
  record.losses.push({
    id: s.id,
    name: label(s),
    cause: String(cause),
    fate,
    day: G.dayCount,
    minute: G.dayMinute
  });
}

export function mwMemorialRoster() {
  const recorded = G.serviceRecord?.losses || [],
    used = new Set();
  const rows = (G.fallen || []).map((text, index) => {
    const split = String(text).split(' — '),
      name = split.shift(),
      cause = split.join(' — ') || 'Lost on service';
    const saved = recorded.find(r => !used.has(r.id) && r.name === name);
    if (saved) used.add(saved.id);
    const uncertain = /missing|prisoner|captured|left behind|left between/i.test(cause);
    return {
      key: 'loss-' + index,
      name,
      cause,
      fate: saved?.fate || (uncertain ? 'missing' : 'dead'),
      day: saved?.day,
      minute: saved?.minute
    };
  });
  for (const row of recorded) if (!used.has(row.id)) rows.push({
    ...row,
    key: 'record-' + row.id
  });
  return rows;
}

export function mwClosingDate(day = G.dayCount) {
  return campaignDate(day).toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'long',
    year: 'numeric'
  });
}

export function mwClosingNumber(value, digits = 0) {
  return Number(value || 0).toLocaleString('en-GB', {
    maximumFractionDigits: digits,
    minimumFractionDigits: digits
  });
}

export function mwClosingFacts() {
  const men = alive(0),
    held = G.trenches.slice(0, Math.max(0, G.F + 1)),
    losses = mwMemorialRoster();
  return {
    men,
    held,
    losses,
    dead: losses.filter(r => r.fate === 'dead'),
    missing: losses.filter(r => r.fate !== 'dead'),
    wounded: men.filter(s => s.wounded),
    fit: men.filter(s => !s.wounded),
    advance: G.F - 2,
    relieved: G.endTitle === 'RELIEVED'
  };
}

export function mwClosingArticle(facts) {
  const {
    dead,
    missing,
    men,
    advance,
    relieved
  } = facts;
  const title = relieved ? advance > 0 ? 'The company comes out of the line' : advance === 0 ? 'The line holds. The company is relieved.' : 'A costly tour comes to an end' : G.won ? G.F >= 5 ? 'German lines driven back' : 'Resistance breaks in the sector' : G.F < 0 ? 'The sector falls after a bitter struggle' : 'The company can hold no longer';
  const ground = advance > 0 ? `The men of the front-line sector made a valiant effort, pushing the German line back by ${advance} trench position${advance === 1 ? '' : 's'} from the company’s original front.` : advance === 0 ? 'After the long watches, the mud and the fighting, the company’s last recorded front stands where it began.' : `The company was forced back by ${-advance} trench position${advance === -1 ? '' : 's'}. Survivors describe a line worn down by the strain of holding it.`;
  const ending = relieved ? 'Relief has reached the sector. The surviving men hand over their positions and leave the trenches behind.' : G.won ? 'Battalion has recorded the operation as a success. The work of carrying in the wounded and accounting for the company remains.' : 'The captain’s final return records the end of the company’s defence. Those still accounted for now wait for news of the men who did not come back.';
  const toll = dead.length ? `${dead.length} ${dead.length === 1 ? 'man is' : 'men are'} recorded dead` : 'No deaths are recorded';
  const absent = missing.length ? `; ${missing.length} more ${missing.length === 1 ? 'is' : 'are'} missing or unaccounted for` : '';
  const finalDispatch = relieved ? `Relief reached the sector after ${TOUR_DAYS} days. The final roll records ${dead.length} dead, ${missing.length} missing or unaccounted for, and ${men.length} survivors on company books. ${G.ordersDone} weekly objective${G.ordersDone === 1 ? ' was' : 's were'} completed.` : G.result;
  return `<article class="closing-article"><div class="closing-masthead"><small>FIELD EDITION · BRITISH EXPEDITIONARY FORCE</small><h1>The Front Line Chronicle</h1><div><span>Western Front</span><time>${mwClosingDate()}</time><span>Company dispatch</span></div></div>
  <h2 tabindex="-1" data-closing-heading>${title}</h2><p class="closing-deck">A captain’s final return from the front-line sector · Day ${G.dayCount}</p>
  <div class="closing-news-columns"><p class="closing-lede">${ground}</p><p>${ending}</p><p>${toll}${absent}. ${men.length} ${men.length === 1 ? 'man remains' : 'men remain'} on the company’s books, including ${facts.wounded.length} wounded. Their names and the state of the company accompany this dispatch.</p>
  <blockquote>“There will be an empty place at stand-to. There will be a name we still turn to call.”<cite>From the captain’s closing notes</cite></blockquote>
  <p>Beyond the report of ground held or given up are the ordinary duties the men carried out: keeping watch, carrying stores, tending a comrade and waiting for the next order.</p></div>
  <aside class="closing-final-dispatch"><b>Captain’s final dispatch</b><p>${tourEscape(finalDispatch)}</p></aside>
  <p class="closing-colophon">Fictional field newspaper · compiled from this game’s company records.</p></article>`;
}

export function mwClosingMemorial(facts) {
  const row = (entry, index) => `<li class="closing-name" data-loss-key="${entry.key}"><svg class="closing-fallen-sprite" viewBox="-26 -9 58 38" aria-hidden="true"><g transform="rotate(${index % 3 === 0 ? -8 : index % 3 === 1 ? 5 : 0})">${soldierSpriteMarkup({
    side: 0
  }, {}, 'dead')}</g></svg><div><h3>${tourEscape(entry.name)}</h3><p>${tourEscape(entry.cause)}</p>${entry.day ? `<small>Day ${entry.day} · ${mwClosingDate(entry.day)}</small>` : ''}</div></li>`;
  return `<article class="closing-memorial"><small class="closing-kicker">THE COMPANY ROLL</small><h2 tabindex="-1" data-closing-heading>Those who did not come home</h2><p class="closing-memorial-note">They shared the same mud, the same waiting, the same hope of another morning. These are the men whose loss was entered in your company’s journal.</p>
  <div class="closing-toll"><span><b>${facts.dead.length}</b> recorded dead</span><span><b>${facts.missing.length}</b> missing or unaccounted for</span></div>
  ${facts.dead.length ? `<h3 class="closing-roll-title">In remembrance</h3><ul class="closing-roll">${facts.dead.map(row).join('')}</ul>` : `<p class="closing-empty">${facts.missing.length ? 'No deaths have been confirmed. The men listed below remain unaccounted for.' : 'Every life is still accounted for. No deaths were recorded under your command.'}</p>`}
  ${facts.missing.length ? `<section class="closing-missing"><h3>Still awaited</h3><p>Missing, captured, or left behind. Their fate has not been confirmed.</p><ul>${facts.missing.map(entry => `<li><b>${tourEscape(entry.name)}</b><span>${tourEscape(entry.cause)}</span>${entry.day ? `<small>Day ${entry.day} · ${mwClosingDate(entry.day)}</small>` : ''}</li>`).join('')}</ul></section>` : ''}
  <p class="closing-epitaph">Their names remain in the book.</p></article>`;
}

export function mwClosingStats(facts) {
  const p = G.sides[0],
    record = G.serviceRecord,
    events = G.calendarEvents || [],
    men = facts.men,
    held = facts.held;
  const sum = (list, fn) => list.reduce((n, x) => n + (Number(fn(x)) || 0), 0),
    avg = (list, fn) => list.length ? sum(list, fn) / list.length : 0;
  const n = mwClosingNumber,
    pct = value => n(value) + '%',
    raids = G.raidRecords || [],
    finished = raids.filter(r => r.finished);
  const deliveries = events.filter(e => ['arrival', 'reinforcements', 'ammunition'].includes(e.type)),
    arrived = deliveries.filter(e => e.status === 'arrived');
  const supplies = arrived.filter(e => e.type === 'ammunition'),
    week = G.week;
  const totalOrders = (G.ordersTotal || 0) + (week && !week.closed ? week.objectives.length : 0),
    active = week ? week.objectives.filter(o => o.status === 'active').length : 0;
  const guns = held.flatMap((_, t) => mwGuns(t)),
    knownNightRaids = (G.nightWatch?.records || []).filter(r => r.visible && r.finished);
  const ledger = (G.rationLedger || []).flatMap(e => Object.entries(e.sources));
  const eaten = -sum(ledger.filter(([source]) => source === 'Meals and daily consumption'), x => x[1]);
  const spoiled = -sum(ledger.filter(([source]) => /spoil|discard|rat infestation/i.test(source)), x => Math.min(0, x[1]));
  const elapsed = Math.max(0, (G.dayCount - 1) * 1440 + G.dayMinute - 360),
    days = Math.floor(elapsed / 1440),
    hours = Math.floor(elapsed % 1440 / 60);
  const row = (label, value, note = '') => `<div class="closing-stat"><dt>${label}${note ? `<small>${note}</small>` : ''}</dt><dd>${value}</dd></div>`;
  const block = (title, rows) => `<section class="closing-stat-group"><h3>${title}</h3><dl>${rows.join('')}</dl></section>`;
  const trackedSince = record?.fullHistory ? 'Recorded throughout this game.' : `Detailed event counters begin on Day ${record?.sinceDay || G.dayCount}. Older saves do not contain earlier event totals.`;
  const blocks = [block('Service & ground', [row('Game mode', G.mode === 'scripted' ? 'Scripted Campaign' : 'Classic'), row('Difficulty', tourEscape(difficultyConfig().label)), row('Time in the line', `${days} day${days === 1 ? '' : 's'} · ${hours} hour${hours === 1 ? '' : 's'}`), row('Final date', mwClosingDate()), row('Trenches held', n(held.length) + ' / 6'), row('Net change from original front', (facts.advance > 0 ? '+' : '') + facts.advance + ' lines'), row('Enemy positions taken at least once', n(G.trenches.filter((t, i) => i > 2 && t.captured).length) + ' / 3')]), block('Company return', [...(record?.startingStrength !== null && record?.startingStrength !== undefined ? [row('Starting strength', n(record.startingStrength))] : []), row('Men joined during service', n(G.campaignArrivals)), row('Survivors on company books', n(men.length)), row('Fit / not wounded', n(facts.fit.length)), row('Still wounded', n(facts.wounded.length)), row('Serious wounds among survivors', n(facts.wounded.filter(s => s.severe).length)), row('Hospital patients', n(men.filter(s => s.role === 'hospital').length), 'Includes hospital journeys'), row('Men on reconnaissance', n(men.filter(s => s.role === 'recon').length)), row('Green / seasoned / veteran survivors', [0, 1, 2].map(xp => n(men.filter(s => s.xp === xp).length)).join(' / ')), row('Battalion reserves available', n(p.reserve)), row('Recorded dead', n(facts.dead.length)), row('Missing / unaccounted for', n(facts.missing.length)), row('Company morale', pct(p.morale)), row('Average individual morale', men.length ? pct(avg(men, s => soldierMorale(s))) : '—'), row('Average fatigue', men.length ? pct(avg(men, s => s.fat)) : '—'), row('Exhausted survivors', n(men.filter(s => s.fat >= 70).length)), row('Survivors below 20 morale', n(men.filter(s => soldierMorale(s) < 20).length))]), block('Fighting & patrols', [row('Friendly assaults launched', n(events.filter(e => e.type === 'battleObserved' && e.side === 0).length)), row('Enemy assaults observed', n(events.filter(e => e.type === 'battleObserved' && e.side === 1).length)), row('Night raids dispatched', n(raids.length)), row('Night raids concluded', n(finished.length)), row('Raid tasks completed', n(raids.filter(r => r.taskComplete).length)), row('Scout / wire / gun tasks completed', ['scout', 'wire', 'mg'].map(task => n(raids.filter(r => r.task === task && r.taskComplete).length)).join(' / ')), row('Raids aborted / failed', n(finished.filter(r => ['Aborted', 'Failed'].includes(r.status)).length)), row('Enemy raids reported', n(knownNightRaids.length)), row('Reconnaissance returned', n(events.filter(e => e.type === 'reconReturn' && e.status === 'returned').length)), row('Reconnaissance missing', n(events.filter(e => e.type === 'reconReturn' && e.status === 'lost').length))]), block('Orders & deliveries', [row('Weekly objectives completed', n(G.ordersDone) + ' / ' + n(totalOrders)), row('Objectives still open at stand-down', n(active), 'Unfinished objectives are not counted as failed'), row('Deliveries received', n(arrived.length)), row('Outstanding deliveries', n(deliveries.filter(e => e.status === 'expected').length)), row('Deliveries with recorded delays', n(deliveries.filter(e => e.disrupted).length)), row('Reinforcement orders advanced', n(deliveries.filter(e => e.advanced).length)), row('Supply wagons received', n(supplies.length)), row('Rations in received wagons', n(sum(supplies, e => e.rations), 1)), row('Rifle rounds in received wagons', n(sum(supplies, e => e.rifleRounds))), row('MG reserve rounds in received wagons', n(sum(supplies, e => e.mgReserve)))]), block('Final stores & readiness', [row('Rations remaining', n(p.rations, 1)), row('Rations consumed as meals', n(eaten, 1), 'From the saved food ledger'), row('Rations spoiled / discarded', n(spoiled, 1), 'From the saved food ledger'), row('Stored rifle rounds', n(sum(held, t => t.rifleStock))), row('Carried rifle rounds', n(sum(men, s => s.role === 'mg' ? 0 : s.rounds))), row('Empty rifles', n(facts.fit.filter(s => s.role !== 'mg' && s.rounds === 0).length)), row('Artillery shells remaining', n(p.shells) + ' / ' + n(p.shellCapacity)), row('MG reserve rounds', n(p.mgReserve)), row('Rounds in held gun belts', n(sum(guns, g => g.mgAmmo))), row('Work munitions', n(p.ammo)), row('Gas masks serviceable', pct(p.gasMasks)), row('Equipment readiness', pct(p.equipment))]), block('The position at stand-down', [row('Average trench condition', held.length ? pct(avg(held, t => t.cond)) : '—'), row('Total upgrade levels on held lines', n(sum(held, t => t.upgrade))), row('Dugouts / observation posts / drains', [n(held.filter(t => t.dugout).length), n(held.filter(t => t.op).length), n(held.filter(t => t.drain).length)].join(' / ')), row('Average trench water level', held.length ? pct(avg(held, t => t.water)) : '—'), row('Held machine guns', n(guns.length)), row('Manned held guns', n(guns.filter(g => mwGunCrew(g.t, g.index).length).length)), row('Destroyed held guns', n(guns.filter(g => g.mgDestroyed).length)), row('Trench projects still underway', n(held.filter(t => t.project).length))]), ...(record ? [block('Detailed event counters', [row('Wounding incidents', n(record.wounds), 'A soldier can be wounded more than once'), row('High-explosive shells fired', n(record.shells.shell)), row('Gas shells fired', n(record.shells.gas)), row('Smoke shells fired', n(record.shells.smoke)), row('Positions taken / lost', [n(record.positionsTaken), n(record.positionsLost)].join(' / '))])] : [])];
  return `<article class="closing-record"><small class="closing-kicker">BATTALION ARCHIVE · FINAL COMPANY RETURN</small><h2 tabindex="-1" data-closing-heading>The service record</h2><p class="closing-record-intro">Final stocks and surviving personnel are shown at stand-down. Events are counted from the company’s saved records; exact enemy losses were not established.</p><div class="closing-stats-grid">${blocks.join('')}</div>${record ? `<p class="closing-record-foot">Detailed event counters: ${trackedSince}</p>` : ''}${G.tour?.reviews?.length ? `<section class="closing-chapters"><h3>Campaign dispatches</h3>${G.tour.reviews.map(r => `<p>${tourEscape(TOUR_CHAPTERS[r.index]?.title || 'Chapter ' + ((r.index ?? 0) + 1))} · ${tourEscape(r.outcome || 'Review filed') + ' · ' + (r.goals || []).filter(g => g.met).length + '/' + (r.goals || []).length + ' objectives met'}</p>`).join('')}</section>` : ''}</article>`;
}

export function mwClosingMarkup() {
  if (tutorial) return '<section class="closing-report" role="dialog" aria-modal="true" aria-label="Training ended"><div class="closing-sheet" data-ui-view="closing-training"><main class="closing-body"><small class="closing-kicker">TRAINING EXERCISE</small><h2 data-closing-heading tabindex="-1">The practice battle has ended</h2><p>You can begin a regular campaign with fresh soldiers and stores. The training exercise will not carry over.</p></main><footer class="closing-footer"><button class="closing-next" data-act="tutorialSkip">Start regular campaign</button></footer></div></section>';
  const page = ['article', 'memorial', 'record'].includes(G.ui.closingPage) ? G.ui.closingPage : 'article',
    index = ['article', 'memorial', 'record'].indexOf(page),
    facts = mwClosingFacts();
  const content = page === 'article' ? mwClosingArticle(facts) : page === 'memorial' ? mwClosingMemorial(facts) : mwClosingStats(facts);
  return `<section class="closing-report" role="dialog" aria-modal="true" aria-label="End of service" data-closing-page="${page}"><div class="closing-sheet" data-ui-view="closing-${page}">
  <nav class="closing-nav" aria-label="Closing report">${[['article', 'The dispatch'], ['memorial', 'Remembrance'], ['record', 'Service record']].map(([key, title], i) => `<button data-act="closingPage" data-arg="${key}" ${page === key ? 'aria-current="page"' : ''}><span>0${i + 1}</span> ${title}</button>`).join('')}</nav>
  <main class="closing-body">${content}</main><footer class="closing-footer">${index > 0 ? `<button data-act="closingPage" data-arg="${index === 1 ? 'article' : 'memorial'}">← ${index === 1 ? 'Dispatch' : 'Remembrance'}</button>` : '<span>Filed at the close of your command</span>'}${index < 2 ? `<button class="closing-next" data-act="closingPage" data-arg="${index === 0 ? 'memorial' : 'record'}">${index === 0 ? 'Remember the men' : 'View service record'} →</button>` : '<button class="closing-next" data-act="new">New battle</button>'}</footer></div></section>`;
}


export function install_service_record_and_closing() {
  mwInitBeforeServiceRecord = init;
  write_init(function (options = NEW_GAME_OPTIONS) {
    const value = mwInitBeforeServiceRecord(options);
    mwServiceRecord();
    return value;
  });
  mwLoadBeforeServiceRecord = tourLoad;
  write_tourLoad(function () {
    const value = mwLoadBeforeServiceRecord();
    if (G && !G.serviceRecord) {
      mwServiceRecord();
      if (G.result) draw();
    }
    return value;
  });
  mwWoundBeforeServiceRecord = wound;
  write_wound(function (s, x, y, cause, gas) {
    const first = s?.alive && s.side === 0 && !s.wounded;
    const value = mwWoundBeforeServiceRecord(s, x, y, cause, gas);
    if (first && s.wounded) mwServiceRecord().wounds++;
    return value;
  });
  mwCasualtyBeforeServiceRecord = casualty;
  write_casualty(function (s, x, y, cause) {
    const wasAlive = s?.alive;
    const value = mwCasualtyBeforeServiceRecord(s, x, y, cause);
    if (wasAlive && s.side === 0 && !s.alive) mwRecordLoss(s, cause);
    return value;
  });
  mwCaptureBeforeServiceRecord = capture;
  write_capture(function (side, a, attackers) {
    const oldFront = G.F,
      men = G.men.filter(s => s.alive && s.side === 0),
      value = mwCaptureBeforeServiceRecord(side, a, attackers);
    if (G.F !== oldFront) {
      const record = mwServiceRecord();
      record[side === 0 ? 'positionsTaken' : 'positionsLost']++;
      for (const s of men) if (!s.alive && !record.losses.some(r => r.id === s.id)) mwRecordLoss(s, 'Unaccounted for after the ' + TN[a.to] + ' fell', 'missing');
    }
    return value;
  });
  mwDispatchBeforeServiceRecord = dispatchPending;
  write_dispatchPending(function (order) {
    const shells = order.kind === 'gun' ? new Set(G.shells) : null,
      value = mwDispatchBeforeServiceRecord(order);
    if (shells) for (const sh of G.shells) if (sh.side === 0 && !shells.has(sh)) {
      const record = mwServiceRecord();
      record.shells[sh.smoke ? 'smoke' : sh.gas ? 'gas' : 'shell']++;
    }
    return value;
  });
  mwFinishBeforeClosing = finish;
  write_finish(function (text, won) {
    const wasFinished = !!G.result;
    mwServiceRecord();
    const value = mwFinishBeforeClosing(text, won);
    if (!wasFinished && G.result) {
      G.ui.closingPage = 'article';
      G.ui.status = false;
      G.ui.briefing = false;
      G.ui.briefingPending = false;
      G.ui.radial = null;
      G.ui.watch = false;
      G.ui.aiming = '';
      G.ui.tourPanel = false;
      G.ui.surplusPanel = false;
      G.ui.rotationMenu = false;
    }
    return value;
  });
  mwActBeforeClosing = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'closingPage') {
      if (!G.result || !['article', 'memorial', 'record'].includes(arg)) return;
      G.ui.closingPage = arg;
      draw();
      app.querySelector('[data-closing-heading]')?.focus({
        preventScroll: true
      });
      return;
    }
    if (G.result && !['new', 'tourSave', 'tourLoad', 'settingsOpen', 'tutorialSkip'].includes(action)) return;
    return mwActBeforeClosing(action, arg, event);
  });
  
  // Keep finished-game navigation inside the closing report rather than reopening battlefield panels.
  mwKeyBeforeClosing = mwCaptureKeyHook;
  write_mwCaptureKeyHook(function (event) {
    if (!G?.result || MW_SETTINGS_UI.open) return mwKeyBeforeClosing?.(event) || false;
    const key = normalBinding(event.key);
    if (key === MW_SETTINGS.bindings.settings) return false;
    const report = app.querySelector('.closing-report');
    if (!report) return mwKeyBeforeClosing?.(event) || false;
    if (key === 'Tab') {
      event.preventDefault();
      event.stopImmediatePropagation();
      const buttons = [...report.querySelectorAll('button:not(:disabled)')],
        at = buttons.indexOf(document.activeElement);
      buttons[at < 0 ? event.shiftKey ? buttons.length - 1 : 0 : (at + (event.shiftKey ? -1 : 1) + buttons.length) % buttons.length]?.focus();
      return true;
    }
    const button = event.target.closest?.('.closing-report button[data-act]');
    if (button && (key === 'Enter' || key === 'Space')) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) doAct(button.dataset.act, button.dataset.arg, event);
      return true;
    }
    event.stopImmediatePropagation();
    return true;
  });
  
  // Collapse identical consecutive field messages into one counted entry while retaining the latest time.
  mwOriginalMessage = msg;
  write_msg(function (text) {
    if (G && G._lastFeedText === text && G.seconds - (G._lastFeedAt || 0) <= 15 && G.feed.length) {
      G._lastFeedAt = G.seconds;
      G._lastFeedRepeat = (G._lastFeedRepeat || 1) + 1;
      G.feed[0] = `${clock()} · ${text} (repeated ${G._lastFeedRepeat} times)`;
      const el = document.querySelector('.feed');
      if (el) el.innerHTML = G.feed.map(x => `<div>${x}</div>`).join('');
      return;
    }
    G._lastFeedText = text;
    G._lastFeedAt = G.seconds;
    G._lastFeedRepeat = 1;
    return mwOriginalMessage(text);
  });
  // Sleep remains part of the saved soldier state. Roles keep off-duty men out of assignment and fire routines.
}
