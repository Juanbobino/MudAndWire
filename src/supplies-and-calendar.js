// supplies and calendar. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { HOSPITAL, OFF_MAP, RANK, TN, TOUR_DAYS, XPN, XS, clamp, difficultyConfig, difficultyDeliveryDelayChance, difficultyInspectRations, difficultyMoraleLoss, isScriptedCampaign, pick, rnd, shuffle } from './configuration.js';
import { mk } from './initial-state.js';
import { receiveReinforcements, settleFriendlyBillets, trenchRoutePoints } from './movement-and-work.js';
import { dawnPost } from './friendly-raids.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { captainNotes, reportCaptainPreparations } from './captain-intelligence.js';
import { tourDawn } from './scripted-campaign-and-saves.js';
import { compactCampaignHistory } from './company-events.js';
import { mwLinkState } from './routes-and-hospital.js';
import { mwRationChange, mwRationNumber } from './journal-guides.js';
import { mwGunActive, mwGunCrew } from './emplacements-and-wire.js';

export let SHELL_INTERVAL, SHELL_RELOAD, SHELL_MORALE_FLOOR, mwByIdCache, byId, alive, owner, inT, crewAll, linkState, isolated, mgActive, isRain, isNight, label, tn, later, rearDelay, wireOff, wireX, assaultInTrench, sumW, fogHit;

export function rationRate() {
  return alive(0).length / 3840 * difficultyConfig().rationUse;
}

export function rationForecast() {
  const rate = rationRate();
  return rate ? `${(G.sides[0].rations / (rate * 960)).toFixed(1)} quiet days at current strength (${(rate * 960).toFixed(1)} rations/day)` : 'No men drawing rations';
}

export function foodRecovery() {
  return G.hunger >= 480 ? .35 : G.hunger >= 240 ? .5 : G.hunger > 0 ? .65 : 1;
}

export function stockLine(t, side = 0) {
  return side === 0 ? t <= 1 && t < G.F && owner(t) === 0 : t >= 4 && t > G.F + 1 && owner(t) === 1;
}

export function stockRoute(t) {
  if (stockLine(t)) return 'At ammunition stock';
  const candidates = [0, 1].filter(x => stockLine(x));
  if (!candidates.length) return 'No safe stock line held; recover a rear position';
  const dest = Math.max(...candidates),
    links = [];
  for (let i = dest; i < t; i++) links.push(linkState(i));
  return links.includes('cut') ? 'Route to ammunition stock blocked — repair the connection' : links.includes('damaged') ? 'Route to stock damaged — slower travel' : 'Route to ammunition stock open';
}

export function pendingSupplyText() {
  const entries = G.calendarEvents.filter(e => e.type === 'ammunition' && e.status === 'expected').sort((a, b) => a.day - b.day);
  return entries.length ? entries.map(e => `${supplyContents(e)} — expected ${campaignDate(e.day).toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'short'
  })}${e.reason ? ' (' + e.reason + ')' : ''}`).join('<br>') : 'No food or ammunition delivery requested.';
}

export function supplyContents(e) {
  return `${mwRationNumber(e.rations)} rations · ${e.ammo} work munitions · ${e.rifleRounds || 0} rifle rounds · ${e.mgReserve} MG rounds${e.grenades ? ` · ${e.grenades} hand grenades` : ''} · ${e.maskFilters || 0} mask filters`;
}

