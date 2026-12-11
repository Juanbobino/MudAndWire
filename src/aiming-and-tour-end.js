import { battlefieldGroundUnproject } from './battlefield-depth.js';
// aiming and tour end. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { TN, TOUR_DAYS, WORKS, XS, clamp, isScriptedCampaign, rnd } from './configuration.js';
import { SHELL_RELOAD, assaultInTrench, byId, closeCampaignWeek, inT, isNight, label, later, msg, rearDelay, tn } from './supplies-and-calendar.js';
import { finish, toast } from './lighting-and-lifecycle.js';
import { posOf } from './movement-and-work.js';
import { workBlock } from './orders.js';
import { smokeAt } from './friendly-raids.js';
import { machineGunPosition } from './trench-and-map-rendering.js';
import { draw } from './scene-and-interface.js';
import { tourOrdersMarkup } from './scripted-campaign-and-saves.js';
import { enemyRaidVisible, flareLightAt } from './night-watch.js';
import { mwRationNumber } from './journal-guides.js';

export function startAim(kind) {
  if (kind.startsWith('mg:')) {
    toast('Machine guns fire automatically in response to attacks');
    return;
  }
  G.ui.aiming = kind;
  G.ui.pointer = null;
  G.ui.radial = null;
  draw();
}

export function screenToMap(ev, unbounded = false) {
  const svg = document.querySelector('.map'),
    p = svg.createSVGPoint();
  p.x = ev.clientX;
  p.y = ev.clientY;
  const plane = svg.querySelector(':scope > .battlefield-plane') || svg;
  const q = battlefieldGroundUnproject(p.matrixTransform(plane.getScreenCTM().inverse()));
  return unbounded ? {
    x: q.x,
    y: q.y
  } : {
    x: clamp(q.x, -150, 1000),
    y: clamp(q.y, 0, 520)
  };
}

export function cannonAt(x, y, kind) {
  const s = G.sides[0];
  if (!G.running) return;
  if (kind === 'smoke') {
    smokeAt(x, y);
    return;
  }
  if (s.gunReload > 0 || s.shells < 1) {
    toast('The cannon is reloading or has no shells');
    return;
  }
  s.shells--;
  s.gunReload = SHELL_RELOAD;
  s.cool.gas = SHELL_RELOAD;
  s.cool.artillery = SHELL_RELOAD;
  const spread = (100 - s.equipment) * .32 * (1 + (G.fog || 0));
  x += rnd(-spread, spread);
  y = clamp(y + rnd(-spread, spread), 10, 510);
  let near = 0;
  for (let i = 1; i < 6; i++) if (Math.abs(XS[i] - x) < Math.abs(XS[near] - x)) near = i;
  const ox = -42,
    oy = 274,
    flight = Math.max(.7, Math.hypot(x - ox, y - oy) / 540);
  let sh = {
    x: ox,
    y: oy,
    ox,
    oy,
    tx: x,
    ty: y,
    flight,
    elapsed: 0,
    arc: 48,
    side: 0,
    idx: near,
    kind: 'ground',
    gas: kind === 'gas'
  };
  if (Math.abs(XS[near] - x) < 28 && y > 70 && y < 450) sh.kind = 'trench';else {
    for (let i = 0; i < 5; i++) if (x > (XS[i] + XS[i + 1]) / 2 - 22 && x < (XS[i] + XS[i + 1]) / 2 + 22 && y > 430) {
      sh.kind = 'link';
      sh.idx = i;
      break;
    }
  }
  G.ui.aiming = '';
  G.ui.pointer = null;
  msg(kind === 'gas' ? 'Gas order sent to the gun crew. The shell will be prepared and fired after a delay; check the wind.' : 'Fire order sent. The gun crew is laying the piece and preparing the shell.');
  later(4 + rearDelay() * 2, 'gun', {
    shell: sh,
    message: kind === 'gas' ? 'The gas shell is away. Watch the wind and keep your men clear.' : 'The battery fires on the marked location.'
  });
  draw();
}

export function openMachineGunTarget(s) {
  if (s.role === 'assault' && !assaultInTrench(s)) return true;
  if (s.role !== 'raid') return false;
  if (s.side === 1) return enemyRaidVisible(s);
  const raid = G.raid;
  if (!raid || !raid.ids.includes(s.id)) return false;
  if (raid.spotted) return true;
  const flare = G.flare;
  if (!flare?.lit) return false;
  const p = posOf(s);
  return !!p && flareLightAt(p.x, p.y, flare);
}

export function machineGunMuzzle(t, index) {
  const gun = machineGunPosition(t, index);
  return {
    x: gun.x + gun.direction * 26,
    y: gun.y - 6
  };
}

export function attackStateText() {
  if (G.attackPending) {
    const order = G.pending.find(p => p.kind === 'assault'),
      left = order ? Math.max(0, Math.ceil(order.at - G.seconds)) : null;
    return left === null ? 'Attack under way · forming at the parapet' : `Attack under way · forming, ${left}s`;
  }
  for (const [side, a] of G.assault.entries()) {
    if (!a) continue;
    const who = side === 0 ? 'Your attack' : 'Enemy attack',
      phase = a.returning ? 'withdrawing' : a.engaged ? `fighting in ${tn(a.to)}` : 'crossing the open ground';
    return `${who} under way · ${phase}`;
  }
  return '';
}

