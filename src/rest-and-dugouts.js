// rest and dugouts. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { multiSelectHeld } from './settings.js';
import { CAP, NEW_GAME_OPTIONS, WORKS, XS, clamp, rnd } from './configuration.js';
import { SOLDIER_FRAME_METRICS } from './sprite-definitions.js';
import { tLen } from './terrain-art.js';
import { init, write_init } from './initial-state.js';
import { alive, byId, inT, isNight, label, linkState, msg, soldierMorale, tn, weight, write_weight } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { queueHospitalEvac, rotationPlan, routePoint, startRotation, write_startRotation } from './casualties-and-rotation.js';
import { ensureWaitingSpot, posOf, startMove, trenchRoutePoints, trenchXAt, workRoutePrefix, write_posOf, write_startMove } from './movement-and-work.js';
import { doAct, selectTroop, startTrenchWork, workBlock, write_doAct, write_startTrenchWork } from './orders.js';
import { tick, visibleCombatTarget, write_tick, write_visibleCombatTarget } from './simulation.js';
import { soldierPose, troopSvg, write_soldierPose, write_troopSvg } from './soldier-rendering.js';
import { mapSvg, write_mapSvg } from './trench-and-map-rendering.js';
import { companyMarkup, write_companyMarkup } from './captain-intelligence.js';
import { draw, updateScene, write_updateScene } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { deploymentAutoStep, deploymentOccupancy, write_deploymentAutoStep } from './deployment.js';
import { tourEscape, tourLoad, write_tourLoad } from './scripted-campaign-and-saves.js';
import { radialMarkup, write_radialMarkup } from './selection-orders.js';
import { mwMoodText } from './remarks-and-radio.js';

export let MW_REST, mwRestRole, mwRestReplaying, mwRestTickBase, mwRestInitBase, mwRestLoadBase, mwRestPosBase, mwRestPoseBase, mwRestWeightBase, mwRestTroopBase, mwRestSceneBase, mwRestMapBase, mwRestRadialBase, mwRestActBase, mwRestMoveBase, mwRestJournalBase, mwRestRotationBase, mwRestWorkBase, mwRestDeploymentBase, mwRestExtraActBase, mwRestVisibilityBase, mwRestSilentSelectBase, mwRestArtMapBase, mwHuddledPoseBase, mwDugoutRosterSceneBase;

export function mwRestInit() {
  if (!G) return;
  if (!G.restVersion) {
    for (const t of [0, 1, 4, 5]) G.trenches[t].dugout = true;
    G.restVersion = 1;
  }
  G.restOrders ||= [];
  G.restSerial ||= 0;
  for (const s of G.men) if (s.side === 0 && s.alive) {
    s.nextRestAt ??= G.seconds + 45 + s.id * 23 % 100;
    if (mwRestRole(s) && !s.rest) s.role = 'line';
  }
}

export function mwRestDanger(s) {
  if (s.t < 0 || s.t > G.F) return 'the position has fallen';
  const t = s.t,
    T = G.trenches[t],
    p = s.fixedSpot || {
      x: XS[t],
      y: 260
    };
  if (G.assault.some(a => a && !a.returning && (a.to === t || a.from === t))) return 'an assault';
  if (t === G.F && (G.standTo || G.attackPending)) return G.standTo ? 'stand-to' : 'the assault whistle';
  if (G.eraid?.spotted && G.eraid.to === t) return 'enemy raiders';
  if (T.supp > 0) return 'shellfire';
  if (G.gas.some(c => Math.abs(c.x - XS[t]) < 105)) return 'gas';
  if (G.shells.some(sh => Math.abs(sh.tx - XS[t]) < 70)) return 'incoming shellfire';
  if (G.bullets.some(b => Math.hypot((b.tx ?? b.x) - p.x, (b.ty ?? b.y) - p.y) < 95 || b.side === 0 && Math.hypot((b.originX ?? b.x) - p.x, (b.originY ?? b.y) - p.y) < 95)) return 'nearby gunfire';
  return '';
}