export function supplyReadinessStep(step) {
  const p = G.sides[0];
  p.gunReload = Math.max(0, p.gunReload - step);
  G.shellSupply += step;
  while (G.shellSupply >= SHELL_INTERVAL) {
    G.shellSupply -= SHELL_INTERVAL;
    if (p.shells < p.shellCapacity) {
      p.shells++;
      if (p.shells === 1) msg('Battery wagon: one artillery shell delivered. The guns can fire again.');
    }
  }
  if (rationRate() > 0 && p.rations > 0 && p.rations / (rationRate() * 960) <= 2) {
    if (!G.lowFoodWarned) {
      G.lowFoodWarned = true;
      msg('Food stores are below two quiet days at current strength. Request rations now; a wagon normally takes two days.');
    }
  } else if (p.rations > 0) G.lowFoodWarned = false;
  const need = rationRate() * step,
    available = Math.min(p.rations, need);
  mwRationChange(-available, 'Meals and daily consumption');
  if (available < need) {
    G.hunger += need ? (1 - available / need) * step : 0;
    const stage = G.hunger >= 480 ? 3 : G.hunger >= 240 ? 2 : 1;
    if (stage > G.foodStage) {
      G.foodStage = stage;
      msg(stage === 1 ? 'Rations exhausted. Rest and hospital recovery are slower; request supplies at the officers’ tent.' : stage === 2 ? 'Continued hunger: fatigue is rising across the company.' : 'Prolonged ration shortage: morale is falling as well as physical readiness.');
    }
    if (G.hunger >= 480) {
      G.hungerMorale += step;
      while (G.hungerMorale >= 180) {
        G.hungerMorale -= 180;
        p.morale = clamp(p.morale - difficultyMoraleLoss(2));
      }
    }
  } else if (p.rations > 0 && G.hunger > 0) {
    G.hunger = Math.max(0, G.hunger - step * .5);
    if (!G.hunger) {
      G.foodStage = 0;
      G.hungerMorale = 0;
      msg('Regular meals have restored the company’s recovery rate.');
    }
  }
  for (const x of G.men) {
    if (!x.alive) continue;
    if (x.side === 0 && G.hunger >= 240) x.fat = clamp(x.fat + step * .025);
    // Only men physically at a rear stock may replenish. No movement is issued here.
    if (!stockLine(x.t, x.side) || x.wounded || x.role !== 'line' || G.assault.some(a => a?.engaged && a.to === x.t) || x.rounds >= 10) {
      x.reloadProgress = 0;
      continue;
    }
    const T = G.trenches[x.t];
    if (T.rifleStock <= 0) {
      x.reloadProgress = 0;
      continue;
    }
    x.reloadProgress += step;
    while (x.reloadProgress >= 2 && x.rounds < 10 && T.rifleStock > 0) {
      x.reloadProgress -= 2;
      x.rounds++;
      T.rifleStock--;
    }
  }
}

export function supplyJournal() {
  const p = G.sides[0],
    front = G.men.filter(x => x.alive && x.side === 0 && (x.t === G.F || x.role === 'assault') && !x.wounded && x.role !== 'mg');
  return `<section class="casualty-register"><h3>Supply and rotation notes</h3><p>Food endurance: ${rationForecast()}. ${G.hunger > 0 ? `Hunger: ${Math.floor(G.hunger)}s · recovery ${Math.round(foodRecovery() * 100)}%${G.hunger >= 240 ? ' · fatigue rising' : ''}${G.hunger >= 480 ? ' · morale falling' : ''}` : 'Regular meals; normal recovery.'}</p><p>Artillery: ${p.shells}/${p.shellCapacity} shells · ${p.gunReload > 0 ? `gun ready in ${Math.ceil(p.gunReload)}s` : 'gun ready'} · automatic shell wagon in ${Math.ceil(SHELL_INTERVAL - G.shellSupply)}s (one shell per 180s, maximum 12). Each shot costs one shell; reload 20s.</p><p>Work munitions: ${Math.floor(p.ammo)} · MG reserve: ${p.mgReserve} rounds. Machine guns retain their own belts.</p>${[0, 1].map(t => `<p>${tn(t)}: ${owner(t) === 0 ? G.trenches[t].rifleStock + ' rifle rounds' + (stockLine(t) ? ' · stock open' : ' · exposed frontline, resupply suspended') : 'stock lost'}.</p>`).join('')}<p>${stockRoute(G.F)}. Order men back yourself: one round is issued every 2s while stationed at a stock, up to 10. They stay there until you send them forward. Empty riflemen can only fight at close quarters, at reduced strength.</p><h4>Frontline rifle ammunition</h4>${front.length ? front.map(x => `<p>${label(x)} · ${x.rounds}/10 rounds · morale ${Math.round(soldierMorale(x))}%${!x.rounds ? ' — EMPTY; cannot shoot' : x.rounds <= 2 ? ' — running low' : ''}</p>`).join('') : '<p>No fit frontline riflemen.</p>'}<h4>Individual morale and relief</h4>
${G.rotation ? `<p><b>Relief underway</b> · ${G.rotation.trips.length / 2} pairs · ${Math.ceil(Math.max(...G.rotation.trips.map(trip => trip.duration - trip.age)))} simulation seconds remaining${G.rotation.interrupted ? ' · returning after route disruption' : ''}.</p>` : ''}
<p>Continuous front-line duty drains green soldiers by about 29 morale per quiet day, seasoned soldiers by 19 and veterans by 12. Rear duty restores morale when fed. A corporal in the same trench slows the drain by 30% and speeds rest by 20%; a lance-corporal by 15% and 10%. Below 20 morale a rifleman cannot join a new assault. Low morale also reduces fighting effectiveness. Use Rotate front line to swap riflemen with loaded, rested replacements.</p>
${G.men.filter(x => x.alive && x.side === 0 && x.role !== 'reserve').map(x => `<p>${label(x)} · ${XPN[x.xp]} · morale ${Math.round(soldierMorale(x))}% · ${x.role === 'rotation' ? 'rotating' : x.t >= 0 ? tn(x.t) : x.role}</p>`).join('')}
<h4>Expected food and ammunition deliveries</h4><p>${pendingSupplyText()}</p></section>`;
}

