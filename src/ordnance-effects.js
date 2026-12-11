// ordnance effects. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { clamp } from './configuration.js';
import { impact, write_impact } from './artillery-and-gas.js';
import { projectileVisualId } from './captain-intelligence.js';
import { mwSetAttr } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { dispatchPending, write_dispatchPending } from './scripted-campaign-and-saves.js';
import { atmosphereState } from './atmosphere-and-audio.js';

export let mwOrdnanceFx, MW_CLOUD_PUFFS, mwOrdnanceEase, mwOrdnanceImpactBase, mwOrdnanceDispatchBase;

export function mwOrdnanceState() {
  if (mwOrdnanceFx.game !== G) mwOrdnanceFx = {
    game: G,
    impacts: [],
    muzzles: [],
    tracked: new WeakSet(),
    shells: new WeakSet()
  };
  const state = mwOrdnanceFx,
    clock = atmosphereState().clock;
  for (const blast of G.blasts) {
    if (!blast.payload || state.tracked.has(blast)) continue;
    state.tracked.add(blast);
    if (blast.communicationHit) continue;
    state.impacts.push({
      id: projectileVisualId(blast),
      x: blast.x,
      y: blast.y,
      kind: blast.payload,
      at: clock - Math.min(.6, blast.age),
      life: blast.payload === 'he' ? 1.5 : 1.05
    });
  }
  for (const shell of G.shells) {
    if (state.shells.has(shell)) continue;
    state.shells.add(shell);
    if (shell.ox === undefined || (shell.elapsed || 0) > (shell.flight || 1) * .3) continue;
    state.muzzles.push({
      id: 'muzzle-' + projectileVisualId(shell),
      x: shell.ox,
      y: shell.oy,
      at: clock,
      direction: shell.side === 1 ? -1 : 1
    });
  }
  state.impacts = state.impacts.filter(effect => clock - effect.at < effect.life);
  state.muzzles = state.muzzles.filter(effect => clock - effect.at < .65);
  return state;
}

export function mwOrdnanceDefs() {
  return `<filter id="ordnance-soft" x="-30%" y="-30%" width="160%" height="160%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="3.2"/></filter>
 <g id="ordnance-shell-body" stroke-linejoin="bevel"><path d="M-8 -3H2L6 -2 9 0 6 2 2 3H-8Z" fill="#777767" stroke="#1c1e19" stroke-width="1.5"/><path d="M-6 -2H2L6 -1" fill="none" stroke="#c2b9a0" stroke-width="1.1"/><path d="M-6 2H3L7 1" fill="none" stroke="#45483b" stroke-width="1.2"/><path d="M-5 -3V3" stroke="#ad8960" stroke-width="2"/><path d="M6 -1L8 0 6 1" fill="#c6bda8" stroke="none"/></g>`;
}

export function mwOrdnanceShellPose(shell) {
  const progress = clamp((shell.elapsed || 0) / Math.max(.001, shell.flight || 1), 0, 1),
    dx = shell.tx - (shell.ox ?? shell.x),
    dy = (shell.ty ?? shell.y) - (shell.oy ?? shell.y),
    arc = shell.arc ?? 48;
  const heading = shell.flight ? Math.atan2(dy - Math.cos(progress * Math.PI) * Math.PI * arc, dx) * 180 / Math.PI : shell.side === 1 ? 180 : 0;
  return {
    x: shell.x,
    y: shell.y,
    heading,
    height: shell.flight ? Math.sin(progress * Math.PI) * arc : 0,
    scale: 1 + (shell.flight ? .14 * Math.sin(progress * Math.PI) : 0)
  };
}

export function mwOrdnanceShellMarkup(shell) {
  const id = projectileVisualId(shell),
    pose = mwOrdnanceShellPose(shell),
    band = shell.gas ? '#a6ab70' : shell.smoke ? '#cec9b9' : '#5f6650';
  return `<g class="shell artillery-round" data-id="ordnance-shell-${id}" data-effect-id="${id}" pointer-events="none"><ellipse class="shell-ground-shadow" rx="6" ry="2.1" fill="#191b16" opacity=".28" transform="translate(${pose.x} ${pose.y + pose.height + 5})"/><path class="shell-air-slip" d="M-20 0H-11" fill="none" stroke="#bbb7a3" stroke-width="1" opacity=".22" transform="translate(${pose.x} ${pose.y}) rotate(${pose.heading})"/><g class="shell-model" transform="translate(${pose.x} ${pose.y}) rotate(${pose.heading}) scale(${pose.scale})"><use href="#ordnance-shell-body"/><path d="M0 -2.7V2.7" stroke="${band}" stroke-width="2.1"/></g></g>`;
}

