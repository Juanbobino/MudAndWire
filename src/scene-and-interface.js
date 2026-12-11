import { battlefieldScene, battlefieldViewBox, battlefieldBoxString } from './battlefield-camera.js';
// scene and interface. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { RAIDS, UNIT_SCALE, XS, clamp, newGameSetupMarkup, pauseMenuMarkup } from './configuration.js';
import { alive, byId, isRain, nightStrength, nightTone } from './supplies-and-calendar.js';
import { unitColourTransfer } from './lighting-and-lifecycle.js';
import { posOf, rows, trenchXAt, write_standingCache } from './movement-and-work.js';
import { doAct, sel } from './orders.js';
import { raidDebriefMarkup } from './friendly-raids.js';
import { soldierGait, updateSoldierPose, updateWalker } from './soldier-rendering.js';
import { battlefieldFraming, mapSvg, syncCommunicationVisuals } from './trench-and-map-rendering.js';
import { cannonAt, ordersBriefingOverlay, screenToMap } from './aiming-and-tour-end.js';
import { companyMarkup, syncProjectileVisuals } from './captain-intelligence.js';
import { hasBattlefieldPanel, radialMarkup } from './selection-orders.js';
import { commandMenuMarkup } from './company-journal.js';
import { syncOrdnanceVisuals } from './ordnance-effects.js';
import { mwClosingMarkup } from './service-record-and-closing.js';
import { supportNegotiationMarkup } from './support-negotiations.js';

export let uiRenderDepth, uiExtrasSeen, updateBattleScene, mwMapPan, endMapPan, resizeFrame;

export function mwSetAttr(node, name, value) {
  value = String(value);
  if (node.getAttribute(name) !== value) node.setAttribute(name, value);
}

export function updateScene() {
  if (!G) return;
  write_standingCache(null);
  syncCommunicationVisuals();
  for (const [id, kind] of [['unit-colours', 'equipment'], ['soldier-colours', 'soldier']]) {
    const channels = unitColourTransfer(kind);
    document.querySelectorAll('#' + id + ' feComponentTransfer > *').forEach((node, i) => {
      mwSetAttr(node, 'slope', channels[i].slope);
      mwSetAttr(node, 'intercept', channels[i].intercept);
    });
  }
  const fog = document.querySelector('.fog-layer');
  if (fog) mwSetAttr(fog, 'opacity', ((G.fog || 0) * .45).toFixed(3));
  {
    const tone = nightTone();
    for (const [c, k] of [['night-tint', 'units'], ['night-ground', 'ground']]) {
      const n = document.querySelector('.' + c);
      if (n) {
        mwSetAttr(n, 'opacity', tone.o.toFixed(3));
        mwSetAttr(n, 'fill', tone[k]);
      }
    }
  }
  {
    const lo = Math.min(1, nightStrength() / .68);
    document.querySelectorAll('.lamp-glow').forEach(n => mwSetAttr(n, 'opacity', (lo * (+n.dataset.base || 1)).toFixed(3)));
    document.querySelectorAll('.lamp-body').forEach(n => mwSetAttr(n, 'opacity', lo.toFixed(3)));
  }
  const R = rows();
  document.querySelectorAll('.troop').forEach(node => {
    const s = byId(Number(node.dataset.id));
    if (!s || !s.alive) {
      node.setAttribute('display', 'none');
      return;
    }
    const p = posOf(s, R),
      gait = soldierGait(s, p),
      face = gait.face;
    node.classList.toggle('walking', gait.moving);
    if (gait.moving) updateWalker(node, s, gait);
    node.classList.toggle('taking-cover', !!p.cover);
    updateSoldierPose(node, s, p);
    node.setAttribute('transform', `translate(${p.x.toFixed(1)} ${p.y.toFixed(1)})`);
    const f = node.querySelector('.flipper');
    if (f) f.setAttribute('transform', `scale(${face * UNIT_SCALE} ${UNIT_SCALE})`);
  });
  syncProjectileVisuals();
  syncOrdnanceVisuals();
  const legacyBlasts = G.blasts.filter(b => !b.payload);
  document.querySelectorAll('.blast').forEach((n, i) => {
    if (legacyBlasts[i]) n.setAttribute('r', 12 + legacyBlasts[i].age * 65);
  });
}
// Keep menu nodes alive through live battlefield refreshes. Native scrolling,
// focus and scrollbar drags must not be restarted by a simulation redraw.

