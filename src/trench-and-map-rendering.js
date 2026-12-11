import { angledBattlefield, angledTentArt, battlefieldViewBox, battlefieldPaintBounds, battlefieldBoxString, uprightAt } from './battlefield-camera.js';
// trench and map rendering. Installed by composition.js in the original registration order.
import { ART, G, app, write_ART } from './runtime.js';
import { accessibilityBattlefieldMarkup } from './settings.js';
import { HOSPITAL, UNIT_SCALE, XS, clamp } from './configuration.js';
import { groundTexture } from './sprite-definitions.js';
import { fieldRandom, rifleCrateAlcoves, rifleCratePositions, rifleStockCrates, shellHoleArt, tLen, tSample, tSegDist, trenchLights, trenchNetworkArt, trenchUpgradeArt, wireSvg } from './terrain-art.js';
import { SHELL_INTERVAL, crewAll, fogLayer, label, linkState, nightRect, owner, stockLine } from './supplies-and-calendar.js';
import { unitColourFilter } from './lighting-and-lifecycle.js';
import { routePoint } from './casualties-and-rotation.js';
import { connectionTravelPoints, posOf, trenchXAt, workReady } from './movement-and-work.js';
import { mwCraterArtCache } from './artillery-and-gas.js';
import { waterSvg } from './friendly-raids.js';
import { enemySoldierVisible } from './simulation.js';
import { ownershipFlags, soldierSpriteMarkup, trenchHud, troopSvg, write_troopSvg } from './soldier-rendering.js';
import { companyMarkup, write_companyMarkup } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { tutorial } from './tutorial.js';
import { atmosphereSvg, rainLightingSvg, rainSvg } from './atmosphere-and-audio.js';
import { companyRatsSvg } from './company-events.js';
import { flareSvg } from './night-watch.js';
import { orderMoveTargets } from './selection-orders.js';
import { mwRouteHp } from './routes-and-hospital.js';
import { mwOrdnanceBurstLayerSvg, mwOrdnanceCloudLayerSvg, mwOrdnanceDefs, mwOrdnanceShellLayerSvg } from './ordnance-effects.js';

export let linkVisualState, baseTroopSvg, baseRearAssets, baseCompanyMarkup;

// Visual-only construction, keyed to the existing consolidation and route condition.
export function capturedLinkProgress(i) {
  const trench = G.trenches[i + 1],
    link = G.links[i];
  if (!trench?.captured || i >= G.F || trench.consol >= 100) return null;
  return Math.max(0, Math.min(100, trench.consol, link.hp)) / 100;
}

export function sapPathD(points) {
  return 'M' + points.map(p => p.x.toFixed(1) + ' ' + p.y.toFixed(1)).join('L');
}

export function capturedLinkMask() {
  let shapes = '';
  for (let i = 0; i < 5; i++) {
    const progress = capturedLinkProgress(i);
    // There is no base trench to hide in the central gap during construction.
    if (i === 2 || progress === null || progress >= .75) continue;
    for (const path of communicationLinkPaths(i)) {
      const samples = tSample(path.pts, 2, 24, tLen(path.pts) - 24);
      if (samples.length > 1) shapes += `<path d="${sapPathD(samples)}" fill="none" stroke="black" stroke-width="72" stroke-linejoin="round" stroke-linecap="butt"/>`;
    }
  }
  return shapes;
}

export function sapBag(x, y, rotation = 0, tone = '#a8916a') {
  return `<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${rotation.toFixed(1)})"><rect x="-3.7" y="-2.4" width="7.4" height="4.8" rx="1.9" fill="${tone}" stroke="#3d3024" stroke-width=".7"/><path d="M-2.4 -1.25H2.3" stroke="#e0cca0" stroke-opacity=".5" stroke-width=".8" stroke-linecap="round"/><path d="M-2.6 1.4H2.5" stroke="#4d3d2b" stroke-opacity=".55" stroke-width=".8" stroke-linecap="round"/></g>`;
}

export function sapTapeArt(points) {
  const d = sapPathD(points),
    pieces = [`<path d="${d}" fill="none" stroke="#9f966b" stroke-width=".9" stroke-dasharray="7 3" opacity=".75"/>`];
  for (const p of tSample(points, 27, 20, tLen(points) - 20)) pieces.push(`<path d="M${(p.x - p.ty * 3).toFixed(1)} ${(p.y + p.tx * 3).toFixed(1)}l${(p.ty * 6).toFixed(1)} ${(-p.tx * 6).toFixed(1)}" stroke="#8a6e4b" stroke-width="1.6"/>`);
  return pieces.join('');
}

export function sapHolesArt(points) {
  const pieces = [sapTapeArt(points)];
  const samples = tSample(points, 18, 24, tLen(points) - 24);
  pieces.push(`<path d="${sapPathD(points)}" fill="none" stroke="#54443a" stroke-width="5" stroke-linejoin="round" opacity=".7"/>`);
  for (const p of samples) {
    pieces.push(`<g transform="translate(${p.x.toFixed(1)} ${p.y.toFixed(1)})"><path d="M-12 -3L-7 -10 4 -11 12 -5 11 4 4 10-7 8-12 2Z" fill="#5a4a3b"/><path d="M-9 -3L-5 -7 3 -8 9 -4 8 3 3 7-5 5Z" fill="#241b14"/><path d="M-7 -1L-3 -4 3 -4 6 -1 4 4-3 3Z" fill="#3d3127"/></g>`);
  }
  return pieces.join('');
}

export function sapShallowArt(points) {
  const d = sapPathD(points),
    pieces = [`<g fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="${d}" stroke="#5a4a3b" stroke-width="35"/><path d="${d}" stroke="#54443a" stroke-width="22"/><path d="${d}" stroke="#3d3127" stroke-width="14"/></g>`];
  for (const p of tSample(points, 17, 24, tLen(points) - 24)) {
    const rotation = Math.atan2(p.ty, p.tx) * 180 / Math.PI;
    pieces.push(`<g transform="translate(${p.x.toFixed(1)} ${p.y.toFixed(1)}) rotate(${rotation.toFixed(1)})"><rect x="-2" y="-11" width="4" height="3" fill="#7a6444"/><rect x="-2" y="8" width="4" height="3" fill="#6b5236"/></g>`);
  }
  return pieces.join('');
}