export function mwOrdnancePaintShell(node, shell) {
  const p = mwOrdnanceShellPose(shell),
    at = `translate(${p.x.toFixed(2)} ${p.y.toFixed(2)}) rotate(${p.heading.toFixed(2)})`;
  mwSetAttr(node.children[0], 'transform', `translate(${p.x.toFixed(2)} ${(p.y + p.height + 5).toFixed(2)})`);
  mwSetAttr(node.children[0], 'opacity', (.29 - .1 * p.height / 60).toFixed(2));
  mwSetAttr(node.children[1], 'transform', at);
  mwSetAttr(node.children[2], 'transform', at + ` scale(${p.scale.toFixed(3)})`);
}

export function mwOrdnanceShellLayerSvg() {
  mwOrdnanceState();
  return `<g class="ordnance-shell-layer" pointer-events="none">${G.shells.map(mwOrdnanceShellMarkup).join('')}</g>`;
}

export function mwOrdnanceCloudEntries() {
  return [...G.smoke.map(cloud => ({
    cloud,
    kind: 'smoke'
  })), ...G.gas.map(cloud => ({
    cloud,
    kind: 'gas'
  }))];
}

export function mwOrdnanceCloudMarkup({
  cloud,
  kind
}) {
  const id = projectileVisualId(cloud),
    colours = kind === 'gas' ? ['#939b6c', '#b3b786', '#757e52'] : ['#b4b1a6', '#cfcbbe', '#92928a'];
  return `<g class="ordnance-cloud ${kind === 'gas' ? 'gasgroup' : 'smoke-cloud'}" data-id="ordnance-cloud-${id}" data-effect-id="${id}" data-payload="${kind}" pointer-events="none" transform="translate(${cloud.x} ${cloud.y})"><g class="cloud-vapour" filter="url(#ordnance-soft)">${MW_CLOUD_PUFFS.map((p, i) => `<ellipse rx="${p[2]}" ry="${p[3]}" fill="${colours[i % 3]}"/>`).join('')}</g></g>`;
}

export function mwOrdnancePaintCloud(node, {
  cloud,
  kind
}) {
  const age = Math.max(0, cloud.age || 0),
    clock = atmosphereState().clock,
    gas = kind === 'gas',
    lifetime = gas ? 11 : 45,
    fade = clamp((lifetime - age) / (gas ? 1 : 8), 0, 1),
    grow = mwOrdnanceEase(age / .9);
  mwSetAttr(node, 'transform', `translate(${cloud.x.toFixed(2)} ${cloud.y.toFixed(2)})`);
  mwSetAttr(node, 'opacity', ((.35 + .65 * grow) * (gas ? .78 : .85) * fade).toFixed(3));
  const puffs = node.firstElementChild.children,
    phase = Number(node.dataset.effectId) % 11;
  for (let i = 0; i < MW_CLOUD_PUFFS.length; i++) {
    const p = MW_CLOUD_PUFFS[i],
      progress = mwOrdnanceEase((age - i % 3 * .06) / .85),
      size = .13 + .87 * progress,
      wave = Math.sin(clock * .58 + i * 1.7 + phase),
      roll = 1 + .025 * Math.cos(clock * .65 + i * 1.3 + phase),
      spread = gas ? .93 : 1;
    const x = p[0] * size * spread + wave * 2.4 * progress,
      y = p[1] * size + Math.cos(clock * .46 + i + phase) * 2 * progress;
    mwSetAttr(puffs[i], 'transform', `translate(${x.toFixed(2)} ${y.toFixed(2)}) scale(${(size * roll).toFixed(3)})`);
    mwSetAttr(puffs[i], 'opacity', (.5 + (i === 0 ? .18 : 0) + .07 * wave).toFixed(3));
  }
}

export function mwOrdnanceCloudLayerSvg() {
  return `<g class="ordnance-cloud-layer" pointer-events="none">${mwOrdnanceCloudEntries().map(entry => {
    const markup = mwOrdnanceCloudMarkup(entry);
    return markup;
  }).join('')}</g>`;
}

