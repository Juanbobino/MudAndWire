// scripted campaign and saves. Installed by composition.js in the original registration order.
import { G, NAMEPOOL, SID, app, write_G, write_NAMEPOOL, write_SID } from './runtime.js';
import { MW_SETTINGS, applySettingsSnapshot, settingsSnapshot } from './settings.js';
import { TN, TOUR_DAYS, XS, clamp, difficultyRationOrder, gameStatusLabel, isScriptedCampaign, normalizeGameOptions, pick, write_NEW_GAME_OPTIONS } from './configuration.js';
import { byId, dayClock, inT, isNight, isRain, isolated, label, linkState, msg, soldierMorale, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { start, toast } from './lighting-and-lifecycle.js';
import { holdForOfficers, queueSurplus, settleFriendlyBillets, write_standingCache } from './movement-and-work.js';
import { launch } from './assaults.js';
import { doAct, write_doAct } from './orders.js';
import { raidRecord } from './friendly-raids.js';
import { loop } from './simulation.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { draw, renderUiExtra, write_draw } from './scene-and-interface.js';
import { tutorial, write_tutorial } from './tutorial.js';
import { companyEventsInit } from './company-events.js';
import { nightWatchInit } from './night-watch.js';
import { recordJournalSnapshot } from './company-journal.js';
import { mwRouteHp } from './routes-and-hospital.js';
import { mwRationChange } from './journal-guides.js';

export let TOUR_SAVE_KEY, GAME_SAVE_KEY, TOUR_CHAPTERS, TOUR_DIALOGUE, TOUR_STAFF, tourSaveMessage, tourEscape, drawWithoutTour, actWithoutTour;

export function tourDate(day) {
  return campaignDate(day).toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'long'
  });
}

export function tourEntry(day, title, status = 'Scheduled') {
  const entry = {
    type: 'tourEntry',
    day,
    title,
    status
  };
  G.calendarEvents.push(entry);
  return entry;
}

export function tourLog(title, text) {
  G.tour.reports.push({
    day: G.dayCount,
    title,
    text
  });
  msg(title + ' · ' + text);
}

export function tourBegin() {
  if (G.running || G.seconds || G.result || !isScriptedCampaign()) return;
  G.tour = {
    chapter: 0,
    reviews: [],
    reports: [],
    scenes: [],
    seen: {},
    events: {},
    reconReturns: [],
    moraleLow: G.sides[0].morale,
    cutLinks: [],
    clerkReports: [],
    runnerUntil: 0,
    nightWatchUntil: 0,
    operationUntil: 0,
    lastSceneDay: 0,
    divisionConfidence: 0,
    briefingUnread: false
  };
  for (let i = 0; i < TOUR_CHAPTERS.length; i++) {
    const chapter = TOUR_CHAPTERS[i];
    tourEntry(chapter.start, chapter.title, 'Orders').chapter = i;
    tourEntry(chapter.end, 'Review · ' + chapter.title, 'Due by end of day').review = i;
  }
  tourEntry(7, 'Enemy pressure period · repeated assaults', 'Expected');
  tourEntry(9, 'Rat infestation · stores response due Day 10', 'Expected · timed response');
  tourEntry(14, 'Battalion offensive · daily assaults begin', 'Expected');
  for (let d = 21; d <= 27; d++) tourEntry(d, `Heavy rain · Day ${d - 20} of 7`, 'Forecast');
  tourEntry(23, 'Flood damage · rear communication trench inspection', 'Expected');
  tourEntry(28, 'Heavy rain expected to ease', 'Expected');
  tourEntry(24, 'Somme bombardment reported along the wider front', 'Historical event');
  tourLog('Taking over', 'Fictional British infantry company, Western Front sector near the Somme, June 1916.');
  G.ui.briefing = true;
  start();
}

export function tourReview(index, early = false) {
  const tour = G.tour;
  if (tour.reviews.some(r => r.index === index)) return;
  const chapter = TOUR_CHAPTERS[index],
    goals = chapter.goals.map(([title,, check]) => ({
      title,
      met: check()
    }));
  const score = goals.filter(g => g.met).length;
  const outcome = early ? 'Tour ended early' : score === 2 ? 'Complete' : score === 1 ? 'Partial' : 'Failed';
  const player = G.sides[0];
  let followUp = 'Battalion records the position as it stands.';
  if (!early) {
    tour.divisionConfidence += score - 1;
    player.morale = clamp(player.morale + score - 1);
    if (chapter.end < 30 && score === 2) {
      const day = G.dayCount + 1;
      G.calendarEvents.push(difficultyRationOrder({
        type: 'ammunition',
        day,
        status: 'expected',
        rations: 4,
        ammo: 2,
        rifleRounds: 30,
        mgReserve: 20,
        grenades: 4,
        maskFilters: 10
      }));
      followUp = 'Battalion allocated a small stores wagon for ' + tourDate(day) + '. The delivery follows the usual route and may be delayed.';
    } else if (chapter.end < 30 && score === 0) {
      followUp = 'Battalion has withheld the extra stores wagon and asks the company to fit the next orders around its present resources.';
    }
  }
  const entry = G.calendarEvents.find(e => e.review === index);
  if (entry) entry.status = outcome;
  const report = {
    index,
    day: G.dayCount,
    outcome,
    goals,
    followUp
  };
  tour.reviews.push(report);
  tourLog('After-action · ' + outcome, goals.map(g => g.title + (g.met ? ' met.' : ' unmet.')).join(' ') + ' ' + followUp);
}

export function tourDawn() {
  const tour = G.tour;
  if (!isScriptedCampaign() || !tour) return;
  const chapter = TOUR_CHAPTERS[tour.chapter];
  if (G.dayCount > chapter.end) {
    tourReview(tour.chapter);
    if (tour.chapter < TOUR_CHAPTERS.length - 1) {
      tour.chapter++;
      const briefing = TOUR_CHAPTERS[tour.chapter];
      tourLog(briefing.title, briefing.brief);
      tour.briefingUnread = true;
      tour.moraleLow = G.sides[0].morale;
    }
  }
  for (const s of G.men) if (s.role === 'tourRest' && s.tourRestUntil <= G.seconds) tourReturnToDuty(s);
  if (G.dayCount === 24) tourOpenEvent('operation');
}

export function tourReturnToDuty(s) {
  s.role = 'line';
  s.tourRestUntil = 0;
  s.fat = Math.max(0, s.fat - 10);
}

export function tourReady(s) {
  return s?.alive && s.side === 0 && s.role === 'line' && !s.wounded;
}

export function tourHoldDuty(s, seconds) {
  if (!tourReady(s) || s.localWalk) return 'The soldier is no longer free for a rest detail.';
  s.role = 'tourRest';
  s.tourRestUntil = G.seconds + seconds;
  s.idle = null;
  s.localWalk = null;
  s.walkTarget = null;
  G.selection = G.selection.filter(id => id !== s.id);
  return label(s) + ' is off duty briefly and will return to his section after resting.';
}