export function capturedLinkArt() {
  const out = [];
  for (let i = 0; i < 5; i++) {
    const progress = capturedLinkProgress(i);
    if (progress === null || progress >= .75) continue;
    for (const path of communicationLinkPaths(i)) {
      const points = i === 2 ? tSample(path.pts, 2, 30, tLen(path.pts) - 30) : path.pts;
      let art, stage;
      if (progress >= .45) {
        art = sapShallowArt(points);
        stage = 'shallow sap';
      } else if (progress >= .2) {
        art = sapHolesArt(points);
        stage = 'linked shell holes';
      } else {
        art = sapTapeArt(points);
        stage = 'taped route';
      }
      out.push(`<g class="captured-link-art" data-link="${i}" data-sap-stage="${stage}" pointer-events="none" shape-rendering="geometricPrecision">${art}</g>`);
    }
  }
  return `<g class="captured-link-network" pointer-events="none">${out.join('')}</g>`;
}

export function consolidationArt() {
  const out = [];
  for (let t = 3; t < 6; t++) {
    const trench = G.trenches[t];
    if (!trench.captured || t > G.F) continue;
    // The retained parapet now faces the enemy; rebuild in tidy, fixed wall bays.
    const stations = [153, 188, 223, 298, 333, 368, 403],
      visible = Math.floor(stations.length * Math.min(1, trench.consol / 100));
    for (const y of stations.slice(0, visible)) {
      const x = trenchXAt(t, y),
        slope = (trenchXAt(t, y + 1) - trenchXAt(t, y - 1)) / 2,
        normal = 1 / Math.hypot(1, slope);
      for (const offset of [-6.6, 0, 6.6]) out.push(sapBag(x + 20 * normal + slope * offset * normal, y - 20 * slope * normal + offset * normal, 90 - Math.atan(slope) * 180 / Math.PI));
    }
    if (t !== G.F || t >= 5) continue;
    for (const path of communicationLinkPaths(t)) {
      const p = tSample(path.pts, 1, 23, 24)[0];
      if (!p) continue;
      const angle = Math.atan2(p.ty, p.tx) * 180 / Math.PI;
      const bags = [];
      for (const depth of [0, 4.8]) for (const cross of [-9.9, -3.3, 3.3, 9.9]) bags.push(sapBag(depth, cross, 90));
      out.push(`<g class="consolidation-barricade" transform="translate(${p.x.toFixed(1)} ${p.y.toFixed(1)}) rotate(${angle.toFixed(1)})"><g opacity="${(.5 + .5 * Math.min(1, trench.consol / 100)).toFixed(2)}">${bags.join('')}</g><path d="M7 -14L12 -10 7 -6 12 -2 7 2 12 6 7 10 12 14M8 -12L13 -8M8 -4L13 0M8 4L13 8" fill="none" stroke="#7e8785" stroke-width=".8"/></g>`);
    }
  }
  return `<g class="captured-consolidation" pointer-events="none" shape-rendering="geometricPrecision">${out.join('')}</g>`;
}

// Visual state is separate from the campaign and never affects route condition or timing.

export function linkVisualFrame() {
  const now = performance.now();
  if (!linkVisualState || linkVisualState.game !== G) linkVisualState = {
    game: G,
    clock: 0,
    lastSim: G.seconds,
    lastReal: now,
    hits: []
  };
  const v = linkVisualState,
    elapsed = G.seconds - v.lastSim;
  if (elapsed > 0) {
    v.clock += Math.min(elapsed, Math.max(.001, (now - v.lastReal) / 1000) * 2);
    v.lastSim = G.seconds;
    v.lastReal = now;
  }
  v.hits = v.hits.filter(hit => v.clock - hit.at < 2.8);
  return v;
}

export function communicationLinkPaths(i) {
  return ['top', 'bottom'].map(kind => ({
    kind,
    pts: connectionTravelPoints(i, i + 1, kind)
  }));
}

export function communicationPathD(points) {
  return 'M' + points.map(p => `${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join('L');
}

export function linkRenderHp(i, kind) {
  const v = linkVisualFrame(),
    hit = v.hits.filter(h => h.index === i && h.route === kind).at(-1);
  if (!hit) return mwRouteHp(i, kind);
  const p = clamp((v.clock - hit.at) / 1.65, 0, 1),
    ease = p * p * (3 - 2 * p);
  return hit.before + (mwRouteHp(i, kind) - hit.before) * ease;
}

export function communicationDamageSites(i) {
  return communicationLinkPaths(i).map(({
    kind,
    pts
  }) => {
    const centre = routePoint(pts, .53),
      tangent = routePoint(pts, .55),
      angle = Math.atan2(tangent.y - centre.y, tangent.x - centre.x) * 180 / Math.PI;
    return {
      kind,
      pts,
      x: centre.x,
      y: centre.y,
      angle
    };
  });
}

export function communicationDamageMask(bounds) {
  return G.links.map((link, i) => {
    if (i === G.F) return '';
    return communicationDamageSites(i).map(site => {
      const hp = linkRenderHp(i, site.kind);
      if (hp >= 70 || capturedLinkProgress(i) !== null && hp >= G.trenches[i + 1].consol - .5) return '';
      return `<g transform="translate(${site.x} ${site.y}) rotate(${site.angle})" fill="black">${hp < 30 ? '<ellipse rx="40" ry="30"/>' : hp < 45 ? '<ellipse cx="7" cy="-9" rx="26" ry="24"/>' : '<ellipse cx="5" cy="-16" rx="20" ry="11"/>'}</g>`;
    }).join('');
  }).join('');
}

export function communicationConditionDefs(bounds) {
  const mask = `<mask id="trench-condition-mask" maskUnits="userSpaceOnUse" x="${bounds.x - 100}" y="${bounds.y - 100}" width="${bounds.w + 200}" height="${bounds.h + 200}" style="mask-type:luminance"><rect x="${bounds.x - 100}" y="${bounds.y - 100}" width="${bounds.w + 200}" height="${bounds.h + 200}" fill="white"/>${capturedLinkMask()}${communicationDamageMask(bounds)}</mask>`;
  return mask + `<mask id="communication-damage-only-mask" maskUnits="userSpaceOnUse" x="${bounds.x - 100}" y="${bounds.y - 100}" width="${bounds.w + 200}" height="${bounds.h + 200}" style="mask-type:luminance"><rect x="${bounds.x - 100}" y="${bounds.y - 100}" width="${bounds.w + 200}" height="${bounds.h + 200}" fill="white"/>${communicationDamageMask(bounds)}</mask>`;
}

export function communicationRubble(site, hp, index) {
  const cut = hp < 30,
    bad = hp < 45,
    seed = 7001 + index * 139 + (site.kind === 'top' ? 29 : 71),
    random = fieldRandom(seed),
    parts = [];
  const dark = '#241b14',
    soil = '#5a4a3b',
    edge = '#665440';
  if (cut) {
    parts.push(shellHoleArt(-17, -3, 23, 19, 'mud', seed), shellHoleArt(16, 4, 25, 20, 'water', seed + 11), shellHoleArt(0, -14, 17, 15, 'dry', seed + 39));
    parts.push('<path d="M-31 1l10 -7 12 4 8 -6 13 7 19 -3-5 10-13 5-13-3-14 4-13-5Z" fill="' + soil + '" stroke="' + edge + '" stroke-width="1.5"/>');
  } else if (bad) {
    parts.push(shellHoleArt(7, -10, 24, 20, 'water', seed));
    parts.push(`<path d="M-21 -18L-5 -22 10 -13 22 -15 17 -3 4 2-10 -3-21 -7Z" fill="${soil}" stroke="${edge}" stroke-width="1.5"/><path d="M-20 9L-10 6-3 9 6 6 20 10" stroke="${dark}" stroke-width="4" fill="none"/>`);
  } else {
    parts.push(`<path d="M-23 -22L-13 -26-1 -20 9 -23 22 -15 13 -7 2 -9-9 -5-21 -12Z" fill="${soil}" stroke="${edge}" stroke-width="2"/><path d="M-12 -20L-5 -14 6 -17 14 -12" stroke="#3d3127" stroke-width="2" fill="none"/>`);
  }
  const amount = cut ? 11 : bad ? 7 : 4;
  for (let n = 0; n < amount; n++) {
    const x = (random() - .5) * (cut ? 67 : 43),
      y = (random() - .5) * (cut ? 37 : 24) - (cut ? 0 : 10),
      rotation = random() * 140 - 70;
    if (n % 2 === 0) parts.push(`<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${rotation.toFixed(0)})"><path d="M-8 -1L3 -1 7 0 2 1-7 1Z" fill="#7a6447" stroke="#33271c" stroke-width=".8"/><path d="M-3 -1L0 0-3 1" stroke="#b29b72" stroke-width=".6"/></g>`);else parts.push(`<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${rotation.toFixed(0)})"><path d="M-4 -2L0 -3 5 -1 3 2-2 2-5 0Z" fill="#9d8762" stroke="#3d3024" stroke-width=".8"/><path d="M2 -1l3 -2m-3 2l3 1" stroke="#e0cca0" stroke-width=".6"/></g>`);
  }
  return `<g class="communication-rubble" data-condition="${cut ? 'cut' : bad ? 'badly-damaged' : 'damaged'}" transform="translate(${site.x.toFixed(1)} ${site.y.toFixed(1)}) rotate(${site.angle.toFixed(1)})" pointer-events="none">${parts.join('')}</g>`;
}