export function reconSetupOverlay() {
  if (!G.ui.reconSetup) return '';
  const candidates = G.men.filter(x => x.alive && x.side === 0 && x.role === 'line' && !x.wounded),
    scout = byId(G.ui.reconSoldier),
    returnDay = G.dayCount + 3,
    blocked = !G.running || !scout || scout.wounded || scout.role !== 'line' || G.sides[0].rations < 2 || !!G.reconMission;
  return `<article class="recon-card"><small>OFFICERS’ TENT · PATROL ORDER</small><h2>Send on Recon</h2><p>Choose one fit soldier to observe enemy activity. They will be unavailable for duty until they return.</p><div class="recon-roster">${candidates.map(x => `<button data-act="reconSelect" data-arg="${x.id}" class="${x.id === G.ui.reconSoldier ? 'selected' : ''}">${label(x)} · ${TN[Math.max(0, x.t)]}</button>`).join('')}</div><div class="recon-preview"><b>Assigned soldier</b><span>${scout ? label(scout) : 'No soldier selected'}</span><b>Expected return</b><span>${campaignDate(returnDay).toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long'
  })} · dawn, in 3 days</span><b>Cost</b><span>2 rations · no ammunition</span></div><p class="recon-risk">The patrol may return with incomplete observations—or fail to return. Findings will remain estimates.</p><button data-act="reconConfirm" ${blocked ? 'disabled' : ''}>Confirm patrol</button></article>`;
}

export function ordersBriefingOverlay() {
  if (!G.ui.briefing) return '';
  return `<section class="orders-paper-screen"><article class="orders-paper"><small>BRITISH EXPEDITIONARY FORCE · FIELD DISPATCH</small><h2>ORDERS OF THE WEEK</h2><h3>Sector instructions · ${campaignDate().toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long'
  })}</h3><p class="dispatch-lede">Captain, these orders come from battalion headquarters. You must abide by them at all costs; our victory is on the line. The weekly casualty ceiling counts confirmed deaths; wounded or missing men do not count. Assault and casualty orders may demand different choices. The casualty ceiling counts confirmed deaths; wounded men do not count. Assault orders and casualty limits may demand different choices.</p>${G.tour ? tourOrdersMarkup() : ''}${weeklyOrdersMarkup()}<p class="dispatch-foot">Report conditions at the command tent. Delivery dates may change if routes are disrupted.</p><button data-act="briefingClose">ACKNOWLEDGE ORDERS</button></article></section>`;
}

export function trenchManagementOverlay() {
  if (!G.ui.trenchMenu) return '';
  const idx = Math.max(0, Math.min(G.F, G.ui.trenchPick || 0)),
    T = G.trenches[idx],
    level = T.upgrade || 0,
    crew = inT(idx, 0).filter(x => x.role === 'line' && !x.wounded),
    p = T.project,
    remaining = p ? Math.max(0, Math.ceil(p.endsAt - G.adminSeconds)) : 0,
    walking = p && G.adminSeconds < p.arrivesAt,
    arrival = walking ? Math.max(0, Math.ceil(p.arrivesAt - G.adminSeconds)) : 0,
    text = {
      repair: 'Restore up to 40 parapet condition.',
      upgrade: `Level ${Math.min(3, level + 1)}: ${Math.min(36, (level + 1) * 12)}% less shell damage.`,
      wire: 'Adds 50% wire in front of this trench. Wire slows an attacking wave and blunts it at the parapet. Front-line wiring parties only go out after dark.',
      dugout: 'Deep shelter. Halves shell casualties here; men tire more slowly and rest better.',
      op: 'Forward trench only. Gives earlier warning of an enemy assault. Can be destroyed by shellfire.',
      drain: 'A sump and channels. Rain fills this trench much more slowly and it dries nearly twice as fast. A waterlogged trench tires men, slows every move through it and, once flooded, crumbles.'
    };
  const cards = Object.keys(WORKS).map(type => {
    const W = WORKS[type],
      why = p ? `Work underway · ${remaining}s` : workBlock(type, idx);
    return `<article><h3>${W.name}</h3><p>${text[type]}<br><i>${W.men} fit soldiers · ${W.dur}s · ${W.ammo} work munitions${W.rations ? ` · ${W.rations} rations` : ''}</i></p><button data-act="trenchWork" data-arg="${type}" ${why ? 'disabled' : ''}>${why || 'Order work'}</button></article>`;
  }).join('');
  return `<article class="trench-manage-card"><small>FIELD ENGINEERS · COMPANY WORK ORDER</small><h2>TRENCH WORKS</h2><p>Pick one of your trenches. Work takes time, spends stores, and takes the working party out of the firing line.</p><div class="trench-pick-list">${Array.from({
    length: G.F + 1
  }, (_, i) => `<button data-act="trenchPick" data-arg="${i}" class="${idx === i ? 'selected' : ''}">${tn(i)}</button>`).join('')}</div><div class="trench-condition"><b>${tn(idx)}</b><span>Parapet ${Math.round(T.cond)}% · Upgrade ${level}/3 · Wire ${Math.round(T.wire || 0)}% · Water ${Math.round(T.water || 0)}% · Drainage ${T.drain ? 'yes' : 'no'} · Dugout ${T.dugout ? 'yes' : 'no'} · Observation post ${T.op ? 'yes' : 'no'} · ${crew.length} fit men here</span>${p ? `<strong>${walking ? `Working party walking to site · ${arrival}s until arrival` : `${WORKS[p.type].name} underway`} · ${remaining}s total remaining · ${p.workerIds.length} soldiers assigned.</strong>` : ''}</div><div class="trench-work-options">${cards}</div><footer>Stores: ${Math.floor(G.sides[0].ammo)} work munitions · ${mwRationNumber(G.sides[0].rations)} rations · ${isNight() ? 'it is dark' : 'it is daylight'}</footer></article>`;
}

