// support negotiations. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { MW_SETTINGS, MW_SETTINGS_UI, mwCaptureKeyHook, normalBinding, write_mwCaptureKeyHook } from './settings.js';
import { CAP, NEW_GAME_OPTIONS, clamp, difficultyConfig } from './configuration.js';
import { init, write_init } from './initial-state.js';
import { alive, label, rationRate, supplyContents } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { casualty, write_casualty } from './casualties-and-rotation.js';
import { capture, endAssault, write_capture, write_endAssault } from './assaults.js';
import { doAct, order, write_doAct, write_order } from './orders.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { draw } from './scene-and-interface.js';
import { TUTORIAL_CAPTAIN, TUTORIAL_LESSONS, tutorial } from './tutorial.js';
import { tourEscape, tourLoad, tourPlate, write_tourLoad } from './scripted-campaign-and-saves.js';
import { companyEventLog } from './company-events.js';
import { battlefieldObjectPanelMarkup, orderPanelButton, write_battlefieldObjectPanelMarkup } from './selection-orders.js';
import { closeCommandPages } from './company-journal.js';
import { mwRationNumber } from './journal-guides.js';

export let MW_SUPPORT, mwSupportPanelBase, mwSupportOrderBase, mwSupportActBase, mwSupportKeyBase, mwSupportInitBase, mwSupportLoadBase, mwSupportCaptureBase, mwSupportDeathBase, mwSupportEndAssaultBase;

export function mwSupportState() {
  if (!G) return null;
  return G.commandSupport || (G.commandSupport = {
    version: 1,
    trust: MW_SUPPORT.initialTrust,
    changes: [],
    serial: 0,
    meeting: null,
    results: {
      captures: 0,
      repulses: 0,
      deaths: 0,
      lost: 0
    }
  });
}

export function mwTrustChange(amount, reason) {
  const state = mwSupportState(),
    before = state.trust;
  state.trust = clamp(before + amount, 0, 100);
  if (state.trust === before) return;
  state.changes.push({
    day: G.dayCount,
    minute: G.dayMinute,
    change: state.trust - before,
    reason,
    value: state.trust
  });
  if (state.changes.length > 40) state.changes.shift();
}

export function mwTrustLabel(value) {
  return value >= 75 ? 'Confident' : value >= 50 ? 'Receptive' : value >= 30 ? 'Sceptical' : 'Strained';
}

export function mwSupportTermsText(t) {
  return [t.rations ? mwRationNumber(t.rations) + ' rations' : '', t.soldiers ? t.soldiers + ' soldiers' : '', t.stores ? 'standard stores wagon' : ''].filter(Boolean).join(' · ') || 'No allocation';
}

export function mwSupportDate(day = G.dayCount + 2) {
  return campaignDate(day).toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'short'
  });
}

export function mwSupportFacts() {
  const state = mwSupportState(),
    p = G.sides[0],
    men = alive(0),
    pending = G.calendarEvents.filter(e => e.status === 'expected');
  const incoming = pending.filter(e => ['reinforcements', 'arrival'].includes(e.type)).reduce((n, e) => n + (e.count || 0), 0);
  const food = pending.filter(e => e.type === 'ammunition').reduce((n, e) => n + (e.rations || 0), 0),
    daily = rationRate() * 960,
    capacity = Math.max(0, G.F + 1) * CAP;
  const shortage = Math.max(0, capacity - men.length - incoming),
    gap = Math.max(0, daily * 3 - p.rations - food);
  const foodLimit = Math.min(MW_SUPPORT.maxRations, Math.max(3, Math.round(7 * difficultyConfig().rationDelivery * (.55 + state.trust / 100) + Math.min(daily * 2, gap * .35))));
  const soldierLimit = p.morale >= 45 ? Math.min(MW_SUPPORT.maxSoldiers, p.reserve, Math.max(1, Math.round(2 + state.trust / 20 + Math.min(4, shortage * .3)))) : 0;
  return {
    men: men.length,
    fit: men.filter(s => !s.wounded).length,
    wounded: men.filter(s => s.wounded).length,
    capacity,
    incoming,
    food,
    daily,
    shortage,
    gap,
    foodLimit,
    soldierLimit
  };
}