export function tourContext() {
  const front = Math.max(0, G.F);
  const men = G.men.filter(s => s.alive && s.side === 0);
  return {
    ready: men.filter(tourReady),
    vets: men.filter(s => tourReady(s) && s.xp > 0),
    exhausted: men.filter(s => tourReady(s) && s.fat >= 55),
    workers: men.filter(s => s.role === 'work'),
    wounded: men.filter(s => s.wounded && s.role === 'hospital'),
    bearers: men.filter(s => s.role === 'medic'),
    recruit: men.filter(s => tourReady(s) && s.xp === 0 && s.joinedDay > 1 && G.dayCount - s.joinedDay <= 3),
    postHeld: G.mail.some(m => m.day >= G.dayCount - 3 && m.text.includes('Post held')),
    damaged: G.links.slice(0, front).some(l => l.hp < 70),
    wet: isRain() || G.trenches.slice(0, front + 1).some(t => t.water >= 30),
    morale: G.sides[0].morale,
    night: isNight()
  };
}

export function tourOfferDialogue() {
  const tour = G.tour,
    day = G.dayCount;
  if (G.eraid?.spotted || G.ui.rotationMenu || G.ui.tourPanel || G.ui.surplusPanel || G.surplusOffer || G.ui.briefing || G.ui.calendar || G.ui.status || G.ui.trenchMenu || G.ui.deployment || G.ui.reconSetup || G.ui.radial || G.ui.aiming || G.attackPending || G.assault.some(Boolean) || G.raid) return;
  if (tour.lastSceneDay === day || tour.scenes.some(s => s.status === 'unread' && s.day >= day - 1)) return;
  const c = tourContext(),
    any = c.ready;
  const candidates = [['sentry', c.exhausted.filter(s => s.t === G.F)], ['letter', any], ['post', c.postHeld ? any : []], ['cards', c.night ? c.vets : []], ['tobacco', any], ['keepsake', !c.wet ? any : []], ['arrival', c.recruit], ['missing', G.calendarEvents.some(e => e.type === 'reconReturn' && e.status === 'lost' && e.day >= day - 3) ? any : []], ['wounded', c.wounded], ['bearer', c.damaged ? c.bearers : []], ['boots', c.wet ? any.filter(s => G.trenches[s.t]?.water >= 30) : []], ['lice', day >= 7 ? c.vets : []], ['water', day >= 5 && G.sides[0].rations < 8 && !c.wet ? true : []], ['cook', G.sides[0].rations < 7], ['message', !!G.hqOrder && c.damaged], ['wire', day >= 6 && G.F >= 0 && G.F < 5 && c.night ? any.filter(s => s.t === G.F) : []], ['volunteer', tour.chapter === 1 && !G.reconMission ? c.exhausted : []], ['item', tour.reconReturns.some(r => r.returned >= day - 2) ? any : []], ['mask', G.sides[0].gasMasks < 80 ? c.vets : []], ['alarm', tour.lastGasDay >= day - 1 ? any : []], ['shaken', any.filter(s => s.shaken > 0)], ['officer', day >= 3 && day <= 9], ['corporal', c.workers.length ? c.vets : []], ['workers', c.workers.filter(s => s.fat >= 40)], ['veteran', c.night && day >= 7 ? c.vets : []], ['recruit', G.attackPending ? c.recruit : []], ['argument', c.vets.filter(s => c.morale < 60 || (s.tourTrust || 0) < 0)], ['relief', day >= 27 ? any : []]].filter(([id, who]) => !tour.seen[id] && (who === true || who?.length));
  if (!candidates.length) return;
  // Favour reports tied to actual changes. Routine conversations fill quiet days.
  const routine = ['letter', 'cards', 'keepsake', 'officer', 'lice'];
  const relevant = candidates.filter(([id]) => !routine.includes(id));
  const [id, who] = pick(relevant.length && Math.random() < .8 ? relevant : candidates);
  const speaker = who === true ? null : who.slice().sort((a, b) => (a.lastTalkDay || 0) - (b.lastTalkDay || 0))[0];
  if (speaker) speaker.lastTalkDay = day;
  tour.lastSceneDay = day;
  const scene = tourAddScene(id, speaker);
  G.ui.tourPanel = true;
  G.ui.tourScene = scene.id;
  G.lastFrame = performance.now();
  draw();
}

export function tourAddScene(id, speaker = null, expiry = null) {
  const [title, role] = TOUR_DIALOGUE[id];
  const scene = {
    id,
    speaker: speaker?.id || null,
    name: speaker ? label(speaker) : TOUR_STAFF[id] || role,
    role,
    portrait: speaker?.id || id.length,
    day: G.dayCount,
    expiry,
    status: 'unread'
  };
  G.tour.scenes.push(scene);
  G.tour.seen[id] = true;
  msg(title + ' · A report is available in the campaign dispatches.');
  return scene;
}

export function tourRequestReport(subject) {
  const tour = G.tour;
  tour.clerkReports.push({
    at: G.seconds + 110 + tourDispatchDelay(),
    subject
  });
}

export function tourDispatchDelay() {
  if (!G?.tour) return 0;
  const tour = G.tour;
  const severed = tour.cutLinks.some(link => link < G.F && linkState(link) === 'cut');
  return severed ? tour.runnerUntil > G.seconds ? 8 : 28 : 0;
}