export function mwRestPath(s) {
  const home = ensureWaitingSpot(s),
    end = {
      x: trenchXAt(s.t, 333) - 17,
      y: 333
    };
  const pts = [{
    x: home.x,
    y: home.y
  }, ...trenchRoutePoints(s.t, home.y, 333), end];
  return pts.filter((p, i) => !i || Math.hypot(p.x - pts[i - 1].x, p.y - pts[i - 1].y) > .01);
}

export function mwBeginRest(s) {
  if (!ensureWaitingSpot(s)) {
    s.nextRestAt = G.seconds + 30;
    return false;
  }
  const shelter = !!G.trenches[s.t].dugout,
    deep = shelter && s.t < G.F,
    path = shelter ? mwRestPath(s) : null;
  s.idle = null;
  s.localWalk = null;
  s.walkTarget = null;
  s.rest = {
    phase: shelter ? 'in' : 'sleep',
    shelter,
    home: {
      ...s.fixedSpot
    },
    path,
    age: 0,
    duration: shelter ? Math.max(3, tLen(path) / 17) : 0,
    remaining: deep ? rnd(MW_REST.rearMin, MW_REST.rearMax) : rnd(MW_REST.frontMin, MW_REST.frontMax)
  };
  s.role = shelter ? 'restTravel' : 'sleep';
}

export function mwWakeSoldier(s, reason = 'an order', natural = false) {
  if (!s?.alive || !s.rest || s.rest.phase === 'waking' || s.rest.phase === 'out') return false;
  const r = s.rest;
  r.interruption = reason;
  r.wakeInside = r.shelter && r.phase === 'sleep';
  if (r.shelter) {
    const travelled = r.phase === 'in' ? tLen(r.path) * clamp(r.age / r.duration, 0, 1) : tLen(r.path);
    r.returnPath = workRoutePrefix(r.path, travelled).reverse();
    if (!r.returnPath.length) r.returnPath = [r.home];
  }
  r.phase = 'waking';
  r.age = 0;
  r.duration = natural ? 2 : r.shelter ? MW_REST.wakeDugout : MW_REST.wakeFront;
  s.role = 'waking';
  if (!natural) {
    s.fat = clamp(s.fat + 1);
    s.morale = clamp(soldierMorale(s) - .3);
  }
  return true;
}

export function mwRestDescription(s) {
  const r = s.rest;
  if (!r) return 'Awake and available';
  if (r.phase === 'in') return 'Walking to shared dugout';
  if (r.phase === 'out') return 'Returning to duty · ' + Math.ceil(Math.max(0, r.duration - r.age)) + 's walk';
  if (r.phase === 'waking') return 'Waking · ' + Math.ceil(Math.max(0, r.duration - r.age)) + 's' + (r.shelter ? ', then walking out' : '');
  return r.shelter ? 'Asleep inside the dugout' : 'Dozing in the exposed trench';
}

export function mwEndRest(s) {
  s.rest = null;
  s.role = 'line';
  s.nextRestAt = G.seconds + rnd(50, 130);
  s.idleNext = G.seconds + 20;
}

