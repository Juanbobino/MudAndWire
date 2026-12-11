// grenades. Installed by composition.js in the original registration order.
import { mwCanSee } from './soldier-vision.js';
import { G, app } from './runtime.js';
import { NEW_GAME_OPTIONS, OFF_MAP, XS, clamp, pick, rnd } from './configuration.js';
import { tSegDist } from './terrain-art.js';
import { init, mk, write_init, write_mk } from './initial-state.js';
import { byId, desc, inT, linkState, msg, owner, soldierMorale, stockLine, tn, wireX, write_desc } from './supplies-and-calendar.js';
import { casualty } from './casualties-and-rotation.js';
import { clearTrenchIdle, posOf, trenchXAt } from './movement-and-work.js';
import { addCrater } from './artillery-and-gas.js';
import { smoked } from './friendly-raids.js';
import { tick, visibleCombatTarget, write_tick } from './simulation.js';
import { communicationLinkPaths, mapSvg, write_mapSvg } from './trench-and-map-rendering.js';
import { draw, updateScene, write_updateScene } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { tourLoad, write_tourLoad } from './scripted-campaign-and-saves.js';
import { MW_AUDIO, atmosphereLive, atmosphereSettings, audioNoiseEvent, audioToneEvent, soundPlay, write_soundPlay } from './atmosphere-and-audio.js';
import { selectionOrdersMarkup, write_selectionOrdersMarkup } from './selection-orders.js';
import { mwDamageRoute } from './routes-and-hospital.js';
import { mwCutWire, mwDestroyGun, mwGunPosition, mwGuns } from './emplacements-and-wire.js';

export let MW_GRENADE, mwGrenadeMkBase, mwGrenadeInitBase, mwGrenadeLoadBase, mwGrenadeTickBase, mwGrenadeSoundBase, mwGrenadeMapBase, mwGrenadeSceneBase, mwGrenadePanelBase, mwGrenadeDescBase;

export function mwGrenadeState() {
  if (!G) return;
  G.grenadeShots ||= [];
  G.grenadeBursts ||= [];
  G.grenadeTransfer ??= 0;
  G.grenadeNextAt ||= [0, 0];
  if (G.ui.aiming === 'grenade') {
    G.ui.aiming = '';
    G.ui.pointer = null;
  }
  delete G.ui.grenadeIds;
  for (let t = 0; t < 6; t++) G.trenches[t].grenadeStock ??= t === 0 || t === 5 ? 18 : t === 1 || t === 4 ? 8 : 0;
  for (const s of G.men) {
    s.grenades ??= s.role === 'line' && (s.side === 0 ? s.t === G.F : s.t === G.F + 1) ? 1 : 0;
    s.grenadeIssue ??= 0;
    s.grenadeReady ??= 0;
  }
}

export function mwGrenadeFit(s) {
  return !!(s && s.alive && !s.wounded && (s.role === 'assault' || s.role === 'line') && (s.grenades || 0) > 0 && G.seconds >= (s.grenadeReady || 0) && soldierMorale(s) >= 20);
}

export function mwGrenadeThrow(s, x, y) {
  const p = posOf(s),
    distance = Math.hypot(x - p.x, y - p.y);
  if (distance > MW_GRENADE.range || !s.alive || s.wounded || s.grenades <= 0 || G.seconds < (s.grenadeReady || 0)) return false;
  s.grenades--;
  s.grenadeReady = G.seconds + 5;
  s.grenadeThrowUntil = G.seconds + .32;
  clearTrenchIdle(s);
  const spread = 4 + (s.fat || 0) / 25,
    landingX = x + rnd(-spread, spread),
    landingY = clamp(y + rnd(-spread, spread), 0, 520);
  G.grenadeShots.push({
    side: s.side,
    throwerId: s.id,
    ox: p.x,
    oy: p.y,
    tx: landingX,
    ty: landingY,
    at: G.seconds
  });
  return true;
}

export function mwGrenadeSafeTarget(side, x, y) {
  return !G.men.some(s => s.alive && !s.wounded && s.side === side && !OFF_MAP.includes(s.role) && Math.hypot(posOf(s).x - x, posOf(s).y - y) < 31);
}