export function communicationDamageArt() {
  return G.links.map((link, i) => {
    if (i === G.F) return '';
    return communicationDamageSites(i).map(site => {
      const hp = linkRenderHp(i, site.kind);
      if (hp >= 70 || capturedLinkProgress(i) !== null && hp >= G.trenches[i + 1].consol - .5) return '';
      const stage = hp < 30 ? 'CUT · IMPASSABLE' : hp < 45 ? 'BADLY DAMAGED · SLOW' : 'DAMAGED · SLOW';
      return communicationRubble(site, hp, i) + `<text class="hud" x="${site.x}" y="${site.y - 36}" text-anchor="middle" fill="#ffd27a" stroke="#171914" stroke-width="2" paint-order="stroke" font-size="7" pointer-events="none">${site.kind.toUpperCase()} · ${stage}${i < G.F ? ' · ' + Math.floor(hp) + '%' : ''}</text>`;
    }).join('');
  }).join('');
}

export function isCommunicationCrater(crater) {
  return G.links.some((link, i) => i !== G.F && communicationLinkPaths(i).some(path => path.pts.some((p, j) => j && tSegDist(crater, path.pts[j - 1], p) < 55)));
}

export function communicationBlastHidden(blast) {
  return linkVisualFrame().hits.some(hit => Math.hypot(hit.x - blast.x, hit.y - blast.y) < 1);
}

export function communicationHitArt() {
  const v = linkVisualFrame();
  return v.hits.map(hit => {
    const age = v.clock - hit.at,
      random = fieldRandom(hit.seed),
      parts = [];
    if (age < .22) parts.push(`<circle r="${(6 + age * 95).toFixed(1)}" fill="#ffe2a0" opacity="${(1 - age / .22).toFixed(2)}"/><path d="M-13 0L-4 -8 0 -22 7 -10 16 -4 6 5-9 7Z" fill="#d88739" opacity="${(1 - age / .22).toFixed(2)}"/>`);
    if (age < 1.2) {
      for (let i = 0; i < 17; i++) {
        const delay = random() * .14,
          t = Math.max(0, age - delay),
          vx = (random() - .5) * 86,
          vy = -(28 + random() * 52),
          x = vx * t,
          y = vy * t + 61 * t * t,
          angle = random() * 180 + t * 160;
        if (t && y < 14) parts.push(`<rect x="-1.5" y="-1" width="${i % 4 === 0 ? 8 : 3}" height="2" fill="${i % 4 === 0 ? '#7a6447' : i % 2 ? '#665440' : '#3d3127'}" transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${angle.toFixed(0)})"/>`);
      }
    }
    const opacity = Math.min(.65, age * 2) * Math.max(0, 1 - age / 2.8),
      radius = 12 + age * 20;
    parts.push(`<g fill="#9d8762" opacity="${opacity.toFixed(2)}"><ellipse cy="${(-age * 7).toFixed(1)}" rx="${radius.toFixed(1)}" ry="${(radius * .58).toFixed(1)}"/><ellipse cx="-15" cy="-9" rx="${(radius * .7).toFixed(1)}" ry="${(radius * .47).toFixed(1)}"/></g>`);
    return `<g class="communication-hit" transform="translate(${hit.x.toFixed(1)} ${hit.y.toFixed(1)})" pointer-events="none">${parts.join('')}</g>`;
  }).join('');
}

export function communicationWorkArt() {
  const men = G.men.filter(s => s.side === 0 && workReady(s) && s.job?.type === 'link');
  return men.map((s, i) => {
    const p = posOf(s),
      phase = (G.seconds + s.id * .73) % 1.9 / 1.9,
      lift = Math.sin(phase * Math.PI),
      x = p.x + 12 + phase * 10,
      y = p.y + 4 - lift * 9;
    return `<g class="digging-earth" pointer-events="none" fill="#665440" opacity="${Math.max(0, .8 - phase).toFixed(2)}"><rect x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="2" height="2"/><rect x="${(x + 3).toFixed(1)}" y="${(y + 3).toFixed(1)}" width="2" height="1"/></g>`;
  }).join('');
}

