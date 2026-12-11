// settings. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { XS } from './configuration.js';
import { pause, start } from './lighting-and-lifecycle.js';
import { draw, renderUiExtra } from './scene-and-interface.js';

export let MW_SETTINGS_KEY, MW_CONTROL_DEFS, MW_SETTINGS, MW_SETTINGS_UI, mwHeldKeys, mwNormalisedEvents, mwOriginalHints, mwCaptureKeyHook;

export function defaultSettings() {
  return {
    version: 1,
    ambientEnabled: true,
    ambientVolume: .35,
    combatVolume: .65,
    interfaceVolume: .4,
    backgroundEffects: true,
    colorMode: 'off',
    battlefieldView: 'top',
    bindings: Object.fromEntries(Object.entries(MW_CONTROL_DEFS).map(([id, def]) => [id, def.key]))
  };
}

export function normalBinding(key) {
  if (key === ' ' || key === 'Spacebar') return 'Space';
  if (key === 'Esc') return 'Escape';
  return key.length === 1 ? key.toLowerCase() : key;
}

export function cleanSettings(value) {
  const out = defaultSettings();
  if (!value || typeof value !== 'object') return out;
  for (const key of ['ambientEnabled', 'backgroundEffects']) if (typeof value[key] === 'boolean') out[key] = value[key];
  for (const key of ['ambientVolume', 'combatVolume', 'interfaceVolume']) if (Number.isFinite(value[key])) out[key] = Math.max(0, Math.min(1, value[key]));
  if (['off', 'deuteranopia', 'protanopia', 'tritanopia'].includes(value.colorMode)) out.colorMode = value.colorMode;
  if (value.battlefieldView === 'angled') out.battlefieldView = 'angled';
  if (value.bindings && typeof value.bindings === 'object') {
    const proposed = {
      ...out.bindings
    };
    for (const id of Object.keys(MW_CONTROL_DEFS)) if (typeof value.bindings[id] === 'string' && value.bindings[id].length > 0 && value.bindings[id].length < 24) proposed[id] = normalBinding(value.bindings[id]);
    // Corrupt settings never silently make two game controls share a key.
    if (new Set(Object.values(proposed)).size === Object.keys(proposed).length) out.bindings = proposed;
  }
  return out;
}

export function bindingLabel(action) {
  const key = MW_SETTINGS.bindings[action] || MW_CONTROL_DEFS[action]?.key || action;
  return key === 'Escape' ? 'Esc' : key === 'Control' ? 'Ctrl' : key === 'Meta' ? 'Command' : key.length === 1 ? key.toUpperCase() : key;
}

export function settingsSnapshot() {
  return JSON.parse(JSON.stringify(MW_SETTINGS));
}

export function publishSettings() {
  document.documentElement.dataset.colorMode = MW_SETTINGS.colorMode;
  try {
    localStorage.setItem(MW_SETTINGS_KEY, JSON.stringify(MW_SETTINGS));
  } catch {}
  window.dispatchEvent(new CustomEvent('mw-settings-change', {
    detail: settingsSnapshot()
  }));
}

export function applySettingsSnapshot(snapshot) {
  MW_SETTINGS = cleanSettings(snapshot);
  publishSettings();
  if (typeof app !== 'undefined') refreshBoundKeyHints();
}

export function multiSelectHeld(event) {
  return mwHeldKeys.has(MW_SETTINGS.bindings.multiSelect) || MW_SETTINGS.bindings.multiSelect === 'Shift' && !!event?.shiftKey || MW_SETTINGS.bindings.multiSelect === 'Control' && !!event?.ctrlKey || MW_SETTINGS.bindings.multiSelect === 'Alt' && !!event?.altKey || MW_SETTINGS.bindings.multiSelect === 'Meta' && !!event?.metaKey;
}