export function soldierMorale(s) {
  return Number.isFinite(s.morale) ? clamp(s.morale) : 75;
}

export function weight(s) {
  if (s.wounded) return 0;
  const ammunition = s.role === 'mg' || s.rounds > 0 ? 1 : .45;
  let moraleFactor = .35 + .65 * soldierMorale(s) / 100;
  if (s.side === 1) moraleFactor /= .8375;
  let w = [1, 1.15, 1.3][s.xp || 0] * ammunition * moraleFactor;
  w *= s.fat < 35 ? 1 : s.fat < 70 ? .85 : .6;
  if (s.shaken > 0) w *= .75;
  if (s.role === 'work') w *= .5;
  return w;
}

export function desc(s) {
  let d = label(s);
  if (s.side === 0 && s.xp >= 1) d += ' · section NCO';
  if (s.side === 0) d += ` · morale ${Math.round(soldierMorale(s))}%`;
  if (s.side === 0 && s.role !== 'mg') d += ` · rifle ${s.rounds}/10 rounds`;
  if (s.wounded) d += ' ✚ wounded';else {
    if (s.fat >= 70) d += ' · exhausted';else if (s.fat >= 35) d += ' · tired';
    if (s.shaken > 0) d += ' · shaken';
    if (s.role === 'mg') d += ' · MG crew';
    if (s.role === 'work') d += s.workTravel?.phase === 'back' ? ' · walking back from works' : s.workTravel?.phase === 'out' ? ' · walking to work site' : ' · digging';
  }
  return d;
}

export function msg(s) {
  G.feed.unshift(`${clock()} · ${s}`);
  G.feed.length = Math.min(40, G.feed.length);
  const el = document.querySelector('.feed');
  if (el) el.innerHTML = G.feed.map(x => `<div>${x}</div>`).join('');
}

export function clock() {
  return `${String(Math.floor(G.seconds / 60)).padStart(2, '0')}:${String(Math.floor(G.seconds % 60)).padStart(2, '0')}`;
}

export function dayClock() {
  let m = Math.floor(G.dayMinute) % 1440;
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
}

export function campaignDawn() {
  G.dayCount++;
}

