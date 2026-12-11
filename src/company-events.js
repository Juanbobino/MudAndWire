// company events. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { TOUR_DAYS, clamp, difficultyMoraleLoss, isScriptedCampaign, modeDay, modeDeliveryDay } from './configuration.js';
import { msg } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { trenchXAt } from './movement-and-work.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { captainIntelligence, captainKnowledge } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { tourEntry, tourEscape } from './scripted-campaign-and-saves.js';
import { mwDamageRoute, mwRouteHp } from './routes-and-hospital.js';
import { mwRationChange } from './journal-guides.js';

export let mwCompanyOperationEventIndex;

// Persistent company events use their own PRNG, separate from combat randomness.
export function companyEventRandom() {
  const s = G.companyEvents;
  s.seed = Math.imul(s.seed || 15485863, 1664525) + 1013904223 >>> 0;
  return s.seed / 4294967296;
}

export function companyOperationEventMap() {
  const events = G?.calendarEvents || [];
  if (mwCompanyOperationEventIndex.events !== events || mwCompanyOperationEventIndex.length !== events.length) {
    const map = new Map();
    for (const e of events) if (e.companyOperationId) map.set(e.companyOperationId, e);
    mwCompanyOperationEventIndex = {
      events,
      length: events.length,
      map
    };
  }
  return mwCompanyOperationEventIndex.map || new Map();
}

export function compactCampaignHistory() {
  if (!G) return;
  const cutoff = G.dayCount - 90;
  if (G.calendarEvents.length > 500) {
    const keep = G.calendarEvents.filter(e => e.day >= cutoff || e.status === 'expected' || e.status === 'inTransit' || e.type === 'companyOperation' && e.status === 'active'),
      pinned = keep.filter(e => e.status === 'expected' || e.status === 'inTransit' || e.type === 'companyOperation' && e.status === 'active'),
      recent = keep.filter(e => !pinned.includes(e)).slice(-Math.max(0, 500 - pinned.length));
    G.calendarEvents = [...recent, ...pinned].sort((a, b) => a.day - b.day);
  }
  const state = G.companyEvents;
  if (state) {
    state.reports = (state.reports || []).slice(-100);
    state.operations = (state.operations || []).filter(op => ['active', 'expected'].includes(op.status) || op.day + op.duration >= cutoff).slice(-80);
  }
  const k = G.captainKnowledge;
  if (k?.reports) k.reports = k.reports.slice(-60);
  if (k?.notes) k.notes = k.notes.slice(-30);
}

export function companyEventsInit() {
  if (!G) return null;
  const scripted = isScriptedCampaign();
  if (!G.companyEvents) {
    G.companyEvents = {
      version: 2,
      mode: G.mode,
      seed: (Date.now() >>> 0 ^ 0x5a71b19) >>> 0,
      reports: [],
      operations: [],
      rats: null,
      lastDawn: 0,
      lastWeekStart: G.week?.startDay || G.dayCount,
      lastWeekAttacks: G.week?.attacks || 0,
      nextRatAt: G.seconds + 900
    };
    const state = G.companyEvents;
    state.nextRatAt = scripted ? Infinity : G.seconds + 900 + companyEventRandom() * 900;
    state.operations = scripted ? [{
      id: 'regional-friendly',
      kind: 'friendly',
      day: 14,
      duration: 7,
      status: 'expected',
      attacks: 0,
      requiredAttacks: 7,
      scripted: true
    }, {
      id: 'regional-enemy',
      kind: 'enemy',
      day: 7,
      duration: 6,
      status: 'expected',
      scripted: true
    }] : [{
      id: 'regional-friendly',
      kind: 'friendly',
      day: G.dayCount + 8 + Math.floor(companyEventRandom() * 3),
      duration: 4,
      status: 'expected',
      attacks: 0,
      requiredAttacks: 1
    }, {
      id: 'regional-enemy',
      kind: 'enemy',
      day: G.dayCount + 16 + Math.floor(companyEventRandom() * 3),
      duration: 3,
      status: 'expected'
    }];
  }
  const state = G.companyEvents;
  state.mode = G.mode;
  state.reports ||= [];
  state.operations ||= [];
  if (scripted) {
    if (!state.scripted) {
      state.scripted = true;
      state.nextRatAt = Infinity;
      for (const op of state.operations) {
        op.scripted = true;
        if (op.kind === 'friendly') {
          op.day = 14;
          op.duration = 7;
          op.requiredAttacks = 7;
        } else {
          op.day = 7;
          op.duration = 6;
        }
      }
    }
    if (G.dayCount < 9 && !state.rats) state.nextRatAt = Infinity;
  } else {
    state.scripted = false;
    state.operations = state.operations.filter(op => !op.scripted);
    if (!Number.isFinite(state.nextRatAt)) state.nextRatAt = G.seconds + 900 + companyEventRandom() * 900;
  }
  for (const op of state.operations) {
    op.day = scripted ? Math.min(TOUR_DAYS, Math.max(1, op.day)) : Math.max(1, op.day);
    const own = companyOperationEventMap().get(op.id);
    if (own) {
      own.day = op.day;
      own.status = op.status;
    } else G.calendarEvents.push({
      type: 'companyOperation',
      day: op.day,
      status: op.status,
      companyOperationId: op.id,
      kind: op.kind
    });
  }
  const rats = G.tour?.events?.rats;
  if (scripted && rats?.status === 'open' && !rats.companyManaged) companyAdoptScriptedEvent('rats');
  return state;
}

