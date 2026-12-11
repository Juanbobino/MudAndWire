// company integration. Installed by composition.js in the original registration order.
import { G, app, mwFrameLastStep } from './runtime.js';
import { accessibilityBattlefieldMarkup, mwBeginSettings, renderSettingsEntrypoints } from './settings.js';
import { NEW_GAME_OPTIONS, startNewGame } from './configuration.js';
import { init, write_init } from './initial-state.js';
import { campaignDawn, campaignMorning, write_campaignDawn, write_campaignMorning } from './supplies-and-calendar.js';
import { pause, start } from './lighting-and-lifecycle.js';
import { endAssault, launch, write_endAssault, write_launch } from './assaults.js';
import { impact, write_impact } from './artillery-and-gas.js';
import { doAct, write_doAct } from './orders.js';
import { fireRifleRound, simStep, tick, write_fireRifleRound, write_simStep, write_tick } from './simulation.js';
import { weeklyOrdersMarkup, write_weeklyOrdersMarkup } from './aiming-and-tour-end.js';
import { captainIntelStep, captainObserveEnemyShell } from './captain-intelligence.js';
import { draw, uiExtrasSeen, uiRenderDepth, updateScene, update_uiRenderDepth, write_draw, write_updateScene } from './scene-and-interface.js';
import { tutorial } from './tutorial.js';
import { TOUR_DIALOGUE, dispatchPending, tourApplyChoice, tourOpenEvent, tourSave, write_dispatchPending, write_tourApplyChoice, write_tourOpenEvent } from './scripted-campaign-and-saves.js';
import { atmosphereMix, atmosphereStep, atmosphereUnlock, soundPlay } from './atmosphere-and-audio.js';
import { companyAdoptScriptedEvent, companyEventAct, companyEventsDawn, companyEventsInit, companyEventsStep, companyRegionalWeeklyMarkup } from './company-events.js';
import { flareSvg, nightWatchDawn, nightWatchInit, orderVeryLight } from './night-watch.js';

export let initBeforeCompanyFeatures, tickBeforeCompanyFeatures, dawnBeforeCompanyFeatures, morningBeforeCompanyFeatures, tourEventBeforeCompanyFeatures, tourChoiceBeforeCompanyFeatures, weeklyBeforeCompanyFeatures, actionBeforeCompanyFeatures, drawBeforeCompanyFeatures, actBeforeGameModes, sceneBeforeCompanyFeatures, mwSceneFxLastPaint, rifleBeforeCompanySounds, impactBeforeCompanySounds, pendingBeforeCompanySounds, simBeforeCompanySounds, launchBeforeCalendarHistory, endAssaultBeforeCalendarHistory, impactBeforeCaptainKnowledge, tickBeforeCaptainKnowledge;