export function mwSupportTerms(value) {
  return {
    rations: clamp(Math.round(Number(value.rations) || 0), 0, MW_SUPPORT.maxRations),
    soldiers: clamp(Math.round(Number(value.soldiers) || 0), 0, MW_SUPPORT.maxSoldiers),
    stores: !!value.stores
  };
}

export function mwSupportBlock(terms, meeting) {
  const p = G.sides[0];
  if (!terms.rations && !terms.soldiers && !terms.stores) return 'Choose an amount of food, replacements or a stores wagon.';
  if (terms.soldiers && p.morale < 45) return 'Company morale must be at least 45 before command will release replacements.';
  if (terms.soldiers > p.reserve) return `Only ${p.reserve} replacement soldiers remain in the battalion reserve.`;
  if ((terms.rations || terms.stores) && p.cool.supply > 0 && !meeting?.locks?.supply) return `Stores requests reopen in ${Math.ceil(p.cool.supply)} simulation seconds.`;
  if (terms.soldiers && p.cool.reinforce > 0 && !meeting?.locks?.reinforce) return `Replacement requests reopen in ${Math.ceil(p.cool.reinforce)} simulation seconds.`;
  return '';
}

export function mwSupportOdds(terms, n) {
  const state = mwSupportState(),
    f = mwSupportFacts(),
    foodLoad = terms.rations / f.foodLimit,
    menLoad = terms.soldiers / Math.max(1, f.soldierLimit);
  const chance = clamp(.30 + state.trust * .005 + (f.gap > 0 && terms.rations ? .10 : 0) + (f.shortage > 0 && terms.soldiers ? .10 : 0) - Math.max(0, foodLoad - 1) * .30 - Math.max(0, menLoad - 1) * .28 - (terms.stores ? .05 : 0) - n.round * .06, .08, .95);
  const previous = n.lastRequest,
    raising = previous && (terms.rations > previous.rations || terms.soldiers > previous.soldiers || terms.stores && !previous.stores);
  const withdrawal = n.round === 0 ? 0 : n.round >= 5 ? 1 : clamp(.08 + (n.round - 1) * .14 + (100 - state.trust) * .0015 + (raising ? .12 : 0), 0, .9);
  return {
    chance,
    withdrawal
  };
}

export function mwSupportNewMeeting(kind = 'supply') {
  const state = mwSupportState();
  state.meeting = {
    id: ++state.serial,
    phase: 'draft',
    round: 0,
    locks: {},
    request: {
      rations: kind === 'reinforce' ? 0 : 7,
      soldiers: kind === 'reinforce' ? Math.min(6, G.sides[0].reserve) : 0,
      stores: kind !== 'reinforce'
    },
    offer: null,
    lastRequest: null,
    transcript: [],
    reply: 'State what the company needs. Battalion will consider your record, present strength and outstanding deliveries.'
  };
  return state.meeting;
}

export function mwSupportOpen(kind) {
  if (!G.running || G.result) {
    toast('Resume the line before meeting battalion.');
    return;
  }
  const state = mwSupportState();
  if (!state.meeting) mwSupportNewMeeting(kind);
  G.ui.supportNegotiation = true;
  G.ui.aiming = '';
  G.ui.pointer = null;
  G.ui.radial = null;
  G.ui.ordersTab = null;
  closeCommandPages();
  draw();
}