export function scheduleNextRandomOperation(completed) {
  if (isScriptedCampaign() || completed.followupScheduled) return;
  completed.followupScheduled = true;
  const state = G.companyEvents,
    pending = state.operations.filter(op => op.status === 'active' || op.status === 'expected');
  const after = Math.max(G.dayCount, ...pending.map(op => op.day + op.duration));
  const kind = companyEventRandom() < .5 ? 'friendly' : 'enemy',
    day = after + 4 + Math.floor(companyEventRandom() * 7);
  state.operations = state.operations.filter(op => op.status === 'active' || op.status === 'expected').slice(-78);
  state.operations.push({
    id: 'regional-' + kind + '-' + day + '-' + state.operations.length,
    kind,
    day,
    duration: kind === 'friendly' ? 4 : 3,
    status: 'expected',
    attacks: 0,
    requiredAttacks: 1
  });
}

export function companyEventDate(day) {
  return campaignDate(day).toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'short'
  });
}

export function companyEventLog(title, text) {
  const state = companyEventsInit();
  state.reports.push({
    day: G.dayCount,
    minute: Math.floor(G.dayMinute),
    title,
    text
  });
  if (state.reports.length > 100) state.reports.splice(0, state.reports.length - 100);
  msg(title + ' · ' + text);
  if (G.tour) G.tour.reports.push({
    day: G.dayCount,
    title,
    text
  });
}

export function startRatInfestation(source = 'Stores inspection') {
  const s = companyEventsInit();
  if (s.rats?.active) return false;
  s.rats = {
    active: true,
    startedDay: G.dayCount,
    startedAt: G.seconds,
    source,
    foodLost: 0,
    moraleLost: 0,
    moraleClock: 0,
    accepted: false,
    huntEndsAt: 0
  };
  s.nextRatAt = G.seconds + 1800 + companyEventRandom() * 1800;
  companyEventLog('Rats in the stores', 'Gnawed sacks and droppings are spreading through the stores. Food is being spoiled and morale will suffer while it continues. Order a rat hunt for 2 work munitions and 120 seconds, or accept continuing losses.');
  return true;
}

export function companyAdoptScriptedEvent(id) {
  if (!isScriptedCampaign()) return;
  const state = G.companyEvents || companyEventsInit();
  if (id === 'rats' && G.tour?.events?.rats) {
    const e = G.tour.events.rats;
    if (e.companyManaged) return;
    e.companyManaged = true;
    delete e.resolveAt;
    const scene = G.tour.scenes.find(x => x.id === 'rats');
    if (scene) scene.expiry = null;
    startRatInfestation('The store orderly’s report');
  }
  if (id === 'operation') {
    const op = state.operations.find(x => x.kind === 'friendly' && x.scripted);
    if (op && op.status === 'expected' && G.dayCount >= op.day) startCompanyOperation(op);
  }
}