export function communicationSurfaceArt() {
  const labels = G.links.map((link, i) => {
    const progress = capturedLinkProgress(i);
    if (progress === null) return '';
    const status = linkState(i) === 'cut' ? 'BLOCKED' : linkState(i) === 'damaged' ? 'SLOW ROUTE' : 'ROUTE OPEN';
    return communicationDamageSites(i).map(site => `<text class="hud" x="${site.x}" y="${site.y - 37}" text-anchor="middle" fill="#ffd27a" stroke="#171914" stroke-width="2" paint-order="stroke" font-size="7">SAP ${Math.floor(progress * 100)}% · ${status}</text>`).join('');
  }).join('');
  return `<g mask="url(#communication-damage-only-mask)">${capturedLinkArt()}</g>${communicationDamageArt()}${communicationWorkArt()}${consolidationArt()}${labels}`;
}

export function linkSvg() {
  return `<g class="communication-surface-layer" pointer-events="none">${communicationSurfaceArt()}</g>`;
}

export function syncCommunicationVisuals() {
  linkVisualFrame();
  const layer = document.querySelector('.communication-surface-layer'),
    mask = document.querySelector('#trench-condition-mask'),
    damageMask = document.querySelector('#communication-damage-only-mask'),
    hits = document.querySelector('.communication-hit-layer');
  const active = linkVisualState.hits.length > 0,
    workers = G.men.some(s => s.role === 'work' && s.job?.type === 'link');
  const hitFrame = active ? Math.floor(linkVisualState.clock * 30) : 0;
  const workFrame = workers ? Math.floor(performance.now() / 100) : 0;
  const key = G.links.map((l, i) => ['top', 'bottom'].map(k => Math.floor(mwRouteHp(i, k))).join(':')).join('/') + '|' + G.trenches.map(t => Math.floor(t.consol)).join('/') + '|' + G.F + '|' + (active ? hitFrame : '') + '|' + (workers ? workFrame : '');
  if (layer && layer.dataset.frame !== key) {
    layer.innerHTML = communicationSurfaceArt();
    layer.dataset.frame = key;
    const bounds = battlefieldBounds(),
      white = `<rect x="${bounds.x - 100}" y="${bounds.y - 100}" width="${bounds.w + 200}" height="${bounds.h + 200}" fill="white"/>`,
      damage = communicationDamageMask(bounds);
    if (mask) mask.innerHTML = white + capturedLinkMask() + damage;
    if (damageMask) damageMask.innerHTML = white + damage;
  }
  if (hits && hits.dataset.frame !== String(hitFrame)) {
    hits.innerHTML = communicationHitArt();
    hits.dataset.frame = String(hitFrame);
  }
}

export function rifleCrateHitTargets() {
  return [0, 1].filter(t => stockLine(t)).flatMap(t => rifleCratePositions(t).map(crate => `<rect class="crate-hit-target" x="${crate.x - 11}" y="${crate.y - 11}" width="22" height="22"
      fill="transparent" pointer-events="all" cursor="pointer" data-act="object" data-arg="stock:${t}"><title>Ammunition crate · ${G.trenches[t].rifleStock} stored rounds</title></rect>`)).join('');
}

export function machineGunPosition(t) {
  const direction = owner(t) === 0 ? 1 : -1;
  return {
    x: trenchXAt(t, 258) + direction * 14,
    y: 264,
    direction
  };
}

export function machineGunHitTargets() {
  return XS.map((_, t) => {
    if (t > G.F) return '';
    const gun = machineGunPosition(t),
      left = gun.x + (gun.direction > 0 ? -16 : -30);
    return `<rect class="mg-hit-target" x="${left}" y="${gun.y - 14}" width="46" height="30"
      fill="transparent" pointer-events="all" cursor="pointer" data-act="object" data-arg="mg:${t}"><title>Machine gun · click for fire orders</title></rect>`;
  }).join('');
}

export function mgEmplacement() {
  let s = '';
  for (const [R, n, c] of [[25, 7, '#9b8359'], [20, 6, '#b49c6f']]) for (let i = 0; i < n; i++) {
    const a = (-62 + 124 * i / (n - 1)) * Math.PI / 180,
      x = 5 + R * Math.cos(a),
      y = -1 + R * Math.sin(a) * .95;
    s += `<rect x="-2.7" y="-4.4" width="5.4" height="8.8" rx="1.5" transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${(a * 180 / Math.PI).toFixed(0)})" fill="${c}" stroke="#3a2d20" stroke-width="1"/>`;
  }
  return `<g class="mg-emplacement"><ellipse cx="6" cy="1" rx="18" ry="13" fill="#6a5841" opacity=".7"/>${s}</g>`;
}

export function mgEmplacements() {
  return XS.map((_, t) => {
    const g = machineGunPosition(t);
    return `<g pointer-events="none" shape-rendering="geometricPrecision" transform="translate(${g.x} ${g.y}) scale(${g.direction} 1)">${mgEmplacement()}</g>`;
  }).join('');
}

export function machineGunSvg() {
  return XS.map((x, t) => {
    const crew = crewAll(t).length,
      T = G.trenches[t],
      gun = machineGunPosition(t);
    const selected = G.ui.radial?.type === 'mg' && G.ui.radial.arg === t;
    return `<g class="mg ${selected ? 'selected' : ''}" transform="translate(${gun.x} ${gun.y}) scale(${gun.direction} 1)" pointer-events="none">
      <use class="object-art machine-gun-sprite" href="#machine-gun-wwi" x="-12" y="-10" width="38" height="17.558" opacity="${crew ? 1 : .78}"/>
      <title>Water-cooled machine gun · ${crew}/2 crew · ${T.mgAmmo}/${T.mgCapacity} rounds</title></g>`;
  }).join('');
}

export function isFieldImpact(c) {
  return c.x >= 364 && c.x <= 636;
}

export function shellCraterArt(c) {
  const cached = mwCraterArtCache.get(c);
  if (cached) return cached;
  const seed = c.seed ?? Math.imul(Math.round(c.x), 277) ^ Math.round(c.y);
  const radius = c.radius ?? 12 + Math.abs(seed) % 6,
    depth = c.depth ?? radius * .72;
  const random = fieldRandom(seed ^ 0x51ed),
    ejecta = [];
  if ((c.payload || 'he') === 'he') for (let i = 0; i < 7; i++) {
    const angle = random() * Math.PI * 2,
      d = 1.15 + random() * .35;
    ejecta.push(`<path d="M${Math.round(c.x + Math.cos(angle) * radius * d)} ${Math.round(c.y + Math.sin(angle) * depth * d)}h${2 + Math.floor(random() * 3)}l-1 2h-3Z" fill="${i % 2 ? '#665440' : '#3d3127'}" opacity=".8"/>`);
  }
  const art = `<g class="shell-crater" data-id="${c.x}:${c.y}:${seed}" pointer-events="none">${ejecta.join('')}${shellHoleArt(c.x, c.y, radius, depth, c.kind || 'mud', seed)}</g>`;
  mwCraterArtCache.set(c, art);
  return art;
}

