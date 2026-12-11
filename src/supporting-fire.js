// supporting fire. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { pick, rnd } from './configuration.js';
import { label, msg } from './supplies-and-calendar.js';
import { posOf } from './movement-and-work.js';
import { enemySoldierVisible, fireRifleRound, visibleCombatTarget, write_fireRifleRound, write_rifleCombatStep } from './simulation.js';
import { mapSvg, write_mapSvg } from './trench-and-map-rendering.js';
import { updateScene, write_updateScene } from './scene-and-interface.js';
import { MW_AUDIO, MW_AUDIO_RANDOM, atmosphereLive, atmosphereSettings, audioPan } from './atmosphere-and-audio.js';
import { mwCanTarget, mwVisionInvalidate } from './soldier-vision.js';

export let mwFireVisuals, mwRifleFeedbackBase, mwFightMapBase, mwFightSceneBase;

export function mwRecordMuzzle(s, bullet) {
  if (!bullet || !s?.alive || s.side === 1 && !enemySoldierVisible(s)) return;
  if (mwFireVisuals.game !== G) mwFireVisuals = {
    game: G,
    flashes: []
  };
  const from = posOf(s),
    to = {
      x: bullet.tx,
      y: bullet.ty
    },
    dx = to.x - from.x,
    dy = to.y - from.y,
    len = Math.hypot(dx, dy) || 1;
  mwFireVisuals.flashes.push({
    at: Math.max(G.seconds, bullet.startAt ?? G.seconds),
    x: bullet.originX ?? bullet.x,
    y: bullet.originY ?? bullet.y,
    ux: dx / len,
    uy: dy / len
  });
  mwFireVisuals.flashes = mwFireVisuals.flashes.filter(f => G.seconds - f.at < .15).slice(-24);
}

export function mwSupportingFire(s, target, delay) {
  if (s.rounds <= 0 || !mwCanTarget(s, target)) return;
  const from = posOf(s),
    to = posOf(target),
    dx = to.x - from.x,
    dy = to.y - from.y,
    len = Math.hypot(dx, dy) || 1,
    ux = dx / len,
    uy = dy / len,
    spread = (MW_AUDIO_RANDOM() - .5) * 12;
  s.rounds--;
  if (s.side === 0 && !s.rounds) msg(`${label(s)} has no rifle rounds left. Order him back to a rear stock to rearm.`);
  const tx = to.x - ux * 4 + uy * spread,
    ty = to.y - uy * 4 - ux * spread,
    x = from.x + ux * 7,
    y = from.y + uy * 4,
    flight = Math.hypot(tx - x, ty - y) || 1,
    shotUx = (tx - x) / flight,
    shotUy = (ty - y) / flight;
  const bullet = {
    x,
    y,
    originX: x,
    originY: y,
    tx,
    ty,
    vx: shotUx * 780,
    vy: shotUy * 780,
    ux: shotUx,
    uy: shotUy,
    side: s.side,
    rifle: true,
    hit: false,
    suppressId: target.id,
    visionValidated: true,
    visionShooter: s.id,
    startAt: G.seconds + delay
  };
  G.bullets.push(bullet);
  s.visionFiredAt = G.seconds;
  mwVisionInvalidate();
  mwRecordMuzzle(s, bullet);
  if (MW_AUDIO && atmosphereLive() && atmosphereSettings().combatVolume > 0) {
    const buffer = MW_AUDIO.samples[s.side === 0 ? 'friendlyRifle' : 'enemyRifle'];
    if (buffer) {
      const c = MW_AUDIO.context,
        source = c.createBufferSource(),
        gain = c.createGain();
      source.buffer = buffer;
      gain.gain.value = .105;
      source.connect(gain);
      const pan = audioPan(gain, MW_AUDIO.combat, s.side === 0 ? -.2 : .2);
      source.start(c.currentTime + delay);
      source.onended = () => {
        source.disconnect();
        gain.disconnect();
        pan?.disconnect();
      };
    }
  }
}