export function mwSetBinding(action, key) {
  MW_SETTINGS.bindings[action] = key;
  MW_SETTINGS_UI.waiting = null;
  MW_SETTINGS_UI.conflict = null;
  MW_SETTINGS_UI.message = MW_CONTROL_DEFS[action].label + ' is now ' + bindingLabel(action) + '.';
  mwHeldKeys.clear();
  publishSettings();
  renderSettingsOnly();
  refreshBoundKeyHints();
}

export function mwBeginSettings() {
  if (MW_SETTINGS_UI.open) return;
  MW_SETTINGS_UI.resume = !!G?.running;
  if (G?.running) pause();
  MW_SETTINGS_UI.open = true;
  MW_SETTINGS_UI.waiting = null;
  MW_SETTINGS_UI.conflict = null;
  MW_SETTINGS_UI.message = '';
  renderSettingsEntrypoints();
  document.querySelector('.mw-settings-close')?.focus({
    preventScroll: true
  });
}

export function mwCloseSettings() {
  const resume = MW_SETTINGS_UI.resume;
  Object.assign(MW_SETTINGS_UI, {
    open: false,
    waiting: null,
    conflict: null,
    resume: false,
    element: null,
    focused: null
  });
  document.querySelector('.mw-settings-overlay')?.remove();
  if (resume && G && !G.result) start();else if (G) draw();
}

export function settingsMarkup() {
  const ui = MW_SETTINGS_UI,
    esc = text => String(text).replace(/[&<>"']/g, c => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;'
    })[c]);
  const slider = (id, label) => `<label class="mw-slider"><span>${label}</span><input type="range" min="0" max="100" value="${Math.round(MW_SETTINGS[id] * 100)}" data-setting-value="${id}" aria-label="${label}"><output data-setting-output="${id}">${Math.round(MW_SETTINGS[id] * 100)}%</output></label>`;
  return `<section class="mw-settings-overlay" role="dialog" aria-modal="true" aria-label="Settings"><article class="mw-settings-sheet"><header><div><small>CAPTAIN’S PREFERENCES</small><h1>Settings</h1></div><button class="mw-settings-close" data-settings-action="close">${esc(bindingLabel('close'))}</button></header><p class="mw-settings-note">The line is paused while these settings are open. Changes are kept between sessions.</p>
  <section><h2>Sound</h2><label class="mw-toggle"><input type="checkbox" data-setting-value="ambientEnabled" ${MW_SETTINGS.ambientEnabled ? 'checked' : ''}> Ambient sound</label>${slider('ambientVolume', 'Ambience')}${slider('combatVolume', 'Combat')}${slider('interfaceVolume', 'Interface')}<p class="mw-settings-note">Set a category to 0% to silence it. Ambient sound can also be switched off above.</p></section>
  <section><h2>Battlefield atmosphere</h2><label class="mw-toggle"><input type="checkbox" data-setting-value="backgroundEffects" ${MW_SETTINGS.backgroundEffects ? 'checked' : ''}> Distant explosions, overhead shells and aircraft</label><p class="mw-settings-note">These background effects cause no damage.</p></section>
  <section><h2>Colour accessibility</h2><label class="mw-mode-label">Accent set <select data-setting-value="colorMode" aria-label="Colour accessibility accent set">${[['off', 'Off · original colours'], ['deuteranopia', 'Deuteranopia'], ['protanopia', 'Protanopia'], ['tritanopia', 'Tritanopia']].map(([v, label]) => `<option value="${v}" ${MW_SETTINGS.colorMode === v ? 'selected' : ''}>${label}</option>`).join('')}</select></label><p class="mw-settings-note">The dark battlefield base is retained. Diamond flags and + marks identify friendly positions and troops; square flags and × marks identify the enemy. Enemy tracers are dashed. Gas and damage have symbols and written labels.</p></section>
  <section><h2>Controls</h2><p class="mw-settings-note">Click a key and press its replacement. Hold the multi-selection key while clicking soldiers. Arrow keys, Enter and Space still operate focused menu controls.</p><div class="mw-control-list">${Object.entries(MW_CONTROL_DEFS).map(([id, def]) => `<label><span>${esc(def.label)}</span><button data-settings-action="bind" data-settings-arg="${id}" ${ui.waiting === id ? 'class="waiting"' : ''}>${ui.waiting === id ? 'Press a key…' : esc(bindingLabel(id))}</button></label>`).join('')}</div>
  ${ui.waiting ? '<button data-settings-action="cancelBind">Cancel rebinding</button>' : ''}${ui.conflict ? `<div class="mw-binding-conflict" role="alert"><b>Key already assigned</b><p>${esc(ui.conflict.label)} is used by ${esc(MW_CONTROL_DEFS[ui.conflict.other].label)}. Swap the two controls, or choose another key.</p><button data-settings-action="swap">Swap keys</button><button data-settings-action="cancelBind">Cancel</button></div>` : ''}<p class="mw-setting-message" role="status">${esc(ui.message)}</p><button data-settings-action="resetKeys">Reset keys to defaults</button></section>
  <footer><button data-settings-action="resetAll">Reset all settings</button><button data-settings-action="close">Return to game</button></footer></article></section>`;
}