export function shellCraterContent(field) {
  return G.craters.filter(c => isFieldImpact(c) === field).map(shellCraterArt).join('');
}

export function fieldImpactArt() {
  return `<g class="field-impact-scars" pointer-events="none">${shellCraterContent(true)}</g>`;
}

export function craterSvg() {
  return `<g class="trench-impact-scars" pointer-events="none">${shellCraterContent(false)}</g>`;
}

export function syncShellCraterVisuals() {
  for (const [selector, field] of [['.field-impact-scars', true], ['.trench-impact-scars', false]]) {
    const layer = app.querySelector(selector);
    if (layer) layer.innerHTML = shellCraterContent(field);
  }
}

export function campGround() {
  return [[-82, 95], [-88, 260], [-82, 425]].map(([x, y]) => `<g transform="translate(${x} ${y})" pointer-events="none" shape-rendering="geometricPrecision" filter="url(#earthy)"><path d="M-58 -36C-20 -40 30 -39 56 -33C64 -10 63 18 54 42C20 47 -24 46 -58 41C-66 16 -66 -12 -58 -36Z" fill="#655440"/><path d="M-50 -28C-10 -31 28 -30 48 -26M-50 34C-10 37 26 36 46 33" stroke="#76644b" stroke-width="2" stroke-opacity=".7"/><path d="M-30 -24H40V30H-30Z" fill="#1e1812" opacity=".3" transform="translate(-14 5)"/></g>`).join('');
}

export function trenchExits() {
  return [80, 470].map(y => `<g transform="translate(40 ${y})" pointer-events="none" shape-rendering="geometricPrecision" filter="url(#earthy)"><path d="M27 -29C10 -29 2 -15 -22 -13V13C2 15 10 29 27 29Z" fill="#5c4b3c"/><path d="M27 -12.5C12 -12 0 -6 -22 -5V5C0 6 12 12 27 12.5Z" fill="url(#exitfloor)"/><path d="M11 -9.5V9.5M3 -7.5V7.5M-5 -6V6" stroke="#2a221b" stroke-width="1.2" stroke-opacity=".6" transform="translate(1 0)"/><path d="M11 -9.5V9.5M3 -7.5V7.5M-5 -6V6" stroke="#7a6550" stroke-width="1.8" stroke-linecap="round"/></g>`).join('');
}

export function rearLinkArt() {
  const d = 'M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95',
    u = 'M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95',
    paths = `<path d="${d}"/><path d="${u}"/>`;
  return `<g class="rear-communications" fill="none" stroke-linejoin="bevel" pointer-events="none"><g shape-rendering="geometricPrecision" stroke-linecap="round" stroke-linejoin="round"><g stroke="#5d4d3b" stroke-width="26" stroke-opacity=".85">${paths}<path d="M-105 260L-88 260M-105 95L-82 95M-105 425L-82 425"/></g><g stroke="#382d23" stroke-width="15">${paths}<path d="M-105 260L-88 260M-105 95L-82 95M-105 425L-82 425"/></g><g stroke="#62513e" stroke-width="10">${paths}<path d="M-105 260L-88 260M-105 95L-82 95M-105 425L-82 425"/></g><g stroke="#6d5b46" stroke-width="3" stroke-dasharray="3 6" stroke-opacity=".7">${paths}</g></g></g>`;
}

export function supplyPartyArt() {
  return G.supplyRuns.map((r, i) => {
    const p = r.progress;
    let x, y;
    if (r.path) {
      const q = routePoint(r.path, p);
      x = q.x;
      y = q.y;
    } else if (p < .43) {
      const q = p / .43;
      x = HOSPITAL.x + (XS[0] - HOSPITAL.x) * q;
      y = 470;
    } else {
      const q = (p - .43) / .57;
      x = XS[0];
      y = 470 - 470 * q;
    }
    return `<g class="supply-party" transform="translate(${x.toFixed(1)} ${y.toFixed(1)})"><ellipse cx="0" cy="8" rx="15" ry="5" fill="#201c17" opacity=".5"/><g transform="translate(-7 0)"><ellipse cy="4" rx="4" ry="7" fill="#4d5238"/><circle cy="-5" r="4" fill="#6d7650"/><path d="M0 3L6 10" stroke="#4d5238" stroke-width="2"/></g><g transform="translate(7 0)"><ellipse cy="4" rx="4" ry="7" fill="#4d5238"/><circle cy="-5" r="4" fill="#6d7650"/><path d="M0 3L-6 10" stroke="#4d5238" stroke-width="2"/></g><g class="supply-crate" transform="translate(0 -11)" shape-rendering="crispEdges"><rect x="-5" y="-5" width="10" height="9" fill="#a76f37" stroke="#3f2a19" stroke-width="1.5"/><path d="M-3 -4V3M0 -4V3M3 -4V3" stroke="#d09a54" stroke-width="1.5"/><path d="M-4 2L4 -3" stroke="#70411f" stroke-width="2"/><path d="M-6 -6H6V-3H-6ZM-6 3H6V6H-6Z" fill="#bb8042" stroke="#50331d" stroke-width="1"/><path d="M-4 -5H4M-4 5H4" stroke="#e0ad68" stroke-width=".8"/></g><title>${r.kind === 'stores' ? 'Supply carriers bringing stores from the hospital rear' : 'Replacement party moving to the supply trench'}</title></g>`;
  }).join('');
}