export function mwRestStep(dt) {
  mwRestInit();
  const alerts = new Map();
  for (const s of G.men) {
    if (!s.alive || s.side !== 0) continue;
    if (s.rest && !mwRestRole(s)) {
      s.rest = null;
      s.nextRestAt = G.seconds + 60;
      continue;
    }
    if (!s.rest) continue;
    if (s.wounded) {
      s.rest = null;
      s.role = 'line';
      queueHospitalEvac(s);
      continue;
    }
    const r = s.rest,
      danger = r.phase === 'sleep' || r.phase === 'in' ? mwRestDanger(s) : '';
    if (danger && mwWakeSoldier(s, danger)) {
      const key = s.t + ':' + danger;
      alerts.set(key, (alerts.get(key) || 0) + 1);
    }
    if (r.phase === 'sleep') {
      r.remaining -= dt;
      if (r.remaining <= 0) mwWakeSoldier(s, 'end of rest', true);
    } else {
      r.age = Math.min(r.duration, r.age + dt);
      if (r.age >= r.duration) {
        if (r.phase === 'in') {
          r.phase = 'sleep';
          s.role = 'sleep';
          r.age = 0;
        } else if (r.phase === 'waking' && r.shelter) {
          r.phase = 'out';
          s.role = 'restTravel';
          r.age = 0;
          r.duration = Math.max(2, tLen(r.returnPath) / 17);
        } else mwEndRest(s);
      }
    }
  }
  for (const [key, n] of alerts) {
    const [t, reason] = key.split(':');
    msg(`${n} resting ${n === 1 ? 'soldier wakes' : 'soldiers wake'} in ${tn(+t)}: ${reason}. They need a moment to get ready.`);
  }
  G.restChoiceClock = (G.restChoiceClock || 0) - dt;
  if (G.running && !G.result && !G.deploymentAuto && G.restChoiceClock <= 0) {
    G.restChoiceClock = 8;
    for (let t = 0; t <= G.F; t++) {
      const all = inT(t, 0).filter(s => !s.wounded),
        resting = all.filter(mwRestRole).length,
        front = t === G.F;
      const limit = Math.min(Math.max(0, all.length - (front ? 2 : 1)), front ? Math.max(1, Math.floor(all.length / 3)) : Math.ceil(all.length * .6));
      if (resting >= limit) continue;
      const candidates = all.filter(s => s.role === 'line' && !s.sleepOrder && !s.reconDuty && !s.localWalk && !s.resupplyTarget && !G.selection.includes(s.id) && G.seconds >= s.nextRestAt && !mwRestDanger(s) && (s.fat >= (front ? 20 : 12) || isNight())).sort((a, b) => b.fat - a.fat || a.id - b.id);
      for (const s of candidates.slice(0, Math.min(1, limit - resting))) mwBeginRest(s);
    }
  }
  mwRunRestOrders();
}

export function mwQueueRestOrder(action, arg, ids, kind = 'action') {
  const men = ids.map(byId).filter(s => s?.alive && s.side === 0),
    sleepers = men.filter(s => s.rest);
  if (!sleepers.length) return false;
  if (kind === 'move' || action === 'ordersDestination') {
    const from = men[0]?.t,
      to = Number(arg);
    if (!Number.isInteger(to) || Math.abs(to - from) !== 1 || to < 0 || to > G.F || linkState(Math.min(from, to)) === 'cut' || deploymentOccupancy(to) >= CAP) return false;
  }
  if (!G.running) {
    toast('Resume the line to wake the men and issue orders.');
    return true;
  }
  if (men.some(s => s.sleepOrder)) {
    toast('These men already have an order waiting for them to wake.');
    return true;
  }
  const id = ++G.restSerial;
  const context = JSON.parse(JSON.stringify({
    radial: G.ui.radial,
    ordersTab: G.ui.ordersTab,
    trenchPick: G.ui.trenchPick,
    rotationFrom: G.ui.rotationFrom,
    rotationTo: G.ui.rotationTo,
    reconSoldier: G.ui.reconSoldier
  }));
  G.restOrders.push({
    id,
    action,
    arg,
    kind,
    ids: men.map(s => s.id),
    trenches: men.map(s => s.t),
    context
  });
  for (const s of men) {
    s.sleepOrder = id;
    if (s.rest) mwWakeSoldier(s, 'the captain’s order');
  }
  msg(`Order held: ${sleepers.length} ${sleepers.length === 1 ? 'man is' : 'men are'} waking before ${action === 'ordersDestination' ? 'moving' : action === 'ordersAssaultConfirm' ? 'forming for the assault' : 'reporting for duty'}. No work or movement begins while they sleep.`);
  draw();
  return true;
}

export function mwRunRestOrders() {
  if (!G.running || G.result || !G.restOrders?.length) return;
  for (const order of G.restOrders.slice()) {
    const men = order.ids.map(byId),
      invalid = men.some((s, i) => !s?.alive || s.wounded || s.t !== order.trenches[i] || !s.rest && s.role !== 'line');
    if (!invalid && men.some(s => s.rest)) continue;
    G.restOrders = G.restOrders.filter(q => q.id !== order.id);
    for (const s of men) if (s) delete s.sleepOrder;
    if (invalid) {
      msg('An order awaiting sleepers was cancelled: a man was wounded, moved or reassigned.');
      continue;
    }
    const selected = G.selection.slice(),
      ui = {
        ...G.ui
      };
    G.selection = order.ids.slice();
    Object.assign(G.ui, order.context);
    mwRestReplaying = true;
    try {
      if (order.kind === 'work') startTrenchWork(order.arg);else if (order.kind === 'move') startMove(order.ids, order.trenches[0], order.arg, 0);else doAct(order.action, order.arg);
    } finally {
      mwRestReplaying = false;
      G.ui = ui;
      G.selection = selected.filter(id => byId(id)?.alive);
    }
    msg('The woken party is ready. Its requested order has been passed on.');
    draw();
  }
}