export function uiNodeKey(node) {
  if (node.nodeType !== 1) return null;
  if (node.dataset.uiExtra) return 'extra:' + node.dataset.uiExtra;
  if (node.id) return 'id:' + node.id;
  for (const [action, arg] of [['data-act', 'data-arg'], ['data-settings-action', 'data-settings-arg'], ['data-setting-value', '']]) {
    if (node.hasAttribute(action)) return node.localName + ':' + action + ':' + node.getAttribute(action) + ':' + (arg ? node.getAttribute(arg) || '' : '');
  }
  const cls = node.getAttribute('class')?.split(/\s+/)[0];
  return cls ? node.localName + ':' + cls : null;
}
// Perf: patch the live battlefield SVG to match fresh markup instead of swapping it out.
// Unchanged nodes (ground filters, sprites, trenches) are kept, so the browser does not
// re-run their SVG filters or restart their animations on every redraw.

// Perf: patch the live battlefield SVG to match fresh markup instead of swapping it out.
// Unchanged nodes (ground filters, sprites, trenches) are kept, so the browser does not
// re-run their SVG filters or restart their animations on every redraw.
export function mwSvgKey(node) {
  if (node.nodeType !== 1) return '#' + node.nodeType;
  return node.localName + '|' + (node.getAttribute('class') || '') + '|' + (node.id || node.getAttribute('data-id') || '');
}

export function mwSyncSvgTree(cur, next) {
  // Preserve the cached relief bitmap across UI redraws.
  if (cur.nodeType === 1 && cur.matches('.depth-viewport')) return cur;
  if (cur.nodeType !== next.nodeType || cur.nodeName !== next.nodeName) {
    cur.replaceWith(next);
    return next;
  }
  if (cur.nodeType !== 1) {
    if (cur.nodeValue !== next.nodeValue) cur.nodeValue = next.nodeValue;
    return cur;
  }
  if (cur.isEqualNode(next)) return cur;
  // One-shot CSS animations must replay for a new hit.
  if (cur.classList.contains('impact')) {
    cur.replaceWith(next);
    return next;
  }
  for (const attr of [...cur.attributes]) if (!next.hasAttribute(attr.name)) cur.removeAttribute(attr.name);
  for (const attr of [...next.attributes]) if (cur.getAttribute(attr.name) !== attr.value) cur.setAttribute(attr.name, attr.value);
  const pools = new Map();
  for (const node of cur.childNodes) {
    const k = mwSvgKey(node);
    if (!pools.has(k)) pools.set(k, []);
    pools.get(k).push(node);
  }
  const used = new Set();
  let ref = cur.firstChild;
  for (const child of [...next.childNodes]) {
    const pool = pools.get(mwSvgKey(child));
    let match = null;
    while (pool && pool.length) {
      const c = pool.shift();
      if (!used.has(c)) {
        match = c;
        break;
      }
    }
    let node;
    if (match) {
      used.add(match);
      const wasRef = match === ref;
      node = mwSyncSvgTree(match, child);
      if (wasRef) ref = node;
    } else node = child;
    if (node === ref) ref = ref.nextSibling;else cur.insertBefore(node, ref);
  }
  while (ref) {
    const gone = ref;
    ref = ref.nextSibling;
    gone.remove();
  }
  return cur;
}

export function syncUiChildren(parent, fresh) {
  const previous = [...parent.childNodes],
    used = new Set(),
    keyed = new Map();
  for (const node of previous) {
    const key = uiNodeKey(node);
    if (key) {
      if (!keyed.has(key)) keyed.set(key, []);
      keyed.get(key).push(node);
    }
  }
  let cursor = parent.firstChild;
  for (const next of [...fresh.childNodes]) {
    const key = uiNodeKey(next);
    let current = key ? keyed.get(key)?.find(node => !used.has(node)) : previous.find(node => !used.has(node) && !uiNodeKey(node) && node.nodeType === next.nodeType && node.nodeName === next.nodeName);
    if (current && current.nodeName !== next.nodeName) current = null;
    if (current) {
      used.add(current);
      const previousNode = current;
      current = syncUiNode(current, next) || current;
      if (cursor === previousNode) cursor = current;
    } else current = next;
    if (current === cursor) cursor = cursor.nextSibling;else parent.insertBefore(current, cursor);
  }
  for (const node of previous) if (!used.has(node) && !node.dataset?.uiExtra) node.remove();
}