export function fieldGunArt(x, y) {
  return `<g class="field-gun" transform="translate(${x} ${y})${uprightAt(51,-6)}" shape-rendering="crispEdges">
    <path d="M-32 16H25L32 20 23 24H-32Z" fill="#211d18" opacity=".64"/>
    <path d="M-30 15L-13 1H12L16 6-24 18H-32Z" fill="#4b4938" stroke="#201f1a" stroke-width="2.8"/>
    <path d="M-27 14L-10 3H7" fill="none" stroke="#8a7a55" stroke-width="2"/>
    <path d="M-7 0V-15H-1V-18H16V-14H20V4H14V7H-2V3Z" fill="#63583e" stroke="#201f1a" stroke-width="2.8"/>
    <path d="M-4 -14H15V-9H-4Z" fill="#8a7a55"/><path d="M16 -12V3" stroke="#4b4938" stroke-width="2"/>
    <path d="M8 -11H44V-9H51V-3H44V-1H8Z" fill="#676047" stroke="#211f1a" stroke-width="2.8"/>
    <path d="M10 -10H45V-8H10Z" fill="#948568"/><path d="M12 -4H46V-2H12Z" fill="#403b2d"/>
    <path d="M46 -10H51V-2H46Z" fill="#7a6a4c"/><path d="M49 -8H52V-4H49Z" fill="#1b1b17"/>
    <path d="M-4 -5H8V3H-4Z" fill="#303027"/><path d="M-1 -5H7" stroke="#766849"/>
    <path d="M-11 0H1V3H5V7H8V17H5V22H1V25H-11V22H-15V17H-18V7H-15V3H-11Z" fill="#262720" stroke="#1b1b17" stroke-width="2.8"/>
    <path d="M-10 3H0V6H4V18H0V21H-10V18H-14V6H-10Z" fill="#8a7a55"/>
    <path d="M-9 6H-1V9H2V15H-1V18H-9V15H-12V9H-9Z" fill="#403b2d"/>
    <path d="M-5 6V18M-11 12H1M-9 8L-1 16M-1 8L-9 16" stroke="#9f8b5b" stroke-width="1.5"/>
    <rect x="-7" y="10" width="4" height="4" fill="#a18a5a" stroke="#403b2d"/>
  </g>`;
}

export function rearAssets() {
  const s = G.sides[0],
    bar = (x, y, left, total, row = 0) => {
      const p = Math.max(0, Math.min(1, 1 - left / total));
      return `<g class="rear-progress" transform="translate(${x - 18} ${y - 37 + row * 5})"><rect width="36" height="3" rx="1.5" fill="#191b15" opacity=".85"/><rect width="${(36 * p).toFixed(1)}" height="3" rx="1.5" fill="#d8c27f"/></g>`;
    },
    crew = (x, y, turn = 0) => `<g class="rear-crew current-soldier" transform="translate(${x} ${y})${uprightAt(0,12.75)} scale(.75)">${soldierSpriteMarkup({
      side: 0
    }, null, 'stand')}</g>`,
    label = t => `<text transform="${uprightAt(0,39)}" x="0" y="39" text-anchor="middle" fill="#e5d9bb" font-size="8" font-weight="900" letter-spacing="1" paint-order="stroke" stroke="#171914" stroke-width="3">${t}</text>`,
    officers = (() => {
      const selected = G.ui.radial?.type === 'hq';
      return `<g class="rear-object ${selected ? 'selected' : ''}" data-act="object" data-arg="hq" transform="translate(-82 95)"><g class="object-art officers-camp">${angledBattlefield() ? angledTentArt(false) : `<ellipse cx="0" cy="8" rx="43" ry="26" fill="#201c17" opacity=".42"/><rect x="-34" y="-20" width="68" height="40" rx="2" fill="#746b4d" stroke="#29271f" stroke-width="4"/><path d="M-34 -20L0 -10 34 -20M0 -10V20" fill="none" stroke="#b2a374" stroke-width="2"/><path d="M-27 -15L-22 -4M27 -15L22 -4M-28 11L-17 15M28 11L17 15" fill="none" stroke="#c1ae7d" stroke-width="1" opacity=".42"/><path d="M-10 20L0 8 10 20" fill="#29251d" stroke="#a49368" stroke-width="1.5"/><path d="M-35 -20L-42 -26M35 -20L42 -26M-35 20L-42 27M35 20L42 27" stroke="#81724e" stroke-width="1.5"/><circle cx="-42" cy="-26" r="2" fill="#aa9362"/><circle cx="42" cy="-26" r="2" fill="#aa9362"/><rect x="38" y="-8" width="17" height="13" fill="#624b34" stroke="#29251e" stroke-width="2"/><path d="M40 -5H53M45 -8V5" stroke="#a98355" stroke-width="1"/><rect x="-49" y="5" width="12" height="12" fill="#524630" stroke="#24231d"/><circle cx="-43" cy="1" r="3" fill="#25241e"/><path d="M-43 1Q-35 -8 -30 -2" fill="none" stroke="#2c2b23" stroke-width="1.5"/>`}${crew(45, 18, -25)}</g>${label('OFFICERS')}<rect x="-57" y="-34" width="114" height="78" fill="transparent"/><title>Officers’ command tent</title></g>`;
    })(),
    cannons = (() => {
      const selected = G.ui.radial?.type === 'cannon';
      const state = !s.shells ? 'EMPTY' : s.gunReload > 0 ? 'RELOADING' : 'READY';
      return `<g class="rear-object ${selected ? 'selected' : ''}" data-act="object" data-arg="cannon" transform="translate(-88 260)"><g class="object-art artillery-position"><ellipse cx="4" cy="13" rx="53" ry="31" fill="#211d18" opacity=".42"/>${fieldGunArt(-15, -17)}${fieldGunArt(-5, 20)}${crew(-43, -22, 35)}${crew(28, 24, -40)}<rect x="-47" y="24" width="13" height="11" fill="#5d4a32" stroke="#25231c" stroke-width="2"/><path d="M-44 27H-37M-44 31H-37" stroke="#98754d"/><path d="M42 -12h8v-6h-8z M43 -16h6" fill="#4e5149" stroke="#2d322f"/></g>${label('CANNONS · ' + s.shells + ' · ' + state)}<rect x="-61" y="-39" width="122" height="84" fill="transparent"/><title>Field artillery · ${state.toLowerCase()} · ${s.shells} shells available</title></g>`;
    })(),
    hospital = (() => {
      const selected = G.ui.radial?.type === 'hospital',
        beds = G.men.filter(m => m.alive && m.side === 0 && m.role === 'hospital').length;
      return `<g class="rear-object ${selected ? 'selected' : ''}" data-act="object" data-arg="hospital" transform="translate(-82 425)"><g class="object-art aid-station">${angledBattlefield() ? angledTentArt(true) : `<ellipse cx="0" cy="9" rx="44" ry="27" fill="#211d18" opacity=".42"/><rect x="-35" y="-21" width="70" height="42" rx="2" fill="#938875" stroke="#2a2822" stroke-width="4"/><path d="M-35 -21L0 -10 35 -21M0 -10V21" fill="none" stroke="#c6bba0" stroke-width="2"/><path d="M-28 -15L-22 -3M28 -15L22 -3M-28 12L-17 16M28 12L17 16" fill="none" stroke="#d2c7ac" stroke-width="1" opacity=".38"/><path d="M-10 21L0 8 10 21" fill="#302b24" stroke="#b7aa8e" stroke-width="1.5"/><path d="M-5 -5H5V1H11V11H5V17H-5V11H-11V1H-5Z" fill="#a94338" stroke="#e5dac2" stroke-width="1"/><path d="M-36 -21L-43 -27M36 -21L43 -27M-36 21L-43 28M36 21L43 28" stroke="#897a5c" stroke-width="1.5"/><g transform="translate(45 10)"><rect x="-6" y="-16" width="12" height="32" fill="#68543d" stroke="#27231d" stroke-width="2"/><path d="M-4 -11H4M-4 11H4" stroke="#b1966c"/><path d="M-10 -16H10M-10 16H10" stroke="#3b3228" stroke-width="2"/></g><rect x="-51" y="8" width="12" height="12" fill="#665139" stroke="#29251e" stroke-width="2"/>`}${crew(-46, -10, 20)}</g>${label(`HOSPITAL · ${beds} IN CARE`)}<rect x="-59" y="-36" width="118" height="82" fill="transparent"/><title>Field hospital and dressing station · ${beds} in care</title></g>`;
    })();
  return `<g class="rear-area">${officers}<g class="officers-support-progress"><title>Support readiness · stores ${Math.ceil(s.cool.supply)}s · replacements ${Math.ceil(s.cool.reinforce)}s</title>${bar(-82, 95, Math.max(s.cool.supply / 600, s.cool.reinforce / 900), 1)}</g>${cannons}${bar(-88, 260, SHELL_INTERVAL - G.shellSupply, SHELL_INTERVAL, 0)}${hospital}</g>`;
}