export function mwSupportSubmit() {
  const n = mwSupportState().meeting;
  if (!n || !['draft', 'offer'].includes(n.phase) || !G.running) return;
  const terms = mwSupportTerms(n.request),
    why = mwSupportBlock(terms, n);
  if (why) {
    toast(why);
    return;
  }
  const odds = mwSupportOdds(terms, n),
    p = G.sides[0];
  if (terms.rations || terms.stores) {
    n.locks.supply = true;
    p.cool.supply = Math.max(p.cool.supply, MW_SUPPORT.supplyCooldown);
  }
  if (terms.soldiers) {
    n.locks.reinforce = true;
    p.cool.reinforce = Math.max(p.cool.reinforce, MW_SUPPORT.reinforceCooldown);
  }
  n.round++;
  n.lastRequest = {
    ...terms
  };
  n.transcript.push({
    who: 'Captain',
    text: mwSupportTermsText(terms)
  });
  if (n.round > 1) mwTrustChange(-2, 'Pressed battalion for a revised allocation');
  if (Math.random() < odds.withdrawal) {
    n.phase = 'refused';
    n.offer = null;
    n.reply = 'Enough, Captain. This conference is closed. The proposed allocation is withdrawn; nothing from this meeting will be dispatched.';
    mwTrustChange(-4, 'Battalion withdrew support after repeated demands');
    n.transcript.push({
      who: 'Battalion',
      text: n.reply
    });
    companyEventLog('Support negotiation closed', 'Battalion withdrew the unaccepted offer after repeated demands. No new stores or men were dispatched. Existing deliveries remain on schedule.');
    draw();
    return;
  }
  const f = mwSupportFacts();
  let offer;
  if (Math.random() < odds.chance) offer = {
    ...terms
  };else {
    offer = {
      rations: Math.min(terms.rations, Math.max(terms.rations ? 1 : 0, Math.floor(f.foodLimit * (.75 + Math.random() * .25)))),
      soldiers: Math.min(terms.soldiers, Math.floor(f.soldierLimit * (.75 + Math.random() * .25))),
      stores: false
    };
    if (offer.rations === terms.rations && offer.soldiers === terms.soldiers) {
      if (offer.rations > 1) offer.rations = Math.max(1, Math.floor(offer.rations * .75));else if (offer.soldiers > 0) offer.soldiers--;
    }
  }
  if (!offer.rations && !offer.soldiers && !offer.stores) {
    n.phase = 'refused';
    n.offer = null;
    n.reply = 'Battalion cannot release an allocation on these terms. No new support will be dispatched from this meeting.';
    companyEventLog('Support request refused', n.reply);
  } else {
    n.phase = 'offer';
    n.offer = offer;
    n.offerDay = G.dayCount + 2;
    const full = offer.rations === terms.rations && offer.soldiers === terms.soldiers && offer.stores === terms.stores;
    n.reply = full ? 'Agreed in principle, Captain. Accept the allocation and the quartermaster will arrange dispatch.' : `We can authorise ${mwSupportTermsText(offer)}. ${f.shortage ? 'Your thin garrison has been taken into account.' : 'Other companies also need men and stores.'} Accept these terms, or submit a revised demand and risk losing the offer.`;
  }
  n.transcript.push({
    who: 'Battalion',
    text: n.reply
  });
  draw();
}

export function mwSupportOfferDay(meeting) {
  return Math.max(G.dayCount + 2, meeting.offerDay || 0);
}