export function campaignMorning() {
  const s = G.sides[0];
  if (G.week?.objectives.some(o => o.type === 'hold') && G.F >= G.week.objectives.find(o => o.type === 'hold').target) G.week.holdDays++;
  tourDawn();
  if (isScriptedCampaign() && G.dayCount > TOUR_DAYS) {
    G.reliefPending = true;
    return;
  }
  if (campaignDate().getDay() === 1) {
    closeCampaignWeek();
    settleFriendlyBillets();
    startCampaignWeek();
    planCalendarEvents();
    if (G.attackPending || G.assault[0] || G.assault[1] || G.raid) G.ui.briefingPending = true;else G.ui.briefing = true;
  }
  reviewDeliverySchedules(G.dayCount);
  const pending = G.calendarEvents.filter(e => ['expected', 'inTransit'].includes(e.status) && ['arrival', 'reinforcements', 'ammunition'].includes(e.type)),
    deliveryNote = pending.length ? pending.map(e => `${e.type === 'ammunition' ? 'Supply wagon: ' + supplyContents(e) : e.count + ' reinforcements'} ${e.status === 'inTransit' ? 'are on the route' : 'expected ' + campaignDate(e.day).toLocaleDateString('en-GB', {
      weekday: 'long',
      day: 'numeric',
      month: 'short'
    })}`).join('; ') : 'No deliveries are currently scheduled.';
  msg(`Morning report: ${alive(0).length} men fit or recovering; ${Math.floor(s.ammo)} work munitions and ${s.rations.toFixed(1)} rations on hand (${rationForecast()}); ${s.shells} artillery shells. ${deliveryNote}`);
  s.gasMasks = Math.max(0, s.gasMasks - 2);
  G.sides[1].gasMasks = Math.max(0, (G.sides[1].gasMasks ?? 100) - 2);
  s.equipment = Math.max(0, s.equipment - 1.5);
  msg(`Dawn, day ${G.dayCount}: ${G.dayArrivals} replacements arrived and ${G.dayLosses} men were lost. Gas masks ${Math.round(s.gasMasks)}% · equipment ${Math.round(s.equipment)}%.`);
  G.dayArrivals = 0;
  G.dayLosses = 0;
  processCalendarEvents(G.dayCount);
  dawnPost();
  compactCampaignHistory();
}

export function startCampaignWeek() {
  const target = G.F < 3 ? G.F + 1 : G.F,
    positionType = G.F < 3 ? 'capture' : 'hold',
    posName = TN[target],
    limit = Math.max(3, Math.ceil(alive(0).length * .15));
  G.week = {
    startDay: G.dayCount,
    casualties: 0,
    confirmedDeaths: 0,
    attacks: 0,
    repelled: 0,
    holdDays: 0,
    objectives: [{
      type: 'casualties',
      title: `Keep confirmed deaths to ${limit} or fewer`,
      detail: `Wounded men are excluded; track confirmed deaths in the progress line.`,
      limit,
      reward: {
        rations: 4,
        morale: 3
      },
      rewardText: '+4 rations · +3 morale',
      status: 'active'
    }, {
      type: 'repulse',
      title: 'Repulse an enemy assault',
      detail: 'It counts when the attack breaks off before taking a friendly trench.',
      target: 1,
      reward: {
        soldiers: 10
      },
      rewardText: '+10 soldiers at the supply line',
      status: 'active'
    }, {
      type: positionType,
      target,
      days: Math.max(1, Math.min((8 - campaignDate().getDay()) % 7 || 7, isScriptedCampaign() ? TOUR_DAYS + 1 - G.dayCount : 7)),
      title: positionType === 'capture' ? `${G.F < 2 ? 'Retake' : 'Capture'} ${posName}` : `Hold ${posName}`,
      detail: positionType === 'capture' ? `Order an assault from your front line and take ${posName}.` : `Keep ${posName} in your hands through Sunday.`,
      reward: positionType === 'capture' ? {
        ammo: 8
      } : {
        rations: 5,
        morale: 3
      },
      rewardText: positionType === 'capture' ? '+8 munitions' : '+5 rations · +3 morale',
      status: 'active'
    }]
  };
  const idx = Math.max(0, Math.min(G.F, 2));
  if ((G.trenches[idx].upgrade || 0) < 3 && Math.random() < .35) {
    G.week.objectives.push({
      type: 'upgrade',
      target: idx,
      level: (G.trenches[idx].upgrade || 0) + 1,
      title: `Reinforce ${TN[idx]}`,
      detail: `Complete one trench upgrade on ${TN[idx]} before Sunday. Work takes 120 seconds and costs 8 munitions plus 5 rations.`,
      reward: {
        ammo: 5,
        morale: 2
      },
      rewardText: '+5 munitions · +2 morale',
      status: 'active'
    });
  }
}

export function awardWeeklyObjective(o) {
  if (o.status !== 'active') return;
  o.status = 'complete';
  G.ordersDone++;
  const s = G.sides[0],
    r = o.reward;
  if (r.rations) mwRationChange(r.rations, 'Weekly objective reward');
  if (r.morale) s.morale = clamp(s.morale + r.morale);
  if (r.ammo) s.ammo += r.ammo;
  if (r.soldiers) for (let i = 0; i < r.soldiers; i++) mk(0, 0);
  msg(`Weekly order complete: ${o.title}. Reward delivered: ${o.rewardText}.`);
}

