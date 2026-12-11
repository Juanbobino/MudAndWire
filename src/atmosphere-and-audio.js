// atmosphere and audio. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { MW_SETTINGS } from './settings.js';
import { clamp } from './configuration.js';
import { fieldRandom } from './terrain-art.js';
import { dayPhase, isRain, nightStrength } from './supplies-and-calendar.js';
import { battlefieldBounds } from './trench-and-map-rendering.js';

export let MW_DISTANT_EXPLOSION_AUDIO, MW_FRIENDLY_RIFLE_AUDIO, MW_ENEMY_RIFLE_AUDIO, MW_ATTACK_WHISTLE_AUDIO, MW_RAIN_AUDIO, MW_PLANE_AUDIO, MW_ATMOSPHERE, MW_AUDIO, MW_ATMOSPHERE_RANDOM, MW_AUDIO_RANDOM;

export function atmosphereRandom(seed) {
  let value = seed >>> 0;
  return () => {
    value = Math.imul(value, 1664525) + 1013904223 >>> 0;
    return value / 4294967296;
  };
}

export function atmosphereSettings() {
  return typeof MW_SETTINGS !== 'undefined' ? MW_SETTINGS : {
    ambientEnabled: true,
    ambientVolume: .45,
    combatVolume: .65,
    interfaceVolume: .45,
    backgroundEffects: true
  };
}

export function atmosphereLive() {
  return !!G?.running && !G.result && !document.hidden;
}

export function atmosphereState() {
  if (!MW_ATMOSPHERE || MW_ATMOSPHERE.game !== G) MW_ATMOSPHERE = {
    game: G,
    clock: 0,
    last: performance.now(),
    lastPaint: 0,
    rainAmount: isRain() ? 1 : 0,
    rainSlant: G.wind * .2,
    flashes: [],
    shells: [],
    planes: [],
    thuds: [],
    nextFlash: 12 + MW_ATMOSPHERE_RANDOM() * 18,
    nextShell: 35 + MW_ATMOSPHERE_RANDOM() * 35,
    nextPlane: 120 + MW_ATMOSPHERE_RANDOM() * 130,
    nextCreak: 13 + MW_ATMOSPHERE_RANDOM() * 24,
    nextBoot: 0,
    nextDrop: 0,
    bugleDay: 0
  };
  return MW_ATMOSPHERE;
}

export function audioNoiseBuffer(context) {
  const frames = Math.floor(context.sampleRate * 4),
    buffer = context.createBuffer(1, frames, context.sampleRate),
    data = buffer.getChannelData(0);
  let brown = 0;
  for (let i = 0; i < frames; i++) {
    const white = MW_AUDIO_RANDOM() * 2 - 1;
    brown = (brown + .023 * white) / 1.023;
    data[i] = white * .65 + brown * 2.5;
  }
  return buffer;
}

export function audioSet(param, value, seconds = .12) {
  if (!param || !MW_AUDIO) return;
  const t = MW_AUDIO.context.currentTime;
  param.cancelScheduledValues(t);
  param.setTargetAtTime(value, t, seconds);
}