export function mwGrenadeAutoStep() {
  if (!G.assault.some(a => a && !a.returning)) return;
  for (let side = 0; side < 2; side++) {
    if (!G.grenadeNextAt[side]) G.grenadeNextAt[side] = G.seconds + rnd(1.5, 3);
    if (G.seconds < G.grenadeNextAt[side]) continue;
    const choices = [],
      attack = G.assault[side],
      defence = G.assault[1 - side];
    // An assault party can bomb a suspected trench before its hidden defenders rise.
    if (attack && !attack.returning && !attack.engaged && (attack.approachGrenades || 0) < 2) {
      for (const id of attack.ids) {
        const s = byId(id);
        if (!mwGrenadeFit(s)) continue;
        const p = posOf(s),
          target = {
            x: trenchXAt(attack.to, p.y),
            y: p.y
          },
          distance = Math.hypot(target.x - p.x, target.y - p.y);
        if (distance >= 50 && distance <= MW_GRENADE.range && mwGrenadeSafeTarget(side, target.x, target.y)) choices.push({
          s,
          target,
          attack
        });
      }
    }
    // Sentries throw at a visible approaching wave, not into their own trench melee.
    if (defence && !defence.returning) {
      for (const s of inT(defence.to, side)) {
        if (!mwGrenadeFit(s) || s.role !== 'line') continue;
        const p = posOf(s);
        for (const id of defence.ids) {
          const target = byId(id);
          if (!target?.alive || target.wounded || !mwCanSee(s, target)) continue;
          const q = posOf(target),
            distance = Math.hypot(q.x - p.x, q.y - p.y);
          if (distance < 33 || distance > MW_GRENADE.range || smoked(p.x, p.y, q.x, q.y) || !mwGrenadeSafeTarget(side, q.x, q.y)) continue;
          choices.push({
            s,
            target: q
          });
          break;
        }
      }
    }
    if (choices.length) {
      const choice = pick(choices);
      if (mwGrenadeThrow(choice.s, choice.target.x, choice.target.y)) {
        if (choice.attack) choice.attack.approachGrenades = (choice.attack.approachGrenades || 0) + 1;
        G.grenadeNextAt[side] = G.seconds + rnd(8, 12);
        continue;
      }
    }
    G.grenadeNextAt[side] = G.seconds + 1.5;
  }
}

export function mwGrenadeBlast(shot) {
  const x = shot.tx,
    y = shot.ty;
  addCrater(x, y, {
    grenade: true
  });
  G.grenadeBursts.push({
    x,
    y,
    at: G.seconds,
    seed: Math.round((x * 13 + y * 7 + shot.at * 11) % 10000)
  });
  soundPlay('grenade', {
    pan: clamp((x - 500) / 500, -1, 1)
  });
  let inside = -1;
  for (let t = 0; t < 6; t++) if (Math.abs(x - trenchXAt(t, y)) < 23) {
    inside = t;
    break;
  }
  for (const s of G.men.filter(s => s.alive && !s.wounded && !OFF_MAP.includes(s.role) && s.role !== 'hospital')) {
    const p = posOf(s),
      distance = Math.hypot(p.x - x, p.y - y);
    if (distance > MW_GRENADE.blast) continue;
    const sheltered = !!s.rest?.shelter || s.role === 'sleep' && s.t !== G.F;
    const shelterLine = XS.findIndex((_, t) => Math.abs(p.x - trenchXAt(t, p.y)) < 23);
    const trenchCover = shelterLine >= 0 && inside !== shelterLine;
    const chance = (.58 - .38 * distance / MW_GRENADE.blast) * (sheltered ? .18 : trenchCover ? .28 : 1);
    if (!sheltered) {
      s.shaken = Math.max(s.shaken || 0, distance < 12 ? 8 : 4);
      s.morale = clamp(soldierMorale(s) - (distance < 12 ? 2 : 1));
    }
    if (Math.random() < chance) casualty(s, p.x, p.y, 'in a grenade blast');
  }
  if (inside >= 0) {
    const T = G.trenches[inside];
    T.cond = Math.max(0, T.cond - 2.5 * (1 - .12 * (T.upgrade || 0)));
    T.supp = Math.max(T.supp, 1.5);
  }
  for (let t = 0; t < 6; t++) {
    if (Math.abs(x - wireX(t)) < 17 && G.trenches[t].wire > 0) {
      const cut = mwCutWire(t, y, 22);
      if (cut > 0 && owner(t) === 0) msg(`Grenade fragments tear the ${tn(t)} wire near the burst.`);
    }
    for (const gun of mwGuns(t)) {
      const p = mwGunPosition(gun),
        d = Math.hypot(x - p.x, y - p.y);
      if (d > 19 || gun.mgDestroyed) continue;
      gun.mgCondition = Math.max(0, (gun.mgCondition ?? 100) - (d < 9 ? 55 : 25));
      gun.mgJam = Math.max(gun.mgJam || 0, G.seconds + 10);
      if (gun.mgCondition <= 0) mwDestroyGun(t, gun.index, owner(t) === 0 || G.assault[0]?.engaged && G.assault[0].to === t, 'a hand grenade');else if (owner(t) === 0) msg(`Grenade fragments jam gun ${gun.index + 1} in ${tn(t)} for a short time.`);
    }
  }
  for (let i = 0; i < G.links.length; i++) for (const path of communicationLinkPaths(i)) if (path.pts.some((p, k) => k && tSegDist({
    x,
    y
  }, path.pts[k - 1], p) < 12)) {
    mwDamageRoute(i, path.kind, 7);
    break;
  }
  if (shot.side === 0) msg(inside >= 0 && owner(inside) === 0 ? 'The grenade bursts inside a friendly trench. Check your men and the parapet.' : 'The grenade bursts. Enemy losses, if any, remain unconfirmed.');else if (x < 650) msg('An enemy grenade bursts near the line.');
}

