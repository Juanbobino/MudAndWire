// configuration. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { MW_SETTINGS, MW_SETTINGS_UI, bindingLabel } from './settings.js';
import { init } from './initial-state.js';
import { msg } from './supplies-and-calendar.js';
import { start } from './lighting-and-lifecycle.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { tutorial, write_tutorial } from './tutorial.js';
import { tourBegin, tourEscape, tourHasSave, tourReadSave, tourSaveMessage, write_tourSaveMessage } from './scripted-campaign-and-saves.js';
import { commandSection } from './company-journal.js';
import { mwRationNumber } from './journal-guides.js';

export let COMMAND_PAGES, clamp, rnd, pick, shuffle, XS, UNIT_SCALE, TN, SURNAMES, INITIALS, RANK, XPN, TOUR_DAYS, OPEN_ROLES, OFF_MAP, DIFFICULTY_LEVELS, GAME_MODES, NEW_GAME_OPTIONS, WORKS, RAIDS, CAP, SAP, HOSPITAL;

export function difficultyConfigFor(key = 'line') {
  return DIFFICULTY_LEVELS[key] || DIFFICULTY_LEVELS.line;
}

export function difficultyConfig() {
  return difficultyConfigFor(G?.difficulty || 'line');
}

export function difficultyMoraleLoss(amount, side = 0) {
  return amount * (side === 0 ? difficultyConfig().moraleLoss : 1);
}

export function difficultyRationOrder(event) {
  if (!event || event.type !== 'ammunition' || event.difficultyRationsPrepared) return event;
  const scale = difficultyConfig().rationDelivery;
  if (scale !== 1) {
    event.rations = Math.round((event.rations || 0) * scale * 10) / 10;
    event.difficultyRationsPrepared = true;
  }
  return event;
}

export function difficultyDeliveryDelayChance(event, disrupted) {
  const base = disrupted ? .38 : .2;
  return event.type === 'ammunition' ? Math.min(.95, base * difficultyConfig().rationDelayScale) : base;
}

export function difficultyInspectRations(event, day) {
  const config = difficultyConfig();
  if (!config.rationShortfallChance || event.type !== 'ammunition' || event.day !== day || event.rationInspectionDone) return;
  event.rationInspectionDone = true;
  if (Math.random() >= config.rationShortfallChance) return;
  const before = event.rations || 0;
  event.rations = Math.round(before * config.rationShortfallShare * 10) / 10;
  event.rationShortfall = Math.round((before - event.rations) * 10) / 10;
  const reason = pick(['water-damaged ration sacks', 'spoiled tins found at the road depot', 'a short allocation from battalion stores']);
  event.reason = event.reason ? event.reason + '; ' + reason : reason;
  msg(`Command-tent update: ${reason}. The wagon now carries ${mwRationNumber(event.rations)} rations (${mwRationNumber(event.rationShortfall)} lost from its allocation). Expected ${campaignDate(event.day).toLocaleDateString('en-GB', {
    weekday: 'long',
    day: 'numeric',
    month: 'short'
  })} at dawn; the other stores remain on the manifest.`);
}

export function normalizeGameOptions(options = {}) {
  return {
    mode: Object.hasOwn(GAME_MODES, options.mode) ? options.mode : 'classic',
    difficulty: ['reserve', 'line', 'front', 'verdun'].includes(options.difficulty) ? options.difficulty : 'line'
  };
}

export function isScriptedCampaign() {
  return G?.mode === 'scripted';
}

export function gameModeLabel() {
  return GAME_MODES[G?.mode]?.label || GAME_MODES.classic.label;
}

export function gameDifficultyLabel() {
  const level = difficultyConfig();
  return level.label || level.title || 'Line';
}

export function gameStatusLabel() {
  return gameModeLabel() + ' · ' + gameDifficultyLabel();
}

export function modeDay(day) {
  return isScriptedCampaign() ? Math.min(TOUR_DAYS, day) : day;
}

export function modeDeliveryDay(day) {
  return isScriptedCampaign() ? Math.min(TOUR_DAYS + 1, day) : day;
}

export function startNewGame(mode = G?.mode || NEW_GAME_OPTIONS.mode, difficulty = G?.difficulty || NEW_GAME_OPTIONS.difficulty) {
  if (G?.frameId) cancelAnimationFrame(G.frameId);
  write_tutorial(null);
  write_tourSaveMessage('');
  init({
    mode,
    difficulty
  });
  if (isScriptedCampaign()) tourBegin();else {
    G.ui.briefing = true;
    start();
  }
}