export function updateWeeklyObjectives() {
  if (!G.week) return;
  for (const o of G.week.objectives) {
    if (['raid', 'raids', 'patrol'].includes(o.type) && (G.week.raids || 0) >= o.target) awardWeeklyObjective(o);
    if (o.type === 'repulse' && G.week.repelled >= o.target) awardWeeklyObjective(o);
    if (o.type === 'capture' && G.F >= o.target) awardWeeklyObjective(o);
    if (o.type === 'upgrade' && (G.trenches[o.target].upgrade || 0) >= o.level) awardWeeklyObjective(o);
  }
}

export function closeCampaignWeek() {
  if (!G.week || G.week.closed) return;
  G.week.closed = true;
  G.ordersTotal += G.week.objectives.length;
  for (const o of G.week.objectives) {
    if (o.status !== 'active') continue;
    if (o.type === 'casualties') {
      const deaths = G.week.confirmedDeaths ?? G.week.casualties;
      if (deaths <= o.limit) awardWeeklyObjective(o);else {
        o.status = 'failed';
        msg(`Weekly order missed: ${o.title}. Confirmed deaths reached ${deaths}.`);
      }
    } else if (o.type === 'hold') {
      if (G.week.holdDays >= (o.days || 7)) awardWeeklyObjective(o);else {
        o.status = 'failed';
        msg(`Weekly order missed: ${o.title}. The position was held ${G.week.holdDays} of ${o.days || 7} days.`);
      }
    } else {
      o.status = 'failed';
      msg(`Weekly order missed: ${o.title}.`);
    }
  }
}

export function planCalendarEvents() {
  if (!G.calendarEvents) G.calendarEvents = [];
  G.calendarEvents = G.calendarEvents.filter(e => e.type !== 'wind');
  const weekday = campaignDate().getDay(),
    toTuesday = (2 - weekday + 7) % 7 || 7,
    arrivalDay = G.dayCount + toTuesday;
  if (!G.calendarEvents.some(e => e.day === arrivalDay && e.type === 'arrival')) G.calendarEvents.push({
    day: arrivalDay,
    type: 'arrival',
    count: 3,
    status: 'expected'
  });
  G.calendarEvents.sort((a, b) => a.day - b.day);
}

export function reviewDeliverySchedules(day) {
  for (const e of G.calendarEvents.filter(x => x.status === 'expected' && ['arrival', 'reinforcements', 'ammunition'].includes(x.type))) {
    const traffic = G.tour && (day === 25 || G.tour.operationUntil > G.seconds),
      flooded = G.tour && G.trenches[0].water >= 65;
    difficultyInspectRations(e, day);
    if (e.day === day && !e.disrupted && Math.random() < difficultyDeliveryDelayChance(e, traffic || flooded)) {
      const delay = 1 + Math.floor(Math.random() * 2);
      e.day += delay;
      e.disrupted = true;
      e.reason = traffic ? 'regional military traffic' : flooded ? 'flooding near the supply trench' : pick(['a damaged supply road', 'enemy shellfire along the route', 'a break in communications']);
      msg(`Command-tent update: ${deliveryLabel(e)} delayed by ${e.reason}. Revised expected arrival: ${campaignDate(e.day).toLocaleDateString('en-GB', {
        weekday: 'long',
        day: 'numeric',
        month: 'short'
      })}.`);
    } else if (e.type === 'reinforcements' && e.day > day + 1 && (G.assault[1] || G.F >= 3 && alive(1).length > alive(0).length) && !e.advanced && Math.random() < .25) {
      e.day = Math.max(day + 1, e.day - 1);
      e.count += 2;
      e.advanced = true;
      e.reason = 'High Command diverted a reserve platoon to the threatened sector';
      msg(`Command-tent update: ${e.reason}. Reinforcements increased to ${e.count}; expected ${campaignDate(e.day).toLocaleDateString('en-GB', {
        weekday: 'long',
        day: 'numeric',
        month: 'short'
      })}.`);
    }
  }
}

export function deliveryLabel(e) {
  return e.type === 'ammunition' ? 'Supply wagon' : 'Reinforcements';
}