export function mwGrenadeStep(dt) {
  if (!G.grenadeShots) mwGrenadeState();
  for (const shot of G.grenadeShots) if (!shot.exploded && G.seconds - shot.at >= MW_GRENADE.fuse) {
    shot.exploded = true;
    mwGrenadeBlast(shot);
  }
  G.grenadeShots = G.grenadeShots.filter(shot => !shot.exploded);
  G.grenadeBursts = G.grenadeBursts.filter(b => G.seconds - b.at < 1.85);
  G.grenadeTransfer += dt;
  if (G.grenadeTransfer >= MW_GRENADE.transfer) {
    G.grenadeTransfer -= MW_GRENADE.transfer;
    for (const [rear, support, link] of [[0, 1, 0], [5, 4, 4]]) if (stockLine(rear, rear === 0 ? 0 : 1) && stockLine(support, rear === 0 ? 0 : 1) && linkState(link) !== 'cut') {
      const T = G.trenches[rear],
        S = G.trenches[support],
        n = Math.min(T.grenadeStock, linkState(link) === 'damaged' ? 1 : 2);
      T.grenadeStock -= n;
      S.grenadeStock += n;
    }
  }
  for (const s of G.men) {
    s.grenades ??= 0;
    s.grenadeIssue ??= 0;
    s.grenadeReady ??= 0;
    if (!s.alive || s.wounded || s.role !== 'line' || !stockLine(s.t, s.side) || s.grenades >= MW_GRENADE.carry) {
      s.grenadeIssue = 0;
      continue;
    }
    const T = G.trenches[s.t];
    if (T.grenadeStock <= 0) {
      s.grenadeIssue = 0;
      continue;
    }
    s.grenadeIssue += dt;
    while (s.grenadeIssue >= MW_GRENADE.issue && s.grenades < MW_GRENADE.carry && T.grenadeStock > 0) {
      s.grenadeIssue -= MW_GRENADE.issue;
      s.grenades++;
      T.grenadeStock--;
    }
  }
  mwGrenadeAutoStep();
}