export function atmosphereUnlock() {
  try {
    if (!MW_AUDIO) {
      const Audio = window.AudioContext || window.webkitAudioContext;
      if (!Audio) return false;
      const context = new Audio(),
        ambient = context.createGain(),
        combat = context.createGain(),
        ui = context.createGain();
      ambient.gain.value = combat.gain.value = ui.gain.value = 0;
      ambient.connect(context.destination);
      combat.connect(context.destination);
      ui.connect(context.destination);
      MW_AUDIO = {
        context,
        ambient,
        combat,
        ui,
        buffer: audioNoiseBuffer(context),
        distantExplosion: null,
        samples: {},
        rainLoop: null,
        rainGain: null,
        planeLoop: null,
        planeGain: null,
        planeStopping: false,
        beds: {},
        lastCombat: -100,
        lastInterface: -100
      };
      const decodeSample = (name, url) => fetch(url).then(r => r.arrayBuffer()).then(data => context.decodeAudioData(data)).then(decoded => {
        if (MW_AUDIO?.context === context) MW_AUDIO.samples[name] = decoded;
      }).catch(() => {});
      decodeSample('distantExplosion', MW_DISTANT_EXPLOSION_AUDIO);
      decodeSample('friendlyRifle', MW_FRIENDLY_RIFLE_AUDIO);
      decodeSample('enemyRifle', MW_ENEMY_RIFLE_AUDIO);
      decodeSample('attackWhistle', MW_ATTACK_WHISTLE_AUDIO);
      decodeSample('plane', MW_PLANE_AUDIO);
      fetch(MW_RAIN_AUDIO).then(r => r.arrayBuffer()).then(data => context.decodeAudioData(data)).then(decoded => {
        if (MW_AUDIO?.context !== context) return;
        MW_AUDIO.samples.rain = decoded;
        const source = context.createBufferSource(),
          gain = context.createGain();
        source.buffer = decoded;
        source.loop = true;
        gain.gain.value = 0;
        source.connect(gain);
        gain.connect(ambient);
        source.start();
        MW_AUDIO.rainLoop = source;
        MW_AUDIO.rainGain = gain;
      }).catch(() => {});
      const bed = (name, type, frequency, q) => {
        const source = context.createBufferSource(),
          filter = context.createBiquadFilter(),
          gain = context.createGain();
        source.buffer = MW_AUDIO.buffer;
        source.loop = true;
        filter.type = type;
        filter.frequency.value = frequency;
        if (q !== undefined) filter.Q.value = q;
        gain.gain.value = 0;
        source.connect(filter);
        filter.connect(gain);
        gain.connect(ambient);
        source.start();
        MW_AUDIO.beds[name] = {
          source,
          filter,
          gain
        };
      };
      bed('wind', 'lowpass', 430, .5);
      bed('rain', 'highpass', 1350, .7);
      bed('rumble', 'lowpass', 82, .7);
      bed('aircraft', 'bandpass', 100, 2.5);
    }
    if (MW_AUDIO.context.state === 'suspended') MW_AUDIO.context.resume().catch(() => {});
    atmosphereMix();
    return true;
  } catch {
    return false;
  }
}

export function syncPlaneSound(active) {
  if (!MW_AUDIO) return;
  const a = MW_AUDIO;
  if (active && a.samples.plane && !a.planeLoop) {
    const source = a.context.createBufferSource(),
      gain = a.context.createGain();
    source.buffer = a.samples.plane;
    source.loop = true;
    gain.gain.value = .0001;
    source.connect(gain);
    gain.connect(a.ambient);
    source.onended = () => {
      source.disconnect();
      gain.disconnect();
      if (a.planeLoop === source) {
        a.planeLoop = null;
        a.planeGain = null;
        a.planeStopping = false;
      }
    };
    source.start();
    a.planeLoop = source;
    a.planeGain = gain;
    a.planeStopping = false;
  }
  if (a.planeGain) {
    if (active) {
      a.planeStopping = false;
      audioSet(a.planeGain.gain, .11, .55);
    } else if (!a.planeStopping) {
      a.planeStopping = true;
      audioSet(a.planeGain.gain, .0001, .65);
      try {
        a.planeLoop?.stop(a.context.currentTime + 2);
      } catch {}
    }
  }
}