export function mwRestPaint() {
  for (const node of app.querySelectorAll('.troop[data-id]')) {
    const s = byId(+node.dataset.id),
      r = s?.rest;
    if (!s || s.side !== 0) continue;
    const hidden = r?.shelter && (r.phase === 'sleep' || r.phase === 'waking' && r.wakeInside),
      state = r?.phase || '';
    node.style.visibility = hidden ? 'hidden' : '';
    const cue = node.querySelector('.rest-cue');
    if (cue) {
      const text = r?.phase === 'sleep' ? 'z z' : r?.phase === 'waking' ? '…' : '';
      if (cue.textContent !== text) cue.textContent = text;
    }
    node.classList.toggle('resting-exposed', !!r && !r.shelter && state === 'sleep');
    const sprite = node.querySelector('.soldier-sprite');
    if (!sprite) continue;
    sprite.style.removeProperty('transform');
    const seated = r && !r.shelter && (state === 'sleep' || state === 'waking' && r.age < r.duration * .6);
    if (seated) {
      // Keep the saved billet and hit target fixed. Only the resting silhouette leans
      // against the parapet (+x, toward no man's land), following this section of wall.
      const home = r.home,
        slope = (trenchXAt(s.t, home.y + 1) - trenchXAt(s.t, home.y - 1)) / 2;
      const settle = state === 'sleep' ? 1 : 1 - clamp(r.age / (r.duration * .6), 0, 1);
      const angle = -Math.atan(slope) * 180 / Math.PI * settle,
        breath = .15 * Math.sin(G.seconds * .55 + s.id) * settle;
      sprite.setAttribute('transform', `rotate(${angle.toFixed(2)} 0 5) translate(${(2 * settle).toFixed(2)} ${breath.toFixed(2)})`);
    } else sprite.removeAttribute('transform');
  }
}

export function mwDugoutTransform(t) {
  const y = 333,
    x = trenchXAt(t, y),
    slope = (trenchXAt(t, y + 1) - trenchXAt(t, y - 1)) / 2;
  return `translate(${x.toFixed(2)} ${y}) rotate(${(-Math.atan(slope) * 180 / Math.PI).toFixed(2)}) scale(${t < 3 ? 1 : -1} 1) translate(-23 0)`;
}

export function mwDugoutTargets() {
  const contour = 'M-13 -13H5L10 -8V10L5 13V14H-10V13H-13Z';
  return G.trenches.map((T, t) => T.dugout && t <= G.F ? `<g id="dugout-target-${t}" class="dugout-hit${G.ui.radial?.type === 'dugout' && +G.ui.radial.arg === t ? ' selected' : ''}" data-act="sleepDugout" data-arg="${t}" transform="${mwDugoutTransform(t)}"><path class="dugout-hit-area" d="${contour}" fill="transparent" stroke="transparent" stroke-width="6"/><path class="dugout-selection-outline" d="${contour}" fill="none" pointer-events="none"/><title>${tn(t)} dugout · click to open or close the resting roster</title></g>` : '').join('');
}

export function mwDugoutPanel() {
  const t = +G.ui.radial.arg,
    men = inT(t, 0).filter(s => s.rest?.shelter);
  return `<section class="selection-panel rest-panel" aria-label="Dugout sleepers"><header><div><b>${tn(t)} · shared dugout</b><span>Low roof, damp boards and shared sleeping space.</span></div><button class="orders-close" data-act="ordersClose">ESC</button></header><p>Deeper rest reduces fatigue faster. Shelling, gas and alerts can still wake the men. Waking takes six seconds, followed by the walk back into the trench.</p>${men.length ? `<ul class="orders-report-list">${men.map(s => `<li><button data-act="sleepSelect" data-arg="${s.id}">${tourEscape(label(s))}</button> · ${mwRestDescription(s)} · fatigue ${Math.round(s.fat)}%</li>`).join('')}</ul><button data-act="sleepWakeAll" data-arg="${t}" ${G.running ? '' : 'disabled'}>Wake resting party</button>` : '<p>No soldiers are resting here. Off-duty riflemen use this shelter during lulls.</p>'}</section>`;
}