export function mwGrenadeBurstArt(b) {
  const age = G.seconds - b.at,
    f = n => n.toFixed(1),
    cl01 = n => Math.max(0, Math.min(1, n)),
    seed = b.seed || 0;
  const flash = cl01(1 - age / .19),
    fire = cl01((age - .035) / .075) * cl01((.44 - age) / .23);
  const earth = cl01((age - .09) / .14) * cl01((1.12 - age) / .58),
    smoke = cl01((age - .17) / .2) * cl01((1.85 - age) / 1.05);
  const debris = [];
  if (age < 1.3) for (let i = 0; i < 11; i++) {
    const angle = i * 2.399 + seed * .013,
      speed = 13 + i * 7 % 12,
      travel = Math.min(age, .85) * speed;
    const x = Math.cos(angle) * travel,
      y = Math.sin(angle) * travel - age * 12 + Math.max(0, age - .38) ** 2 * 27;
    debris.push(`<rect x="${f(x)}" y="${f(y)}" width="${i % 4 === 0 ? 3 : 2}" height="${i % 3 === 0 ? 3 : 2}" fill="${i % 3 === 0 ? '#ab8b62' : i % 3 === 1 ? '#493b31' : '#77634f'}" opacity="${f(cl01((1.3 - age) / .7))}"/>`);
  }
  const rise = cl01((age - .08) / .38) * 8,
    drift = (G.wind || 1) * Math.max(0, age - .18) * 6;
  return `<g class="grenade-burst" transform="translate(${f(b.x)} ${f(b.y)})" shape-rendering="crispEdges" pointer-events="none">
  ${flash ? `<g opacity="${f(flash)}" transform="scale(${f(.75 + age * 3)})"><path d="M0 -16L3 -6L11 -11L7 -2L17 1L7 4L11 12L2 7L-1 16L-4 7L-13 10L-8 2L-17 -2L-6 -5L-9 -13L-2 -7Z" fill="#e9bb71" stroke="#5d432e" stroke-width="1"/><path d="M0 -9L2 -3L8 -6L4 0L9 2L3 3L5 8L0 5L-3 9L-4 4L-9 5L-5 0L-8 -5L-2 -3Z" fill="#f2e3b2"/></g>` : ''}
  ${fire ? `<g opacity="${f(fire)}" transform="scale(${f(.8 + age * 1.25)})"><path d="M-15 2L-10 -5L-5 -3L-2 -16L3 -7L9 -13L9 -3L16 -2L12 5L4 7L0 13L-5 7L-12 8Z" fill="#9d5e36" stroke="#40372f" stroke-width="1.2"/><path d="M-8 2L-4 -5L0 -4L3 -10L5 -2L10 1L5 5L-4 6Z" fill="#d5a35b"/></g>` : ''}
  ${earth ? `<g opacity="${f(earth)}" transform="translate(0 -${f(rise)})"><path d="M-22 8L-19 1L-14 -1L-13 -10L-7 -9L-4 -20L2 -16L6 -23L11 -11L17 -10L17 -2L23 4L19 10L8 9L3 14L-8 10Z" fill="#433b34" stroke="#302c29" stroke-width="1.5"/><path d="M-19 3L-13 1L-9 -9L-5 -8L-3 -17L1 -13L4 -17L9 -9L14 -7L17 2L8 0L4 7L-8 4Z" fill="#766653"/><path d="M-13 1L-7 -1L-5 -10L-2 -8M5 -12L9 -5L15 -4" fill="none" stroke="#b09876" stroke-width="2" opacity=".8"/></g>` : ''}
  ${debris.join('')}
  ${smoke ? `<g opacity="${f(smoke * .78)}" transform="translate(${f(drift)} -${f(Math.max(0, age - .22) * 7)})"><path d="M-21 7v-7h4v-7h8v-5h8v-5h9v6h7v5h5v7h-5v7h-29v-2Z" fill="#53524d" stroke="#373a37" stroke-width="1.4"/><path d="M-14 -4v-5h7v-5h6v4h8v-4h4v8h6v5H2v4h-13v-3h-7v-4Z" fill="#77736b" opacity=".72"/><path d="M-20 8h39" stroke="#302d2b" stroke-width="3" opacity=".55"/></g>` : ''}
 </g>`;
}

export function mwGrenadeArt() {
  const f = n => n.toFixed(1),
    out = [];
  for (const shot of G.grenadeShots || []) {
    const age = G.seconds - shot.at,
      p = clamp(age / MW_GRENADE.flight, 0, 1),
      x = shot.ox + (shot.tx - shot.ox) * p,
      y = shot.oy + (shot.ty - shot.oy) * p - Math.sin(p * Math.PI) * 20;
    if (age < MW_GRENADE.flight) {
      out.push(shot.side === 0 ? `<g transform="translate(${f(x)} ${f(y)}) rotate(${f(p * 180)})"><rect x="-2.5" y="-3.5" width="5" height="7" rx="1" fill="#373b2e" stroke="#c2b58a" stroke-width=".7"/><path d="M-2 -1h4M-2 1h4" stroke="#687057" stroke-width=".6"/><rect x="-1.3" y="-4.5" width="2.6" height="1" fill="#a59972"/></g>` : `<g transform="translate(${f(x)} ${f(y)}) rotate(${f(p * 150)})"><path d="M0 0v7" stroke="#9b7a4e" stroke-width="1.7"/><rect x="-2.6" y="-4" width="5.2" height="5" fill="#36382e" stroke="#b0a17b" stroke-width=".6"/></g>`);
    } else out.push(`<g transform="translate(${f(shot.tx)} ${f(shot.ty)})" opacity="${(1 - .12 * (age - MW_GRENADE.flight)).toFixed(2)}"><rect x="-3" y="-2" width="6" height="4" fill="#373b2e" stroke="#b8aa84" stroke-width=".6"/><path d="M0 -3q2 -3 0 -5" fill="none" stroke="#a8a39a" stroke-width=".8" opacity=".55"/></g>`);
  }
  for (const b of G.grenadeBursts || []) out.push(mwGrenadeBurstArt(b));
  for (const s of G.men.filter(s => s.alive && !s.wounded && s.grenadeThrowUntil > G.seconds)) {
    const p = posOf(s),
      dir = s.side === 0 ? 1 : -1;
    out.push(`<g transform="translate(${f(p.x)} ${f(p.y)}) scale(${dir} 1)"><path d="M2 -7L9 -16l4 2" fill="none" stroke="#292a21" stroke-width="4"/><path d="M2 -7L9 -16" fill="none" stroke="#666746" stroke-width="2.5"/><rect x="11" y="-17" width="3" height="3" fill="#c6b289"/></g>`);
  }
  return out.join('');
}