export function atmosphereMix() {
  if (!MW_AUDIO) return;
  const settings = atmosphereSettings(),
    live = atmosphereLive(),
    night = typeof nightStrength === 'function' ? nightStrength() / .68 : 0,
    rain = G?.weather === 'Heavy rain',
    busy = !!(G?.assault?.some(Boolean) || G?.attackPending),
    a = atmosphereState();
  audioSet(MW_AUDIO.ambient.gain, live && settings.ambientEnabled ? Math.max(0, settings.ambientVolume) : 0);
  audioSet(MW_AUDIO.combat.gain, live ? Math.max(0, settings.combatVolume) * (busy ? 1.08 : 1) : 0);
  audioSet(MW_AUDIO.ui.gain, document.hidden ? 0 : Math.max(0, settings.interfaceVolume));
  audioSet(MW_AUDIO.beds.wind.gain.gain, .028 * (1 - night * .24) * (rain ? 1.3 : 1));
  audioSet(MW_AUDIO.beds.wind.filter.frequency, 360 + Math.sin(a.clock * .08) * 100 + night * 90, .4);
  audioSet(MW_AUDIO.beds.rain.gain.gain, rain ? .006 : 0, .65);
  audioSet(MW_AUDIO.rainGain?.gain, rain ? .13 : 0, .65);
  audioSet(MW_AUDIO.beds.rumble.gain.gain, (busy ? .025 : .007) * (1 - night * .4));
  const plane = settings.backgroundEffects && a.planes[0],
    progress = plane ? (a.clock - plane.at) / plane.duration : 0;
  syncPlaneSound(!!plane && live);
  audioSet(MW_AUDIO.beds.aircraft.gain.gain, plane ? .005 * Math.max(0, Math.sin(progress * Math.PI)) : 0);
  audioSet(MW_AUDIO.beds.aircraft.filter.frequency, plane ? 100 - 20 * progress : 100, .3);
}

export function audioPan(node, bus, pan) {
  const c = MW_AUDIO.context;
  if (c.createStereoPanner) {
    const p = c.createStereoPanner();
    p.pan.value = pan || 0;
    node.connect(p);
    p.connect(bus);
    return p;
  }
  node.connect(bus);
  return null;
}

export function audioNoiseEvent(bus, volume, duration, frequency, pan = 0, delay = 0) {
  if (!MW_AUDIO) return;
  const c = MW_AUDIO.context,
    t = c.currentTime + delay,
    source = c.createBufferSource(),
    filter = c.createBiquadFilter(),
    gain = c.createGain();
  source.buffer = MW_AUDIO.buffer;
  filter.type = 'lowpass';
  filter.frequency.value = frequency;
  gain.gain.setValueAtTime(.0001, t);
  gain.gain.exponentialRampToValueAtTime(Math.max(.0002, volume), t + .012);
  gain.gain.exponentialRampToValueAtTime(.0001, t + duration);
  source.connect(filter);
  filter.connect(gain);
  const p = audioPan(gain, bus, pan);
  source.start(t, MW_AUDIO_RANDOM() * Math.max(.1, 3.9 - duration));
  source.stop(t + duration + .03);
  source.onended = () => {
    source.disconnect();
    filter.disconnect();
    gain.disconnect();
    p?.disconnect();
  };
}

export function audioToneEvent(bus, frequency, endFrequency, volume, duration, type = 'sine', pan = 0, delay = 0) {
  if (!MW_AUDIO) return;
  const c = MW_AUDIO.context,
    t = c.currentTime + delay,
    oscillator = c.createOscillator(),
    gain = c.createGain();
  oscillator.type = type;
  oscillator.frequency.setValueAtTime(frequency, t);
  oscillator.frequency.exponentialRampToValueAtTime(Math.max(20, endFrequency), t + duration);
  gain.gain.setValueAtTime(.0001, t);
  gain.gain.exponentialRampToValueAtTime(Math.max(.0002, volume), t + .025);
  gain.gain.exponentialRampToValueAtTime(.0001, t + duration);
  oscillator.connect(gain);
  const p = audioPan(gain, bus, pan);
  oscillator.start(t);
  oscillator.stop(t + duration + .02);
  oscillator.onended = () => {
    oscillator.disconnect();
    gain.disconnect();
    p?.disconnect();
  };
}