export function resolveRecon(e) {
  const m = G.reconMission;
  if (!m) return;
  e.status = 'returned';
  const scout = byId(m.soldierId);
  if (Math.random() < .2) {
    e.status = 'lost';
    if (scout) {
      scout.alive = false;
      scout.role = 'line';
    }
    G.dayLosses++;
    G.campaignLosses++;
    G.fallen.push(`${m.soldierName} — missing on reconnaissance, presumed killed or captured`);
    msg(`Reconnaissance report: ${m.soldierName} failed to return. The patrol is missing; their fate is unknown.`);
    G.reconMission = null;
    return;
  }
  if (G.tour) G.tour.reconReturns.push({
    sent: m.sentDay,
    returned: G.dayCount,
    soldierId: m.soldierId
  });
  if (scout) {
    scout.role = 'line';
    scout.t = 0;
    scout.job = null;
    scout.wounded = Math.random() < .12;
    if (scout.wounded) {
      scout.heal = 0;
      scout.injury = null;
      scout.severe = false;
    }
  }
  const roll = Math.random(),
    missing = roll < .1 ? 0 : roll < .4 ? 1 : 2,
    all = ['troops', 'supplies', 'attack'],
    missingSet = new Set(shuffle(all).slice(0, missing)),
    reports = [];
  if (!missingSet.has('troops')) {
    const n = alive(1).length,
      lo = Math.max(1, Math.floor(n * .75)),
      hi = Math.max(lo, Math.ceil(n * 1.25));
    reports.push(`Enemy strength: patrol observed signs consistent with roughly ${lo}–${hi} men. Estimate only.`);
  }
  if (!missingSet.has('supplies')) {
    const stock = G.trenches.filter((_, i) => owner(i) === 1).reduce((a, t) => a + (t.rifleStock || 0) / 10 + (t.mgAmmo || 0) / 20, 0);
    const status = stock < 25 ? 'strained' : stock < 55 ? 'serviceable' : 'well stocked';
    reports.push(`Enemy supplies: stores appear ${status}; the patrol could not inspect their full reserve.`);
  }
  if (!missingSet.has('attack')) {
    const plans = Math.random() < .42;
    if (plans) {
      const intel = reportCaptainPreparations('Reconnaissance patrol', 'Probable', 'recon:' + G.dayCount + ':' + m.soldierId, true);
      reports.push('Enemy activity: ' + intel.text + ' Estimated timing: ' + intel.timing + '. ' + intel.reliability + '.');
    } else reports.push('Enemy activity: no clear signs of an imminent attack. This is not proof they will remain quiet.');
  }
  captainNotes('Reconnaissance patrol · ' + m.soldierName, reports);
  const missingText = missing ? ` ${missing} report${missing === 1 ? ' was' : 's were'} missing.` : '';
  msg(`Reconnaissance report from ${m.soldierName}:${reports.length ? ' ' + reports.join(' ') : ' no intelligence returned.'}${missingText}`);
  G.reconMission = null;
}

export function processCalendarEvents(day) {
  for (const e of G.calendarEvents.filter(x => x.day === day && x.status === 'expected')) {
    if (e.type === 'reconReturn') {
      resolveRecon(e);
    } else if (e.type === 'arrival' || e.type === 'reinforcements') {
      e.status = 'inTransit';
      e.deliveryId ||= `delivery-${day}-${Math.floor(G.seconds)}-${G.calendarEvents.indexOf(e)}`;
      G.supplyRuns.push({
        kind: 'men',
        count: e.count,
        deliveryId: e.deliveryId,
        progress: 0,
        duration: 32,
        path: supplyDeliveryPath(e.day % 2 ? 'top' : 'bottom')
      });
      msg(`Battalion dispatch is due at dawn: ${e.count} replacement soldiers have entered the rear route. The men are added when the carrying party reaches the trenches.`);
    } else if (e.type === 'ammunition') {
      e.status = 'inTransit';
      e.deliveryId ||= `delivery-${day}-${Math.floor(G.seconds)}-${G.calendarEvents.indexOf(e)}`;
      G.supplyRuns.push({
        kind: 'stores',
        deliveryId: e.deliveryId,
        stores: {
          rations: e.rations || 0,
          ammo: e.ammo || 0,
          rifleRounds: e.rifleRounds || 0,
          mgReserve: e.mgReserve || 0,
          grenades: e.grenades || 0,
          maskFilters: e.maskFilters || 0
        },
        progress: 0,
        duration: 36,
        path: supplyDeliveryPath(e.day % 2 ? 'top' : 'bottom')
      });
      msg(`High Command supply wagon is due at dawn with ${supplyContents(e)}. The stores party is carrying it through the rear communication trench.`);
    }
  }
}