export function mwSupportAccept() {
  const state = mwSupportState(),
    n = state.meeting;
  if (!n || n.phase !== 'offer' || !n.offer || !G.running) return;
  const terms = {
      ...n.offer
    },
    why = mwSupportBlock(terms, n);
  if (why) {
    toast(why);
    return;
  }
  const day = mwSupportOfferDay(n),
    p = G.sides[0];
  if (terms.soldiers) {
    p.reserve -= terms.soldiers;
    G.calendarEvents.push({
      day,
      type: 'reinforcements',
      count: terms.soldiers,
      status: 'expected',
      supportAgreement: n.id,
      reason: 'Negotiated battalion allocation'
    });
    p.cool.reinforce = Math.max(p.cool.reinforce, MW_SUPPORT.reinforceCooldown);
  }
  if (terms.rations || terms.stores) {
    const stores = terms.stores;
    G.calendarEvents.push({
      day,
      type: 'ammunition',
      rations: terms.rations,
      ammo: stores ? 6 : 0,
      rifleRounds: stores ? 120 : 0,
      mgReserve: stores ? 120 : 0,
      grenades: stores ? 12 : 0,
      maskFilters: stores ? 25 : 0,
      status: 'expected',
      supportAgreement: n.id,
      difficultyRationsPrepared: true,
      reason: 'Negotiated battalion allocation'
    });
    p.cool.supply = Math.max(p.cool.supply, MW_SUPPORT.supplyCooldown);
    if (tutorial) tutorial.supplyRequested = true;
  }
  n.phase = 'agreed';
  n.agreedDay = day;
  n.reply = `Allocation signed: ${mwSupportTermsText(terms)}. Expected ${mwSupportDate(day)} at dawn. The calendar now records the manifest; route events may revise it.`;
  n.transcript.push({
    who: 'Battalion',
    text: n.reply
  });
  companyEventLog('Support allocation agreed', n.reply);
  draw();
}

export function mwSupportTentMarkup() {
  const p = G.sides[0],
    n = mwSupportState().meeting,
    active = n && ['draft', 'offer'].includes(n.phase);
  const supply = p.cool.supply > 0 ? Math.ceil(p.cool.supply) + 's until stores requests reopen' : 'Food and stores requests open';
  const men = p.cool.reinforce > 0 ? Math.ceil(p.cool.reinforce) + 's until replacement requests reopen' : p.morale < 45 ? 'Replacements require 45 morale' : p.reserve + ' replacement soldiers in reserve';
  return `<p>Negotiate an amount of rations and replacement soldiers with battalion. Ask for a standard ammunition, grenade, and filter wagon as part of the same proposal. High trust improves the chance of a generous allocation.</p><p>${supply} · ${men}.</p><div class="orders-secondary">${orderPanelButton('supportOpen', active ? 'Resume allocation conference' : 'Negotiate support', !G.running)}</div><p class="orders-detail-note">Nothing is issued until you accept an offer. Repeated demands can cost trust and leave this meeting with no allocation. Approved support follows the existing calendar and dawn delivery system.</p>`;
}

export function mwSupportTrustMarkup() {
  const state = mwSupportState(),
    f = mwSupportFacts(),
    last = state.changes.at(-1);
  return `<div class="command-trust"><b>High Command trust: ${Math.round(state.trust)}/100 · ${mwTrustLabel(state.trust)}</b><p>Taking a line +6 · repulsing an assault +3 · losing a line −6 · each confirmed death −1. Current strength ${f.men}/${f.capacity}; ${f.incoming} replacements already expected.</p><p>Command record: ${state.results.captures} lines taken · ${state.results.repulses} assaults repulsed · ${state.results.deaths} confirmed deaths · ${state.results.lost} lines lost since trust tracking began.</p>${last ? `<small>Latest: ${tourEscape(last.reason)} · ${last.change > 0 ? '+' : ''}${last.change} trust (Day ${last.day}).</small>` : '<small>Battalion has not yet recorded a change in confidence.</small>'}</div>`;
}