export function renderSettingsOnly() {
  if (!MW_SETTINGS_UI.open) return;
  MW_SETTINGS_UI.element = renderUiExtra('settings', settingsMarkup());
}

export function mwSettingsAction(action, arg) {
  const ui = MW_SETTINGS_UI;
  if (action === 'open') {
    mwBeginSettings();
    return;
  }
  if (action === 'close') {
    mwCloseSettings();
    return;
  }
  if (action === 'bind') {
    ui.waiting = arg;
    ui.conflict = null;
    ui.message = '';
    renderSettingsOnly();
    return;
  }
  if (action === 'cancelBind') {
    ui.waiting = null;
    ui.conflict = null;
    ui.message = 'No binding changed.';
    renderSettingsOnly();
    return;
  }
  if (action === 'swap' && ui.conflict) {
    const c = ui.conflict,
      old = MW_SETTINGS.bindings[c.action];
    MW_SETTINGS.bindings[c.other] = old;
    mwSetBinding(c.action, c.key);
    return;
  }
  if (action === 'resetKeys') {
    MW_SETTINGS.bindings = defaultSettings().bindings;
    ui.waiting = null;
    ui.conflict = null;
    ui.message = 'Default keys restored.';
    publishSettings();
    renderSettingsOnly();
    refreshBoundKeyHints();
    return;
  }
  if (action === 'resetAll') {
    MW_SETTINGS = defaultSettings();
    ui.waiting = null;
    ui.conflict = null;
    ui.message = 'Default settings restored.';
    publishSettings();
    renderSettingsOnly();
    refreshBoundKeyHints();
  }
}