export function supplyDeliveryPath(side) {
  const pts = side === 'top' ? [{
    x: HOSPITAL.x,
    y: HOSPITAL.y
  }, {
    x: -105,
    y: 425
  }, {
    x: -105,
    y: 95
  }, {
    x: -82,
    y: 80
  }, {
    x: -60,
    y: 80
  }, {
    x: -36,
    y: 90
  }, {
    x: 0,
    y: 90
  }, {
    x: 22,
    y: 80
  }, {
    x: 65,
    y: 80
  }, ...trenchRoutePoints(0, 80, 0)] : [{
    x: HOSPITAL.x,
    y: HOSPITAL.y
  }, {
    x: -105,
    y: 425
  }, {
    x: -105,
    y: 455
  }, {
    x: -82,
    y: 470
  }, {
    x: -60,
    y: 470
  }, {
    x: -36,
    y: 480
  }, {
    x: 0,
    y: 480
  }, {
    x: 22,
    y: 470
  }, {
    x: 65,
    y: 470
  }, ...trenchRoutePoints(0, 470, 0)];
  return pts;
}

export function advanceSupplyRuns(dt) {
  for (const r of G.supplyRuns) {
    r.progress = Math.min(1, r.progress + dt / r.duration);
    if (r.progress < 1) continue;
    const e = G.calendarEvents.find(x => x.deliveryId === r.deliveryId);
    if (r.kind === 'men') {
      const received = receiveReinforcements(r.count);
      if (e) e.status = 'arrived';
      msg(`Battalion dispatch reaches the trenches: ${r.count} replacements report. ${received.placed} fit into open billets; ${received.held} await your decision.`);
    } else if (r.kind === 'stores') {
      const s = G.sides[0],
        v = r.stores || {};
      mwRationChange(v.rations, 'Supply delivery');
      s.ammo += v.ammo;
      G.trenches[0].rifleStock += v.rifleRounds;
      G.trenches[0].grenadeStock = (G.trenches[0].grenadeStock || 0) + (v.grenades || 0);
      s.mgReserve += v.mgReserve;
      s.gasMasks = Math.min(100, s.gasMasks + v.maskFilters);
      if (e) e.status = 'arrived';
      msg(`The supply party reaches the rear line. Received: ${e ? supplyContents(e) : 'stores'}.`);
    }
  }
  G.supplyRuns = G.supplyRuns.filter(r => r.progress < 1);
}

export function dawnAndDusk(prev, dt) {
  const m = G.dayMinute,
    cross = x => prev < x && m >= x;
  if (cross(270)) {
    G.fogTarget = Math.random() < .45 && !isRain() ? rnd(.6, 1) : 0;
    if (G.fogTarget) msg('Mist is rising off the ground before dawn. Visibility will be poor until it burns off, and dawn attacks are likely in weather like this.');
  }
  if (cross(540)) {
    if ((G.fog || 0) > .2) msg('The morning mist burns off.');
    G.fogTarget = 0;
  }
  G.fog = (G.fog || 0) + ((G.fogTarget || 0) - (G.fog || 0)) * Math.min(1, dt * .08);
  if (G.fog < .005 && !G.fogTarget) G.fog = 0;
  const stand = m >= 300 && m < 390 || m >= 1080 && m < 1140;
  if (stand && !G.standTo) msg(m < 720 ? 'Stand-to at dawn: every man is on the fire-step with his rifle until full light.' : 'Stand-to at dusk: every man is on the fire-step until dark.');
  if (!stand && G.standTo) msg('Stand down. Sentries stay posted and the rest of the company returns to routine.');
  G.standTo = stand;
}

export function fogLayer(b) {
  return `<rect class="fog-layer" x="${b.x - 2}" y="${b.y - 2}" width="${b.w + 4}" height="${b.h + 4}" fill="#cfcbbf" opacity="${((G.fog || 0) * .45).toFixed(3)}" pointer-events="none"/>`;
}

