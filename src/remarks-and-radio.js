// remarks and radio. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { byId, inT, label, soldierMorale, tn } from './supplies-and-calendar.js';
import { doAct, write_doAct } from './orders.js';
import { syncUiNode } from './scene-and-interface.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { MW_ATMOSPHERE_RANDOM, MW_AUDIO, MW_AUDIO_RANDOM, atmosphereLive, atmosphereSettings, atmosphereState, atmosphereStep, audioPan, write_atmosphereStep } from './atmosphere-and-audio.js';
import { radialMarkup, write_radialMarkup } from './selection-orders.js';

export let MW_MORALE_LINES, MW_COMPANY_AUDIO, MW_MOOD_TEXT, mwMoodText, mwMoodPanelBase, mwMoodActionBase, MW_RADIO_SONG, mwRadioState, mwQuietRadioStepBase;

export function mwMoodBand(value) {
  return value < 30 ? 'low' : value < 65 ? 'steady' : 'high';
}

export function mwMoodTargetMatches(target) {
  const menu = G?.ui.radial;
  if (!menu || !target) return false;
  if (target.kind === 'trench') return menu.type === 'trench' && menu.arg === target.id;
  const soldier = byId(target.id);
  if (!soldier?.alive || soldier.side !== 0) return false;
  if (menu.type === 'mg') return soldier.role === 'mg' && soldier.t === menu.arg && (soldier.mgGun || 0) === (menu.gunIndex || 0);
  return menu.type === 'troop' && G.selection.length === 1 && G.selection[0] === target.id;
}

export function mwMoodNoteMarkup() {
  const state = mwMoodText,
    note = state.note;
  if (state.game !== G || !mwMoodTargetMatches(note)) return '';
  return `<aside class="company-mood-note" role="status" aria-live="polite" aria-atomic="true"><small>${tourEscape(note.speaker)} <span>· ${tourEscape(note.mood)}</span></small><p>“${tourEscape(note.line)}”</p></aside>`;
}

export function mwChooseMoodNote(target) {
  const state = mwMoodText,
    now = performance.now();
  if (state.game !== G) {
    state.game = G;
    state.lastAt = -Infinity;
    state.lastAttemptAt = -Infinity;
    state.lastByKey.clear();
    state.lastLine = '';
    state.note = null;
  }
  if (!mwMoodTargetMatches(target)) {
    state.note = null;
    return;
  }
  const key = target.kind + ':' + target.id;
  const sameNote = state.note?.key === key;
  if (now - state.lastAttemptAt < MW_MOOD_TEXT.selectionGapMs) return;
  if (now - state.lastAt < MW_MOOD_TEXT.cooldownMs || now - (state.lastByKey.get(key) ?? -Infinity) < MW_MOOD_TEXT.sameSelectionCooldownMs) return;
  state.lastAttemptAt = now;
  // The first selection always speaks in text; later clicks can prompt a remark more often without spamming.
  if (Number.isFinite(state.lastAt) && MW_AUDIO_RANDOM() >= MW_MOOD_TEXT.responseChance) {
    if (!sameNote) state.note = null;
    return;
  }
  const band = mwMoodBand(target.morale),
    choices = MW_MORALE_LINES[band].filter(line => line !== state.lastLine),
    line = choices[Math.floor(MW_AUDIO_RANDOM() * choices.length)];
  state.lastAt = now;
  state.lastByKey.set(key, now);
  state.lastLine = line;
  state.note = {
    ...target,
    key,
    line,
    mood: {
      low: 'Worried',
      steady: 'Holding on',
      high: 'Determined'
    }[band]
  };
}

export function mwSyncMoodNote() {
  const panel = app.querySelector('.mapwrap > .selection-panel');
  if (!panel) return;
  const current = panel.querySelector(':scope > .company-mood-note'),
    markup = mwMoodNoteMarkup();
  if (!markup) {
    current?.remove();
    return;
  }
  const template = document.createElement('template');
  template.innerHTML = markup;
  const next = template.content.firstElementChild;
  if (current) syncUiNode(current, next);else panel.querySelector(':scope > header')?.insertAdjacentElement('afterend', next);
}