export function companyOperationDeadline(op) {
  return op.deadlineDay ?? modeDay(op.day + op.duration);
}

export function companyOperationDeliveries(op) {
  if (op.deliveryOrdered) return;
  op.deliveryOrdered = true;
  let delivery;
  if (op.kind === 'friendly') {
    if (op.scripted) delivery = G.calendarEvents.find(e => e.type === 'reinforcements' && e.status === 'expected' && e.day === G.dayCount + 1 && !e.companyOperationId);
    if (delivery) {
      delivery.count = Math.max(delivery.count, 6);
      delivery.companyOperationId = op.id;
      delivery.reason = 'Battalion expanded the allocation for the regional offensive';
    } else {
      delivery = {
        type: 'reinforcements',
        day: modeDeliveryDay(G.dayCount + 1),
        count: 6,
        status: 'expected',
        companyOperationId: op.id,
        reason: 'Regional offensive support allocation'
      };
      G.calendarEvents.push(delivery);
    }
    companyEventLog('Battalion support', `${delivery.count} additional soldiers allocated for the regional offensive. Expected ${companyEventDate(delivery.day)} at dawn. They follow the normal delivery and capacity rules.`);
  } else {
    for (const e of G.calendarEvents.filter(x => x.status === 'expected' && ['ammunition', 'reinforcements', 'arrival'].includes(x.type) && !x.regionalDelay)) {
      e.day = Math.max(G.dayCount + 1, e.day + 1);
      e.regionalDelay = op.id;
      e.reason = 'Enemy fire and traffic on the threatened regional supply road';
      companyEventLog('Delivery revised', `${e.type === 'ammunition' ? 'Supply wagon' : e.count + ' soldiers'} delayed by enemy fire and road congestion. Revised expected arrival: ${companyEventDate(e.day)} at dawn.`);
    }
    delivery = {
      type: 'reinforcements',
      day: modeDeliveryDay(G.dayCount + 3),
      count: 4,
      status: 'expected',
      companyOperationId: op.id,
      reason: 'Regional reserve allocated, delayed by fighting on the approach road',
      regionalDelay: op.id
    };
    G.calendarEvents.push(delivery);
    companyEventLog('Battalion reserve', `Four soldiers are allocated to the threatened sector, but the approach road is under fire. Expected ${companyEventDate(delivery.day)} at dawn.`);
  }
}

export function startCompanyOperation(op) {
  if (op.status !== 'expected') return;
  op.status = 'active';
  op.startedAt = G.seconds;
  op.deadlineDay = modeDay(op.day + op.duration);
  op.attacks ||= 0;
  if (op.kind === 'friendly' && op.scripted) {
    op.requiredAttacks = 7;
    G.tour.offensiveStartFront = G.F;
    G.tour.offensiveDays = 0;
    G.tour.offensiveAttackDays = [];
    for (let d = 14; d <= 20; d++) tourEntry(d, 'Daily battalion assault order · launch one assault', 'Due before dawn').type = 'assaultOrder';
  }
  const s = companyEventsInit();
  s.lastWeekStart = G.week?.startDay || G.dayCount;
  s.lastWeekAttacks = G.week?.attacks || 0;
  if (op.kind === 'friendly') companyEventLog('Regional friendly offensive', op.scripted ? 'A major friendly offensive has begun nearby. Battalion orders one local assault every day from Day 14 through Day 20. Miss a day and the operation fails; raids and cancelled orders do not count. Six reinforcements are on the way. Meeting all seven orders earns 6 work munitions, 4 rations and 3 morale. Failure costs 4 morale.' : 'A major friendly offensive has begun nearby. Battalion requires one local assault by the deadline.');else if (captainKnowledge().reports.some(report => report.operationId === op.id && G.dayCount <= report.expiresDay)) captainIntelligence({
    source: 'Field observers',
    reliability: 'Confirmed',
    text: 'The previously reported enemy concentrations are now engaged elsewhere in the sector. The duration and scale remain uncertain.',
    timing: 'over the next few days',
    minDays: 0,
    maxDays: 3,
    operationId: op.id,
    key: 'operation-active:' + op.id
  });
  companyOperationDeliveries(op);
  const e = G.calendarEvents.find(x => x.companyOperationId === op.id);
  if (e) e.status = 'active';
}