export function newGameSetupMarkup() {
  const descriptions = {
    reserve: 'Slower morale wear · rare, smaller attacks · generous, reliable food.',
    line: 'Current balance for morale, attacks and rations.',
    front: 'Faster morale wear · larger, more frequent attacks · two enemy machine guns per held trench · tighter food.',
    verdun: 'Severe morale wear · heavy, frequent attacks · three enemy machine guns per held trench · scarce food and disrupted wagons.'
  };
  let saved = '';
  try {
    const save = tourReadSave();
    if (save) saved = '<p>Saved game: ' + tourEscape(GAME_MODES[save.game.mode].label) + ' · ' + tourEscape(DIFFICULTY_LEVELS[save.game.difficulty].label || DIFFICULTY_LEVELS[save.game.difficulty].title) + '</p><button data-act="tourLoad">Load saved game</button>';
  } catch {}
  return `<div class="intro"><div class="introbox game-setup"><h1>HOLD THE LINE</h1><p>Keep the company supplied, rested and ready. Select a soldier for orders, a field gun for shells or gas, and Officers for reports and support.</p><fieldset><legend>Battlefield view</legend><div class="setup-modes setup-views">${[['top', '2D · Top-down'], ['angled', '2.5D · Angled']].map(([view, title]) => `<button type="button" data-battlefield-view="${view}" aria-pressed="${MW_SETTINGS.battlefieldView === view}"><b>${title}</b></button>`).join('')}</div></fieldset><fieldset><legend>Game mode</legend><div class="setup-modes">${Object.entries(GAME_MODES).map(([key, mode]) => `<button data-act="gameMode" data-arg="${key}" aria-pressed="${G.mode === key}"><b>${mode.label}</b><small>${mode.detail}</small></button>`).join('')}</div></fieldset><fieldset><legend>Difficulty</legend><div class="setup-difficulties">${Object.entries(DIFFICULTY_LEVELS).map(([key, level]) => `<button data-act="gameDifficulty" data-arg="${key}" aria-pressed="${G.difficulty === key}"><b>${level.label || level.title}</b><small>${descriptions[key]}</small></button>`).join('')}</div></fieldset><p class="setup-selected">${tourEscape(gameStatusLabel())}</p><p><b>${bindingLabel('journal')}</b> Company Journal · <b>${bindingLabel('calendar')}</b> Calendar · <b>${bindingLabel('works')}</b> Trench work · <b>${bindingLabel('watch')}</b> Watch</p><button data-act="start">Begin battle</button>${saved}${tourSaveMessage ? `<p role="status">${tourEscape(tourSaveMessage)}</p>` : ''}</div></div>`;
}

export function pauseMenuMarkup() {
  if (!G || G.running || !G.seconds && !G.started || G.result || tutorial || G.ui.status || G.ui.briefing || G.ui.tourPanel || G.ui.rotationMenu || G.ui.surplusPanel || G.ui.watch || G.ui.radial || G.ui.aiming || commandSection() || MW_SETTINGS_UI.open) return '';
  const saved = tourHasSave();
  return `<section class="campaign-pause-panel" aria-label="Paused game"><small>PAUSED · DAY ${G.dayCount}</small><h2>${tourEscape(gameStatusLabel())}</h2><p>${isScriptedCampaign() ? 'Authored tour · ' + TOUR_DAYS + ' days' : 'No end date · take every enemy trench to win'}</p><fieldset class="pause-view-choice"><legend>Battlefield view</legend><div class="setup-modes">${[['top', '2D · Top-down'], ['angled', '2.5D · Angled']].map(([view, title]) => `<button type="button" data-battlefield-view="${view}" aria-pressed="${MW_SETTINGS.battlefieldView === view}">${title}</button>`).join('')}</div></fieldset><div class="pause-actions"><button data-act="gameSave">Save game</button>${saved ? '<button data-act="gameAskLoad">Load saved game</button>' : ''}</div>${G.ui.gameLoadConfirm ? '<p>Replace this position with the saved game?</p><button data-act="tourLoad">Load save</button><button data-act="gameCancelLoad">Cancel</button>' : ''}${tourSaveMessage ? `<p role="status">${tourEscape(tourSaveMessage)}</p>` : ''}</section>`;
}

export function write_NEW_GAME_OPTIONS(value) { return NEW_GAME_OPTIONS = value; }