export function tourApplyChoice(scene, effect) {
  const s = byId(scene.speaker),
    player = G.sides[0],
    tour = G.tour;
  if (effect === 'rest') return tourHoldDuty(s, 100);
  if (effect === 'letter' && s?.alive) {
    if (!tourReady(s) || s.localWalk) return tourHoldDuty(s, 100);
    const duty = tourHoldDuty(s, 100);
    s.letterNote = 'wrote to his sister during a short writing detail';
    G.mail.unshift({
      day: G.dayCount,
      text: label(s) + ' wrote to his sister during a short writing detail.'
    });
    return duty + ' His letter is entered for the next outgoing post.';
  }
  if (effect === 'protect' || effect === 'discard') {
    const runner = effect === 'protect' ? inT(0, 0).find(x => tourReady(x) && x.fat < 70 && !x.localWalk) : null;
    const loss = Math.min(player.rations, runner ? 1 : 2);
    mwRationChange(-loss, 'Inspected rations discarded');
    return (runner ? tourHoldDuty(runner, 100) + ' ' : '') + loss.toFixed(1) + ' rations discarded after inspection.';
  }
  if (effect === 'trust' || effect === 'stern' || effect === 'mentor') {
    const mentor = effect === 'mentor' ? G.men.find(v => v.id !== s?.id && v.xp > 0 && tourReady(v)) : null;
    if (effect === 'mentor' && !mentor) return 'No experienced rifleman was free. The section will welcome him on its normal duties.';
    if (s?.alive) {
      s.tourTrust = clamp((s.tourTrust || 0) + (effect === 'stern' ? -1 : 1), -3, 3);
      s.morale = clamp(s.morale + (effect === 'stern' ? -5 : 4));
      if (mentor) {
        s.mentorId = mentor.id;
        return label(mentor) + ' has agreed to look in on ' + label(s) + ' during normal duty. Personal morale +4; this also improves his combat contribution.';
      }
    }
    return effect === 'stern' ? 'The watch stays as posted. Personal morale −5; his combat contribution is reduced.' : 'The section has heard your answer. Personal morale +4; this also improves his combat contribution.';
  }
  if (effect === 'morale') {
    player.morale = clamp(player.morale + 1);
    return 'Company morale +1.';
  }
  if (effect === 'runner') {
    tour.runnerUntil = G.seconds + 160;
    return 'A runner is covering dispatches while communications are disrupted.';
  }
  if (effect === 'post' || effect === 'missing') {
    tourRequestReport(effect);
    return 'The clerk will reply when he can check the register.';
  }
  if (effect === 'food' || effect === 'operation') {
    const wagon = G.calendarEvents.filter(e => e.type === 'ammunition' && e.status === 'expected').sort((a, b) => a.day - b.day)[0];
    return wagon ? 'Next stores wagon expected ' + tourDate(wagon.day) + '.' : 'There is no wagon on the manifest. Requests go through the officers’ tent.';
  }
  if (effect === 'watch') {
    const sentry = tourReady(s) && s.t === G.F ? s : inT(G.F, 0).find(x => tourReady(x) && x.fat < 70);
    if (!sentry) return 'No fit sentry was available. The ordinary watch remains in place.';
    sentry.fat = clamp(sentry.fat + 5);
    tour.nightWatchUntil = tour.events.night.resolveAt + 1;
    return label(sentry) + ' takes the additional watch. Fatigue +5.';
  }
  if (effect === 'inspect') return 'Reported in the sector log. Repairs still require a working party and available stores.';
  if (effect === 'mask') return 'The orderly records the inspection. Use the hospital’s mask service to carry out repairs.';
  if (effect === 'observe') return 'Logged as an unconfirmed observation.';
  if (effect === 'drain') return 'Drainage can be ordered in Trench Works.';
  return 'Entered in the company record.';
}

export function tourResolveScene(scene, choice) {
  if (scene.status !== 'unread') return;
  const option = TOUR_DIALOGUE[scene.id][3][choice];
  if (!option) return;
  const [label,, effect] = option;
  scene.choice = label;
  scene.status = 'answered';
  scene.result = tourApplyChoice(scene, effect);
  tourLog(TOUR_DIALOGUE[scene.id][0], label + '. ' + scene.result);
  const event = G.tour.events[scene.id];
  if (event && scene.id !== 'night') {
    event.status = 'closed';
    const entry = G.calendarEvents.find(e => e.eventId === event.id);
    if (entry) entry.status = 'Report answered';
  }
  if (effect === 'drain') {
    G.ui.tourPanel = false;
    G.ui.trenchMenu = true;
    G.ui.trenchPick = G.tour.events.flood.trench;
  }
}

export function tourOpenEvent(id, details = {}) {
  const tour = G.tour;
  if (!isScriptedCampaign() || !tour || tour.events[id] || G.dayCount > TOUR_DAYS) return;
  const event = tour.events[id] = {
    id,
    day: G.dayCount,
    status: 'open',
    ...details
  };
  const dateEntry = id === 'operation' ? G.calendarEvents.find(e => e.type === 'tourEntry' && e.day === 24 && e.title.startsWith('Regional operation')) : tourEntry(G.dayCount, TOUR_DIALOGUE[id][0], id === 'night' ? 'Reported · unconfirmed' : 'Reported');
  if (dateEntry) {
    dateEntry.eventId = id;
    if (id === 'operation') dateEntry.status = 'Reported';
  }
  if (id === 'operation') {
    tour.operationUntil = G.seconds + 600;
    const readiness = tour.reviews.find(r => r.index === 3);
    const day = 25;
    if (readiness?.outcome === 'Complete' && tour.divisionConfidence >= 0) {
      G.calendarEvents.push({
        type: 'reinforcements',
        day,
        count: 2,
        status: 'expected'
      });
      tourLog('Battalion reserve', 'Two replacements are expected ' + tourDate(day) + ' through the usual delivery system.');
    } else {
      G.calendarEvents.push(difficultyRationOrder({
        type: 'ammunition',
        day,
        status: 'expected',
        rations: 4,
        ammo: 2,
        rifleRounds: 20,
        mgReserve: 0,
        grenades: 3,
        maskFilters: 10
      }));
      tourLog('Battalion stores', 'A small sustainment wagon is expected ' + tourDate(day) + '. Travel on the roads may be delayed.');
    }
  }
  if (id === 'night') {
    event.resolveAt = G.seconds + 85;
    event.visit = Math.random() < .5;
  }
  if (id === 'rats') event.resolveAt = G.seconds + 320;
  const speaker = id === 'night' ? inT(G.F, 0).find(tourReady) : id === 'flood' ? inT(details.trench, 0).find(tourReady) : null;
  tourAddScene(id, speaker, event.resolveAt || null);
}

export function tourReportCut(link) {
  if (!isScriptedCampaign() || !G.tour || link < 0 || link >= G.F || linkState(link) !== 'cut') return;
  if (!G.tour.cutLinks.includes(link)) G.tour.cutLinks.push(link);
  tourOpenEvent('telephone', {
    link
  });
}