export function battlefieldBounds() {
  return battlefieldPaintBounds(battlefieldFraming());
}

export function battlefieldFraming() {
  const el = typeof document !== 'undefined' ? document.querySelector('.mapwrap') : null,
    sw = Math.max(1, el?.clientWidth || (typeof window !== 'undefined' ? window.innerWidth : 1150)),
    sh = Math.max(1, el?.clientHeight || (typeof window !== 'undefined' ? window.innerHeight : 520)),
    base = {
      x: -150,
      y: 0,
      w: 1150,
      h: 520
    },
    screenRatio = sw / sh,
    worldRatio = base.w / base.h;
  if (screenRatio < 1.12) {
    const w = 520 * screenRatio,
      center = Number.isFinite(G?.cameraX) ? G.cameraX : XS[Math.max(0, G?.F || 0)],
      x = clamp(center - w / 2, base.x, base.x + base.w - w);
    return {
      x,
      y: 0,
      w,
      h: 520
    };
  }
  if (screenRatio > worldRatio) {
    const w = base.h * screenRatio;
    return {
      x: base.x - (w - base.w) / 2,
      y: base.y,
      w,
      h: base.h
    };
  }
  const h = base.w / screenRatio;
  return {
    x: base.x,
    y: base.y - (h - base.h) / 2,
    w: base.w,
    h
  };
}

export function groundTextureUses(bounds) {
  let out = '',
    x0 = Math.floor(bounds.x / 1000),
    x1 = Math.ceil((bounds.x + bounds.w) / 1000),
    y0 = Math.floor(bounds.y / 520),
    y1 = Math.ceil((bounds.y + bounds.h) / 520);
  for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) out += `<use href="#ground-detail-tile" transform="translate(${x * 1000} ${y * 520})"/>`;
  return `<g class="ground-texture-tiles" pointer-events="none">${out}</g>`;
}

