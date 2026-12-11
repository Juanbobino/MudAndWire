// lighting and lifecycle. Installed by composition.js in the original registration order.
import { G, toastTimer, write_toastTimer } from './runtime.js';
import { TOUR_DAYS } from './configuration.js';
import { dayPhase, msg, nightStrength, nightTone } from './supplies-and-calendar.js';
import { loop } from './simulation.js';
import { draw } from './scene-and-interface.js';
import { tourLog, tourReview } from './scripted-campaign-and-saves.js';
import { atmosphereUnlock, soundPlay } from './atmosphere-and-audio.js';

// Keep soldier hues neutral as the shared battlefield lighting grows darker.
export function unitColourTransfer(kind = 'equipment') {
  const tone = nightTone(),
    strength = nightStrength();
  const rgb = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);
  const tint = rgb(tone.units),
    original = rgb(nightColor());
  return tint.map((channel, i) => {
    const multiplier = 1 - tone.o + tone.o * channel;
    if (kind === 'soldier') return {
      slope: (1 - .48 * tone.k) / multiplier,
      intercept: 0
    };
    return {
      slope: (1 - strength) / multiplier,
      intercept: strength * original[i] / multiplier
    };
  });
}

export function unitColourFilter() {
  return [['unit-colours', 'equipment'], ['soldier-colours', 'soldier']].map(([id, kind]) => {
    const channels = unitColourTransfer(kind);
    return `<filter id="${id}" color-interpolation-filters="sRGB"><feComponentTransfer>${channels.map((c, i) => `<feFunc${'RGB'[i]} type="linear" slope="${c.slope}" intercept="${c.intercept}"/>`).join('')}</feComponentTransfer></filter>`;
  }).join('');
}

export function nightColor() {
  return dayPhase() === 'DAWN' || dayPhase() === 'DUSK' ? '#78543d' : '#17203a';
}

export function playAttackWhistle() {
  atmosphereUnlock();
  soundPlay('whistle');
}

export function toast(s) {
  let el = document.querySelector('.command-toast') || document.querySelector('.toast');
  if (!el) return;
  el.textContent = s;
  el.classList.add('on');
  clearTimeout(toastTimer);
  write_toastTimer(setTimeout(() => el.classList.remove('on'), 2600));
}

export function start() {
  if (G.running || G.result) return;
  G.started = true;
  G.running = true;
  if (!G.seconds) msg('The line is live. Keep the trenches connected, supplied and manned.');
  G.lastFrame = performance.now();
  G.frameId = requestAnimationFrame(loop);
  draw();
}

export function pause() {
  G.running = false;
  if (G.frameId) cancelAnimationFrame(G.frameId);
  G.frameId = null;
  draw();
}

export function finish(text, won) {
  if (G.result) return;
  if (G.tour) {
    tourReview(G.tour.chapter, G.dayCount <= TOUR_DAYS);
    tourLog('Final company return', text);
  }
  G.running = false;
  G.result = text;
  G.won = won;
  msg(text);
}

// ---------- casualties ----------

export function write_finish(value) { return finish = value; }

export function install_lighting_and_lifecycle() {
  
}