export function playSoundSample(name, bus, volume, pan = 0, rate = 1) {
  const clip = MW_AUDIO?.samples?.[name];
  if (!clip) return false;
  const c = MW_AUDIO.context,
    source = c.createBufferSource(),
    gain = c.createGain();
  source.buffer = clip;
  source.playbackRate.value = rate;
  gain.gain.value = volume;
  source.connect(gain);
  const panNode = audioPan(gain, bus, pan);
  source.start();
  source.onended = () => {
    source.disconnect();
    gain.disconnect();
    panNode?.disconnect();
  };
  return true;
}

export function soundPlay(kind, options = {}) {
  if (!MW_AUDIO) return;
  const settings = atmosphereSettings(),
    a = MW_AUDIO,
    t = a.context.currentTime,
    pan = Math.max(-1, Math.min(1, options.pan || 0));
  if (kind === 'interface' || kind === 'order') {
    if (settings.interfaceVolume <= 0 || t - a.lastInterface < .06) return;
    a.lastInterface = t;
    audioToneEvent(a.ui, kind === 'order' ? 220 : 370, kind === 'order' ? 160 : 320, .024, .09, 'triangle');
    return;
  }
  if (!atmosphereLive() || settings.combatVolume <= 0 || t - a.lastCombat < .022) return;
  a.lastCombat = t;
  if (kind === 'rifle') {
    const sample = options.side === 1 ? 'enemyRifle' : 'friendlyRifle';
    if (!playSoundSample(sample, a.combat, .18, pan, .98 + MW_AUDIO_RANDOM() * .04)) {
      audioNoiseEvent(a.combat, .12, .1, 2600, pan);
      audioToneEvent(a.combat, 110, 55, .03, .13, 'triangle', pan);
    }
  } else if (kind === 'machinegun') {
    for (let i = 0; i < 5; i++) audioNoiseEvent(a.combat, .075, .06, 2100, pan, i * .065);
  } else if (kind === 'shell' || kind === 'impact') {
    audioNoiseEvent(a.combat, kind === 'impact' ? .19 : .105, kind === 'impact' ? 1.05 : .42, kind === 'impact' ? 310 : 650, pan);
    audioToneEvent(a.combat, 70, 30, kind === 'impact' ? .055 : .025, .65, 'sine', pan);
  } else if (kind === 'flare') {
    audioNoiseEvent(a.combat, .07, .15, 1800, pan);
    audioToneEvent(a.combat, 760, 160, .012, .65, 'sine', pan);
  } else if (kind === 'whistle') {
    if (!playSoundSample('attackWhistle', a.combat, .12, pan, .98 + MW_AUDIO_RANDOM() * .04)) {
      audioNoiseEvent(a.combat, .035, .8, 2200, pan);
      audioToneEvent(a.combat, 930, 1390, .065, .24, 'sine', pan);
      audioToneEvent(a.combat, 1390, 1060, .065, .64, 'sine', pan, .2);
    }
  }
}