// Wireless listening uses period Morse and receiver interference, independent of simulation speed.
export function mwWirelessBurst() {
  if (!MW_AUDIO || !atmosphereLive() || !atmosphereSettings().ambientEnabled || atmosphereSettings().ambientVolume <= 0) return false;
  const c = MW_AUDIO.context,
    root = c.createGain(),
    band = c.createBiquadFilter(),
    pan = c.createStereoPanner ? c.createStereoPanner() : null;
  root.gain.value = MW_COMPANY_AUDIO.wirelessGain;
  band.type = 'bandpass';
  band.frequency.value = 1250;
  band.Q.value = .85;
  root.connect(band);
  if (pan) {
    band.connect(pan);
    pan.pan.value = -.65;
    pan.connect(MW_AUDIO.ambient);
  } else band.connect(MW_AUDIO.ambient);
  const random = MW_AUDIO_RANDOM,
    morse = ['...- ...- ...-', '.-. . -.-. . .. ...- . -..', '.- -.-. -.-', '... - .- -. -.. / - ---'],
    message = morse[Math.floor(random() * morse.length)],
    start = c.currentTime + .04;
  let cursor = start;
  const noise = c.createBufferSource(),
    noiseGain = c.createGain();
  noise.buffer = MW_AUDIO.buffer;
  noise.loop = true;
  noiseGain.gain.setValueAtTime(.0001, start);
  noiseGain.gain.linearRampToValueAtTime(.11, start + .2);
  noise.connect(noiseGain);
  noiseGain.connect(root);
  noise.start(start);
  for (const symbol of message) {
    if (symbol === ' ') {
      cursor += .19;
      continue;
    }
    if (symbol === '/') {
      cursor += .3;
      continue;
    }
    const duration = symbol === '.' ? .065 : .19,
      osc = c.createOscillator(),
      gain = c.createGain();
    osc.type = 'sine';
    osc.frequency.value = 650 + random() * 170;
    gain.gain.setValueAtTime(.0001, cursor);
    gain.gain.linearRampToValueAtTime(.1, cursor + .009);
    gain.gain.setValueAtTime(.1, cursor + duration - .008);
    gain.gain.linearRampToValueAtTime(.0001, cursor + duration);
    osc.connect(gain);
    gain.connect(root);
    osc.start(cursor);
    osc.stop(cursor + duration + .01);
    osc.onended = () => {
      osc.disconnect();
      gain.disconnect();
    };
    cursor += duration + .075;
  }
  const end = cursor + .5;
  noiseGain.gain.setValueAtTime(.11, end - .25);
  noiseGain.gain.linearRampToValueAtTime(.0001, end);
  noise.stop(end + .02);
  noise.onended = () => {
    noise.disconnect();
    noiseGain.disconnect();
    root.disconnect();
    band.disconnect();
    pan?.disconnect();
  };
  return true;
}
// The supplied song is an occasional, quiet receiver selection; it adds no campaign event.

export function mwStopRadioSong() {
  const state = mwRadioState;
  state.token++;
  state.pending = false;
  const source = state.source,
    gain = state.gain;
  state.source = null;
  state.gain = null;
  if (source && MW_AUDIO) {
    const now = MW_AUDIO.context.currentTime;
    try {
      gain.gain.cancelScheduledValues(now);
      gain.gain.setTargetAtTime(0, now, .18);
      source.stop(now + .75);
    } catch {}
  }
}

export function mwRadioPriority() {
  return !!(G?.attackPending || G?.assault?.some(Boolean) || G?.raid || G?.eraid?.spotted || G?.ui?.briefing || G?.ui?.tourPanel || G?.ui?.surplusPanel);
}

export async function mwPlayRadioSong() {
  const state = mwRadioState,
    settings = atmosphereSettings();
  if (!MW_AUDIO || !atmosphereLive() || !settings.ambientEnabled || settings.ambientVolume <= 0 || mwRadioPriority() || state.source || state.pending) return false;
  const game = G,
    token = ++state.token,
    context = MW_AUDIO.context;
  state.pending = true;
  try {
    if (!state.cache) state.cache = fetch(MW_RADIO_SONG).then(r => r.arrayBuffer()).then(b => context.decodeAudioData(b)).catch(error => {
      state.cache = null;
      throw error;
    });
    const buffer = await state.cache;
    if (token !== state.token || G !== game || !atmosphereLive() || mwRadioPriority() || !atmosphereSettings().ambientEnabled || atmosphereSettings().ambientVolume <= 0) {
      if (token === state.token) state.pending = false;
      return false;
    }
    const source = context.createBufferSource(),
      high = context.createBiquadFilter(),
      low = context.createBiquadFilter(),
      gain = context.createGain();
    source.buffer = buffer;
    high.type = 'highpass';
    high.frequency.value = 300;
    low.type = 'lowpass';
    low.frequency.value = 2800;
    const now = context.currentTime,
      end = now + buffer.duration,
      fade = Math.min(4, buffer.duration / 3);
    gain.gain.setValueAtTime(0, now);
    gain.gain.linearRampToValueAtTime(MW_COMPANY_AUDIO.songGain, now + 3);
    gain.gain.setValueAtTime(MW_COMPANY_AUDIO.songGain, end - fade);
    gain.gain.linearRampToValueAtTime(0, end);
    source.connect(high);
    high.connect(low);
    low.connect(gain);
    const pan = audioPan(gain, MW_AUDIO.ambient, -.65);
    state.pending = false;
    state.source = source;
    state.gain = gain;
    state.lastSongAt = atmosphereState().clock;
    source.onended = () => {
      source.disconnect();
      high.disconnect();
      low.disconnect();
      gain.disconnect();
      pan?.disconnect();
      if (state.source === source) {
        state.source = null;
        state.gain = null;
      }
    };
    source.start();
    return true;
  } catch {
    if (token === state.token) state.pending = false;
    return false;
  }
}