export function mwCaptureKey(event) {
  if (mwNormalisedEvents.has(event)) return;
  if (typeof mwCaptureKeyHook === 'function' && mwCaptureKeyHook(event)) return;
  const key = normalBinding(event.key),
    ui = MW_SETTINGS_UI;
  mwHeldKeys.add(key);
  if (ui.open) {
    if (ui.waiting) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.repeat) return;
      if (['Shift', 'Control', 'Alt', 'Meta'].includes(key) && ui.waiting !== 'multiSelect' || ['Enter', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(key)) {
        ui.message = 'Choose another key. These keys are reserved for menu navigation or modifiers.';
        renderSettingsOnly();
        return;
      }
      const other = Object.keys(MW_CONTROL_DEFS).find(id => id !== ui.waiting && MW_SETTINGS.bindings[id] === key);
      if (other) {
        ui.conflict = {
          action: ui.waiting,
          other,
          key,
          label: key === 'Escape' ? 'Esc' : key.length === 1 ? key.toUpperCase() : key
        };
        renderSettingsOnly();
        return;
      }
      mwSetBinding(ui.waiting, key);
      return;
    }
    if (key === MW_SETTINGS.bindings.close || key === MW_SETTINGS.bindings.settings) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) mwCloseSettings();
      return;
    }
    if (key === 'Tab') {
      event.preventDefault();
      event.stopImmediatePropagation();
      const controls = [...document.querySelectorAll('.mw-settings-sheet button,.mw-settings-sheet input,.mw-settings-sheet select')].filter(el => !el.disabled),
        i = controls.indexOf(document.activeElement);
      controls[(i + (event.shiftKey ? -1 : 1) + controls.length) % controls.length]?.focus();
      return;
    }
    const button = event.target.closest?.('button[data-settings-action]');
    if (button && (key === 'Enter' || key === 'Space')) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) mwSettingsAction(button.dataset.settingsAction, button.dataset.settingsArg);
      return;
    }
    event.stopImmediatePropagation();
    return;
  }
  if (event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.target.matches?.('input,select,textarea,[contenteditable="true"]')) return;
  const action = Object.keys(MW_CONTROL_DEFS).find(id => MW_SETTINGS.bindings[id] === key && !MW_CONTROL_DEFS[id].held);
  // Preserve standard focused-button activation outside a live raid.
  if (key === 'Space' && !G?.raid && event.target.closest?.('button')) return;
  if (action) {
    event.preventDefault();
    event.stopImmediatePropagation();
    if (event.repeat) return;
    const def = MW_CONTROL_DEFS[action];
    if (def.command) {
      if (action === 'settings') mwBeginSettings();else window.dispatchEvent(new CustomEvent('mw-command', {
        detail: {
          action: def.command
        }
      }));
      return;
    }
    const normalised = new KeyboardEvent('keydown', {
      key: def.legacy,
      code: def.code,
      bubbles: true,
      cancelable: true,
      shiftKey: event.shiftKey
    });
    mwNormalisedEvents.add(normalised);
    event.target.dispatchEvent(normalised);
    return;
  }
  // Old keys lose their game action once rebound, including Space during a raid.
  if (Object.entries(MW_CONTROL_DEFS).some(([id, def]) => !def.held && normalBinding(def.key) === key) && !(key === 'Space' && !G?.raid)) {
    event.preventDefault();
    event.stopImmediatePropagation();
  }
}

export function boundHintText(text) {
  const names = {
    Tab: 'journal',
    Space: 'raidGround',
    Escape: 'close',
    Esc: 'close',
    R: 'works',
    C: 'calendar',
    D: 'deployment',
    T: 'watch',
    O: 'dispatches',
    Shift: 'multiSelect'
  };
  return text.replace(/\b(Tab|Space|Escape|Esc|Shift)\b|\b(Press|press|with|Use|use) ([RCDTO])\b|\b([RCDTO])(?= closes game speed)/g, (whole, name, prefix, letter, trailing) => name ? bindingLabel(names[name]) : prefix ? prefix + ' ' + bindingLabel(names[letter]) : bindingLabel(names[trailing]));
}