export function syncUiNode(current, next) {
  if (current.isEqualNode(next)) return;
  if (current.nodeType !== 1) {
    if (current.nodeValue !== next.nodeValue) current.nodeValue = next.nodeValue;
    return;
  }
  // The battlefield still rebuilds its SVG; only menus need persistent DOM.
  if (current.matches('svg.map')) {
    return mwSyncSvgTree(current, next);
  }
  const top = current.scrollTop,
    left = current.scrollLeft,
    viewChanged = current.getAttribute('data-ui-view') !== next.getAttribute('data-ui-view');
  for (const attr of [...current.attributes]) if (!next.hasAttribute(attr.name)) current.removeAttribute(attr.name);
  for (const attr of [...next.attributes]) if (current.getAttribute(attr.name) !== attr.value) current.setAttribute(attr.name, attr.value);
  syncUiChildren(current, next);
  if (current instanceof HTMLInputElement) {
    current.checked = next.checked;
    if (document.activeElement !== current && current.value !== next.value) current.value = next.value;
  }
  if (current instanceof HTMLSelectElement && current.value !== next.value) current.value = next.value;
  if (viewChanged) {
    current.scrollTop = 0;
    current.scrollLeft = 0;
  } else {
    if (current.scrollTop !== top) current.scrollTop = top;
    if (current.scrollLeft !== left) current.scrollLeft = left;
  }
}

export function renderBattleApp(markup) {
  const previousPage = app.querySelector('.command-menu')?.dataset.page;
  const template = document.createElement('template');
  template.innerHTML = markup;
  syncUiChildren(app, template.content);
  const menu = app.querySelector('.command-menu');
  if (menu && menu.dataset.page !== previousPage) menu.querySelector('[aria-current="page"]')?.focus({
    preventScroll: true
  });
}

export function renderUiExtra(key, markup, parent = app) {
  if (!parent || !markup) return null;
  uiExtrasSeen.add(key);
  const template = document.createElement('template');
  template.innerHTML = markup;
  const next = template.content.firstElementChild;
  if (!next) return null;
  next.dataset.uiExtra = key;
  const current = [...parent.children].find(node => node.dataset.uiExtra === key);
  if (current) {
    syncUiNode(current, next);
    return current;
  }
  parent.appendChild(next);
  return next;
}
// Keep the saved menu flag and existing key binding compatible with older campaigns.

// Keep the saved menu flag and existing key binding compatible with older campaigns.
export function gameSpeedMarkup() {
  if (!G.ui.watch) return '';
  const locked = !!(G.assault[0] || G.assault[1] || G.raid || G.attackPending),
    speed = G.timeSpeed || 1;
  return `<section class="speed-menu" role="dialog" aria-label="Game speed"><header><b>Game speed <span>×${speed}</span></b><button class="speed-close" data-act="watchToggle" aria-label="Close game speed">ESC</button></header><div class="speed-options" role="group" aria-label="Simulation speed">${[1, 2, 4, 8].map(v => `<button data-act="timeSpeed" data-arg="${v}" aria-pressed="${speed === v}" class="${speed === v ? 'selected' : ''}" ${locked ? 'disabled' : ''}>×${v}</button>`).join('')}</div><small>${locked ? 'Fighting in progress · speed held at ×1' : 'Attacks automatically return to ×1.'}</small></section>`;
}