export function syncCompanyOperationAttacks() {
  const s = companyEventsInit(),
    w = G.week;
  if (!w) return;
  const id = w.startDay || 0,
    count = w.attacks || 0,
    delta = s.lastWeekStart === id ? Math.max(0, count - (s.lastWeekAttacks || 0)) : count;
  s.lastWeekStart = id;
  s.lastWeekAttacks = count;
  if (delta) for (const op of s.operations.filter(x => x.kind === 'friendly' && x.status === 'active' && !x.scripted)) op.attacks = (op.attacks || 0) + delta;
}

export function resolveCompanyOperation(op, success) {
  if (op.status !== 'active') return;
  op.status = success ? 'complete' : 'failed';
  op.resolvedDay = G.dayCount;
  if (op.kind === 'friendly') {
    if (success) {
      G.sides[0].ammo += 6;
      mwRationChange(4, 'Regional support reward');
      G.sides[0].morale = clamp(G.sides[0].morale + 3);
      companyEventLog('Battalion commendation', `Regional support order met: ${op.attacks}/${op.requiredAttacks} assaults launched. 6 work munitions and 4 rations issued; company morale +3.`);
    } else {
      G.sides[0].morale = clamp(G.sides[0].morale - 4);
      companyEventLog('Battalion reprimand', `Regional support order missed: ${op.attacks || 0}/${op.requiredAttacks} assaults launched by the stated deadline. Company morale −4.`);
    }
  } else companyEventLog('Regional pressure eases', 'The nearby enemy offensive has subsided. Patrol and shelling pressure return to their normal level; delivery dates remain those last reported.');
  const e = companyOperationEventMap().get(op.id);
  if (e) e.status = op.status;
  scheduleNextRandomOperation(op);
}

export function companyEventsStep(dt) {
  const state = companyEventsInit();
  if (!state || G.result) return;
  syncCompanyOperationAttacks();
  for (const op of state.operations) if (op.status === 'active' && op.kind === 'friendly' && (op.attacks || 0) >= op.requiredAttacks) resolveCompanyOperation(op, true);
  const enemyPush = state.operations.find(op => op.kind === 'enemy' && op.status === 'active');
  if (enemyPush && !G.assault[1] && !G.attackPending && G.ai.phase === 'wait') G.ai.timer = Math.min(G.ai.timer, 720);
  if (G.tour && G.dayCount >= 21 && G.dayCount <= 27) {
    G.weather = 'Heavy rain';
    G.weatherLeft = Math.max(G.weatherLeft, 100000);
  }
  if (G.tour?.rainDamageApplied && G.tour.rainRouteRepaired) {
    for (const delivery of G.calendarEvents.filter(e => e.status === 'expected' && e.reason === 'flood damage cut the rear communication trench')) {
      delivery.reason = 'route repaired; stores movement resumed';
      companyEventLog('Stores route reopened', `${delivery.type === 'ammunition' ? 'Supply wagon' : delivery.count + ' soldiers'} can continue along the repaired connection. Revised expected date: ${companyEventDate(delivery.day)}.`);
    }
  }
  const rats = state.rats;
  if (rats?.active) {
    if (G.tour && rats.responseDueDay && G.dayCount > rats.responseDueDay && !rats.escalated) {
      rats.escalated = true;
      const penalty = Math.min(4, G.sides[0].rations);
      mwRationChange(-penalty, 'Rat infestation: missed response deadline');
      G.sides[0].morale = clamp(G.sides[0].morale - 2);
      rats.foodLost += penalty;
      rats.moraleLost += 2;
      companyEventLog('Rat infestation worsens', `The response deadline passed. Another ${penalty.toFixed(1)} rations were spoiled and company morale fell by 2. The infestation continues until hunted.`);
    }
    const strength = G.men.filter(s => s.alive && s.side === 0).length,
      loss = Math.min(G.sides[0].rations, dt * .0015 * Math.max(.5, strength / 20));
    mwRationChange(-loss, 'Rat spoilage');
    rats.foodLost += loss;
    rats.moraleClock += dt;
    while (rats.moraleClock >= 480) {
      rats.moraleClock -= 480;
      G.sides[0].morale = clamp(G.sides[0].morale - difficultyMoraleLoss(1));
      rats.moraleLost += difficultyMoraleLoss(1);
    }
    if (rats.huntEndsAt && G.seconds >= rats.huntEndsAt) {
      rats.active = false;
      rats.resolvedDay = G.dayCount;
      rats.huntEndsAt = 0;
      if (G.tour?.events?.rats) G.tour.events.rats.status = 'closed';
      companyEventLog('Rat hunt completed', `The stores detail clears the infestation and secures the sacks. Spoilage stops. Total loss: ${rats.foodLost.toFixed(1)} rations and ${rats.moraleLost} morale.`);
    }
  } else if (G.seconds >= state.nextRatAt && !G.assault.some(Boolean) && !G.raid && !G.attackPending) startRatInfestation();
}