export function refreshBoundKeyHints() {
  if (!app) return;
  for (const container of app.querySelectorAll('.introbox,.tutorial-guide,.raid-hud,.speed-options')) {
    const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
    let node;
    while (node = walker.nextNode()) {
      const tutorialControl = node.parentElement?.dataset.tutorialControl;
      if (tutorialControl) {
        node.nodeValue = bindingLabel(tutorialControl);
        continue;
      }
      let hint = mwOriginalHints.get(node);
      if (!hint || typeof hint === 'string' || node.nodeValue !== hint.rendered) hint = {
        source: node.nodeValue,
        rendered: node.nodeValue
      };
      let text = hint.source;
      if (node.parentElement?.matches('b,kbd') && ['R', 'C', 'D', 'T', 'O'].includes(text.trim())) text = bindingLabel({
        R: 'works',
        C: 'calendar',
        D: 'deployment',
        T: 'watch',
        O: 'dispatches'
      }[text.trim()]);else text = boundHintText(text);
      node.nodeValue = text;
      hint.rendered = text;
      mwOriginalHints.set(node, hint);
    }
  }
  app.querySelector('.journal-hint span')?.replaceChildren(document.createTextNode(bindingLabel('journal') + ' · Company Journal'));
  const journalClose = app.querySelector('.company-overlay > .close');
  if (journalClose) journalClose.textContent = 'Close · ' + bindingLabel('journal');
  for (const el of app.querySelectorAll('.orders-close,.tour-close,.deployment-card>.close,.command-close kbd')) if (!el.matches('[data-settings-action]')) el.textContent = bindingLabel('close');
  for (const el of app.querySelectorAll('[data-act="rotationClose"],[data-act="calendarClose"],[data-act="reconCancel"],[data-act="trenchMenuClose"],[data-act="raidDebriefClose"]')) {
    if (/^\s*(?:esc|escape|close(?:\s*[·:]\s*(?:esc|escape))?)\s*$/i.test(el.textContent)) el.textContent = bindingLabel('close');else el.title = el.textContent.trim() + ' · ' + bindingLabel('close');
  }
  for (const el of app.querySelectorAll('.command-nav button kbd')) {
    const page = el.closest('button').dataset.arg,
      action = {
        works: 'works',
        deployment: 'deployment',
        calendar: 'calendar'
      }[page];
    if (action) el.textContent = bindingLabel(action);
  }
  const pauseButton = app.querySelector('.head .order');
  if (pauseButton) pauseButton.title = (G?.running ? 'Pause' : 'Resume') + ' · ' + bindingLabel('pause');
  const tour = app.querySelector('.tour-hud');
  if (tour) tour.textContent = tour.textContent.replace(/^O\b/, bindingLabel('dispatches'));
  for (const el of app.querySelectorAll('[title],svg [aria-label]')) {
    for (const attr of ['title', 'aria-label']) if (el.hasAttribute(attr)) {
      const storage = 'mwOriginal' + attr.replace('-', '');
      if (!el.dataset[storage]) el.dataset[storage] = el.getAttribute(attr);
      el.setAttribute(attr, boundHintText(el.dataset[storage]));
    }
  }
}

export function renderSettingsEntrypoints() {
  document.documentElement.dataset.colorMode = MW_SETTINGS.colorMode;
  const intro = app.querySelector('.introbox');
  if (intro) renderUiExtra('intro-settings', '<button class="mw-main-settings" data-settings-action="open">Settings</button>', intro);
  const head = app.querySelector('.head');
  if (head && G?.seconds > 0 && !G.running) renderUiExtra('pause-settings', '<button class="mw-pause-settings" data-settings-action="open">Settings</button>', head);
  if (MW_SETTINGS_UI.open) renderSettingsOnly();
  for (const button of app.querySelectorAll('[data-settings-action="open"]')) button.title = 'Settings · ' + bindingLabel('settings');
  refreshBoundKeyHints();
}
// Redundant battlefield cues supplement allegiance colours. They expose no hidden unit.

// Redundant battlefield cues supplement allegiance colours. They expose no hidden unit.
export function accessibilityBattlefieldMarkup() {
  const mode = MW_SETTINGS.colorMode;
  const flagCues = G.trenches.map((T, t) => {
    const x = XS[t],
      own = t <= G.F;
    return `<g class="accessibility-owner ${own ? 'friendly' : 'enemy'}" pointer-events="none" transform="translate(${x - 12} 33)">${own ? '<path d="M-3 1L0 -3 3 1 0 5Z"/>' : '<path d="M-3 -3H3V3H-3Z"/>'}${mode === 'off' ? '' : `<text x="6" y="3">${own ? 'OWN' : 'ENEMY'}</text>`}</g>`;
  }).join('');
  const unitCues = '';
  const gas = '';
  return `<g class="accessibility-cues" pointer-events="none">${flagCues}${unitCues}${gas}</g>`;
}

// These four planning pages share the command screen. Battlefield order panels remain contextual.

export function write_mwCaptureKeyHook(value) { return mwCaptureKeyHook = value; }