export function mwMuzzleMarkup() {
  if (mwFireVisuals.game !== G) return '';
  return mwFireVisuals.flashes.filter(f => G.seconds >= f.at && G.seconds - f.at < .13).map(f => `<path d="M${(f.x - f.uy * 1.6).toFixed(1)} ${(f.y + f.ux * 1.6).toFixed(1)}L${(f.x + f.ux * 5).toFixed(1)} ${(f.y + f.uy * 5).toFixed(1)}L${(f.x + f.uy * 1.6).toFixed(1)} ${(f.y - f.ux * 1.6).toFixed(1)}Z" fill="#e4c185" opacity="${(1 - (G.seconds - f.at) / .13).toFixed(2)}"/>`).join('');
}


export function install_supporting_fire() {
  mwFireVisuals = {
    game: null,
    flashes: []
  };
  mwRifleFeedbackBase = fireRifleRound;
  write_fireRifleRound(function (s, target) {
    const before = G.bullets.length;
    mwRifleFeedbackBase(s, target);
    if (G.bullets.length > before) mwRecordMuzzle(s, G.bullets.at(-1));
  });
  write_rifleCombatStep(function (step) {
    for (let side = 0; side < 2; side++) {
      G.rifleClock[side] = Math.max(0, G.rifleClock[side] - step);
      if (G.rifleClock[side] > 0) continue;
      const targets = G.men.filter(s => s.alive && visibleCombatTarget(side, s) && ['line', 'mg', 'assault', 'retreat', 'sleep', 'waking', 'restTravel'].includes(s.role));
      const shooters = G.men.filter(s => s.alive && s.side === side && !s.wounded && s.rounds > 0 && (s.role === 'assault' || s.role === 'line' && G.assault.some(a => a && a.to === s.t)));
      if (!shooters.length || !targets.length) {
        G.rifleClock[side] = .45;
        continue;
      }
      const shooter = pick(shooters),
        from = posOf(shooter),
        visible = targets.filter(t => {
          const p = posOf(t);
          return Math.hypot(p.x - from.x, p.y - from.y) < 520 && mwCanTarget(shooter, t);
        });
      if (!visible.length) {
        G.rifleClock[side] = .7;
        continue;
      }
      const nearest = (s, list) => {
        const p = posOf(s);
        return list.reduce((best, t) => {
          const q = posOf(t);
          return !best || Math.hypot(q.x - p.x, q.y - p.y) < best.d ? {
            t,
            d: Math.hypot(q.x - p.x, q.y - p.y)
          } : best;
        }, null)?.t;
      };
      fireRifleRound(shooter, nearest(shooter, visible));
      G.rifleClock[side] = rnd(2.2, 3.2);
      const extras = shooters.filter(s => s !== shooter && s.rounds > 2).sort((a, b) => a.id - b.id),
        count = Math.min(2, Math.floor(shooters.length / 3));
      const start = extras.length ? Math.floor(MW_AUDIO_RANDOM() * extras.length) : 0;
      for (let i = 0; i < Math.min(count, extras.length); i++) {
        const soldier = extras[(start + i) % extras.length],
          target = nearest(soldier, targets.filter(t => mwCanTarget(soldier, t)));
        if (target) {
          const p = posOf(soldier),
            q = posOf(target);
          if (Math.hypot(p.x - q.x, p.y - q.y) < 520) mwSupportingFire(soldier, target, .14 + i * .18);
        }
      }
    }
  });
  mwFightMapBase = mapSvg;
  write_mapSvg(function () {
    return mwFightMapBase().replace('<g class="bullet-layer"', `<g class="mw-muzzle-layer" pointer-events="none">${mwMuzzleMarkup()}</g><g class="bullet-layer"`);
  });
  mwFightSceneBase = updateScene;
  write_updateScene(function () {
    mwFightSceneBase();
    const map = app.querySelector('svg.map');
    if (!map) return;
    let layer = map.querySelector('.mw-muzzle-layer');
    if (!layer) {
      layer = map.querySelector('.mw-muzzle-fallback');
    }
    if (layer) {
      const html = mwMuzzleMarkup();
      if (layer.dataset.art !== html) {
        layer.innerHTML = html;
        layer.dataset.art = html;
      }
    }
  });
  
  // Artillery presentation: live keyed layers share the existing simulation trajectory.
  // This state is visual only; ammunition, flight times, impacts and cloud effects stay in G.
}