export function tourStep() {
  const tour = G.tour;
  if (!isScriptedCampaign() || !tour || G.result) return;
  const s = G.sides[0];
  tour.moraleLow = Math.min(tour.moraleLow, s.morale);
  if (G.gas.some(c => c.age > 0 && c.x < XS[G.F] + 55)) tour.lastGasDay = G.dayCount;
  for (const man of G.men) {
    if (man.role === 'tourRest') {
      if (man.tourRestUntil <= G.seconds) tourReturnToDuty(man);
    } else if (man.mentorId && !man.mentorSettled && tourReady(man)) {
      const mentor = byId(man.mentorId);
      if (tourReady(mentor) && mentor.t === man.t && man.fat < 45) {
        man.mentorSettled = true;
        man.tourTrust = clamp((man.tourTrust || 0) + 1, -3, 3);
        man.morale = clamp(man.morale + 3);
        tourLog('Section note', label(man) + ' has settled into the watch under ' + label(mentor) + '. Personal morale +3; his combat contribution improves.');
      }
    }
  }
  tour.cutLinks = tour.cutLinks.filter(link => linkState(link) === 'cut');
  const replies = tour.clerkReports.filter(report => report.at <= G.seconds);
  if (replies.length) {
    tour.clerkReports = tour.clerkReports.filter(report => report.at > G.seconds);
    for (const reply of replies) tourLog('Clerk’s reply', reply.subject === 'missing' ? 'There is still no further confirmed entry in the missing man’s register.' : 'The orderly room has checked the post ledger. The next bag is still subject to the route being open.');
  }
  for (const event of Object.values(tour.events)) {
    if (event.status !== 'open' || !(event.resolveAt <= G.seconds)) continue;
    event.status = 'closed';
    const scene = tour.scenes.find(x => x.id === event.id);
    if (scene?.status === 'unread') scene.status = 'elapsed';
    if (event.id === 'rats') {
      const loss = Math.min(s.rations, 2);
      mwRationChange(-loss, 'Stores return spoilage');
      tourLog('Stores return', loss.toFixed(1) + ' rations were discarded during the next issue.');
    }
    if (event.id === 'night') {
      const watched = tour.nightWatchUntil > G.seconds;
      if (!event.visit || G.F < 0) tourLog('Night report', 'No patrol was confirmed during the watch.');else if (watched) tourLog('Night report', 'The strengthened watch recorded movement. The party withdrew and the trench remained secure.');else {
        const t = G.trenches[G.F];
        t.cond = Math.max(0, t.cond - 4);
        tourLog('Night report', 'A small party was reported and withdrew. The parapet lost 4 condition.');
      }
    }
    const entry = G.calendarEvents.find(e => e.eventId === event.id);
    if (entry) entry.status = 'Reported and resolved';
  }
  if (tour.lastPulse === undefined || G.seconds >= tour.lastPulse + 10) {
    tour.lastPulse = G.seconds;
    if (G.ui.briefing || G.assault.some(Boolean) || G.raid) return;
    if (G.dayMinute >= 510 && G.dayMinute <= 1150 && G.dayCount >= 2 && Math.random() < .32) tourOfferDialogue();
    if (!G.eraid && G.dayCount >= 5 && G.dayMinute >= 1190 && G.dayMinute <= 1280 && G.F >= 0 && G.F < 5 && G.ai.phase === 'wait' && Math.random() < .12) tourOpenEvent('night');
    if (isRain() && G.dayCount >= 2) {
      const trench = G.trenches.findIndex((t, i) => i <= G.F && t.water >= 50);
      if (trench >= 0) tourOpenEvent('flood', {
        trench
      });
    }
  }
}

export function dispatchPending({
  kind,
  data
}) {
  if (kind === 'gun') {
    G.shells.push(data.shell);
    msg(data.message);
  } else if (kind === 'headquarters') {
    const {
      type
    } = data;
    G.hqPending = false;
    G.hqOrder = {
      type,
      deadline: G.seconds + 240
    };
    msg(type === 'hold' ? 'Battalion order received: hold the sector and conserve your strength. Acknowledge it at the officers’ tent.' : 'Battalion order received: prepare a patrol and keep the front alert. Acknowledge it at the officers’ tent.');
  } else if (kind === 'serviceMasks') {
    const side = G.sides[0];
    side.gasMasks = Math.min(100, side.gasMasks + 35);
    msg('The serviced gas masks return to the hospital stores, ready for issue.');
  } else if (kind === 'assault') {
    const {
      ids,
      from,
      to
    } = data;
    G.attackPending = false;
    const assembly = ids.map(byId).filter(soldier => soldier?.alive && soldier.role === 'assaultAssembly');
    const ready = ids.filter(id => {
      const soldier = byId(id);
      return soldier?.alive && !soldier.wounded && soldierMorale(soldier) >= 20 && ['line', 'assaultAssembly'].includes(soldier.role) && soldier.t === from;
    });
    if (G.F !== from || G.assault[0] || G.assault[1] || !ready.length) {
      for (const soldier of assembly) holdForOfficers(soldier);
      queueSurplus(assembly.map(soldier => soldier.id));
      G.attackStage = null;
      msg('The assault order arrives late; no assigned soldier remains ready. The attack is stood down.');
      draw();
      return;
    }
    const stage = G.attackStage;
    G.attackStage = null;
    launch(0, ready, stage);
    if (G.week) {
      G.week.attacks++;
      updateWeeklyObjectives();
    }
    msg(ready.length === 1 ? `One soldier climbs out and advances toward the ${TN[to]}.` : `${ready.length} men climb out and advance toward the ${TN[to]}.`);
    toast(`Assault underway — ${ready.length} ${ready.length === 1 ? 'soldier' : 'men'} crossing`);
  }
}

export function tourReadSave() {
  const raw = localStorage.getItem(GAME_SAVE_KEY) || localStorage.getItem(TOUR_SAVE_KEY);
  if (!raw) return null;
  const saved = JSON.parse(raw, (key, value) => value === '__MW_INFINITY__' ? Infinity : value);
  if (![1, 2].includes(saved.version) || !saved.game || !Array.isArray(saved.game.pending) || !Array.isArray(saved.game.men) || !Array.isArray(saved.namePool) || !Number.isFinite(saved.sid)) throw Error('Save format is unsupported.');
  const options = normalizeGameOptions({
    mode: saved.mode || saved.game.mode || (saved.game.tour ? 'scripted' : 'classic'),
    difficulty: saved.difficulty || saved.game.difficulty || 'line'
  });
  Object.assign(saved.game, options);
  if (options.mode === 'scripted' && !saved.game.tour) throw Error('Scripted save is missing its tour record.');
  if (options.mode === 'classic') {
    delete saved.game.tour;
    saved.game.reliefPending = false;
    saved.game.calendarEvents = (saved.game.calendarEvents || []).filter(e => !['tourEntry', 'assaultOrder', 'relief'].includes(e.type));
  }
  return saved;
}

export function tourSave() {
  if (!G || !G.seconds && !G.started || tutorial) return;
  try {
    const game = {
      ...G,
      frameId: null,
      lastFrame: 0,
      hit: null,
      ui: {
        ...G.ui,
        atHQ: false
      }
    };
    localStorage.setItem(GAME_SAVE_KEY, JSON.stringify({
      version: 2,
      mode: G.mode,
      difficulty: G.difficulty,
      game,
      sid: SID,
      namePool: NAMEPOOL,
      settings: settingsSnapshot()
    }, (key, value) => value === Infinity ? '__MW_INFINITY__' : value));
    tourSaveMessage = gameStatusLabel() + ' saved on Day ' + G.dayCount + ', ' + dayClock() + '.';
  } catch {
    tourSaveMessage = 'Could not save. Browser storage may be disabled or full.';
  }
  draw();
}