export function mwRestPoseDefs() {
  return `<symbol id="soldier-frame-blue-sleep" viewBox="-15 -17 27 31">
 <g filter="url(#soldier-colours)" shape-rendering="crispEdges" stroke-linejoin="bevel">
  <path d="M7 8H1L-4 10H-10V12H-5L0 14H6L9 12V9Z" fill="#333116" stroke="#25230e" stroke-width="1.2"/>
  <path d="M3 -8H7V-6H9V-2H10V5H9V10H5V12H0V10H-2V6H0V0H1V-6H3Z" fill="#494523" stroke="#25230e" stroke-width="1.2"/>
  <path d="M5 -6H8V-1H9V6H7V9H3V6H4Z" fill="#333116"/>
  <path d="M1 -5H4V-1H3V4H1V7H-1V3H0Z" fill="#625b31"/>
  <path d="M1 4H5V7H1ZM6 3H8V7H6Z" fill="#5d5630"/>
  <path d="M5 8L-1 0H-5L-7 3-3 6 1 12H5Z" fill="#494523" stroke="#25230e" stroke-width="1.2"/>
  <path d="M-5 0L-8 3-10 8-13 10-12 13-8 11-4 6-2 3Z" fill="#494523" stroke="#25230e" stroke-width="1.2"/>
  <path d="M-5 2L-7 5-8 8M-2 3L2 9" fill="none" stroke="#625b31" stroke-width="1.5"/>
  <path d="M-13 9H-10V12L-12 13H-15V11H-14ZM-10 10H-7V13H-12V12Z" fill="#25230e"/>
  <path d="M2 -6H5V-3L1 0-4 2H-7V-1L-2 -3Z" fill="#494523" stroke="#25230e" stroke-width="1.2"/>
  <path d="M1 -4L-2 -2-5 -1" fill="none" stroke="#625b31" stroke-width="1.6"/>
  <path d="M-7 -1H-4V2H-8V0Z" fill="#d6c992"/>
  <path d="M8 -2H10V4L11 9H8L7 4Z" fill="#333116" stroke="#25230e" stroke-width="1"/>
  <path d="M8 9H11V11H8Z" fill="#d6c992"/>
 </g>
 <g transform="rotate(-10 5 -7) translate(10 -16) scale(-.105 .105)"><svg width="105" height="82" viewBox="592 75 105 82" overflow="hidden"><use href="#soldier-sheet-blue"/></svg></g>
 </symbol>`;
}

// Keep every battlefield orders panel clear of dugout hit areas. Tall soldier,
// trench and equipment panels used to cover the entrances after another object
// was selected, leaving no way to reopen the dugout.
export function mwPlaceDugoutRoster() {
  const panel = app.querySelector('.mapwrap > .selection-panel'),
    wrap = app.querySelector('.mapwrap');
  if (!panel || !wrap) return;
  const targets = [...app.querySelectorAll('.dugout-hit')];
  if (!targets.length) return;
  const w = wrap.getBoundingClientRect(),
    rs = targets.map(n => n.getBoundingClientRect());
  const overlap = rect => rs.reduce((sum, r) => {
    const left = Math.max(rect.left, r.left - 8),
      right = Math.min(rect.right, r.right + 8),
      top = Math.max(rect.top, r.top - 8),
      bottom = Math.min(rect.bottom, r.bottom + 8);
    return sum + (right > left && bottom > top ? (right - left) * (bottom - top) : 0);
  }, 0);
  const current = panel.getBoundingClientRect();
  if (!overlap(current)) return;
  const candidates = ['top', 'bottom'].map(side => {
    panel.style.top = side === 'top' ? '14px' : 'auto';
    panel.style.bottom = side === 'bottom' ? '14px' : 'auto';
    const rect = panel.getBoundingClientRect();
    return {
      side,
      score: overlap(rect),
      rect
    };
  });
  const best = candidates.sort((a, b) => a.score - b.score)[0];
  panel.style.top = best.side === 'top' ? '14px' : 'auto';
  panel.style.bottom = best.side === 'bottom' ? '14px' : 'auto';
  // At very short window heights neither side may have enough room. Keep the
  // nearest usable edge and cap the panel before it can cover an entrance.
  if (best.score) {
    const nearest = rs.reduce((n, r) => Math.min(n, Math.abs((best.side === 'top' ? w.top : w.bottom) - (best.side === 'top' ? r.top : r.bottom))), Infinity);
    panel.style.maxHeight = Math.max(80, Math.floor(Math.min(420, w.height * .54, nearest - 24))) + 'px';
  }
}