export function supportNegotiationMarkup() {
  if (!G.ui.supportNegotiation || G.result) return '';
  const state = mwSupportState(),
    n = state.meeting || mwSupportNewMeeting(),
    terms = n.request,
    f = mwSupportFacts(),
    odds = mwSupportOdds(terms, n),
    why = mwSupportBlock(terms, n),
    ended = ['agreed', 'refused'].includes(n.phase),
    p = G.sides[0];
  const pending = G.calendarEvents.filter(e => e.status === 'expected' && ['arrival', 'ammunition', 'reinforcements'].includes(e.type));
  const label = (id, title, value, max, disabled) => `<label class="support-field" for="support-${id}"><span>${title}</span><input id="support-${id}" type="number" inputmode="numeric" min="0" max="${max}" step="1" value="${value}" data-support-field="${id}" ${disabled ? 'disabled' : ''}></label>`;
  const canRestart = p.cool.supply <= 0 || p.cool.reinforce <= 0 && p.morale >= 45 && p.reserve > 0;
  return `<section class="support-screen" role="dialog" aria-modal="true" aria-label="Negotiate battalion support"><article class="support-sheet" data-ui-view="support-${n.id}"><header class="support-heading"><div><small>BATTALION QUARTERMASTER · DAY ${G.dayCount}</small><h2>Support allocation</h2><p>Planning holds the battlefield clock. Nothing is dispatched until both sides agree.</p></div><button data-act="supportClose" class="support-close">ESC</button></header>${mwSupportTrustMarkup()}<div class="support-columns"><section><h3>Your proposal</h3>${label('rations', 'Rations', terms.rations, MW_SUPPORT.maxRations, ended)}${label('soldiers', 'Replacement soldiers', terms.soldiers, Math.min(MW_SUPPORT.maxSoldiers, p.reserve), ended)}<label class="support-stores"><input id="support-stores" type="checkbox" data-support-field="stores" ${terms.stores ? 'checked' : ''} ${ended ? 'disabled' : ''}> Add standard stores wagon</label><p class="support-small">Wagon: 6 work munitions · 120 rifle rounds · 120 MG rounds · 12 hand grenades · 25 mask filters. Food and men use the quantities above. Artillery shells keep their automatic supply.</p><p class="support-small">${mwRationNumber(p.rations)} rations on hand · ${f.daily.toFixed(1)} used per quiet day. ${f.fit} fit, ${f.wounded} wounded · ${f.incoming} replacements in transit. ${f.shortage} unfilled trench places after expected arrivals.</p>${!ended ? `<p class="support-odds">Full-request approval: <b>${Math.round(odds.chance * 100)}%</b>${n.round ? ` · withdrawal risk on another demand: <b>${Math.round(odds.withdrawal * 100)}%</b>` : ''}</p><p class="support-small">Estimates reflect trust, company need, request size and previous demands. Each repeated demand costs 2 trust; a withdrawn offer costs 4 more. A smaller request is easier to justify.</p>${why ? `<p class="support-warning">${tourEscape(why)}</p>` : ''}<button class="support-primary" data-act="supportSubmit" ${why || !G.running ? 'disabled' : ''}>${n.round ? 'Submit revised demand' : 'Send proposal'}</button><p class="support-small">Submitting starts the existing request cooldowns, even if you do not reach an agreement.</p>` : ''}</section><section><div class="support-officer">${tourPlate(41, 'captain')}<div><small>FOR HIGH COMMAND</small><h3>Battalion quartermaster</h3><b>${n.phase === 'offer' ? 'Terms offered' : n.phase === 'agreed' ? 'Agreement signed' : n.phase === 'refused' ? 'Conference closed' : 'Awaiting your proposal'}</b></div></div><blockquote>${tourEscape(n.reply)}</blockquote>${n.phase === 'offer' ? `<div class="support-offer"><b>${mwSupportTermsText(n.offer)}</b><p>Expected ${mwSupportDate(mwSupportOfferDay(n))} · dawn</p><button class="support-primary" data-act="supportAccept" ${!G.running || mwSupportBlock(n.offer, n) ? 'disabled' : ''}>Accept allocation & arrange dispatch</button><p class="support-small">Dispatch takes two days from signing. This offer is not a scheduled delivery yet. Countering puts the whole unsigned allocation at risk.</p></div>` : ''}${n.phase === 'agreed' ? `<p class="support-confirmed">✓ Recorded in the calendar. Stores and men arrive through the usual rear routes.</p>` : ''}${ended ? `<button data-act="supportNew" ${canRestart ? '' : 'disabled'}>Start a new request</button><p class="support-small">Request cooldowns still apply to any new conference.</p>` : ''}<details class="support-transcript"><summary>Conference record · ${n.round} proposal${n.round === 1 ? '' : 's'}</summary>${n.transcript.map(m => `<p><b>${m.who}:</b> ${tourEscape(m.text)}</p>`).join('') || '<p>No proposal submitted yet.</p>'}</details></section></div><section class="support-pending"><h3>Already on the road</h3>${pending.length ? pending.map(e => `<p>${tourEscape(e.type === 'ammunition' ? supplyContents(e) : e.count + ' replacement soldiers')} · expected ${mwSupportDate(e.day)}, dawn${e.reason ? ' · ' + tourEscape(e.reason) : ''}</p>`).join('') : '<p>No stores or replacements currently scheduled.</p>'}<p class="support-small">Existing signed allocations are unaffected if a later negotiation fails. Weather, traffic and enemy fire can still delay deliveries.</p></section><footer><button data-act="supportClose">Return to officers</button><small>Leaving keeps an unsigned offer and the conference record; reopening does not reroll the response.</small></footer></article></section>`;
}