export function tourLoad() {
  try {
    const saved = tourReadSave();
    if (!saved) {
      tourSaveMessage = 'There is no saved campaign in this browser.';
      draw();
      return;
    }
    if (G.frameId) cancelAnimationFrame(G.frameId);
    write_G(saved.game);
    G.started = G.started ?? (G.seconds > 0 || !!G.result || !!G.tour);
    write_NEW_GAME_OPTIONS(normalizeGameOptions(G));
    if (saved.settings) applySettingsSnapshot({...saved.settings, battlefieldView: MW_SETTINGS.battlefieldView});
    nightWatchInit();
    companyEventsInit();
    G.raidRecords ||= [];
    if (G.week) G.week.raids ||= 0;
    if (G.tour) G.tour.raidReturns ||= [];
    if (G.raid) raidRecord(G.raid);
    write_SID(saved.sid);
    write_NAMEPOOL(saved.namePool);
    write_tutorial(null);
    write_standingCache(null);
    G.frameId = null;
    for (const soldier of G.men) soldier.morale = soldierMorale(soldier);
    G.lastFrame = performance.now();
    G.ui.tourConfirm = false;
    G.ui.gameLoadConfirm = false;
    settleFriendlyBillets();
    recordJournalSnapshot();
    tourSaveMessage = 'Resumed ' + gameStatusLabel() + ' on Day ' + G.dayCount + ', ' + dayClock() + '.';
    if (G.running && !G.result) G.frameId = requestAnimationFrame(loop);
    draw();
  } catch {
    tourSaveMessage = 'Could not load the campaign from browser storage.';
    draw();
  }
}

export function tourHasSave() {
  try {
    return !!tourReadSave();
  } catch {
    return false;
  }
}

export function tourPlate(seed, kind = 'soldier') {
  // Original, stylised portrait print. Features vary with the persistent character ID.
  const faces = ['#baa47d', '#a68c69', '#c1ab86', '#8d755a'],
    face = faces[seed % faces.length];
  const cap = kind === 'captain' ? '<path d="M30 27L39 21H71L80 27V38H30Z" fill="#474b38" stroke="#252a23" stroke-width="2"/><path d="M29 36H81V41L65 46H43L29 42Z" fill="#252a23"/><path d="M31 35H79" stroke="#927c52" stroke-width="2"/><path d="M53 27H58V32H53Z" fill="#ae9763"/>' : '<path d="M24 44V39H31V27H41V22H69V27H79V38H87V44Z" fill="#474b38"/><path d="M36 30H74M27 42H85" stroke="#6d6c4d" stroke-width="3"/>';
  const rank = kind === 'captain' ? '<path d="M25 85L40 80M70 80L85 85" stroke="#252a23" stroke-width="5"/><path d="M28 84L37 81M73 81L82 84" stroke="#b6a16f" stroke-width="2" stroke-dasharray="2 2"/>' : '';
  const collar = seed % 2 ? 'M25 74L42 88 53 76 68 88 83 73' : 'M26 75L51 90 60 82 72 90 86 75';
  return `<svg class="tour-portrait" viewBox="0 0 110 116" aria-hidden="true" shape-rendering="crispEdges">
  <rect width="110" height="116" fill="#a08d66"/><path d="M8 0V116M18 0V116M92 0V116M102 0V116" stroke="#93805c" stroke-width="2"/>
  <path d="M10 116V102L25 81 42 73H68L87 81 100 101V116" fill="#514d39"/><path d="${collar}" fill="none" stroke="#252a23" stroke-width="5"/>
  <path d="M36 44H75V63L66 76H47L35 63Z" fill="${face}"/><path d="M39 46V61L48 69V74H54V63L46 55V44Z" fill="#816b51"/>
  ${cap}${rank}
  <path d="M44 51H49M62 51H67" stroke="#34291d" stroke-width="2"/><path d="M50 ${seed % 3 === 0 ? 62 : 66}H63" stroke="#4d3e2c" stroke-width="${seed % 3 === 0 ? 4 : 2}"/>
  <path d="M55 89V116M31 105H47M66 105H82" stroke="#312d23" stroke-width="2"/><circle cx="59" cy="98" r="2" fill="#af9661"/></svg>`;
}

export function tourGoalProgress(index, goal, met) {
  if (index === 0 && goal === 1) return 'Lowest recorded morale ' + Math.floor(G.tour.moraleLow);
  if (index === 1 && goal === 0) return 'Enemy assaults repulsed during the push: ' + (G.tour.enemyRepelled || 0) + ' / 2';
  if (index === 2 && goal === 0) return 'Daily assaults launched: ' + (G.tour.offensiveDays || 0) + ' / 7';
  if (index === 2 && goal === 1) return 'Front held at trench ' + Math.max(0, G.F) + ' · offensive began at ' + (G.tour.offensiveStartFront ?? G.F);
  if (index === 3 && goal === 1) return 'Flooded bottom route repair: ' + Math.floor(mwRouteHp(0, 'bottom')) + '% · ' + (G.tour.rainRouteRepaired ? 'restored' : '70% required');
  if (index === 4 && goal === 1) return G.sides[0].rations.toFixed(1) + ' rations on hand';
  return met ? 'Requirement met at present' : 'Requirement pending';
}

export function tourOrdersMarkup() {
  const t = G.tour,
    index = t.chapter,
    c = TOUR_CHAPTERS[index],
    review = t.reviews.find(r => r.index === index);
  const goals = c.goals.map(([title, detail, check], i) => {
    const met = review ? review.goals[i].met : check();
    return `<li><b>${title}</b><span>${detail}</span><small>${review ? met ? 'Met at review' : 'Unmet at review' : tourGoalProgress(index, i, met)}</small></li>`;
  }).join('');
  const offensive = G.dayCount >= 14 && G.dayCount <= 20 ? `<p class="tour-note"><b>Daily assault orders</b> · ${G.tour.offensiveDays || 0}/7 launched · one assault is required each day. A missed day fails the operation.</p>` : '';
  return `<section class="tour-orders"><small>OPERATION PERIOD · DAYS ${c.start}–${c.end}</small><h3>${c.title}</h3><p>${c.brief}</p><p><b>Deadline</b> · End of Day ${c.end}, ${tourDate(c.end)}.</p>${offensive}<ul>${goals}</ul>
     <p class="tour-note">${c.end === 30 ? 'Two requirements met gives a complete handover report. One gives a partial report. None gives a failed report.' : 'Two requirements met earns a dated stores allocation and +1 morale. One met records partial completion. None met withholds the extra allocation and costs 1 morale. Battalion uses your record when assigning support.'}</p></section>`;
}

export function tourUnread() {
  return G.tour.scenes.filter(s => s.status === 'unread').length;
}