export function draw() {
  if (!G) return;
  write_standingCache(null);
  const s = G.sides[0],
    men = alive(0),
    fit = men.filter(x => !x.wounded).length,
    wounded = men.length - fit,
    on = G.running;
  const hint = G.ui.aiming ? `<div class="aim-hint">${G.ui.aiming === 'shell' ? 'Click the battlefield to place the shell' : G.ui.aiming === 'gas' ? 'Click the battlefield to place the gas shell' : G.ui.aiming === 'smoke' ? 'Click the battlefield to place the smoke screen' : 'Click an enemy position for machine-gun fire'} · <button data-act="aimCancel">Cancel</button></div>` : '';
  const S = sel();
  const lyingOut = men.filter(x => x.role === 'down').length,
    calm = !(G.assault[0] || G.assault[1] || G.raid || G.attackPending || G.rescues.length);
  const landed = `<div class="battle-hud journal-hint"><span>Tab · Company Journal</span></div>`;
  const R = G.raid,
    raidHud = R ? `<div class="aim-hint raid-hud"><b>NIGHT RAID</b> · ${RAIDS[R.obj]} · ${R.spotted ? 'spotted · running home' : R.phase === 'out' ? 'approaching enemy wire' : R.phase === 'work' ? `working · ${Math.ceil(Math.max(0, 15 - R.work))}s remaining` : 'returning to own trench'}${R.done ? ' · TASK COMPLETE' : ''}${R.frozen ? ' · <b>gone to ground</b>' : ''} · enemy alert ${Math.round(R.alert)}% <span class="alertbar"><i style="width:${Math.round(R.alert)}%"></i></span>${G.flare ? ` <b class="flarewarn">${G.flare.lit ? 'FLARE UP' : 'FLARE RISING'}</b>` : ''} <button data-act="raidFreeze" ${R.fast ? 'disabled' : ''}>${R.frozen ? 'Move on' : 'Go to ground'} · Space</button> <button data-act="raidAbort" ${R.phase === 'back' ? 'disabled' : ''}>Abort</button></div>` : '';
  const speedPanel = gameSpeedMarkup();
  renderBattleApp(`<header class="head"><div class="live">● ${on ? 'LIVE BATTLE' : 'PAUSED'}${G.assault[0] || G.assault[1] ? ' · ASSAULT IN PROGRESS' : ''} · ${isRain() ? 'HEAVY RAIN' : (G.fog || 0) > .2 ? 'MIST' : 'CLEAR'}${G.standTo ? ' · STAND-TO' : ''}</div><button class="order" data-act="${on ? 'pause' : 'start'}">${on ? 'Pause' : 'Resume'}</button></header><div class="layout"><main class="mapwrap ${G.ui.aiming ? 'aim-cursor' : ''}">${battlefieldScene(mapSvg())}<div class="toast"></div>${hint}${raidHud}${radialMarkup()}${landed}${speedPanel}</main></div>${companyMarkup()}${ordersBriefingOverlay()}${commandMenuMarkup()}${supportNegotiationMarkup()}${raidDebriefMarkup()}${G.result && !on ? mwClosingMarkup() : ''}${!on && !G.result && !G.started && !G.seconds ? newGameSetupMarkup() : ''}${pauseMenuMarkup()}`);
  updateScene();
}

export function write_draw(value) { return draw = value; }
export function write_updateScene(value) { return updateScene = value; }
export function write_renderBattleApp(value) { return renderBattleApp = value; }
export function update_uiRenderDepth(delta, postfix) { const previous = uiRenderDepth; uiRenderDepth += delta; return postfix ? previous : uiRenderDepth; }