export function install_remarks_and_radio() {
  MW_MORALE_LINES = {
    "low": ["I don't want to die, sir.", "I'm scared.", "How much longer can we hold?", "I'd give anything for a quiet night."],
    "steady": ["Still here, sir.", "We could use a spell off the line.", "We'll do what we can.", "Mind the men, sir."],
    "high": ["We'll hold this bit, sir.", "Keep us supplied. We'll manage.", "I mean to get home.", "We're ready when you need us."]
  };
  MW_COMPANY_AUDIO = {
    wirelessGain: .12,
    songGain: .022,
    songChance: .22,
    songGap: 420
  };
  MW_MOOD_TEXT = {
    responseChance: .55,
    cooldownMs: 5000,
    selectionGapMs: 1200,
    sameSelectionCooldownMs: 12000
  };
  mwMoodText = {
    game: null,
    lastAt: -Infinity,
    lastAttemptAt: -Infinity,
    lastByKey: new Map(),
    lastLine: '',
    note: null
  };
  mwMoodPanelBase = radialMarkup;
  write_radialMarkup(function () {
    const html = mwMoodPanelBase(),
      note = mwMoodNoteMarkup();
    return note ? html.replace('</header>', '</header>' + note) : html;
  });
  mwMoodActionBase = doAct;
  write_doAct(function (action, arg, event) {
    let target = null;
    if (event && G && !G.result && !G.ui.aiming) {
      if (action === 'sel' || action === 'object' && String(arg).startsWith('troop:')) {
        const id = action === 'sel' ? +arg : +String(arg).split(':')[1],
          s = byId(id);
        if (s?.alive && s.side === 0) target = {
          kind: 'soldier',
          id,
          morale: soldierMorale(s),
          speaker: label(s)
        };
      } else if (action === 'selT' || action === 'object' && String(arg).startsWith('trench:')) {
        const t = action === 'selT' ? +arg : +String(arg).split(':')[1];
        if (t >= 0 && t <= G.F) {
          const men = inT(t, 0);
          if (men.length) target = {
            kind: 'trench',
            id: t,
            morale: men.reduce((sum, s) => sum + soldierMorale(s), 0) / men.length,
            speaker: 'From the ' + tn(t)
          };
        }
      }
    }
    if (['ordersClose', 'clear', 'new', 'tutorialStart', 'tourLoad'].includes(action)) mwMoodText.note = null;
    mwMoodActionBase(action, arg, event);
    if (target) {
      mwChooseMoodNote(target);
      mwSyncMoodNote();
    }
  });
  // Wireless listening uses period Morse and receiver interference, independent of simulation speed.
  MW_RADIO_SONG = "@@asset:radio-song.m4a@@";
  mwRadioState = {
    game: null,
    token: 0,
    source: null,
    gain: null,
    cache: null,
    pending: false,
    lastSongAt: -Infinity
  };
  mwQuietRadioStepBase = atmosphereStep;
  write_atmosphereStep(function () {
    mwQuietRadioStepBase();
    if (!G) return;
    const state = mwRadioState,
      a = atmosphereState(),
      settings = atmosphereSettings();
    if (state.game !== G) {
      mwStopRadioSong();
      state.game = G;
      state.lastSongAt = -Infinity;
    }
    if ((state.source || state.pending) && (!atmosphereLive() || mwRadioPriority() || !settings.ambientEnabled || settings.ambientVolume <= 0)) mwStopRadioSong();
    a.nextRadio ??= a.clock + 24 + MW_ATMOSPHERE_RANDOM() * 45;
    if (a.clock < a.nextRadio || !atmosphereLive()) return;
    const busy = mwRadioPriority() || state.source || state.pending;
    if (busy) {
      a.nextRadio = a.clock + 12 + MW_ATMOSPHERE_RANDOM() * 15;
      return;
    }
    const song = settings.ambientEnabled && settings.ambientVolume > 0 && a.clock - state.lastSongAt >= MW_COMPANY_AUDIO.songGap && MW_ATMOSPHERE_RANDOM() < MW_COMPANY_AUDIO.songChance;
    if (song) {
      const game = G;
      mwPlayRadioSong().then(played => {
        if (!played && G === game && atmosphereLive() && !mwRadioPriority()) mwWirelessBurst();
      });
    } else mwWirelessBurst();
    a.nextRadio = a.clock + 65 + MW_ATMOSPHERE_RANDOM() * 100;
  });
  window.addEventListener('mw-settings-change', () => {
    if (!atmosphereSettings().ambientEnabled || atmosphereSettings().ambientVolume <= 0) mwStopRadioSong();
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) mwStopRadioSong();
  });
  
  // Supporting fire has real ammunition cost, but never adds a second casualty roll.
  // Contact, withdrawal, concealed visibility and capture still use the existing combat rules.
}
