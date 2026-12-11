// initial state. Installed by composition.js in the original registration order.
import { G, NAMEPOOL, SID, update_SID, write_G, write_NAMEPOOL, write_SID } from './runtime.js';
import { DIFFICULTY_LEVELS, INITIALS, NEW_GAME_OPTIONS, SURNAMES, TOUR_DAYS, XS, isScriptedCampaign, normalizeGameOptions, pick, rnd, shuffle, write_NEW_GAME_OPTIONS } from './configuration.js';
import { planCalendarEvents, startCampaignWeek } from './supplies-and-calendar.js';
import { settleFriendlyBillets } from './movement-and-work.js';
import { draw } from './scene-and-interface.js';
import { recordJournalSnapshot } from './company-journal.js';

// ---------- state ----------
export function mk(side, t, role = 'line', xp = 0) {
  const s = {
    id: update_SID(1, false),
    side,
    t,
    role,
    xp,
    joinedDay: G.dayCount,
    morale: 75,
    rounds: 10,
    reloadProgress: 0,
    fat: 0,
    wounded: false,
    shaken: 0,
    alive: true,
    heal: 0,
    job: null,
    idle: null,
    idleNext: (G?.seconds || 0) + rnd(4, 24)
  };
  if (side === 0) {
    if (!NAMEPOOL.length) write_NAMEPOOL(shuffle(SURNAMES));
    s.name = pick(INITIALS) + '. ' + NAMEPOOL.pop();
    if (G.seconds > 0) {
      G.dayArrivals++;
      G.campaignArrivals++;
    }
  }
  G.men.push(s);
  return s;
}

export function init(options = NEW_GAME_OPTIONS) {
  const selected = normalizeGameOptions(options);
  write_NEW_GAME_OPTIONS({
    ...selected
  });
  write_SID(0);
  write_NAMEPOOL(shuffle(SURNAMES));
  write_G({
    mode: selected.mode,
    difficulty: selected.difficulty,
    started: false,
    running: false,
    result: '',
    won: false,
    seconds: 0,
    adminSeconds: 0,
    dayMinute: 360,
    timeSpeed: 1,
    dayCount: 1,
    acc: 0,
    simAcc: 0,
    lastFrame: 0,
    wind: Math.random() < .5 ? -1 : 1,
    weather: 'Clear',
    weatherLeft: 0,
    nextEvent: rnd(180, 300),
    nextShell: rnd(300, 540),
    F: 2,
    ui: {
      radial: null,
      aiming: '',
      status: false,
      calendar: false,
      calendarShift: 0,
      atHQ: false,
      watch: false,
      briefing: false,
      briefingPending: false,
      trenchMenu: false,
      trenchPick: 0,
      reconSetup: false,
      reconSoldier: 0,
      surplusPanel: false,
      deployment: false,
      deploymentStrategy: 'balanced',
      deploymentTargets: {}
    },
    trenches: XS.map((x, i) => ({
      cond: 100,
      upgrade: 0,
      captured: false,
      rifleStock: i === 0 ? 100 : i === 1 ? 80 : i === 4 ? 80 : i === 5 ? 100 : 0,
      mgAmmo: 120,
      mgCapacity: 120,
      consol: 100,
      supp: 0,
      mgClock: 0,
      cover: 0,
      stranded: false,
      wire: i === 2 || i === 3 ? 100 : 0,
      dugout: i === 0 || i === 1 || i === 4 || i === 5,
      op: false,
      mgJam: 0,
      water: 0,
      drain: false,
      waterNote: 0
    })),
    links: [0, 1, 2, 3, 4].map(i => ({
      hp: i === 2 ? 0 : 100,
      dug: i !== 2
    })),
    men: [],
    surplusOffer: null,
    rotation: null,
    attackStage: null,
    moves: [],
    retreats: [],
    assault: [null, null],
    gas: [],
    shells: [],
    bullets: [],
    blasts: [],
    impacts: [],
    rifleClock: [1.4, 2.1],
    dead: [],
    craters: [],
    feed: [],
    fallen: [],
    pending: [],
    selection: [],
    hit: null,
    raid: null,
    raidRecords: [],
    rescues: [],
    hospitalRuns: [],
    supplyRuns: [],
    flare: null,
    nextFlare: 0,
    intel: 0,
    snipe: 6,
    ordersDone: 0,
    ordersTotal: 0,
    endTitle: '',
    fog: 0,
    fogTarget: 0,
    standTo: false,
    eraid: null,
    mud: 0,
    smoke: [],
    news: [],
    mail: [],
    patrolDue: null,
    flow: 0,
    flowN: 0,
    ration: 0,
    lowFoodWarned: false,
    hunger: 0,
    hungerMorale: 0,
    foodStage: 0,
    shellSupply: 0,
    regen: 0,
    maint: 0,
    lifeClock: 0,
    nextHQOrder: 720,
    hqPending: false,
    hqOrder: null,
    attackPending: false,
    dayLosses: 0,
    dayArrivals: 0,
    campaignLosses: 0,
    campaignArrivals: 0,
    calendarEvents: [],
    journalHistory: [],
    week: null,
    iso: 0,
    isoWarned: false,
    ai: {
      timer: rnd(600, 900),
      phase: 'wait',
      reinf: rnd(600, 900),
      shuffle: 45
    },
    sides: [{
      reserve: 18,
      rations: DIFFICULTY_LEVELS[selected.difficulty].startingRations,
      ammo: 30,
      shells: 6,
      shellCapacity: 12,
      gunReload: 0,
      mgReserve: 120,
      morale: 75,
      gasMasks: 100,
      equipment: 100,
      cool: {
        attack: 0,
        gas: 0,
        smoke: 0,
        reinforce: 0,
        supply: 0,
        artillery: 0,
        machinegun: 0,
        maskService: 0
      }
    }, {
      reserve: 18,
      mgReserve: 120,
      morale: 75,
      gasMasks: 100,
      equipment: 100,
      cool: {}
    }]
  });
  [[2, 4], [1, 6], [0, 6]].forEach(([t, n]) => {
    for (let i = 0; i < n; i++) mk(0, t);
  });
  for (const t of [0, 1, 2]) {
    const gunner = G.men.find(s => s.alive && s.side === 0 && s.t === t && s.role === 'line');
    if (gunner) gunner.role = 'mg';
  }
  const mine = shuffle(G.men.filter(s => s.side === 0));
  mine.slice(0, 4).forEach(s => s.xp = 1);
  mine[4].xp = 2;
  [[3, 3], [4, 6], [5, 6]].forEach(([t, n]) => {
    for (let i = 0; i < n; i++) mk(1, t);
    mk(1, t, 'mg');
  });
  settleFriendlyBillets();
  startCampaignWeek();
  planCalendarEvents();
  if (isScriptedCampaign()) G.calendarEvents.push({
    day: TOUR_DAYS + 1,
    type: 'relief',
    status: 'expected'
  });
  recordJournalSnapshot(true);
  draw();
}

// ---------- helpers ----------

export function write_init(value) { return init = value; }
export function write_mk(value) { return mk = value; }

export function install_initial_state() {
  
}