export function install_settings() {
  MW_SETTINGS_KEY = 'mud-and-wire.settings.v1';
  MW_CONTROL_DEFS = {
    journal: {
      label: 'Company Journal',
      key: 'Tab',
      legacy: 'Tab',
      code: 'Tab'
    },
    calendar: {
      label: 'Company calendar',
      key: 'c',
      legacy: 'c',
      code: 'KeyC'
    },
    works: {
      label: 'Trench works',
      key: 'r',
      legacy: 'r',
      code: 'KeyR'
    },
    watch: {
      label: 'Game speed',
      key: 't',
      legacy: 't',
      code: 'KeyT'
    },
    deployment: {
      label: 'Troop deployment',
      key: 'd',
      legacy: 'd',
      code: 'KeyD'
    },
    dispatches: {
      label: 'Campaign dispatches',
      key: 'o',
      legacy: 'o',
      code: 'KeyO'
    },
    raidGround: {
      label: 'Raid: go to ground / resume',
      key: 'Space',
      legacy: ' ',
      code: 'Space'
    },
    close: {
      label: 'Close current menu / clear selection',
      key: 'Escape',
      legacy: 'Escape',
      code: 'Escape'
    },
    multiSelect: {
      label: 'Hold to select several soldiers',
      key: 'Shift',
      held: true
    },
    pause: {
      label: 'Pause / resume',
      key: 'p',
      command: 'pause'
    },
    flare: {
      label: 'Fire a Very light',
      key: 'f',
      command: 'fireFlare'
    },
    settings: {
      label: 'Settings',
      key: 'F10',
      command: 'settings'
    }
  };
  MW_SETTINGS = (() => {
    try {
      return cleanSettings(JSON.parse(localStorage.getItem(MW_SETTINGS_KEY)));
    } catch {
      return defaultSettings();
    }
  })();
  document.documentElement.dataset.colorMode = MW_SETTINGS.colorMode;
  MW_SETTINGS_UI = {
    open: false,
    waiting: null,
    conflict: null,
    message: '',
    resume: false,
    element: null,
    focused: null,
    scroll: 0
  };
  mwHeldKeys = new Set();
  mwNormalisedEvents = new WeakSet();
  mwOriginalHints = new WeakMap();
  mwCaptureKeyHook = null;
  window.addEventListener('keydown', mwCaptureKey, true);
  window.addEventListener('keyup', event => mwHeldKeys.delete(normalBinding(event.key)), true);
  window.addEventListener('blur', () => mwHeldKeys.clear());
  window.addEventListener('pointerdown', event => {
    const button = event.target.closest?.('[data-settings-action]');
    if (button) {
      event.preventDefault();
      event.stopImmediatePropagation();
      mwSettingsAction(button.dataset.settingsAction, button.dataset.settingsArg);
      return;
    }
    if (event.target.closest?.('.mw-settings-overlay')) event.stopPropagation();
  }, true);
  app.addEventListener('click', event => {
    const choice = event.target.closest?.('.game-setup [data-battlefield-view], .campaign-pause-panel [data-battlefield-view]');
    if (!choice || G?.started && G.running || !['top', 'angled'].includes(choice.dataset.battlefieldView)) return;
    MW_SETTINGS.battlefieldView = choice.dataset.battlefieldView;
    publishSettings();
    draw();
    app.querySelector('[data-battlefield-view="' + MW_SETTINGS.battlefieldView + '"]')?.focus({preventScroll: true});
  });
  window.addEventListener('focusin', event => {
    if (event.target.closest?.('.mw-settings-overlay')) MW_SETTINGS_UI.focused = event.target;
  }, true);
  window.addEventListener('input', event => {
    const id = event.target.dataset?.settingValue;
    if (!id || !event.target.closest('.mw-settings-overlay')) return;
    if (id.endsWith('Volume')) {
      MW_SETTINGS[id] = Number(event.target.value) / 100;
      const output = document.querySelector('[data-setting-output="' + id + '"]');
      if (output) output.textContent = event.target.value + '%';
    } else if (id === 'ambientEnabled' || id === 'backgroundEffects') MW_SETTINGS[id] = event.target.checked;else if (id === 'colorMode') MW_SETTINGS.colorMode = event.target.value;
    publishSettings();
  }, true);
}