export function install_company_integration() {
  initBeforeCompanyFeatures = init;
  write_init(function (options = NEW_GAME_OPTIONS) {
    initBeforeCompanyFeatures(options);
    nightWatchInit();
    companyEventsInit();
    draw();
  });
  tickBeforeCompanyFeatures = tick;
  write_tick(function (dt) {
    tickBeforeCompanyFeatures(dt);
    companyEventsStep(dt);
  });
  dawnBeforeCompanyFeatures = campaignDawn;
  write_campaignDawn(function () {
    dawnBeforeCompanyFeatures();
  });
  morningBeforeCompanyFeatures = campaignMorning;
  write_campaignMorning(function () {
    morningBeforeCompanyFeatures();
    nightWatchDawn();
    companyEventsDawn();
  });
  tourEventBeforeCompanyFeatures = tourOpenEvent;
  write_tourOpenEvent(function (id, details = {}) {
    tourEventBeforeCompanyFeatures(id, details);
    companyAdoptScriptedEvent(id);
  });
  tourChoiceBeforeCompanyFeatures = tourApplyChoice;
  write_tourApplyChoice(function (scene, effect) {
    if (['companyRatHunt', 'companyRatAccept'].includes(effect)) {
      companyEventAct(effect);
      return effect === 'companyRatHunt' ? 'The stores detail has your rat-hunt order.' : 'The stores losses have been accepted.';
    }
    return tourChoiceBeforeCompanyFeatures(scene, effect);
  });
  weeklyBeforeCompanyFeatures = weeklyOrdersMarkup;
  write_weeklyOrdersMarkup(function () {
    return weeklyBeforeCompanyFeatures() + companyRegionalWeeklyMarkup();
  });
  actionBeforeCompanyFeatures = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'fireFlare') {
      orderVeryLight();
      return;
    }
    if (action === 'settingsOpen') {
      mwBeginSettings();
      return;
    }
    if (companyEventAct(action, arg)) return;
    actionBeforeCompanyFeatures(action, arg, event);
  });
  window.addEventListener('mw-command', event => {
    if (event.detail.action === 'fireFlare') orderVeryLight();else if (event.detail.action === 'pause' && G && G.seconds > 0 && !G.result) {
      G.running ? pause() : start();
    }
  });
  drawBeforeCompanyFeatures = draw;
  write_draw(function () {
    const outer = uiRenderDepth === 0;
    if (outer) uiExtrasSeen.clear();
    update_uiRenderDepth(1, true);
    try {
      drawBeforeCompanyFeatures();
      renderSettingsEntrypoints();
    } finally {
      update_uiRenderDepth(-1, true);
      if (outer) for (const panel of app.querySelectorAll('[data-ui-extra]')) if (!uiExtrasSeen.has(panel.dataset.uiExtra) && !['company-guides', 'company-attention'].includes(panel.dataset.uiExtra)) panel.remove();
    }
  });
  actBeforeGameModes = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'gameMode' || action === 'gameDifficulty') {
      if (G.running || G.started || G.seconds) return;
      init({
        mode: action === 'gameMode' ? arg : G.mode,
        difficulty: action === 'gameDifficulty' ? arg : G.difficulty
      });
      return;
    }
    if (action === 'start' && !G.running && !G.started && !G.seconds && !tutorial) {
      startNewGame(G.mode, G.difficulty);
      return;
    }
    if (action === 'tourStart') {
      startNewGame('scripted', G.difficulty);
      return;
    }
    if (action === 'gameSave') {
      tourSave();
      return;
    }
    if (action === 'gameAskLoad') {
      G.ui.gameLoadConfirm = true;
      draw();
      return;
    }
    if (action === 'gameCancelLoad') {
      G.ui.gameLoadConfirm = false;
      draw();
      return;
    }
    actBeforeGameModes(action, arg, event);
  });
  sceneBeforeCompanyFeatures = updateScene;
  mwSceneFxLastPaint = 0;
  write_updateScene(function () {
    sceneBeforeCompanyFeatures();
    atmosphereStep();
    const now = performance.now();
    if (now - mwSceneFxLastPaint >= 34) {
      mwSceneFxLastPaint = now;
      const light = document.querySelector('.very-light-layer');
      if (light) {
        const html = flareSvg();
        if (light.dataset.liveArt !== html) {
          light.innerHTML = html;
          light.dataset.liveArt = html;
        }
      }
      const cues = document.querySelector('.accessible-battlefield-layer');
      if (cues) {
        const html = accessibilityBattlefieldMarkup();
        if (cues.dataset.liveArt !== html) {
          cues.innerHTML = html;
          cues.dataset.liveArt = html;
        }
      }
    }
  });
  rifleBeforeCompanySounds = fireRifleRound;
  write_fireRifleRound(function (shooter, target) {
    const rounds = shooter.rounds;
    rifleBeforeCompanySounds(shooter, target);
    if (shooter.rounds < rounds) soundPlay('rifle', {
      pan: shooter.side === 0 ? -.25 : .25,
      side: shooter.side
    });
  });
  impactBeforeCompanySounds = impact;
  write_impact(function (shell) {
    impactBeforeCompanySounds(shell);
    soundPlay('impact', {
      pan: shell.side === 0 ? .25 : -.25
    });
  });
  pendingBeforeCompanySounds = dispatchPending;
  write_dispatchPending(function (p) {
    const count = G.shells.length;
    pendingBeforeCompanySounds(p);
    if (p.kind === 'gun' && G.shells.length > count) soundPlay('shell', {
      pan: -.5
    });
  });
  simBeforeCompanySounds = simStep;
  write_simStep(function (dt) {
    const bullets = new Set(G.bullets);
    simBeforeCompanySounds(dt);
    if (G.bullets.some(b => !b.rifle && !bullets.has(b))) soundPlay('machinegun');
  });
  window.addEventListener('pointerdown', event => {
    atmosphereUnlock();
    if (event.target.closest?.('[data-act],[data-settings-action]')) soundPlay('interface');
  }, true);
  window.addEventListener('keydown', event => {
    if (event.isTrusted) atmosphereUnlock();
  }, true);
  window.addEventListener('blur', () => atmosphereMix());
  TOUR_DIALOGUE.rats[3] = [['Order a rat hunt', '2 work munitions · 120 simulation seconds', 'companyRatHunt'], ['Accept continued losses', 'Food spoilage continues · −1 morale now', 'companyRatAccept']];
  // Record attacks only when the captain issues one or sees troops crossing.
  launchBeforeCalendarHistory = launch;
  write_launch(function (side, ids, stage) {
    const before = G.assault[side],
      result = launchBeforeCalendarHistory(side, ids, stage),
      assault = G.assault[side];
    if (side === 0 && ids.length && assault && assault !== before) {
      if (side === 0) {
        const order = [...G.calendarEvents].reverse().find(e => e.type === 'plannedAttack' && String(e.status).startsWith('Preparing'));
        if (order) order.status = 'Launched';
      }
      const entry = {
        id: 'battle-' + side + '-' + G.dayCount + '-' + G.seconds + '-' + G.calendarEvents.length,
        type: 'battleObserved',
        day: G.dayCount,
        title: side === 0 ? 'Friendly assault launched' : 'Enemy assault observed',
        status: 'Fighting underway',
        side
      };
      G.calendarEvents.push(entry);
      assault.calendarEventId = entry.id;
    }
    return result;
  });
  endAssaultBeforeCalendarHistory = endAssault;
  write_endAssault(function (side, cool) {
    const event = G.assault[side]?.calendarEventId,
      entry = G.calendarEvents.find(e => e.id === event);
    const result = endAssaultBeforeCalendarHistory(side, cool);
    if (entry?.type === 'battleObserved') entry.status = 'Engagement ended';
    return result;
  });
  impactBeforeCaptainKnowledge = impact;
  write_impact(function (shell) {
    impactBeforeCaptainKnowledge(shell);
    captainObserveEnemyShell(shell);
  });
  tickBeforeCaptainKnowledge = tick;
  write_tick(function (dt) {
    tickBeforeCaptainKnowledge(dt);
    if (mwFrameLastStep) captainIntelStep();
  });
  // Integrated startup below.
  
  // Independent communication routes and physical hospital journeys.
}