export function install_configuration() {
  COMMAND_PAGES = {
    works: {
      label: 'Trench works',
      note: 'Repairs and upgrades',
      key: 'R',
      flag: 'trenchMenu'
    },
    deployment: {
      label: 'Deployment',
      note: 'Company formations',
      key: 'D',
      flag: 'deployment'
    },
    calendar: {
      label: 'Calendar',
      note: 'Deliveries and dates',
      key: 'C',
      flag: 'calendar'
    },
    recon: {
      label: 'Reconnaissance',
      note: 'Patrol orders',
      flag: 'reconSetup'
    }
  };
  clamp = (n, a = 0, b = 100) => Math.max(a, Math.min(b, n));
  rnd = (a, b) => a + Math.random() * (b - a);
  pick = a => a[Math.floor(Math.random() * a.length)];
  shuffle = a => {
    a = a.slice();
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a;
  };
  XS = [65, 205, 325, 675, 795, 935];
  UNIT_SCALE = 1;
  TN = ['supply line', 'second line', 'front line', 'enemy front line', 'enemy second line', 'enemy supply line'];
  SURNAMES = 'Ashworth,Baker,Barlow,Booth,Carter,Chadwick,Clegg,Cooper,Dawson,Dixon,Ellis,Fletcher,Foster,Gibbs,Greenwood,Hargreaves,Harper,Holt,Hughes,Jarvis,Kemp,Lawson,Marsden,Mills,Naylor,Ogden,Parkin,Pearce,Platt,Reed,Rigby,Shaw,Sutcliffe,Tate,Thorpe,Varley,Walsh,Webb,Whitaker,Yates,Bell,Croft,Dunn,Firth,Hale,Ingham,Lowe,Moss,Nash,Pike'.split(',');
  INITIALS = 'ABCDEFGHJLMNPRSTW'.split('');
  RANK = ['Pte.', 'L/Cpl.', 'Cpl.'];
  XPN = ['green', 'seasoned', 'veteran'];
  TOUR_DAYS = 30;
  OPEN_ROLES = ['assault', 'raid', 'rescue'];
  OFF_MAP = ['move', 'assault', 'retreat', 'recon', 'down', 'raid', 'rescue', 'medic', 'hospital', 'supply', 'reserve', 'assaultAssembly', 'rotation', 'gunRelief'];
  DIFFICULTY_LEVELS = Object.freeze({
    reserve: {
      label: 'Reserve',
      subtitle: 'Easy',
      description: 'Slower morale wear, rare small assaults and generous, reliable food wagons.',
      startingRations: 40,
      moraleLoss: .6,
      enemyRate: .55,
      enemyShare: .45,
      enemyMin: 2,
      enemyFrontTarget: 4,
      rationUse: .85,
      rationDelivery: 1.35,
      rationDelayScale: .25,
      rationShortfallChance: 0,
      rationShortfallShare: 1
    },
    line: {
      label: 'Line',
      subtitle: 'Normal',
      description: 'The current balance of morale, assaults and supplies.',
      startingRations: 30,
      moraleLoss: 1,
      enemyRate: 1,
      enemyShare: .7,
      enemyMin: 3,
      enemyFrontTarget: 5,
      rationUse: 1,
      rationDelivery: 1,
      rationDelayScale: 1,
      rationShortfallChance: 0,
      rationShortfallShare: 1
    },
    front: {
      label: 'Front',
      subtitle: 'Hard',
      description: 'Faster morale wear, more and larger assaults, two machine guns in each enemy-held trench, tighter food allocations and occasional shortfalls.',
      startingRations: 25,
      moraleLoss: 1.35,
      enemyRate: 1.35,
      enemyShare: .85,
      enemyMin: 3,
      enemyFrontTarget: 7,
      rationUse: 1.1,
      rationDelivery: .85,
      rationDelayScale: 1.35,
      rationShortfallChance: .15,
      rationShortfallShare: .75
    },
    verdun: {
      label: 'Verdun',
      subtitle: 'Very hard',
      description: 'Severe attrition, frequent heavy assaults, three machine guns in each enemy-held trench and scarce food wagons that are often delayed or spoiled.',
      startingRations: 20,
      moraleLoss: 1.8,
      enemyRate: 1.8,
      enemyShare: 1,
      enemyMin: 4,
      enemyFrontTarget: 9,
      rationUse: 1.25,
      rationDelivery: .65,
      rationDelayScale: 2.2,
      rationShortfallChance: .35,
      rationShortfallShare: .6
    }
  });
  GAME_MODES = {
    classic: {
      label: 'Classic',
      detail: 'Endless, replayable defence. Take all enemy trenches to win; events are drawn from the random pool.'
    },
    scripted: {
      label: 'Scripted Campaign',
      detail: 'The authored 30-day tour: dated battalion orders, company conversations and changing operation periods.'
    }
  };
  NEW_GAME_OPTIONS = {
    mode: 'classic',
    difficulty: 'line'
  };
  WORKS = {
    repair: {
      name: 'Repair parapet',
      men: 2,
      ammo: 3,
      rations: 2,
      dur: 60
    },
    upgrade: {
      name: 'Upgrade trench',
      men: 3,
      ammo: 8,
      rations: 5,
      dur: 120
    },
    wire: {
      name: 'Lay barbed wire',
      men: 2,
      ammo: 4,
      rations: 0,
      dur: 90
    },
    dugout: {
      name: 'Dig a dugout',
      men: 3,
      ammo: 6,
      rations: 3,
      dur: 150
    },
    op: {
      name: 'Observation post',
      men: 2,
      ammo: 4,
      rations: 0,
      dur: 120
    },
    drain: {
      name: 'Dig drainage',
      men: 3,
      ammo: 3,
      rations: 2,
      dur: 180
    }
  };
  RAIDS = {
    scout: 'Scout their line',
    wire: 'Cut their wire',
    mg: 'Bomb the machine gun'
  };
  CAP = 10;
  SAP = 'M325 470L365 454 405 470 465 470 505 454 545 470 605 470 645 454 675 470';
  HOSPITAL = {
    x: -82,
    y: 425
  };
}