export function companyEventsDawn() {
  const s = companyEventsInit();
  if (!s || s.lastDawn === G.dayCount || G.result) return;
  s.lastDawn = G.dayCount;
  syncCompanyOperationAttacks();
  const dailyOffensive = s.operations.find(op => op.kind === 'friendly' && op.scripted && op.status === 'active');
  if (dailyOffensive && G.dayCount > 14 && G.dayCount <= 21 && !G.tour.offensiveAttackDays?.includes(G.dayCount - 1)) {
    resolveCompanyOperation(dailyOffensive, false);
    for (const e of G.calendarEvents.filter(e => e.type === 'assaultOrder' && e.status === 'Scheduled')) e.status = 'Offensive failed after missed day';
  }
  for (const op of s.operations) {
    if (op.status === 'expected' && G.dayCount >= op.day) startCompanyOperation(op);
    if (op.status === 'active' && G.dayCount > companyOperationDeadline(op)) resolveCompanyOperation(op, op.kind === 'enemy' || (op.attacks || 0) >= op.requiredAttacks);
  }
  if (G.tour && G.dayCount === 9 && !s.rats?.active) {
    startRatInfestation('Scheduled campaign stores report');
    if (s.rats) s.rats.responseDueDay = 10;
    const e = G.calendarEvents.find(e => e.type === 'tourEntry' && e.day === 9 && e.title.startsWith('Rat infestation'));
    if (e) e.status = 'Reported · respond by Day 10';
  }
  if (G.tour && G.dayCount === 21) {
    s.rainWeek = {
      startDay: 21,
      endDay: 27
    };
    companyEventLog('Seven days of rain', 'Battalion weather report: heavy rain is expected to persist through Day 27. Low ground, stores routes and trench drainage are at risk.');
    const e = G.calendarEvents.find(e => e.type === 'tourEntry' && e.day === 21 && e.title.startsWith('Heavy rain'));
    if (e) e.status = 'Rain reported · through Day 27';
  }
  if (G.tour && G.dayCount === 23 && !G.tour.rainDamageApplied) {
    G.tour.rainDamageApplied = true;
    mwDamageRoute(0, 'bottom', Math.max(0, mwRouteHp(0, 'bottom') - 25));
    companyEventLog('Rear connection flooded', 'The bank has slumped into the rear communication trench. The bottom route to the second line is cut. Parties use the top route until a working party repairs the flooded bank.');
    const event = G.calendarEvents.find(e => e.type === 'tourEntry' && e.day === 23 && e.title.startsWith('Flood damage'));
    if (event) event.status = 'Route cut · repair required';
    for (const delivery of G.calendarEvents.filter(e => e.status === 'expected' && ['arrival', 'ammunition', 'reinforcements'].includes(e.type) && e.day > G.dayCount)) {
      delivery.day = Math.max(delivery.day, G.dayCount + 2);
      delivery.reason = 'flood damage cut the rear communication trench';
    }
    companyEventLog('Stores route delayed', 'The carrying parties cannot move stores past the flooded connection. Deliveries remain on the calendar with revised dates until the route is restored.');
  }
  if (G.tour && G.dayCount >= 21 && G.dayCount <= 27) {
    G.weather = 'Heavy rain';
    G.weatherLeft = Math.max(G.weatherLeft, 100000);
  }
  if (G.tour && G.dayCount === 28 && s.rainWeek) {
    G.weather = 'Clear';
    G.weatherLeft = 0;
    companyEventLog('Rain eases', 'The week-long rain has passed. The ground remains waterlogged and trenches will take time to drain.');
  }
  const rats = s.rats;
  if (rats?.active) companyEventLog('Morning stores report', `Rats remain in the stores. ${rats.foodLost.toFixed(1)} rations have been spoiled and ${rats.moraleLost} morale lost so far.${rats.huntEndsAt ? ' The hunt is under way; ' + Math.ceil(Math.max(0, rats.huntEndsAt - G.seconds)) + ' seconds remain.' : ' A hunt costs 2 work munitions and takes 120 seconds.'}`);
}