export function dayPhase() {
  let h = G.dayMinute / 60;
  return h >= 5 && h < 7 ? 'DAWN' : h >= 7 && h < 17 ? 'DAY' : h >= 17 && h < 19 ? 'DUSK' : 'NIGHT';
}

export function nightStrength() {
  let h = G.dayMinute / 60,
    light = clamp((h - 5) / 2, 0, 1) * clamp((19 - h) / 2, 0, 1);
  return .68 * (1 - light);
}

export function mixHex(a, b, t) {
  const p = s => [1, 3, 5].map(i => parseInt(s.slice(i, i + 2), 16));
  const A = p(a),
    B = p(b);
  return '#' + A.map((v, i) => Math.round(v + (B[i] - v) * t).toString(16).padStart(2, '0')).join('');
}

export function nightTone() {
  const k = Math.min(1, nightStrength() / .68);
  return {
    k,
    o: Math.min(1, k * 1.5),
    ground: mixHex('#c89c78', '#646f78', k),
    units: mixHex('#e8d0b4', '#a9b3b8', k)
  };
}

export function nightRect(cls, key, b) {
  const t = nightTone();
  return `<rect class="${cls}" x="${b.x - 2}" y="${b.y - 2}" width="${b.w + 4}" height="${b.h + 4}" fill="${t[key]}" opacity="${t.o.toFixed(3)}" style="mix-blend-mode:multiply" pointer-events="none"/>`;
}
// Keep soldier hues neutral as the shared battlefield lighting grows darker.

export function write_campaignDawn(value) { return campaignDawn = value; }
export function write_campaignMorning(value) { return campaignMorning = value; }
export function write_msg(value) { return msg = value; }
export function write_processCalendarEvents(value) { return processCalendarEvents = value; }
export function write_resolveRecon(value) { return resolveRecon = value; }
export function write_supplyJournal(value) { return supplyJournal = value; }
export function write_weight(value) { return weight = value; }
export function write_desc(value) { return desc = value; }

export function install_supplies_and_calendar() {
  SHELL_INTERVAL = 180;
  SHELL_RELOAD = 20;
  SHELL_MORALE_FLOOR = 35;
  mwByIdCache = {
    arr: null,
    len: -1,
    map: null
  };
  byId = id => {
    const men = G.men;
    if (mwByIdCache.arr !== men || mwByIdCache.len !== men.length) {
      const map = new Map();
      for (const s of men) if (!map.has(s.id)) map.set(s.id, s);
      mwByIdCache = {
        arr: men,
        len: men.length,
        map
      };
    }
    const s = mwByIdCache.map.get(id);
    if (s && s.id === id) return s;
    const found = men.find(x => x.id === id);
    if (found) mwByIdCache.map.set(id, found);
    return found;
  };
  alive = side => G.men.filter(s => s.alive && s.side === side);
  owner = t => t <= G.F ? 0 : 1;
  inT = (t, side) => G.men.filter(s => s.alive && s.t === t && s.side === side && !OFF_MAP.includes(s.role));
  crewAll = (t, index) => mwGunCrew(t, index);
  linkState = i => mwLinkState(i);
  isolated = t => {
    for (let i = 0; i < t; i++) if (linkState(i) === 'cut') return true;
    return false;
  };
  mgActive = (t, index) => mwGunActive(t, index);
  isRain = () => G.weather === 'Heavy rain';
  isNight = () => nightStrength() > .4;
  label = s => `${RANK[s.xp]} ${s.name}`;
  tn = t => t > 2 && t <= G.F ? 'captured ' + TN[t].replace('enemy ', '') : t <= 2 && t > G.F ? 'lost ' + TN[t] : TN[t];
  later = (delay, kind, data = {}) => G.pending.push({
    at: G.seconds + delay,
    kind,
    data
  });
  rearDelay = () => isolated(G.F) ? 4 : 0;
  wireOff = t => owner(t) === 0 && t === 2 || owner(t) === 1 && t === 3 ? 75 : 50;
  wireX = t => XS[t] + (owner(t) === 0 ? 1 : -1) * wireOff(t);
  assaultInTrench = s => s?.role === 'assault' && !!G.assault[s.side]?.engaged;
  sumW = a => a.reduce((x, s) => x + weight(s), 0);
  fogHit = () => 1 - .55 * (G.fog || 0);
}