export function install_rest_and_dugouts() {
  MW_REST = {
    frontMin: 20,
    frontMax: 42,
    rearMin: 100,
    rearMax: 180,
    wakeFront: 4,
    wakeDugout: 6
  };
  mwRestRole = s => !!s && ['sleep', 'waking', 'restTravel'].includes(s.role);
  mwRestReplaying = false;
  mwRestTickBase = tick;
  write_tick(function (dt) {
    mwRestStep(dt);
    mwRestTickBase(dt);
  });
  mwRestInitBase = init;
  write_init(function (options = NEW_GAME_OPTIONS) {
    const value = mwRestInitBase(options);
    mwRestInit();
    draw();
    return value;
  });
  mwRestLoadBase = tourLoad;
  write_tourLoad(function () {
    const value = mwRestLoadBase();
    mwRestInit();
    draw();
    return value;
  });
  mwRestPosBase = posOf;
  write_posOf(function (s, R) {
    const r = s.rest;
    if (r && mwRestRole(s)) {
      if (r.shelter) {
        const path = r.phase === 'out' ? r.returnPath : r.phase === 'waking' ? r.returnPath : r.path;
        const p = r.phase === 'waking' ? 0 : r.phase === 'sleep' ? 1 : clamp(r.age / r.duration, 0, 1);
        return {
          ...routePoint(path, p),
          walk: r.phase === 'in' || r.phase === 'out',
          flip: r.phase === 'out'
        };
      }
      return {
        ...r.home,
        walk: false,
        flip: false
      };
    }
    return mwRestPosBase(s, R);
  });
  mwRestPoseBase = soldierPose;
  write_soldierPose(function (s, p) {
    const r = s.rest;
    if (r && mwRestRole(s)) return r.phase === 'sleep' ? 'prone' : r.phase === 'waking' ? r.age < r.duration * .6 ? 'ready' : 'stand' : p?.walk ? 'walk' : 'stand';
    return mwRestPoseBase(s, p);
  });
  mwRestWeightBase = weight;
  write_weight(function (s) {
    return mwRestRole(s) ? 0 : mwRestWeightBase(s);
  });
  mwRestTroopBase = troopSvg;
  write_troopSvg(function (s) {
    let html = mwRestTroopBase(s);
    if (s.side === 0) html = html.replace('<rect class="troop-hit"', `<text class="rest-cue" x="-7" y="-20" pointer-events="none"></text><rect class="troop-hit"`);
    return html;
  });
  mwRestSceneBase = updateScene;
  write_updateScene(function () {
    mwRestSceneBase();
    mwRestPaint();
  });
  mwRestMapBase = mapSvg;
  write_mapSvg(function () {
    const markup = mwRestMapBase(),
      end = markup.lastIndexOf('</svg>');
    return end < 0 ? markup : markup.slice(0, end) + mwDugoutTargets() + markup.slice(end);
  });
  mwRestRadialBase = radialMarkup;
  write_radialMarkup(function () {
    if (G.ui.radial?.type === 'dugout') return mwDugoutPanel();
    let html = mwRestRadialBase();
    if (!html) return html;
    const men = G.selection.map(byId).filter(s => s?.alive && s.rest),
      waiting = G.selection.map(byId).find(s => s?.sleepOrder);
    if (men.length || waiting) {
      const text = men.map(s => `${tourEscape(label(s))}: ${mwRestDescription(s)}`).join('<br>');
      const note = `<aside class="rest-order-note"><p>${text || 'The party is waiting to carry out its order.'}</p>${waiting ? '<p>Order queued · it will be checked again when the men are awake.</p><button data-act="sleepCancelOrder" data-arg="' + waiting.sleepOrder + '">Cancel waiting order</button>' : '<p>Movement and reassignment requests will wake these men first.</p><button data-act="sleepWake" ' + (G.running ? '' : 'disabled') + '>Wake selected men</button>'}</aside>`;
      html = html.replace('</header>', '</header>' + note);
    }
    return html;
  });
  mwRestActBase = doAct;
  write_doAct(function (action, arg, event) {
    if (!G) return;
    if (action === 'sleepDugout') {
      const same = G.ui.radial?.type === 'dugout' && +G.ui.radial.arg === +arg;
      G.selection = [];
      G.ui.radial = same ? null : {
        type: 'dugout',
        arg: +arg
      };
      G.ui.ordersTab = null;
      draw();
      return;
    }
    if (action === 'sleepSelect') {
      const s = byId(+arg);
      if (s?.alive) {
        G.selection = [s.id];
        G.ui.radial = {
          type: 'troop',
          arg: s.id
        };
        G.ui.ordersTab = null;
        draw();
      }
      return;
    }
    if (action === 'sleepWake' || action === 'sleepWakeAll') {
      if (!G.running) {
        toast('Resume the line to wake the men.');
        return;
      }
      const men = action === 'sleepWakeAll' ? inT(+arg, 0) : G.selection.map(byId);
      let n = 0;
      for (const s of men) if (mwWakeSoldier(s, 'the captain’s call')) n++;
      if (n) msg(`${n} resting ${n === 1 ? 'soldier is' : 'soldiers are'} waking. They will be available after standing up and leaving shelter.`);
      draw();
      return;
    }
    if (action === 'sleepCancelOrder') {
      const id = +arg;
      G.restOrders = G.restOrders.filter(q => q.id !== id);
      for (const s of G.men) if (s.sleepOrder === id) delete s.sleepOrder;
      msg('The order awaiting sleepers has been cancelled. Men already woken return to their billets.');
      draw();
      return;
    }
    const selectedActions = ['ordersDestination', 'ordersAssaultConfirm', 'raidGo', 'mg', 'attack', 'stretcher', 'parapet', 'linkRear', 'linkFwd', 'fwd', 'back', 'line'];
    if (!mwRestReplaying && selectedActions.includes(action) && mwQueueRestOrder(action, arg, G.selection.slice())) return;
    return mwRestActBase(action, arg, event);
  });
  mwRestMoveBase = startMove;
  write_startMove(function (ids, from, to, side) {
    if (side === 0 && !mwRestReplaying && mwQueueRestOrder('move', to, ids, 'move')) return 0;
    return mwRestMoveBase(ids, from, to, side);
  });
  mwRestJournalBase = companyMarkup;
  write_companyMarkup(function () {
    let html = mwRestJournalBase();
    if (!html) return html;
    const rest = alive(0).filter(s => s.rest),
      sleeping = rest.filter(s => s.rest.phase === 'sleep'),
      front = sleeping.filter(s => !s.rest.shelter),
      rear = sleeping.filter(s => s.rest.shelter),
      note = `<p class="journal-rest-note"><b>Sleep & watch</b> · ${front.length} dozing in exposed trenches · ${rear.length} asleep in dugouts · ${rest.length - sleeping.length} waking or walking to / from shelter. Watchmen and gun crews remain on duty. Click a dugout to inspect or wake its occupants.</p>`;
    return html.replace('<section class="casualty-register">', note + '<section class="casualty-register">');
  });
  for (const lesson of TUTORIAL_LESSONS) if (lesson.id === 'routine') lesson.text += ' Tired riflemen sleep in turns. Front-line sleep is brief and exposed; rear dugouts allow deeper rest. Click a dugout for its roster. An order to a sleeping man waits while he wakes and walks out; alerts interrupt sleep.';
  mwRestRotationBase = startRotation;
  write_startRotation(function () {
    if (!mwRestReplaying) {
      const plan = rotationPlan();
      if (plan.pairs.length && mwQueueRestOrder('rotationConfirm', '', plan.pairs.flatMap(p => [p.out.id, p.incoming.id]))) return;
    }
    return mwRestRotationBase();
  });
  mwRestWorkBase = startTrenchWork;
  write_startTrenchWork(function (type) {
    if (!mwRestReplaying && WORKS[type]) {
      const t = clamp(G.ui.trenchPick || 0, 0, G.F),
        need = WORKS[type].men,
        awake = inT(t, 0).filter(s => s.role === 'line' && !s.wounded);
      const sleeping = inT(t, 0).filter(s => mwRestRole(s) && !s.wounded),
        crew = [...awake, ...sleeping].slice(0, need);
      if (!workBlock(type, t) && crew.length === need && mwQueueRestOrder('trenchWork', type, crew.map(s => s.id), 'work')) return;
    }
    return mwRestWorkBase(type);
  });
  mwRestDeploymentBase = deploymentAutoStep;
  write_deploymentAutoStep(function () {
    if (G.deploymentAuto && alive(0).some(s => s.rest)) {
      if (G.assault.some(Boolean) || G.attackPending || G.raid) {
        G.deploymentAuto = false;
        G.deploymentMessage = 'Reorganisation stopped because fighting began.';
        return;
      }
      G.deploymentMessage = 'Formation ordered. Waiting for resting riflemen to wake and leave shelter before transfers begin.';
      return;
    }
    return mwRestDeploymentBase();
  });
  mwRestExtraActBase = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'reconConfirm' && !mwRestReplaying && mwQueueRestOrder(action, arg, [+G.ui.reconSoldier])) return;
    const result = mwRestExtraActBase(action, arg, event);
    if (['deploymentStrategy', 'deploymentTarget'].includes(action) && G.deploymentAuto) {
      let n = 0;
      for (const s of alive(0)) if (mwWakeSoldier(s, 'the deployment order')) n++;
      if (n) {
        G.deploymentMessage = `Formation ordered: ${n} resting men are waking first.`;
        msg(G.deploymentMessage);
        draw();
      }
    }
    return result;
  });
  mwRestVisibilityBase = visibleCombatTarget;
  write_visibleCombatTarget(function (side, target) {
    if (target?.rest?.shelter && (target.rest.phase === 'sleep' || target.rest.phase === 'waking' && target.rest.wakeInside)) return false;
    return mwRestVisibilityBase(side, target);
  });
  mwRestSilentSelectBase = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'sel' && byId(+arg)?.rest) {
      mwMoodText.note = null;
      selectTroop(+arg, multiSelectHeld(event));
      if (G.selection.includes(+arg)) {
        G.ui.radial = {
          type: 'troop',
          arg: +arg
        };
        G.ui.ordersTab = null;
      } else G.ui.radial = null;
      draw();
      return;
    }
    return mwRestSilentSelectBase(action, arg, event);
  });
  // Seated against the parapet: dropped head, one raised knee, an arm resting on it.
  // The original walking-frame helmet is reused without its rifle or standing legs.
  SOLDIER_FRAME_METRICS['blue-sleep'] = {
    x: -15,
    y: -17,
    width: 27,
    height: 31
  };
  mwRestArtMapBase = mapSvg;
  write_mapSvg(function () {
    return mwRestArtMapBase().replace('</defs>', mwRestPoseDefs() + '</defs>');
  });
  mwHuddledPoseBase = soldierPose;
  write_soldierPose(function (s, p) {
    const r = s.rest;
    if (s.side === 0 && r && (s.role === 'sleep' && r.phase === 'sleep' || !r.shelter && s.role === 'waking' && r.age < r.duration * .6)) return 'sleep';
    return mwHuddledPoseBase(s, p);
  });
  
  // Keep every battlefield orders panel clear of dugout hit areas. Tall soldier,
  // trench and equipment panels used to cover the entrances after another object
  // was selected, leaving no way to reopen the dugout.
  mwDugoutRosterSceneBase = updateScene;
  write_updateScene(function () {
    mwDugoutRosterSceneBase();
    mwPlaceDugoutRoster();
  });
  
  // Battalion support: trust, recorded negotiations and the existing dawn deliveries.
}