export function atmosphereAmbient(kind, pan = 0) {
  const s = atmosphereSettings();
  if (!MW_AUDIO || !s.ambientEnabled || s.ambientVolume <= 0 || !atmosphereLive()) return;
  const bus = MW_AUDIO.ambient;
  if (kind === 'thud') {
    const distance = MW_AUDIO_RANDOM(),
      level = .075 + distance * .09,
      tone = 650 + distance * 1250,
      stereo = Math.max(-1, Math.min(1, pan + (MW_AUDIO_RANDOM() - .5) * .34)),
      rate = .94 + MW_AUDIO_RANDOM() * .12;
    if (MW_AUDIO.samples.distantExplosion) {
      const c = MW_AUDIO.context,
        source = c.createBufferSource(),
        gain = c.createGain(),
        filter = c.createBiquadFilter();
      source.buffer = MW_AUDIO.samples.distantExplosion;
      source.playbackRate.value = rate;
      filter.type = 'lowpass';
      filter.frequency.value = tone;
      gain.gain.value = level;
      source.connect(filter);
      filter.connect(gain);
      const panNode = audioPan(gain, bus, stereo);
      source.start();
      source.onended = () => {
        source.disconnect();
        filter.disconnect();
        gain.disconnect();
        panNode?.disconnect();
      };
    }
    audioNoiseEvent(bus, .08 + distance * .07, 1.5 + distance * .5, 100 + distance * 80, stereo, 0);
    audioToneEvent(bus, 48 + distance * 12, 24, .025 + distance * .018, 1.2, 'sine', stereo);
    audioToneEvent(bus, 40, 22, .01, 1, 'sine', stereo, .28);
  } else if (kind === 'overhead') {
    audioToneEvent(bus, 460, 95, .017, 1.2, 'sine', pan);
    audioNoiseEvent(bus, .019, .9, 1100, pan);
  } else if (kind === 'boot') {
    audioNoiseEvent(bus, .018, .2, 220, pan);
    audioNoiseEvent(bus, .008, .09, 1300, pan, .1);
  } else if (kind === 'drop') {
    audioNoiseEvent(bus, .012, .05, 5200, pan);
    audioToneEvent(bus, 1900, 1350, .004, .055, 'triangle', pan);
  } else if (kind === 'creak') {
    audioToneEvent(bus, 105, 67, .012, .9, 'triangle', pan);
    audioNoiseEvent(bus, .008, .55, 160, pan);
  } else if (kind === 'bugle') {
    const notes = [261.63, 329.63, 392, 329.63, 392, 523.25];
    for (let i = 0; i < notes.length; i++) audioToneEvent(bus, notes[i], notes[i] * .998, .012, i === notes.length - 1 ? .8 : .34, 'triangle', -.65, i * .39);
  }
}

export function atmosphereContent(bounds) {
  const a = atmosphereState();
  if (!atmosphereSettings().backgroundEffects) return '';
  const out = [],
    f = v => v.toFixed(1),
    night = typeof nightStrength === 'function' ? nightStrength() / .68 : 0;
  for (const flash of a.flashes) {
    const age = a.clock - flash.at,
      fade = Math.max(0, 1 - age / 1.3),
      x = flash.side < 0 ? bounds.x + 8 : bounds.x + bounds.w - 8,
      y = bounds.y + bounds.h * flash.height;
    out.push(`<g class="distant-shellburst" transform="translate(${f(x)} ${f(y)})" opacity="${fade.toFixed(3)}"><path d="M-5 8L-14 -3-6 0-3 -14 2 -4 11 -10 7 0 18 6 8 8Z" fill="#d88739"/><path d="M-3 7L-7 -2 0 1 3 -8 6 5Z" fill="#ffe2a0"/><ellipse cy="-4" rx="${f(14 + age * 19)}" ry="${f(7 + age * 12)}" fill="#665440" opacity=".45"/></g>`);
    if (age < .24) out.push(`<rect class="horizon-flicker" x="${flash.side < 0 ? bounds.x : bounds.x + bounds.w - 80}" y="${bounds.y}" width="80" height="${bounds.h}" fill="#ffe2a0" opacity="${((1 - age / .24) * (.018 + night * .045)).toFixed(3)}"/>`);
  }
  for (const shell of a.shells) {
    const p = Math.min(1, (a.clock - shell.at) / shell.duration),
      sx = bounds.x + bounds.w + 35,
      tx = bounds.x - 35,
      x = sx + (tx - sx) * p,
      y = bounds.y + bounds.h * shell.height - Math.sin(p * Math.PI) * 45;
    out.push(`<path class="overhead-shell" d="M${f(x + 18)} ${f(y + 2)}L${f(x)} ${f(y)}" stroke="#b7a078" stroke-width=".8" opacity=".36"/>`);
  }
  for (const plane of a.planes) {
    const p = Math.min(1, (a.clock - plane.at) / plane.duration),
      d = plane.direction,
      sx = d > 0 ? bounds.x - 35 : bounds.x + bounds.w + 35,
      tx = d > 0 ? bounds.x + bounds.w + 35 : bounds.x - 35,
      x = sx + (tx - sx) * p,
      y = bounds.y + bounds.h * plane.height;
    out.push(`<g class="spotter-plane-shadow" transform="translate(${f(x + 27)} ${f(y + 45)}) scale(${d * 1.4} 1.4) rotate(90)" fill="#171914" opacity=".18"><path d="M-12 -7H12V-4H-12ZM-10 4H10V7H-10ZM-2 -13H2V12H-2Z"/></g><g class="spotter-plane" transform="translate(${f(x)} ${f(y)}) scale(${d * 1.4} 1.4) rotate(90)" shape-rendering="crispEdges"><path d="M-11 -6H11V-3H-11ZM-10 3H10V6H-10Z" fill="#746b4d" stroke="#29271f" stroke-width=".8"/><path d="M-2 -12H2V10L0 13-2 10Z" fill="#938875" stroke="#29271f" stroke-width=".8"/><path d="M-5 9H5V11H-5Z" fill="#746b4d"/><path d="M-8 -5V5M8 -5V5M-3 -12H3" fill="none" stroke="#29271f" stroke-width=".7"/><rect x="-.8" y="-3" width="1.6" height="3" fill="#29271f"/></g>`);
  }
  return out.join('');
}