export function finishTour() {
  if (!isScriptedCampaign()) return;
  closeCampaignWeek();
  const adv = G.F - 2,
    lost = G.campaignLosses,
    ground = adv > 0 ? `the line advanced by ${adv} trench${adv > 1 ? 'es' : ''}` : adv === 0 ? 'the line exactly where you found it' : `${-adv} trench${adv < -1 ? 'es' : ''} lost`,
    verdict = adv > 0 && lost <= 8 ? 'Battalion calls it a model tour.' : adv >= 0 ? lost <= 10 ? 'Battalion is satisfied: the sector held and the company is still a company.' : 'The sector held, but the cost has been noted.' : 'Battalion will want an explanation.';
  G.endTitle = 'RELIEVED';
  finish(`Relieved after ${TOUR_DAYS} days in the line. You hand over the sector with ${ground}. ${lost} men were killed and ${G.campaignArrivals} replacements joined; ${G.ordersDone} of ${G.ordersTotal} weekly orders were met. ${verdict}${TOUR_DAYS === 30 ? ' It is the first of July. As the company marches out, the guns to the south stop at half past seven and the infantry go over on the Somme.' : ''}`, adv >= 0);
}

export function campaignDate(day = G.dayCount) {
  const d = new Date(1916, 5, 1);
  d.setDate(d.getDate() + day - 1);
  return d;
}

export function weeklyOrdersMarkup() {
  const w = G.week;
  if (!w) return '';
  const mondayOffset = (campaignDate().getDay() + 6) % 7,
    monday = new Date(1916, 5, 1);
  monday.setDate(monday.getDate() + G.dayCount - 1 - mondayOffset);
  const cards = w.objectives.map(o => {
    let progress = '';
    if (o.type === 'casualties') progress = `Confirmed deaths this week: ${w.confirmedDeaths ?? w.casualties} / ${o.limit} maximum${w.confirmedDeaths === undefined ? ' · older save count may include missing men' : ''}`;else if (o.type === 'repulse') progress = `Enemy assaults stopped: ${Math.min(w.repelled, o.target)} / ${o.target}`;else if (o.type === 'capture') progress = `Assaults launched: ${w.attacks} · trench taken: ${G.F >= o.target ? 'yes' : 'no'}`;else if (o.type === 'hold') progress = `Days held: ${Math.min(w.holdDays, o.days || 7)} / ${o.days || 7}`;else if (['raid', 'raids', 'patrol'].includes(o.type)) progress = `Successful raids: ${Math.min(w.raids || 0, o.target)} / ${o.target}`;else if (o.type === 'upgrade') progress = `${TN[o.target]} upgrade level: ${G.trenches[o.target].upgrade || 0} / ${o.level}`;
    const status = o.status === 'complete' ? 'REWARDED' : o.status === 'failed' ? 'MISSED' : o.type === 'casualties' && w.casualties > o.limit ? 'LIMIT EXCEEDED' : 'IN PROGRESS';
    return `<article class="weekly-objective ${o.status}"><header><b>${o.title}</b><span>${status}</span></header><p>${o.detail}</p><div class="objective-progress">${progress}</div><div class="objective-reward"><small>REWARD</small><b>${o.rewardText}</b></div></article>`;
  }).join('');
  return `<section class="weekly-orders"><header><div><small>BATTALION ORDERS · WEEK OF</small><h3>${monday.toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'long'
  })}</h3></div><span>New orders every Monday</span></header><div class="weekly-objectives">${cards}</div></section>`;
}
// Captain-facing knowledge is separate from the simulation's private schedules.
// This state is part of G and therefore travels with campaign saves.

export function write_cannonAt(value) { return cannonAt = value; }
export function write_weeklyOrdersMarkup(value) { return weeklyOrdersMarkup = value; }
export function write_trenchManagementOverlay(value) { return trenchManagementOverlay = value; }
export function write_reconSetupOverlay(value) { return reconSetupOverlay = value; }

export function install_aiming_and_tour_end() {
  
}