export function regionalPressure() {
  const s = companyEventsInit();
  return s?.operations.some(op => op.kind === 'enemy' && op.status === 'active') ? 1.6 : 1;
}

export function companyRatControls() {
  const rats = companyEventsInit()?.rats;
  if (!rats?.active) return '';
  const busy = !!rats.huntEndsAt,
    left = busy ? Math.ceil(Math.max(0, rats.huntEndsAt - G.seconds)) : 0;
  return `<div class="orders-secondary"><button data-act="companyRatHunt" ${!G.running || busy || G.sides[0].ammo < 2 ? 'disabled' : ''}>${busy ? 'Rat hunt · ' + left + 's remaining' : 'Order rat hunt · 2 work munitions · 120s'}</button><button data-act="companyRatAccept" ${!G.running || busy || rats.accepted ? 'disabled' : ''}>${rats.accepted ? 'Losses accepted · infestation continues' : 'Accept ongoing food losses · −1 morale now'}</button></div>`;
}

export function companyEventAct(action, arg) {
  if (!['companyRatHunt', 'companyRatAccept'].includes(action)) return false;
  const rats = companyEventsInit()?.rats;
  if (!G.running) {
    toast('Resume the battle before ordering the stores detail.');
    return true;
  }
  if (!rats?.active) {
    toast('No active infestation is reported.');
    return true;
  }
  if (rats.huntEndsAt) {
    toast('The rat hunt is already under way.');
    return true;
  }
  if (action === 'companyRatHunt') {
    if (G.sides[0].ammo < 2) {
      toast('The stores detail needs 2 work munitions.');
      return true;
    }
    G.sides[0].ammo -= 2;
    rats.huntEndsAt = G.seconds + 120;
    companyEventLog('Stores detail ordered', 'Two work munitions issued for a rat hunt. It takes 120 simulation seconds; some spoilage continues until the stores are cleared.');
  } else if (!rats.accepted) {
    rats.accepted = true;
    G.sides[0].morale = clamp(G.sides[0].morale - 1);
    rats.moraleLost++;
    companyEventLog('Stores losses accepted', 'The captain accepts continued rat spoilage. Company morale −1 now; food and morale losses continue until a hunt is ordered.');
  }
  draw();
  return true;
}