export function atmosphereSvg(bounds) {
  return `<g class="atmosphere-layer" pointer-events="none" aria-hidden="true">${atmosphereContent(bounds)}</g>`;
}
// Rain uses the real-time atmosphere clock, so redraws and campaign speed cannot reset it.

// Rain uses the real-time atmosphere clock, so redraws and campaign speed cannot reset it.
export function rainLightLevels() {
  const amount = atmosphereState().rainAmount || 0,
    night = clamp(nightStrength() / .68, 0, 1);
  return {
    shade: amount * .46 * (1 - night * .72),
    haze: amount * .035 * (1 - night * .85)
  };
}

export function rainLightingSvg(bounds) {
  const light = rainLightLevels(),
    rect = `x="${bounds.x - 2}" y="${bounds.y - 2}" width="${bounds.w + 4}" height="${bounds.h + 4}"`;
  return `<g class="rain-lighting" pointer-events="none" aria-hidden="true"><rect class="rain-overcast" ${rect} fill="#89918d" opacity="${light.shade.toFixed(3)}" style="mix-blend-mode:multiply"/><rect class="rain-haze" ${rect} fill="#afb7b1" opacity="${light.haze.toFixed(3)}"/></g>`;
}

export function rainPaths(bounds) {
  const a = atmosphereState(),
    random = fieldRandom(0x7261696e),
    paths = ['', '', '', ''],
    f = n => n.toFixed(1);
  const count = clamp(Math.round(bounds.w * bounds.h / 3000), 150, 340),
    height = bounds.h + 40,
    width = bounds.w + 80;
  for (let i = 0; i < count; i++) {
    const depth = i % 3,
      speed = 185 + depth * 65 + random() * 50,
      length = 3.5 + depth * 1.8 + random() * 3;
    const travel = random() * height + a.clock * speed,
      y = bounds.y - 20 + travel % height;
    const x = bounds.x - 40 + ((random() * width + a.rainSlant * travel) % width + width) % width;
    paths[depth] += `M${f(x)} ${f(y)}l${f(a.rainSlant * length)} ${f(length)}`;
  }
  // A few tiny ground splashes break up the falling streaks without hiding units.
  for (let i = 0; i < 24; i++) {
    const x = bounds.x + random() * bounds.w,
      y = bounds.y + random() * bounds.h,
      phase = (a.clock * .9 + random() * 3) % 1;
    if (phase > .22) continue;
    const radius = .8 + phase * 5;
    paths[3] += `M${f(x - radius)} ${f(y)}l${f(radius)} -.6 ${f(radius)} .6`;
  }
  return paths;
}