export function install_scene_and_interface() {
  uiRenderDepth = 0;
  uiExtrasSeen = new Set();
  updateBattleScene = updateScene;
  updateScene = function () {
    updateBattleScene();
    const map = document.querySelector('.mapwrap');
    if (map) {
      let t = map.querySelector('.battle-event');
      if (!t) {
        t = document.createElement('div');
        t.className = 'battle-event';
        map.appendChild(t);
      }
      t.textContent = G.feed[0] || 'Select soldiers or a battlefield position to issue orders.';
    }
  };
  mwMapPan = null;
  app.addEventListener('pointerdown', ev => {
    const svg = ev.target.closest?.('svg.map');
    if (!G || !svg || G.ui.aiming || G.ui.ordersTab === 'move' || window.innerWidth / Math.max(1, window.innerHeight) >= 1.12 || ev.target.closest?.('[data-act],.troop,.rear-object,.selection-panel')) return;
    const bounds = battlefieldFraming(),
      rect = svg.getBoundingClientRect();
    mwMapPan = {
      id: ev.pointerId,
      x: ev.clientX,
      center: Number.isFinite(G.cameraX) ? G.cameraX : XS[Math.max(0, G.F || 0)],
      scale: battlefieldViewBox(bounds).w / Math.max(1, rect.width),
      svg
    };
    svg.setPointerCapture?.(ev.pointerId);
    ev.preventDefault();
    ev.stopImmediatePropagation();
  }, true);
  app.addEventListener('pointermove', ev => {
    if (!mwMapPan || ev.pointerId !== mwMapPan.id) return;
    const b = battlefieldFraming(),
      min = -150 + b.w / 2,
      max = 1000 - b.w / 2;
    G.cameraX = clamp(mwMapPan.center - (ev.clientX - mwMapPan.x) * mwMapPan.scale, min, max);
    mwMapPan.svg.setAttribute('viewBox', battlefieldBoxString(battlefieldViewBox(battlefieldFraming())));
    ev.preventDefault();
  }, true);
  endMapPan = ev => {
    if (mwMapPan && ev.pointerId === mwMapPan.id) mwMapPan = null;
  };
  app.addEventListener('pointerup', endMapPan, true);
  app.addEventListener('pointercancel', endMapPan, true);
  app.addEventListener('pointerdown', ev => {
    if (!G) return;
    const el = ev.target.closest && ev.target.closest('[data-act]');
    if (G.ui.aiming && (!el || !['aimCancel', 'pause', 'start'].includes(el.dataset.act))) {
      const svg = ev.target.closest && ev.target.closest('svg.map');
      if (svg) {
        ev.preventDefault();
        const kind = G.ui.aiming,
          p = screenToMap(ev);
        if (kind === 'shell' || kind === 'gas' || kind === 'smoke') cannonAt(p.x, p.y, kind);
        return;
      }
    }
    if (!el) {
      if (hasBattlefieldPanel() && !ev.target.closest?.('.selection-panel, .command-menu')) {
        if (G.ui.ordersTab === 'move' && ev.target.closest?.('svg.map')) {
          const point = screenToMap(ev);
          const to = XS.findIndex((_, t) => t <= G.F && Math.abs(trenchXAt(t, point.y) - point.x) < 28);
          if (to >= 0) {
            doAct('ordersDestination', to, ev);
            return;
          }
        }
        doAct('ordersClose');
      }
      return;
    }
    if (el.disabled) return;
    ev.preventDefault();
    doAct(el.dataset.act, el.dataset.arg, ev);
  });
  app.addEventListener('pointermove', ev => {
    if (!G?.ui.aiming) return;
    const svg = ev.target.closest && ev.target.closest('svg.map');
    if (!svg) return;
    const p = screenToMap(ev);
    G.ui.pointer = {
      x: p.x,
      y: p.y
    };
    const c = svg.querySelector('.aim-mark');
    if (c) {
      c.setAttribute('cx', p.x);
      c.setAttribute('cy', p.y);
    } else draw();
  });
  window.addEventListener('keydown', ev => {
    if (ev.key === 'Escape' && G) {
      if (G.ui.deployment) G.ui.deployment = false;else if (G.ui.calendar) G.ui.calendar = false;else if (G.ui.aiming) {
        G.ui.aiming = '';
        G.ui.pointer = null;
      } else if (G.ui.trenchMenu) G.ui.trenchMenu = false;else if (G.ui.reconSetup) G.ui.reconSetup = false;else if (G.ui.status) G.ui.status = false;else G.ui.radial = null;
      draw();
    }
  });
  // Night-raid ground control is held and rebindable; handled by the patrol extension.
  resizeFrame = 0;
  window.addEventListener('resize', () => {
    cancelAnimationFrame(resizeFrame);
    resizeFrame = requestAnimationFrame(() => {
      if (!G) return;
      G.ui.radial = null;
      draw();
    });
  });
  
  // Guided practice uses the live game; leaving it always creates a fresh campaign.
}