export function companyRegionalWeeklyMarkup() {
  const ops = companyEventsInit()?.operations.filter(x => x.kind === 'friendly' && x.status !== 'expected') || [];
  if (!ops.length) return '';
  return `<section class="weekly-orders"><header><div><small>BATTALION · REGIONAL PRIORITY</small><h3>Support the nearby offensive</h3></div></header>${ops.map(op => `<article class="weekly-objective ${op.status === 'complete' ? 'complete' : op.status === 'failed' ? 'failed' : ''}"><header><b>Launch ${op.requiredAttacks} supporting assault</b><span>${op.status === 'complete' ? 'REWARDED' : op.status === 'failed' ? 'MISSED' : 'IN PROGRESS'}</span></header><p>Deadline: end of ${companyEventDate(companyOperationDeadline(op))}. An assault counts when the men actually go over the parapet after orders arrive. Raids and cancelled orders do not count.</p><div class="objective-progress">Assaults launched during the operation: ${Math.min(op.attacks || 0, op.requiredAttacks)} / ${op.requiredAttacks}</div><div class="objective-reward"><small>REWARD / CONSEQUENCE</small><b>+6 work munitions · +4 rations · +3 morale / missed deadline: −4 morale</b></div></article>`).join('')}</section>`;
}

export function companyEventJournalMarkup() {
  const s = companyEventsInit(),
    rats = s.rats,
    ops = s.operations.filter(op => op.kind === 'friendly' && (op.status === 'active' || op.status === 'expected'));
  return `<section class="casualty-register sector-log"><h3>Stores and regional reports</h3>${rats?.active ? `<p><b>Rat infestation active</b> · ${rats.foodLost.toFixed(1)} rations spoiled · ${rats.moraleLost} morale lost. ${rats.huntEndsAt ? 'Hunt under way.' : 'Food continues to spoil until the stores are cleared.'}</p>${companyRatControls()}` : '<p>No active rat infestation reported.</p>'}${ops.map(op => `<p><b>${op.kind === 'friendly' ? 'Friendly regional offensive' : 'Enemy regional offensive'}</b> · ${op.status === 'expected' ? 'Expected ' + companyEventDate(op.day) : 'Active through ' + companyEventDate(companyOperationDeadline(op))}${op.kind === 'friendly' && op.status === 'active' ? ' · supporting assaults ' + (op.attacks || 0) + '/' + op.requiredAttacks : ''}</p>`).join('')}${s.reports.slice().reverse().map(r => `<p><b>Day ${r.day} · ${tourEscape(r.title)}</b> — ${tourEscape(r.text)}</p>`).join('')}</section>`;
}

export function companyEventCalendarText(e) {
  if (e.type !== 'companyOperation') return null;
  const op = companyEventsInit()?.operations.find(x => x.id === e.companyOperationId);
  if (!op) return '';
  return `${op.kind === 'friendly' ? '⚑ Friendly' : '⚠ Enemy'} regional offensive · ${op.status === 'expected' ? 'expected ' + companyEventDate(op.day) : op.status === 'active' ? 'active through ' + companyEventDate(companyOperationDeadline(op)) : op.status === 'complete' ? op.kind === 'friendly' ? 'support order met' : 'operation ended' : 'support order missed'}`;
}

export function companyRatsSvg() {
  const rats = G.companyEvents?.rats;
  if (!rats?.active) return '';
  const marks = [];
  for (let i = 0; i < 4; i++) {
    const t = Math.min(G.F, i % 2);
    if (t < 0) continue;
    const phase = (G.seconds * .12 + i * 1.7) % (Math.PI * 2),
      y = 190 + i * 91 % 190 + Math.sin(phase) * 9,
      x = trenchXAt(t, y) - 8,
      face = Math.cos(phase) >= 0 ? 1 : -1;
    marks.push(`<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) scale(${face} 1)"><path d="M-2 1l-3 1-2 -1" fill="none" stroke="#241b14" stroke-width=".8"/><path d="M-2 -1H1L3 0 2 2H-2Z" fill="#3d332b" stroke="#171914" stroke-width=".6"/><rect x="1" y="-1" width="1" height="1" fill="#665440"/><path d="M-1 2v1M1 2v1" stroke="#171914" stroke-width=".6"/></g>`);
  }
  return `<g class="company-rats" pointer-events="none" shape-rendering="crispEdges">${marks.join('')}</g>`;
}

// Night-watch records belong to the saved campaign; illumination remains local to a flare.

export function write_companyEventCalendarText(value) { return companyEventCalendarText = value; }

export function install_company_events() {
  mwCompanyOperationEventIndex = {
    events: null,
    length: -1,
    map: null
  };
}