export function rainSvg(bounds) {
  const a = atmosphereState(),
    paths = rainPaths(bounds);
  return `<g class="rain-fall-layer" opacity="${a.rainAmount.toFixed(3)}" pointer-events="none" aria-hidden="true" shape-rendering="geometricPrecision">${paths.map((d, i) => `<path class="${i === 3 ? 'rain-splashes' : 'rain-streaks'}" d="${d}" stroke-width="${[.65, .8, .95, .65][i]}" opacity="${[.12, .21, .3, .24][i]}"/>`).join('')}</g>`;
}

export function syncRainVisuals() {
  const a = atmosphereState(),
    light = rainLightLevels();
  const shade = document.querySelector('.rain-overcast'),
    haze = document.querySelector('.rain-haze');
  if (shade) shade.setAttribute('opacity', light.shade.toFixed(3));
  if (haze) haze.setAttribute('opacity', light.haze.toFixed(3));
  const layer = document.querySelector('.rain-fall-layer');
  if (!layer) return;
  layer.setAttribute('opacity', a.rainAmount.toFixed(3));
  if (a.rainAmount < .001) return;
  const paths = rainPaths(battlefieldBounds());
  layer.querySelectorAll('path').forEach((node, i) => node.setAttribute('d', paths[i]));
}

export function atmosphereStep() {
  if (!G) return;
  const a = atmosphereState(),
    now = performance.now(),
    delta = Math.max(0, Math.min(.08, (now - a.last) / 1000));
  a.last = now;
  const live = atmosphereLive(),
    settings = atmosphereSettings();
  if (live) {
    a.clock += delta;
    const target = isRain() ? 1 : 0,
      fade = delta / (target ? 1.5 : 2.4);
    a.rainAmount = clamp(a.rainAmount + clamp(target - a.rainAmount, -fade, fade), 0, 1);
    a.rainSlant += (G.wind * .2 - a.rainSlant) * Math.min(1, delta * 1.2);
  }
  syncRainVisuals();
  if (live) {
    const phase = dayPhase(),
      night = phase === 'NIGHT',
      busy = !!(G.assault.some(Boolean) || G.attackPending),
      rain = isRain();
    if (phase === 'DAWN' && a.bugleDay !== G.dayCount) {
      a.bugleDay = G.dayCount;
      atmosphereAmbient('bugle');
    }
    if (settings.backgroundEffects) {
      if (a.clock >= a.nextFlash) {
        const side = MW_ATMOSPHERE_RANDOM() < .5 ? -1 : 1;
        a.flashes.push({
          at: a.clock,
          side,
          height: .04 + MW_ATMOSPHERE_RANDOM() * .27
        });
        a.thuds.push({
          at: a.clock + 1.1 + MW_ATMOSPHERE_RANDOM() * 1.7,
          pan: side * .8
        });
        a.nextFlash = a.clock + (busy ? 8 : 22) + MW_ATMOSPHERE_RANDOM() * (busy ? 13 : 35);
      }
      if (a.clock >= a.nextShell) {
        a.shells.push({
          at: a.clock,
          height: .08 + MW_ATMOSPHERE_RANDOM() * .27,
          duration: 1.7
        });
        atmosphereAmbient('overhead', .35);
        a.nextShell = a.clock + 45 + MW_ATMOSPHERE_RANDOM() * 65;
      }
      if (a.clock >= a.nextPlane) {
        if (!night && !rain && (G.fog || 0) < .2 && !a.planes.length) a.planes.push({
          at: a.clock,
          duration: 18 + MW_ATMOSPHERE_RANDOM() * 7,
          direction: MW_ATMOSPHERE_RANDOM() < .5 ? -1 : 1,
          height: .12 + MW_ATMOSPHERE_RANDOM() * .35
        });
        a.nextPlane = a.clock + 130 + MW_ATMOSPHERE_RANDOM() * 160;
      }
      for (const thud of a.thuds) if (thud.at <= a.clock && !thud.done) {
        atmosphereAmbient('thud', thud.pan);
        thud.done = true;
      }
    } else {
      a.flashes = [];
      a.shells = [];
      a.planes = [];
      a.thuds = [];
    }
    const walking = G.men.some(s => s.alive && s.side === 0 && (['move', 'rotation', 'assault', 'medic', 'rescue'].includes(s.role) || s.localWalk));
    if (walking && a.clock >= a.nextBoot) {
      atmosphereAmbient('boot', MW_AUDIO_RANDOM() * .6 - .3);
      a.nextBoot = a.clock + .7 + MW_AUDIO_RANDOM() * .6;
    }
    if (rain && a.clock >= a.nextDrop) {
      atmosphereAmbient('drop', MW_AUDIO_RANDOM() * 1.6 - .8);
      a.nextDrop = a.clock + .18 + MW_AUDIO_RANDOM() * .65;
    }
    if (a.clock >= a.nextCreak) {
      atmosphereAmbient('creak', MW_AUDIO_RANDOM() * 1.4 - .7);
      a.nextCreak = a.clock + 18 + MW_AUDIO_RANDOM() * 35;
    }
  }
  a.flashes = a.flashes.filter(e => a.clock - e.at < 1.3);
  a.shells = a.shells.filter(e => a.clock - e.at < e.duration);
  a.planes = a.planes.filter(e => a.clock - e.at < e.duration);
  a.thuds = a.thuds.filter(e => !e.done);
  atmosphereMix();
  const layer = document.querySelector('.atmosphere-layer');
  if (layer && (now - a.lastPaint > 32 || !live)) {
    layer.innerHTML = atmosphereContent(battlefieldBounds());
    a.lastPaint = now;
  }
}