export function mwOrdnanceBurstMarkup(effect) {
  const he = effect.kind === 'he',
    dust = he ? '#81715b' : effect.kind === 'gas' ? '#9ca578' : '#b8b5a9';
  return `<g class="ordnance-burst" data-id="ordnance-burst-${effect.id}" data-effect-id="${effect.id}" pointer-events="none" transform="translate(${effect.x} ${effect.y})"><path class="burster-flash" d="M-5 3L-18 0-8 -5-10 -12-2 -8 2 -19 6 -8 15 -11 11 -3 20 2 8 5 1 11-3 6Z" fill="${he ? '#f0cf88' : '#c8c0a0'}"/><g class="earth-fountain" fill="${he ? '#69533e' : '#8c826d'}"><path d="M-13 6L-19 -9-14 -17-11 -7-5 5ZM-6 5L-9 -18-3 -32 0 -12 4 5ZM2 6L9 -21 16 -26 11 -7 8 7ZM10 7L21 -7 28 -9 21 3 17 9Z"/><path d="M-10 4L-13 -6M0 1L-2 -16M10 3L15 -11" fill="none" stroke="#b19771" stroke-width="1.6"/></g><g class="burst-dust" filter="url(#ordnance-soft)" fill="${dust}"><ellipse cx="-17" cy="1" rx="18" ry="12"/><ellipse cy="-7" rx="23" ry="19"/><ellipse cx="20" cy="5" rx="19" ry="13"/><ellipse cx="4" cy="13" rx="25" ry="12"/></g><g class="shell-debris" fill="#514330" stroke="#a58b63" stroke-width=".5">${Array.from({
    length: he ? 7 : 3
  }, (_, i) => `<path d="M-2 -1L1 -2 3 0 0 1Z" data-fragment="${i}"/>`).join('')}</g></g>`;
}

export function mwOrdnancePaintBurst(node, effect) {
  const age = Math.max(0, atmosphereState().clock - effect.at),
    he = effect.kind === 'he',
    size = he ? 1 : .48,
    progress = mwOrdnanceEase(age / (he ? .65 : .42)),
    fade = clamp((effect.life - age) / .65, 0, 1);
  mwSetAttr(node.children[0], 'opacity', clamp(1 - age / (he ? .16 : .11), 0, 1).toFixed(3));
  mwSetAttr(node.children[0], 'transform', `scale(${((.35 + progress * .9) * size).toFixed(3)})`);
  mwSetAttr(node.children[1], 'transform', `translate(0 ${(-age * 4).toFixed(2)}) scale(${((.15 + progress * .85) * size).toFixed(3)})`);
  mwSetAttr(node.children[1], 'opacity', (clamp(1 - age / .95, 0, 1) * (he ? 1 : .55)).toFixed(3));
  mwSetAttr(node.children[2], 'transform', `scale(${((.22 + progress * 1.18) * size).toFixed(3)})`);
  mwSetAttr(node.children[2], 'opacity', (clamp(age / .14, 0, 1) * fade * (he ? .8 : .55)).toFixed(3));
  for (let i = 0; i < node.children[3].children.length; i++) {
    const angle = i * 2.399 + Number(effect.id) * .71,
      velocity = (27 + i % 3 * 13) * size,
      x = Math.sin(angle) * velocity * age,
      y = -Math.abs(Math.cos(angle)) * velocity * age + 36 * age * age;
    mwSetAttr(node.children[3].children[i], 'transform', `translate(${x.toFixed(2)} ${y.toFixed(2)}) rotate(${(i * 41 + age * (i % 2 ? 170 : -140)).toFixed(2)})`);
  }
  mwSetAttr(node.children[3], 'opacity', (clamp(1 - age / 1.1, 0, 1) * fade).toFixed(3));
}

export function mwOrdnanceMuzzleMarkup(effect) {
  return `<g class="ordnance-muzzle" data-id="${effect.id}" data-effect-id="${effect.id}" pointer-events="none" transform="translate(${effect.x} ${effect.y}) scale(${effect.direction} 1)"><path d="M0 -2L8 -5 5 -1 19 0 6 2 9 5 0 3Z" fill="#edc686"/><ellipse cx="-4" cy="0" rx="8" ry="5" fill="#a49b88" filter="url(#ordnance-soft)"/></g>`;
}