export function mapSvg() {
  if (!ART) write_ART({
    ground: groundTexture()
  });
  const bounds = battlefieldBounds(),
    viewBox = battlefieldBoxString(battlefieldViewBox(battlefieldFraming()));
  return `<svg class="map" viewBox="${viewBox}" preserveAspectRatio="xMidYMid meet" shape-rendering="crispEdges" image-rendering="pixelated" aria-label="${angledBattlefield() ? 'Angled 2.5D' : 'Top-down'} pixel-art view of a First World War trench battlefield"><defs>${unitColourFilter()}${mwOrdnanceDefs()}${communicationConditionDefs(bounds)}<filter id="earthy" x="-5%" y="-5%" width="110%" height="110%"><feTurbulence type="fractalNoise" baseFrequency=".085" numOctaves="2" seed="4" result="n"/><feDisplacementMap in="SourceGraphic" in2="n" scale="5" xChannelSelector="R" yChannelSelector="G"/></filter><linearGradient id="exitfloor" x1="1" x2="0" y1="0" y2="0"><stop offset="0" stop-color="#433629"/><stop offset="1" stop-color="#5f4f3c"/></linearGradient><filter id="blur"><feGaussianBlur stdDeviation="12"/></filter><radialGradient id="flareg"><stop offset="0" stop-color="#fff4d8" stop-opacity=".55"/><stop offset=".3" stop-color="#f2ecd4" stop-opacity=".3"/><stop offset=".7" stop-color="#dfe0d2" stop-opacity=".1"/><stop offset="1" stop-color="#d6dccf" stop-opacity="0"/></radialGradient><filter id="lampglow"><feGaussianBlur stdDeviation="4"/></filter><radialGradient id="lamplight"><stop offset="0" stop-color="#ffb65a" stop-opacity=".75"/><stop offset=".35" stop-color="#e98d3a" stop-opacity=".3"/><stop offset="1" stop-color="#e98d3a" stop-opacity="0"/></radialGradient><marker id="arrow" markerWidth="8" markerHeight="8" refX="5" refY="3" orient="auto"><path d="M0 0L6 3L0 6Z" fill="#eee5c8"/></marker><pattern id="earth" width="32" height="32" patternUnits="userSpaceOnUse"><rect width="32" height="32" fill="#493c32"/><rect x="3" y="5" width="5" height="3" fill="#57473b"/><rect x="18" y="3" width="4" height="4" fill="#40352d"/><rect x="11" y="16" width="7" height="3" fill="#514238"/><rect x="25" y="23" width="4" height="5" fill="#40352d"/><rect x="2" y="25" width="3" height="3" fill="#604d3e"/><rect x="22" y="12" width="5" height="3" fill="#40352d"/></pattern><g id="ground-detail-tile">${ART.ground}</g></defs><g class="battlefield-ground"><rect x="${bounds.x - 2}" y="${bounds.y - 2}" width="${bounds.w + 4}" height="${bounds.h + 4}" fill="url(#earth)"/>${groundTextureUses(bounds)}<rect class="field-ground" x="350" y="${bounds.y}" width="300" height="${bounds.h}" fill="url(#field-scars)" pointer-events="none"/>${fieldImpactArt()}${trenchNetworkArt(bounds)}${trenchUpgradeArt()}${mgEmplacements()}${waterSvg()}${linkSvg()}${rifleCrateAlcoves()}${craterSvg()}</g>${ownershipFlags()}${tutorial ? `<g font-family="var(--mw-font-body)" font-size="11" font-weight="900" letter-spacing="2"><text x="26" y="22" fill="#b9e4ef">YOUR SECTOR</text><text x="830" y="22" fill="#f0c1b4">ENEMY SECTOR</text></g>` : ''}${rearAssets()}${wireSvg(bounds)}${rifleStockCrates()}${companyRatsSvg()}${nightRect('night-ground', 'ground', bounds)}${machineGunSvg()}<g class="communication-hit-layer" pointer-events="none">${communicationHitArt()}</g><g class="bullet-layer" pointer-events="none"></g>${G.blasts.filter(b => !b.payload).map((b, i) => `<circle class="blast" style="visibility:${communicationBlastHidden(b) ? 'hidden' : 'visible'}" data-blast="${i}" cx="${b.x}" cy="${b.y}" r="${12 + b.age * 65}"/>`).join('')}<g class="bullet-impact-layer" pointer-events="none"></g>${G.ui.pointer ? `<circle class="aim-mark" cx="${G.ui.pointer.x}" cy="${G.ui.pointer.y}" r="13"/>` : ''}${G.hit && G.hit.until > performance.now() ? `<g class="impact" transform="translate(${G.hit.x} ${G.hit.y})"><circle r="17" fill="none" stroke="#f1d68a" stroke-width="4"/></g>` : ''}${G.dead.filter(d => d.side === 0 || d.witnessed).map(d => `<g class="corpse" transform="translate(${d.x} ${d.y}) scale(${(d.side === 0 ? 1 : -1) * UNIT_SCALE} ${UNIT_SCALE})">${soldierSpriteMarkup(d, null, 'dead')}</g>`).join('')}${angledBattlefield() ? '<g class="battlefield-troops">' : ''}${G.men.filter(s => enemySoldierVisible(s) && !(s.side === 0 && s.role === 'hospital' && !G.hospitalRuns.some(r => r.patient === s.id && (r.phase === 'in' || r.phase === 'out'))) && !(s.side === 0 && s.role === 'medic' && G.hospitalRuns.some(r => r.medic === s.id && r.phase === 'care'))).map(troopSvg).join('')}${angledBattlefield() ? '</g>' : ''}${mwOrdnanceCloudLayerSvg()}${mwOrdnanceBurstLayerSvg()}${mwOrdnanceShellLayerSvg()}${machineGunHitTargets()}${rifleCrateHitTargets()} ${fogLayer(bounds)}${nightRect('night-tint', 'units', bounds)}${rainLightingSvg(bounds)}${trenchLights()}<g class="very-light-layer" pointer-events="none">${flareSvg()}</g>${atmosphereSvg(bounds)}${rainSvg(bounds)}<g class="accessible-battlefield-layer" pointer-events="none">${accessibilityBattlefieldMarkup()}</g>${trenchHud()}${orderMoveTargets()}</svg>`;
}

export function openObject(key, ev) {
  const [type, arg] = key.split(':');
  const wrap = document.querySelector('.mapwrap'),
    r = wrap.getBoundingClientRect(),
    x = ev.clientX - r.left,
    y = ev.clientY - r.top;
  const scale = clamp(Math.min(r.width, r.height) / 400, .65, 1),
    reach = 190 * scale,
    mx = Math.min(r.width / 2, reach),
    my = Math.min(r.height / 2, reach);
  G.ui.ordersTab = null;
  G.ui.radial = {
    type,
    arg: Number.isNaN(+arg) ? arg : +arg,
    x: clamp(x, mx, r.width - mx),
    y: clamp(y, my, r.height - my),
    scale
  };
  draw();
}

export function write_machineGunPosition(value) { return machineGunPosition = value; }
export function write_machineGunSvg(value) { return machineGunSvg = value; }
export function write_machineGunHitTargets(value) { return machineGunHitTargets = value; }
export function write_mgEmplacements(value) { return mgEmplacements = value; }
export function write_openObject(value) { return openObject = value; }
export function write_mapSvg(value) { return mapSvg = value; }

export function install_trench_and_map_rendering() {
  linkVisualState = null;
  baseTroopSvg = troopSvg;
  write_troopSvg(function (s) {
    let html = baseTroopSvg(s);
    if (s.side !== 0) return html;
    const patientRun = G.hospitalRuns.find(r => r.patient === s.id && (r.phase === 'in' || r.phase === 'out'));
    if (patientRun && !patientRun.walking && patientRun.phase === 'in') html = html.replace('<g class="flipper">', '<g class="flipper" style="display:none">').replace('<g class="troop ', '<g class="troop on-stretcher ');
    const carryRun = s.role === 'medic' && G.hospitalRuns.find(r => r.medic === s.id && r.phase === 'in');
    if (carryRun) {
      const art = `<g class="stretcher-party" transform="scale(.85)">${soldierSpriteMarkup({
        side: 0
      }, null, 'stretcher')}</g>`;
      html = html.replace('<title>', art + '<title>');
    }
    return html;
  });
  baseRearAssets = rearAssets;
  rearAssets = function () {
    return `<g class="rear-network-and-assets">${baseRearAssets().replace(' IN CARE', ' PATIENTS')}${supplyPartyArt()}</g>`;
  };
  baseCompanyMarkup = companyMarkup;
  write_companyMarkup(function () {
    let html = baseCompanyMarkup();
    if (!G.ui.status) return html;
    const patients = G.men.filter(s => s.alive && s.side === 0 && s.role === 'hospital');
    if (!patients.length) return html;
    const rows = patients.map(s => {
      const r = G.hospitalRuns.find(x => x.patient === s.id);
      const status = r?.phase === 'in' ? r.walking ? 'Walking to the hospital' : 'Being carried to the hospital' : r?.phase === 'out' ? 'Walking back to the assigned trench' : s.recoverAt ? `In hospital · ${Math.ceil(Math.max(0, s.recoverAt - G.adminSeconds))} seconds of recovery remaining` : 'Awaiting a stretcher party';
      return `<p>✚ ${label(s)} — ${status}${s.recoveryEstimate ? ` · estimated care ${s.recoveryEstimate}s` : ''}</p>`;
    }).join('');
    return html.replace('</section></section>', `</section><section class="casualty-register"><h3>Hospital & evacuation</h3>${rows}</section></section>`);
  });
}