export function install_support_negotiations() {
  MW_SUPPORT = {
    initialTrust: 55,
    maxRations: 30,
    maxSoldiers: 12,
    supplyCooldown: 600,
    reinforceCooldown: 900,
    captureTrust: 6,
    lostTrust: -6,
    repulseTrust: 3,
    deathTrust: -1
  };
  mwSupportPanelBase = battlefieldObjectPanelMarkup;
  write_battlefieldObjectPanelMarkup(function () {
    let html = mwSupportPanelBase();
    if (html && G.ui.radial?.type === 'hq') html = html.replace('</header>', '</header>' + mwSupportTrustMarkup());
    return html;
  });
  mwSupportOrderBase = order;
  write_order(function (kind) {
    if (['supply', 'reinforce'].includes(kind)) {
      if (G.ui.atHQ) mwSupportOpen(kind);
      return;
    }
    return mwSupportOrderBase(kind);
  });
  mwSupportActBase = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'supportOpen' || action === 'objectSupport' && G.ui.radial?.type === 'hq') {
      if (G.ui.radial?.type === 'hq') mwSupportOpen('supply');
      return;
    }
    if (action === 'supportClose') {
      G.ui.supportNegotiation = false;
      G.ui.radial = {
        type: 'hq'
      };
      G.ui.ordersTab = null;
      draw();
      return;
    }
    if (action === 'supportSubmit') {
      mwSupportSubmit();
      return;
    }
    if (action === 'supportAccept') {
      mwSupportAccept();
      return;
    }
    if (action === 'supportNew') {
      const p = G.sides[0];
      if (p.cool.supply <= 0 || p.cool.reinforce <= 0 && p.morale >= 45 && p.reserve > 0) {
        mwSupportNewMeeting(p.cool.supply > 0 ? 'reinforce' : 'supply');
        draw();
      }
      return;
    }
    return mwSupportActBase(action, arg, event);
  });
  window.addEventListener('input', event => {
    const field = event.target.dataset?.supportField;
    if (!field || !event.target.closest('.support-screen')) return;
    const n = mwSupportState().meeting;
    if (!n || ['agreed', 'refused'].includes(n.phase)) return;
    n.request = mwSupportTerms({
      ...n.request,
      [field]: field === 'stores' ? event.target.checked : event.target.value
    });
    draw();
  });
  mwSupportKeyBase = mwCaptureKeyHook;
  write_mwCaptureKeyHook(function (event) {
    if (!G?.ui.supportNegotiation || MW_SETTINGS_UI.open) return mwSupportKeyBase?.(event) || false;
    const key = normalBinding(event.key);
    if (key === MW_SETTINGS.bindings.settings) return false;
    event.stopImmediatePropagation();
    if (key === MW_SETTINGS.bindings.close) {
      event.preventDefault();
      if (!event.repeat) doAct('supportClose');
      return true;
    }
    if (key === 'Tab') {
      event.preventDefault();
      const nodes = [...app.querySelectorAll('.support-sheet button:not(:disabled),.support-sheet input:not(:disabled),.support-sheet summary')],
        at = nodes.indexOf(document.activeElement);
      nodes[(at + (event.shiftKey ? -1 : 1) + nodes.length) % nodes.length]?.focus();
      return true;
    }
    const button = event.target.closest?.('.support-sheet button[data-act]');
    if (button && (key === 'Enter' || key === 'Space')) {
      event.preventDefault();
      if (!event.repeat && !button.disabled) doAct(button.dataset.act, button.dataset.arg, event);
    }
    return true;
  });
  mwSupportInitBase = init;
  write_init(function (options = NEW_GAME_OPTIONS) {
    const value = mwSupportInitBase(options);
    mwSupportState();
    return value;
  });
  mwSupportLoadBase = tourLoad;
  write_tourLoad(function () {
    const value = mwSupportLoadBase();
    if (G) mwSupportState();
    return value;
  });
  mwSupportCaptureBase = capture;
  write_capture(function (side, a, attackers) {
    const from = G.F,
      value = mwSupportCaptureBase(side, a, attackers);
    if (G.F !== from) {
      const state = mwSupportState();
      state.results[side === 0 ? 'captures' : 'lost']++;
      mwTrustChange(side === 0 ? MW_SUPPORT.captureTrust : MW_SUPPORT.lostTrust, side === 0 ? 'A trench captured and held' : 'A company trench lost');
    }
    return value;
  });
  mwSupportDeathBase = casualty;
  write_casualty(function (s, x, y, cause) {
    const living = s?.alive,
      value = mwSupportDeathBase(s, x, y, cause);
    if (living && s.side === 0 && !s.alive) {
      mwSupportState().results.deaths++;
      mwTrustChange(MW_SUPPORT.deathTrust, 'Confirmed death: ' + label(s));
    }
    return value;
  });
  mwSupportEndAssaultBase = endAssault;
  write_endAssault(function (side, cool) {
    const a = G.assault[side];
    if (side === 1 && a && !a.supportTrustCounted && a.to <= G.F && (a.returning || !a.ids.length)) {
      a.supportTrustCounted = true;
      mwSupportState().results.repulses++;
      mwTrustChange(MW_SUPPORT.repulseTrust, 'Enemy assault repulsed; company line held');
    }
    return mwSupportEndAssaultBase(side, cool);
  });
  for (const lesson of TUTORIAL_LESSONS) if (lesson.id === 'supplies') {
    lesson.text = 'Click Officers → Support to open the allocation conference. Choose rations and replacement soldiers, and optionally a standard ammunition and filter wagon. Send a proposal, then accept battalion’s offer to schedule it for dawn two days later. Countering may improve the allocation, but repeated demands cost trust and can leave you with nothing. Victories build High Command trust; confirmed deaths and lost trenches reduce it. Replacements still require 45 company morale and available battalion reserves. The agreed manifest and expected date appear in the calendar. Riflemen carry ten rounds; send empty men to a safe rear crate, then forward again yourself. Ration use rises with company size.';
    lesson.goal = 'Agree a food or stores allocation through Officers → Support.';
  }
  TUTORIAL_CAPTAIN.supplies.answer = 'Requests are negotiated, not guaranteed. Accept an offer before planning around it; an unsigned counteroffer is not a delivery. High trust and an honest shortage help. Do not argue away a wagon you actually need.';
  TUTORIAL_CAPTAIN.supplies.feedback = 'Allocation agreed. You have successfully ordered something you cannot eat yet. That is most of command work.';
  
  // Recon orders can be written in daylight; the existing patrol leaves only on a quiet night watch.
}