export function write_audioSet(value) { return audioSet = value; }
export function write_syncRainVisuals(value) { return syncRainVisuals = value; }
export function write_atmosphereStep(value) { return atmosphereStep = value; }
export function write_soundPlay(value) { return soundPlay = value; }

export function install_atmosphere_and_audio() {
  MW_DISTANT_EXPLOSION_AUDIO = "@@asset:distant-explosion.m4a@@";
  MW_FRIENDLY_RIFLE_AUDIO = "@@asset:friendly-rifle.m4a@@";
  MW_ENEMY_RIFLE_AUDIO = "@@asset:enemy-rifle.m4a@@";
  MW_ATTACK_WHISTLE_AUDIO = "@@asset:attack-whistle.m4a@@";
  MW_RAIN_AUDIO = "@@asset:rain.m4a@@";
  MW_PLANE_AUDIO = "@@asset:plane.m4a@@";
  MW_ATMOSPHERE = null;
  MW_AUDIO = null;
  MW_ATMOSPHERE_RANDOM = atmosphereRandom(0x19160601);
  MW_AUDIO_RANDOM = atmosphereRandom(0x19160701);
  window.addEventListener('mw-settings-change', () => {
    atmosphereMix();
    if (MW_ATMOSPHERE && !atmosphereSettings().backgroundEffects) {
      MW_ATMOSPHERE.flashes = [];
      MW_ATMOSPHERE.shells = [];
      MW_ATMOSPHERE.planes = [];
      MW_ATMOSPHERE.thuds = [];
    }
    const layer = document.querySelector('.atmosphere-layer');
    if (layer) layer.innerHTML = atmosphereContent(battlefieldBounds());
  });
  
  // Persistent company events use their own PRNG, separate from combat randomness.
}