export function mwOrdnancePaintMuzzle(node, effect) {
  const age = Math.max(0, atmosphereState().clock - effect.at);
  mwSetAttr(node.children[0], 'opacity', clamp(1 - age / .13, 0, 1).toFixed(3));
  mwSetAttr(node.children[1], 'opacity', (.42 * clamp(1 - age / .65, 0, 1)).toFixed(3));
  mwSetAttr(node.children[1], 'transform', `translate(${(-age * 9).toFixed(2)} ${(-age * 5).toFixed(2)}) scale(${(1 + age * 2).toFixed(3)})`);
}

export function mwOrdnanceBurstLayerSvg() {
  const state = mwOrdnanceState();
  return `<g class="ordnance-burst-layer" pointer-events="none">${state.impacts.map(mwOrdnanceBurstMarkup).join('')}${state.muzzles.map(mwOrdnanceMuzzleMarkup).join('')}</g>`;
}

export function mwOrdnanceSyncLayer(layer, items, markup, paint, idOf) {
  if (!layer) return;
  const nodes = new Map([...layer.children].map(node => [node.dataset.effectId, node])),
    visible = new Set();
  for (const item of items) {
    const id = idOf(item);
    let node = nodes.get(id);
    if (!node) {
      layer.insertAdjacentHTML('beforeend', markup(item));
      node = layer.lastElementChild;
    }
    paint(node, item);
    visible.add(id);
  }
  for (const [id, node] of nodes) if (!visible.has(id)) node.remove();
}

export function syncOrdnanceVisuals() {
  if (!G) return;
  const state = mwOrdnanceState(),
    map = app.querySelector('svg.map');
  if (!map) return;
  mwOrdnanceSyncLayer(map.querySelector('.ordnance-shell-layer'), G.shells, mwOrdnanceShellMarkup, mwOrdnancePaintShell, projectileVisualId);
  mwOrdnanceSyncLayer(map.querySelector('.ordnance-cloud-layer'), mwOrdnanceCloudEntries(), mwOrdnanceCloudMarkup, mwOrdnancePaintCloud, entry => projectileVisualId(entry.cloud));
  const layer = map.querySelector('.ordnance-burst-layer');
  mwOrdnanceSyncLayer(layer, [...state.impacts, ...state.muzzles], effect => effect.direction ? mwOrdnanceMuzzleMarkup(effect) : mwOrdnanceBurstMarkup(effect), (node, effect) => effect.direction ? mwOrdnancePaintMuzzle(node, effect) : mwOrdnancePaintBurst(node, effect), effect => effect.id);
}


export function install_ordnance_effects() {
  mwOrdnanceFx = {
    game: null,
    impacts: [],
    muzzles: [],
    tracked: new WeakSet(),
    shells: new WeakSet()
  };
  MW_CLOUD_PUFFS = [[0, 0, 42, 61], [-23, -42, 33, 45], [20, -63, 31, 40], [-24, 47, 35, 48], [22, 62, 31, 43], [-43, 3, 28, 40], [39, -17, 30, 44], [14, 20, 37, 48]];
  mwOrdnanceEase = value => {
    const t = clamp(value, 0, 1);
    return t * t * (3 - 2 * t);
  };
  mwOrdnanceImpactBase = impact;
  write_impact(function (shell) {
    const before = G.blasts.length;
    mwOrdnanceImpactBase(shell);
    for (const blast of G.blasts.slice(before)) {
      blast.payload = shell.smoke ? 'smoke' : shell.gas ? 'gas' : 'he';
      blast.communicationHit = shell.kind === 'link' && !shell.gas && !shell.smoke;
    }
    mwOrdnanceState();
  });
  
  // Register the launch before fast simulation substeps can move the round away.
  mwOrdnanceDispatchBase = dispatchPending;
  write_dispatchPending(function (order) {
    mwOrdnanceDispatchBase(order);
    if (order.kind === 'gun') mwOrdnanceState();
  });
  for (const lesson of TUTORIAL_LESSONS) if (lesson.id === 'assault') lesson.text += ' Riflemen provide short supporting exchanges of fire; every shot spends a carried round, so prepare loaded relief before committing.';
  // A saved company return supplements existing calendar, stores and casualty records.
  // These hooks only record events; they do not resolve combat or spend resources.
}