export function tourPanelMarkup() {
  const t = G.tour,
    id = G.ui.tourScene,
    scene = t.scenes.find(s => s.id === id),
    close = '<button class="tour-close" data-act="tourClose" aria-label="Close campaign dispatches">ESC</button>';
  if (scene) {
    const [title,, speech, options] = TOUR_DIALOGUE[scene.id];
    const choices = options.map(([answer, impact], i) => `<button data-act="tourChoice" data-arg="${i}"><b>${answer}</b><small>${impact}</small></button>`).join('');
    const expiry = scene.expiry && scene.status === 'unread' ? ' · Response needed this watch' : '';
    return `<section class="tour-screen" role="dialog" aria-modal="true" aria-label="Company conversation"><article class="tour-paper tour-conversation" data-ui-view="${scene.id}">
      ${close}<small>${tourDate(scene.day)}${expiry}</small><h2>${title}</h2><div class="tour-dialogue-grid">${tourPlate(scene.portrait)}<div><h3>${tourEscape(scene.name)}</h3><small>${scene.role}</small><blockquote>${speech}</blockquote></div></div>
      ${scene.status === 'unread' ? `<div class="tour-choices">${choices}</div>` : `<div class="tour-choice-record">${scene.choice ? `<b>${scene.choice}</b><p>${tourEscape(scene.result)}</p>` : '<p>This report has elapsed.</p>'}</div>`}
      <footer><button data-act="tourBack">${scene.status === 'unread' ? 'Read later' : 'Back to dispatches'}</button></footer></article></section>`;
  }
  const dispatches = [...t.scenes].reverse().map(s => `<li><button data-act="tourScene" data-arg="${s.id}">${TOUR_DIALOGUE[s.id][0]}</button><span>${tourDate(s.day)} · ${tourEscape(s.name)} · ${s.status}</span></li>`).join('');
  const reports = [...t.reports].reverse().map(r => `<li><b>${tourEscape(r.title)}</b><small>${tourDate(r.day)}</small><span>${tourEscape(r.text)}</span></li>`).join('');
  return `<section class="tour-screen" role="dialog" aria-modal="true" aria-label="Campaign dispatches"><article class="tour-paper" data-ui-view="dispatch-list">
    ${close}<small>BRITISH EXPEDITIONARY FORCE · JUNE 1916</small><h2>Campaign dispatches</h2><p>Fictional infantry company · Western Front sector near the Somme · Day ${Math.min(TOUR_DAYS, G.dayCount)}</p>
    <div class="tour-tools"><button data-act="tourSave">Save campaign</button>${tourHasSave() ? '<button data-act="tourAskLoad">Load saved campaign</button>' : ''}<small>One save slot in this browser.</small></div>
    <p class="tour-clock-note">The battlefield clock is held while Dispatches is open.</p>
    ${G.ui.tourConfirm ? '<p class="tour-note">Loading will replace the current campaign with the saved position. <button data-act="tourLoad">Load save</button> <button data-act="tourCancelLoad">Cancel</button></p>' : ''}
    ${tourSaveMessage ? `<p class="tour-note" role="status">${tourEscape(tourSaveMessage)}</p>` : ''}
    ${tourOrdersMarkup()}<section><h3>Company conversations</h3>${dispatches ? `<ul class="tour-list">${dispatches}</ul>` : '<p>No conversations waiting.</p>'}</section>
    <section><h3>Orders and after-action log</h3><ul class="tour-list">${reports}</ul></section></article></section>`;
}

export function openTourPanel() {
  if (!G.tour) return;
  G.tour.briefingUnread = false;
  G.ui.tourPanel = true;
  G.ui.tourScene = null;
  G.ui.tourConfirm = false;
  G.ui.aiming = '';
  G.ui.pointer = null;
  G.ui.radial = null;
  draw();
}

export function write_tourSaveMessage(value) { return tourSaveMessage = value; }
export function write_tourOpenEvent(value) { return tourOpenEvent = value; }
export function write_tourApplyChoice(value) { return tourApplyChoice = value; }
export function write_dispatchPending(value) { return dispatchPending = value; }
export function write_tourLoad(value) { return tourLoad = value; }