export function install_grenades() {
  MW_GRENADE = {
    carry: 2,
    range: 76,
    flight: .72,
    fuse: 1.55,
    blast: 27,
    issue: 9,
    transfer: 18
  };
  mwGrenadeMkBase = mk;
  write_mk(function (side, t, role = 'line', xp = 0) {
    const s = mwGrenadeMkBase(side, t, role, xp);
    s.grenades = role === 'line' && (side === 0 ? t === G.F : t === G.F + 1) ? 1 : 0;
    s.grenadeIssue = 0;
    s.grenadeReady = 0;
    return s;
  });
  mwGrenadeInitBase = init;
  write_init(function (options = NEW_GAME_OPTIONS) {
    const value = mwGrenadeInitBase(options);
    mwGrenadeState();
    for (const s of G.men) if (s.role === 'mg') s.grenades = 0;
    return value;
  });
  mwGrenadeLoadBase = tourLoad;
  write_tourLoad(function () {
    const value = mwGrenadeLoadBase();
    if (G) {
      mwGrenadeState();
      draw();
    }
    return value;
  });
  mwGrenadeTickBase = tick;
  write_tick(function (dt) {
    mwGrenadeTickBase(dt);
    if (G && !G.result) mwGrenadeStep(dt);
  });
  mwGrenadeSoundBase = soundPlay;
  write_soundPlay(function (kind, options = {}) {
    if (kind !== 'grenade') return mwGrenadeSoundBase(kind, options);
    if (!MW_AUDIO || !atmosphereLive() || atmosphereSettings().combatVolume <= 0) return;
    const pan = options.pan || 0;
    audioNoiseEvent(MW_AUDIO.combat, .09, .08, 1700, pan);
    audioNoiseEvent(MW_AUDIO.combat, .07, .29, 280, pan, .025);
    audioToneEvent(MW_AUDIO.combat, 74, 38, .024, .32, 'triangle', pan);
  });
  mwGrenadeMapBase = mapSvg;
  write_mapSvg(function () {
    return mwGrenadeMapBase().replace('<g class="ordnance-cloud-layer"', `<g class="hand-grenade-layer" pointer-events="none">${mwGrenadeArt()}</g><g class="ordnance-cloud-layer"`);
  });
  mwGrenadeSceneBase = updateScene;
  write_updateScene(function () {
    mwGrenadeSceneBase();
    const layer = app.querySelector('.hand-grenade-layer');
    if (layer) {
      const art = mwGrenadeArt();
      if (layer.dataset.art !== art) {
        layer.innerHTML = art;
        layer.dataset.art = art;
      }
    }
  });
  mwGrenadePanelBase = selectionOrdersMarkup;
  write_selectionOrdersMarkup(function () {
    let html = mwGrenadePanelBase();
    if (!html) return html;
    const wave = G.assault[0],
      ids = G.ui.radial?.type === 'assault' && wave ? wave.ids : G.selection,
      carried = (ids || []).map(byId).filter(s => s?.alive).reduce((n, s) => n + (s.grenades || 0), 0);
    return html.replace(' · Morale ', ` · Grenades ${carried} (auto) · Morale `);
  });
  mwGrenadeDescBase = desc;
  write_desc(function (s) {
    const v = mwGrenadeDescBase(s);
    return s.side === 0 && s.role !== 'mg' ? v + ` · ${s.grenades || 0}/${MW_GRENADE.carry} grenades` : v;
  });
  for (const lesson of TUTORIAL_LESSONS) if (lesson.id === 'assault') lesson.text += ' Riflemen carry a few hand grenades. They throw automatically while closing on a trench or defending against a visible assault, when they judge their own side clear. A throw can still land short and harm friends. Grenades are issued only at a safe ammunition stock; order men back there yourself.';
}