export function install_scripted_campaign_and_saves() {
  TOUR_SAVE_KEY = 'mud-and-wire.scripted-tour.v1';
  GAME_SAVE_KEY = 'mud-and-wire.game.v2';
  TOUR_CHAPTERS = [{
    start: 1,
    end: 6,
    title: 'Relieve into the sector',
    brief: 'The line has just changed hands. Establish the watch, check stores and keep the communication routes open while the company learns its ground.',
    goals: [['Hold the original front', 'Finish Day 6 holding the front line you inherited.', () => G.F >= 2], ['Keep the company steady', 'Keep company morale at or above 60 through the review.', () => G.tour.moraleLow >= 60]]
  }, {
    start: 7,
    end: 13,
    title: 'The enemy presses the line',
    brief: 'Enemy activity is rising. Expect repeated attacks, roughly one every day or two. Keep the guns manned, ammunition forward and a reserve ready.',
    goals: [['Repulse two enemy assaults', 'Stop two enemy assaults before they capture a trench.', () => G.tour.enemyRepelled >= 2], ['Keep the supply route open', 'Finish Day 13 holding the original front with no cut route behind it.', () => G.F >= 2 && !isolated(2)]]
  }, {
    start: 14,
    end: 20,
    title: 'Battalion orders a sustained attack',
    brief: 'A friendly offensive is under way nearby. Battalion expects a local assault every day of this period. Missing a day ends the offensive and counts as a failed operation. Reinforcements are being sent to support the push.',
    goals: [['Attack each day from Day 14 to Day 20', 'Launch one assault on each campaign day. The objective counts an assault order actually launched, not a raid or cancelled order.', () => G.tour.offensiveDays === 7], ['Take the next enemy trench', 'Capture at least one trench beyond the line held at the start of the offensive.', () => G.F >= G.tour.offensiveStartFront + 1]]
  }, {
    start: 21,
    end: 27,
    title: 'Hold through the rain',
    brief: 'A week of heavy rain is forecast. The ground will stay soaked; routes slow, trenches flood and men tire. Protect stores, improve drainage and keep the line supplied.',
    goals: [['Keep the original front', 'Hold the inherited front through Day 27.', () => G.F >= 2], ['Repair the flooded rear connection', 'Restore the communication trench damaged by the flood to at least 70% condition by Day 27.', () => !!G.tour.rainRouteRepaired]]
  }, {
    start: 28,
    end: 30,
    title: 'Prepare the handover',
    brief: 'Relief is due on 1 July. Keep the front secure, account for the men and leave a ration reserve for the incoming company.',
    goals: [['Hand over the original front line', 'Hold the original front at the end of Day 30.', () => G.F >= 2], ['Retain a ration reserve', 'Have at least three company rations at the end of Day 30.', () => G.sides[0].rations >= 3]]
  }];
  TOUR_DIALOGUE = {
    sentry: ['The exhausted sentry', 'Sentry', 'I watched the same gap till morning, sir. Near the end I could scarcely tell a post from a man.', [['Arrange a shorter watch', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Keep the watch as posted', 'Keeps the post, but personal morale falls by 5 and combat contribution is reduced.', 'stern']]],
    letter: ['A sheet of paper', 'Rifleman', 'Would there be a sheet going spare, sir? My sister thinks I have forgotten the address.', [['Give him a short writing detail', 'Off duty for 100 seconds; then fatigue falls by 10.', 'letter'], ['Keep him on his present duty', 'No time is spent; the letter waits.', 'none']]],
    post: ['The delayed post', 'Rifleman', 'We had the same empty mailbag up yesterday. Has anything been heard from the orderly room?', [['Tell him what the log confirms', 'Personal morale +4; combat contribution improves.', 'trust'], ['Ask the orderly room to check', 'Delayed clerk reply; no stores arrive from this request.', 'post']]],
    cards: ['The card game', 'Section corporal', 'There is more argument over a pair of cards than there is over the watch bill.', [['Keep the stakes out of it', 'Corporal’s personal morale +4; combat contribution improves.', 'trust'], ['Leave it with the section', 'No time or stores are spent; the dispute remains.', 'none']]],
    tobacco: ['The spare cigarette', 'Rifleman', 'I have two left. Would you mind if the man in the next bay had one? He has been making his last go since yesterday.', [['Let him share it with his mate', 'Personal morale +4; combat contribution improves.', 'trust'], ['Keep him on his present duty', 'No time or stores are spent.', 'none']]],
    keepsake: ['A little keepsake', 'Rifleman', 'This bit of brass was lying beside the duckboards. I thought it might make a frame for a photograph.', [['Set aside a short personal detail', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Ask him to show his section', 'Personal morale +4; combat contribution improves.', 'trust']]],
    arrival: ['The new arrival', 'Replacement rifleman', 'I know my number, sir. It is the faces and the turns in the trench that I have yet to learn.', [['Introduce him to a veteran', 'If a veteran is free: morale +4 now, then +3 after they settle into the same section.', 'mentor'], ['Give him a short rest', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Let his section take him in', 'No time is spent; he remains on duty.', 'none']]],
    missing: ['The missing friend', 'Rifleman', 'The clerk says missing. I wonder if he means there is another list we have not seen.', [['Share what has actually been confirmed', 'Personal morale +4; combat contribution improves.', 'trust'], ['Ask for an update from the clerk', 'Delayed clerk reply; the register is checked again.', 'missing']]],
    wounded: ['The wounded man’s request', 'Wounded rifleman', 'If I go down to the dressing station, will you tell the others I did not ask to leave?', [['Reassure him and follow medical advice', 'Personal morale +4; recovery continues as usual.', 'trust'], ['Send word to his section', 'The section is informed; recovery continues as usual.', 'trust']]],
    bearer: ['The bearer’s report', 'Stretcher-bearer', 'That turn has come down again. A stretcher will never go round it while it is like that.', [['Mark the damage for the working party', 'Record the affected route.', 'inspect'], ['Wait for a safer interval', 'No work is assigned.', 'none']]],
    boots: ['The damp boots', 'Rifleman', 'My feet are still wet from yesterday, sir. There is nowhere dry to put the socks.', [['Give him a short rest detail', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Ask the orderly to have a look', 'Personal morale +4; trench water is unchanged.', 'trust']]],
    lice: ['The clothing detail', 'Section corporal', 'We are picking the seams again. If we had an hour with the spare shirts we might get some sleep.', [['Allow time to sort the clothing', 'Company morale +1.', 'morale'], ['Leave the watch bill as it stands', 'No men are taken off watch.', 'none']]],
    water: ['The water detail', 'Water carrier', 'The last bay keeps getting the dregs, sir. I do not think the men in the first bay have noticed.', [['Check the issue with the section', 'Carrier’s personal morale +4; combat contribution improves.', 'trust'], ['Record the complaint for the next issue', 'Adds a company record; water is not a tracked resource.', 'none']]],
    cook: ['The ration cook', 'Cook', 'There is enough to issue tonight if I am careful. After that, the men will start counting the tins themselves.', [['Check the wagon dates', 'Reports the next expected stores delivery; does not change its date.', 'food'], ['Explain the shortage to the section', 'Cook’s personal morale +4; combat contribution improves.', 'trust']]],
    rats: ['Rats in the stores', 'Store orderly', 'They have got through the sacks by the low shelf. Some of it can be saved if somebody has time to sort it.', [['Put a man on the stores detail', 'One fit rifleman is off duty briefly. Save one ration.', 'protect'], ['Discard the damaged food', 'Lose up to two rations.', 'discard']]],
    telephone: ['The damaged telephone line', 'Signaller', 'There is no answer along the line. The runner can get through, but he will take time.', [['Put a runner on dispatches', 'Reduce the added order delay for about four hours.', 'runner'], ['Record the damage for repair', 'The delay remains until the route recovers.', 'inspect']]],
    message: ['Two copies of one order', 'Runner', 'The new slip says one thing and the old one another. I will take back whichever you tell me is current.', [['Confirm the written order', 'A short runner detail reduces dispatch delay.', 'runner'], ['Keep to the last confirmed order', 'No change in dispatch arrangements.', 'none']]],
    wire: ['A change at the wire', 'Patrol rifleman', 'There was a different sound across the wire last night. I could not make out what they were doing.', [['Record the observation', 'No confirmed enemy movement.', 'observe'], ['Leave it unconfirmed', 'No change to duty.', 'none']]],
    volunteer: ['A tired volunteer', 'Rifleman', 'You asked for names for the patrol, sir. I put mine down. I will manage if you want me.', [['Let him rest and consider another man', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Thank him and hold the list', 'No patrol departs; his personal morale rises by 4.', 'trust']]],
    item: ['An uncertain identification', 'Returned patrolman', 'This was in the mud near the wire. It might tell battalion something. It does not tell me much.', [['Forward it with the patrol report', 'Record it as unconfirmed.', 'observe'], ['File it as inconclusive', 'No change to intelligence.', 'none']]],
    mask: ['The respirator check', 'Section corporal', 'One of the men says the cloth on his helmet has torn. The rest ought to be checked while the line is quiet.', [['Log it for the hospital orderly', 'Mask service remains available at the hospital.', 'mask'], ['Finish the current duty first', 'Condition stays as recorded.', 'none']]],
    alarm: ['After the alarm', 'Rifleman', 'I knew the drill until the warning went up. Then I could only think of the man next to me.', [['Ask a comrade to practise with him', 'Personal morale +4; combat contribution improves.', 'trust'], ['Let the orderly talk with him', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest']]],
    shaken: ['After the shelling', 'Rifleman', 'I can hear the next one coming even when there is nothing in the air. I need a little while, sir.', [['Relieve him from watch for now', 'Off duty for 100 seconds; then fatigue falls by 10.', 'rest'], ['Hear him out and inform the orderly', 'Personal morale +4; combat contribution improves.', 'trust']]],
    officer: ['Advice from the company office', 'Second lieutenant', 'The men obey quickly enough. I am less sure they understand why I keep altering their duties.', [['Explain the reasons at the next parade', 'Company morale +1.', 'morale'], ['Ask a corporal to speak with him', 'Mentor raises personal morale now and again after they settle into the same section.', 'mentor']]],
    corporal: ['The repair rota', 'Corporal', 'The same section has had the shovels three nights running. They have started keeping a count.', [['Review the rota', 'Records the working parties; the current job remains unchanged.', 'inspect'], ['Explain the current priorities', 'Corporal’s personal morale +4; combat contribution improves.', 'trust']]],
    workers: ['The overworked party', 'Working party rifleman', 'I can finish this stretch, sir. I would rather someone else had the next one.', [['Review the working party after this job', 'Existing work continues.', 'inspect'], ['Leave the order in place', 'Existing work continues.', 'none']]],
    veteran: ['The quiet opposite', 'Veteran rifleman', 'Some nights they hammer till dawn. Tonight there is neither hammer nor a voice, and I do not like it.', [['Keep a watch and record it', 'No confirmed enemy movement.', 'observe'], ['Keep the usual routine', 'No change to duty.', 'none']]],
    recruit: ['Before going over', 'New rifleman', 'Everyone else seems to know what to do while they are waiting. I cannot even keep my hands still.', [['Explain what is confirmed', 'Personal morale +4; combat contribution improves.', 'trust'], ['Introduce him to a veteran', 'If a veteran is free: personal morale +4 now, then +3 after they settle into the same section.', 'mentor']]],
    argument: ['An argument over duty', 'Section corporal', 'One man says the watch was his. The other says he had already been up twice. I can hear them from the next bay.', [['Hear both accounts', 'Personal morale +4; combat contribution improves.', 'trust'], ['Keep the order in force', 'Personal morale −5; his combat contribution is reduced.', 'stern']]],
    relief: ['Word of relief', 'Rifleman', 'They say another company is coming up. I have put nothing in my letter yet, in case it is only talk.', [['Share the provisional date', 'Personal morale +4; combat contribution improves.', 'trust'], ['Prepare quietly for handover', 'No men or stores are committed yet.', 'none']]],
    operation: ['Guns to the south', 'Battalion liaison officer', 'The batteries have opened elsewhere on the Somme. Battalion asks you to keep this line steady while the roads are busy.', [['Ask about the next stores wagon', 'Records support and its expected date.', 'operation'], ['Acknowledge the holding order', 'Records the dispatch.', 'none']]],
    night: ['An uncertain night warning', 'Sentry', 'There was movement beyond the wire. It might have been a working party. I would not swear to it in daylight.', [['Strengthen the watch tonight', 'One sentry tires slightly. Reduces disruption if the report proves right.', 'watch'], ['Keep the usual watch', 'The report remains unconfirmed.', 'none']]],
    flood: ['Water rising', 'Working party corporal', 'The low bay is taking water faster than we can bail. The drainage will decide how long we can stand in it.', [['Review drainage work', 'Opens trench works after the dispatch.', 'drain'], ['Keep the men on their present duties', 'Water and mud follow the weather.', 'none']]]
  };
  TOUR_STAFF = {
    officer: '2nd Lt. Arthur Bell',
    operation: 'Capt. Edwin Holt',
    cook: 'Pte. George Nash',
    rats: 'Pte. Hugh Webb',
    telephone: 'L/Cpl. Samuel Price',
    message: 'Pte. Thomas Field',
    water: 'Pte. Daniel Ward'
  };
  tourSaveMessage = '';
  tourEscape = value => String(value ?? '').replace(/[&<>"']/g, c => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;'
  })[c]);
  drawWithoutTour = draw;
  write_draw(function () {
    drawWithoutTour();
    if (!G) return;
    if (!G.tour) return;
    if (G.ui.tourPanel) {
      const newlyOpened = !app.querySelector('.tour-screen');
      renderUiExtra('dispatches', tourPanelMarkup());
      if (newlyOpened) app.querySelector('.tour-close')?.focus({
        preventScroll: true
      });
    } else if (!G.ui.briefing && !G.ui.trenchMenu && !G.ui.status && !G.ui.deployment && !G.ui.reconSetup) {
      const parent = app.querySelector(G.result ? '.introbox' : '.journal-hint');
      const notice = G.tour.briefingUnread ? ' · New orders' : tourUnread() ? ' · ' + tourUnread() + ' unread' : '';
      renderUiExtra('tour-hud', `<button class="tour-hud" data-act="tourOpen">O · Dispatches${notice}</button>`, parent);
    }
  });
  actWithoutTour = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'tourStart') {
      tourSaveMessage = '';
      tourBegin();
      return;
    }
    if (action === 'tourLoad') {
      tourLoad();
      return;
    }
    if (action === 'tourOpen') {
      openTourPanel();
      return;
    }
    if (G.tour && G.ui.tourPanel) {
      if (action === 'tourSave') {
        tourSave();
        return;
      }
      if (action === 'tourAskLoad') {
        G.ui.tourConfirm = true;
        draw();
        return;
      }
      if (action === 'tourCancelLoad') {
        G.ui.tourConfirm = false;
        draw();
        return;
      }
      if (action === 'tourScene') {
        G.ui.tourScene = arg;
        draw();
        return;
      }
      if (action === 'tourBack') {
        const scene = G.tour.scenes.find(s => s.id === G.ui.tourScene);
        if (scene?.status === 'unread') {
          G.ui.tourPanel = false;
          G.ui.tourScene = null;
          G.lastFrame = performance.now();
        } else G.ui.tourScene = null;
        draw();
        return;
      }
      if (action === 'tourClose') {
        G.ui.tourPanel = false;
        G.ui.tourScene = null;
        G.lastFrame = performance.now();
        draw();
        return;
      }
      if (action === 'tourChoice') {
        const scene = G.tour.scenes.find(s => s.id === G.ui.tourScene);
        if (scene) tourResolveScene(scene, Number(arg));
        draw();
        return;
      }
      return;
    }
    if (action === 'briefingClose' && G.tour) G.tour.briefingUnread = false;
    if (action === 'new') tourSaveMessage = '';
    actWithoutTour(action, arg, event);
  });
  window.addEventListener('keydown', event => {
    if (!G?.tour || event.ctrlKey || event.altKey || event.metaKey) return;
    const key = event.key.toLowerCase();
    if (key === 'o' || key === 'escape' && G.ui.tourPanel) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) doAct(G.ui.tourPanel ? 'tourClose' : 'tourOpen');
    } else if (G.ui.tourPanel) {
      event.stopImmediatePropagation();
      if (key === 'tab') {
        event.preventDefault();
        const buttons = [...app.querySelectorAll('.tour-paper button:not(:disabled)')];
        const index = buttons.indexOf(document.activeElement);
        if (buttons.length) buttons[(index + (event.shiftKey ? -1 : 1) + buttons.length) % buttons.length].focus();
      } else if ((key === 'enter' || key === ' ') && !event.repeat) {
        const button = event.target.closest?.('.tour-paper button[data-act]');
        if (button && !button.disabled) {
          event.preventDefault();
          doAct(button.dataset.act, button.dataset.arg, event);
        }
      }
    }
  }, true);
  app.addEventListener('keydown', event => {
    const button = event.target.closest?.('button[data-act^="tour"]');
    if (!button || button.disabled || !['Enter', ' '].includes(event.key)) return;
    event.preventDefault();
    doAct(button.dataset.act, button.dataset.arg, event);
  });
  
  // Cosmetic clocks and random streams are independent of campaign state.
}
