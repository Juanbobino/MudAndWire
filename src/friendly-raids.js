// friendly raids. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { bindingLabel } from './settings.js';
import { RAIDS, TN, XS, clamp, isScriptedCampaign, pick, rnd, shuffle } from './configuration.js';
import { TRENCH_PATHS } from './sprite-definitions.js';
import { SHELL_RELOAD, byId, crewAll, inT, isNight, isRain, isolated, label, later, msg, owner, rearDelay, soldierMorale, tn, updateWeeklyObjectives } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { casualty, dropRescue, queueHospitalEvac } from './casualties-and-rotation.js';
import { clearBilletMovement, holdForOfficers, placeInFriendlyTrench, posOf, queueSurplus } from './movement-and-work.js';
import { sel } from './orders.js';
import { raidX } from './enemy-actions.js';
import { captainEnemySituation, reportCaptainPreparations } from './captain-intelligence.js';
import { draw } from './scene-and-interface.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { flareLightAt } from './night-watch.js';
import { commandSection } from './company-journal.js';
import { mwOrdnanceCloudMarkup } from './ordnance-effects.js';

export let inSmoke, NEWS, LETTERS;

// ---------- night raids, stretcher parties, flares ----------
export function raidBook() {
  return G.raidRecords || (G.raidRecords = []);
}

export function raidRecord(r) {
  r.memberIds ||= (r.ids || []).slice();
  r.uid ||= 'raid-' + G.dayCount + '-' + Math.round(G.seconds * 1000) + '-' + r.memberIds.join('-');
  let record = raidBook().find(x => x.id === r.uid);
  if (!record) {
    record = {
      id: r.uid,
      task: r.obj,
      from: r.from,
      to: r.to,
      sentDay: G.dayCount,
      sentMinute: G.dayMinute,
      strength: r.n || r.memberIds.length,
      participants: r.memberIds.map(id => ({
        id,
        name: byId(id) ? label(byId(id)) : 'Soldier'
      })),
      status: 'Underway',
      effects: r.done ? ['This task was completed before the saved patrol resumed. Its existing battlefield effects are retained; rewards are not replayed.'] : [],
      reports: [],
      taskComplete: !!r.done
    };
    if (r.done && G.trenches[r.to]) {
      const T = G.trenches[r.to];
      if (r.obj === 'wire') {
        T.raidWireKnown = true;
        record.effects.push('Saved enemy wire level: ' + Math.round(T.wire || 0) + '%.');
      }
      if (r.obj === 'mg') {
        T.raidGunKnown = true;
        record.effects.push('Saved gun-disable time remaining: ' + Math.max(0, Math.ceil((T.mgJam || 0) - G.seconds)) + 's.');
      }
      if (r.obj === 'scout') record.reports.push('Detailed observations from this older saved raid were not recorded and cannot be reconstructed.');
    }
    if ((r.n || 0) > r.memberIds.length) record.effects.push('This older save retained only the surviving party roster. Earlier losses are counted as missing; their injuries were not recorded separately.');
    raidBook().push(record);
  }
  return record;
}

export function startRaid(obj) {
  const S = sel(),
    F = G.F;
  if (!G.running || G.raid || G.rotation || G.assault.some(Boolean) || G.attackPending || F < 0 || F >= 5 || S.t !== F || !S.line || S.fit.length < 2 || S.fit.length > 4 || !isNight() || !RAIDS[obj]) {
    toast('A raid needs 2–4 fit men from the forward trench, after dark');
    return;
  }
  const ids = S.fit.map(x => x.id),
    slot = {};
  ids.forEach((id, i) => {
    slot[id] = i;
    const s = byId(id);
    clearBilletMovement(s);
    s.role = 'raid';
    s.job = null;
  });
  G.timeSpeed = 1;
  G.selection = [];
  G.ui.radial = null;
  G.raid = {
    ids,
    memberIds: ids.slice(),
    slot,
    obj,
    from: F,
    to: F + 1,
    phase: 'out',
    pos: 0,
    alert: 0,
    frozen: false,
    fast: false,
    spotted: false,
    done: false,
    work: 0,
    n: ids.length
  };
  raidRecord(G.raid);
  G.nextFlare = rnd(5, 10);
  msg(`${ids.length} men slip over the parapet. Objective: ${RAIDS[obj].toLowerCase()}. Hold ${bindingLabel('raidGround')} to stay down; release to continue. Abort brings the party home.`);
  draw();
}

export function completeRaid(r) {
  if (r.done) return;
  const T = G.trenches[r.to],
    record = raidRecord(r);
  r.done = true;
  r.phase = 'back';
  r.frozen = false;
  record.taskComplete = true;
  record.completedAt = G.seconds;
  if (r.obj === 'scout') {
    G.intel = G.seconds + 900;
    const n = inT(r.to, 1).length,
      stock = G.trenches.filter((_, i) => owner(i) === 1).reduce((v, t) => v + (t.rifleStock || 0) / 10 + (t.mgAmmo || 0) / 20, 0);
    record.reports = [`Enemy ${TN[r.to]}: signs suggest ${Math.max(0, n - 2)}–${n + 2} defenders. This is an estimate, not an occupancy count.`, `Supply activity appears ${stock < 25 ? 'strained' : stock < 55 ? 'serviceable' : 'well stocked'}; full reserves were not inspected.`];
    if (captainEnemySituation().signs) {
      const intel = reportCaptainPreparations('Night-raid scout', 'Probable', 'raid:' + record.id);
      if (intel) {
        record.warningWindow = intel.timing;
        record.reports.push(intel.reliability + ': ' + intel.text + ' Estimated timing: ' + intel.timing + '.');
      }
    } else record.reports.push('No clear assembly was observed. This does not rule out an attack.');
    record.effects.push('Scout observations recorded in the Company Journal. Recent intelligence remains flagged as available for assault planning for 900 seconds.');
  } else if (r.obj === 'wire') {
    record.wireBefore = T.wire || 0;
    T.wire = Math.max(0, record.wireBefore - 60);
    record.wireAfter = T.wire;
    T.raidWireKnown = true;
    record.effects.push(`Enemy wire reduced from ${Math.round(record.wireBefore)}% to ${Math.round(T.wire)}% (${Math.round(record.wireBefore - T.wire)} percentage points cut). The actual obstacle to the next assault is reduced.`);
  } else {
    T.mgJam = Math.max(T.mgJam || 0, G.seconds + 300);
    T.raidGunKnown = true;
    record.gunUntil = T.mgJam;
    const gunner = crewAll(r.to)[0];
    if (gunner) casualty(gunner, XS[r.to], 258, 'in the raid');
    record.effects.push('Enemy machine gun disabled for 300 simulation seconds from the bombing. Its defensive and covering fire are stopped.');
    r.alert = 100;
  }
  G.sides[0].morale = clamp(G.sides[0].morale + 3);
  record.companyReward = 3;
  const week = G.week;
  if (week) {
    week.raids = (week.raids || 0) + 1;
    updateWeeklyObjectives();
  }
  if (G.tour) {
    G.tour.raidReturns ||= [];
    G.tour.raidReturns.push({
      id: record.id,
      task: r.obj,
      sent: record.sentDay,
      completed: G.dayCount
    });
  }
  msg(`Raid task completed: ${RAIDS[r.obj]}. ${record.effects.join(' ')} The party must still return.`);
}

export function finishRaid(r, reason = 'returned') {
  const record = raidRecord(r);
  if (record.finished) return;
  const members = record.participants.map(p => ({
    person: byId(p.id),
    entry: p
  }));
  const survivors = members.filter(x => x.person?.alive && !x.person.wounded && x.person.role === 'raid');
  const wounded = r.casualties ? r.casualties.filter(x => x.wounded).length : members.filter(x => x.person?.wounded).length;
  // Men wounded out on the raid remain in the existing hospital/rescue systems.
  const overflow = [];
  for (const {
    person: s
  } of survivors) {
    s.role = 'line';
    s.t = Math.max(0, Math.min(G.F, r.from));
    s.job = null;
    s.fat = clamp(s.fat + 20);
    s.idleNext = G.seconds + rnd(12, 30);
    if (r.done) {
      s.morale = clamp(soldierMorale(s) + 4);
      if (s.xp < 2 && Math.random() < .5) s.xp++;
    }
    if (G.F >= 0 && !placeInFriendlyTrench(s, s.t, s.fixedSpot)) {
      holdForOfficers(s);
      overflow.push(s.id);
    }
  }
  if (overflow.length) queueSurplus(overflow, 'The returned raid party needs trench billets');
  record.finished = true;
  record.returnDay = G.dayCount;
  record.returnMinute = G.dayMinute;
  record.returned = survivors.length;
  record.wounded = wounded;
  record.killed = Math.max(0, (record.strength || record.participants.length) - survivors.length - wounded);
  record.spotted = !!r.spotted;
  record.reason = r.done && r.spotted && reason === 'returned' ? 'Spotted during withdrawal; the task effect remains in place' : reason;
  record.status = r.done ? survivors.length < r.n ? 'Partial success' : 'Success' : r.aborted ? 'Aborted' : 'Failed';
  record.effects.push(r.done ? `${record.companyReward ? 'Company morale +3 on task completion; ' : ''}returning raiders gain +4 personal morale. Casualty morale penalties are applied separately.` : 'No task effect or success reward. Casualty morale penalties are applied separately.');
  G.raid = null;
  if (G.tour && r.done && r.obj === 'scout' && survivors.length) {
    G.tour.reconReturns.push({
      sent: record.sentDay,
      returned: G.dayCount,
      raidId: record.id
    });
  }
  patrolReport(r.done);
  msg(`Raid debrief — ${record.status}: ${RAIDS[r.obj]}. ${record.returned}/${record.strength || record.participants.length} fit return; ${record.wounded} wounded; ${record.killed} killed or missing. ${record.effects.join(' ')}`);
  G.ui.radial = null;
  G.ui.ordersTab = null;
  G.ui.aiming = '';
  G.ui.pointer = null;
  G.ui.raidDebrief = record.id;
}

export function raidStep(dt) {
  const r = G.raid;
  if (!r) return;
  raidRecord(r);
  r.ids = r.ids.filter(id => {
    const s = byId(id);
    return s?.alive && !s.wounded && s.role === 'raid';
  });
  if (!r.ids.length) {
    finishRaid(r, 'No fit raider remains');
    return;
  }
  if (r.from > G.F || r.to !== r.from + 1) {
    r.reason = 'The front changed during the patrol';
    r.phase = 'back';
    r.fast = true;
    r.frozen = false;
  }
  const lit = r.ids.some(id => {
      const s = byId(id),
        p = s && posOf(s);
      return p && flareLightAt(p.x, p.y);
    }),
    n = r.ids.length,
    active = !r.frozen || r.fast;
  const gain = active ? .15 * n * (r.phase === 'work' && r.obj === 'mg' ? 2 : 1) + (lit ? 14 : 0) : lit ? .3 * n : .02 * n;
  r.alert = Math.min(100, r.alert + gain * (isRain() ? .6 : 1) * (1 - .4 * (G.fog || 0)) * (inSmoke(raidX(r), 250) ? .4 : 1) * dt);
  if (!isNight() && !r.spotted) {
    r.alert = 100;
    r.reason = 'Caught by daybreak';
    msg('Dawn catches the raiding party in the open.');
  }
  if (r.alert >= 100 && !r.spotted) {
    r.spotted = true;
    r.fast = true;
    r.frozen = false;
    msg(r.done ? 'The task is done, but the raiders are spotted on the way back. Its effect remains in place.' : 'The raid is discovered before completing its task. The party retreats under fire.');
    const probability = r.done ? .2 : .35;
    for (const id of r.ids.slice()) if (Math.random() < probability) {
      const s = byId(id);
      if (s) {
        const p = posOf(s);
        casualty(s, p.x, p.y, 'when the raid was discovered');
      }
    }
    r.phase = 'back';
  }
  if (!r.ids.length) {
    finishRaid(r, 'The party was lost under fire');
    return;
  }
  const rate = .86 / 40 * (isRain() ? .8 : 1);
  if (r.phase === 'out' && (!r.frozen || r.fast)) {
    r.pos = Math.min(.86, r.pos + rate * dt);
    if (r.pos >= .86) {
      r.phase = 'work';
      msg('The raiders reach the enemy wire and begin their task.');
    }
  } else if (r.phase === 'work' && (!r.frozen || r.fast)) {
    r.work += dt;
    if (r.work >= 15) completeRaid(r);
  } else if (r.phase === 'back' && (!r.frozen || r.fast)) {
    r.pos = Math.max(0, r.pos - rate * (r.fast ? 3 : 1) * dt);
    if (r.pos <= 0) finishRaid(r, r.reason || 'returned');
  }
}

export function raidOutcomeMarkup(record) {
  const effects = record.effects.map(text => `<p>${tourEscape(text)}</p>`).join('');
  const intel = record.reports?.length ? `<h3>Scout observations · reported, uncertain</h3>${record.reports.map(text => `<p>${tourEscape(text)}</p>`).join('')}` : '';
  return `<h3>${tourEscape(RAIDS[record.task] || record.task)} · ${tourEscape(record.status)}</h3><p>Sent Day ${record.sentDay}${record.finished ? ` · Returned Day ${record.returnDay} · ${record.returned}/${record.strength || record.participants.length} fit return · ${record.wounded} wounded · ${record.killed} killed or missing` : ' · Party away'}</p>${record.reason && record.reason !== 'returned' ? `<p>${tourEscape(record.reason)}</p>` : ''}${effects}${record.finished ? intel : ''}`;
}

export function raidJournalMarkup() {
  return raidBook().length ? `<section class="casualty-register sector-log"><h3>Night patrol reports</h3>${raidBook().slice().reverse().map(record => `<article>${raidOutcomeMarkup(record)}${record.finished ? `<button data-act="raidDebriefOpen" data-arg="${record.id}">Read debrief</button>` : ''}</article>`).join('')}</section>` : '';
}

export function raidDebriefMarkup() {
  if (!G.ui.raidDebrief || G.ui.status || G.ui.briefing || G.ui.tourPanel || G.ui.rotationMenu || G.ui.surplusPanel || commandSection() || G.assault.some(Boolean) || G.attackPending || G.result) return '';
  const record = raidBook().find(x => x.id === G.ui.raidDebrief && x.finished);
  if (!record) return '';
  return `<section class="recon-screen raid-debrief"><article class="recon-card"><button class="orders-close" data-act="raidDebriefClose" style="float:right">ESC</button><small>COMPANY PATROL · DEBRIEF</small><h2>Night raid report</h2>${raidOutcomeMarkup(record)}<button data-act="raidDebriefClose">Acknowledge</button></article></section>`;
}

export function rescueStep(dt) {
  for (const r of G.rescues.slice()) {
    const b = byId(r.bearer),
      w = byId(r.target);
    if (!b || !b.alive || b.role !== 'rescue') {
      dropRescue(r);
      continue;
    }
    if (r.phase === 'out') {
      if (!w || !w.alive || w.role !== 'down' || !w.injury || w.rescuedBy) {
        r.phase = 'back';
        continue;
      }
      const dx = w.injury.x - r.x,
        dy = w.injury.y - r.y,
        d = Math.hypot(dx, dy),
        v = 22 * (isRain() ? .7 : 1) * dt;
      if (d <= v + 2) {
        r.phase = 'back';
        w.rescuedBy = b.id;
        w.injury = null;
        msg(`${label(b)} reaches ${label(w)} and starts back with him.`);
      } else {
        r.x += dx / d * v;
        r.y += dy / d * v;
      }
    } else {
      const carrying = w && w.alive && w.rescuedBy === b.id;
      r.x -= (carrying ? 13 : 22) * dt;
      if (r.x <= XS[r.home] + 10) {
        b.role = 'line';
        b.fat = clamp(b.fat + 12);
        if (carrying) {
          w.rescuedBy = null;
          w.role = 'line';
          w.t = r.home;
          w.injury = null;
          msg(`${label(w)} is brought in to the ${tn(r.home)}.`);
          queueHospitalEvac(w);
        }
        G.rescues = G.rescues.filter(x => x !== r);
      }
    }
  }
}

// ---------- mud, smoke, post, patrol orders ----------
export function assaultWhy(a) {
  const w = [];
  w.push(a.contactAttackers ? `${a.contactAttackers} of ${a.n0} reached the trench` : `none of the ${a.n0} reached the trench`);
  if (a.mgLoss) w.push(`${a.mgLoss} were hit by the machine gun in the open`);
  if ((a.wire0 || 0) > 50) w.push('the wire was uncut');
  if (a.contactDefenders) w.push('defenders resisted inside the trench; their full strength was unconfirmed');
  if (a.cond0 > 60) w.push('the parapet was largely intact');
  return 'Why: ' + w.join('; ') + '.';
}

export function weatherGround(step) {
  const rain = isRain();
  G.mud = clamp(G.mud + (rain ? .15 : -.08) * step);
  for (let t = 0; t < 6; t++) {
    const T = G.trenches[t],
      own = owner(t) === 0;
    if (rain) T.water = clamp(T.water + .17 * ((T.upgrade || 0) >= 3 ? .6 : 1) * (T.drain ? .6 : 1) * step);else T.water = clamp(T.water - (T.drain ? .09 : own ? .05 : .08) * step);
    if (T.water >= 65 && T.cond > 30) T.cond = Math.max(30, T.cond - .008 * step);
    const lvl = T.water >= 65 ? 2 : T.water >= 30 ? 1 : 0;
    if (own && lvl !== T.waterNote) {
      if (lvl > T.waterNote) msg(lvl === 2 ? `Your ${tn(t)} is flooding. The men stand in water, every move through it is slow and the walls are slumping. Drainage or duckboards would help.` : `Your ${tn(t)} is turning to mud. Men tire faster there and rest badly.`);else if (lvl === 0) msg(`The ${tn(t)} has dried out.`);
    }
    T.waterNote = lvl;
  }
}

export function waterSvg() {
  return G.trenches.map((T, t) => {
    const w = T.water || 0;
    if (w < 30) return '';
    const fl = w >= 65;
    return `<g pointer-events="none" opacity="${Math.min(.85, (w - 15) / 100).toFixed(2)}"><path d="${TRENCH_PATHS[t]}" fill="none" stroke="${fl ? '#4a6470' : '#5a4a38'}" stroke-width="21" stroke-linejoin="bevel"/>${fl ? `<path d="${TRENCH_PATHS[t]}" fill="none" stroke="#9dbcc7" stroke-width="2" stroke-dasharray="6 22" stroke-linejoin="bevel"/>` : ''}</g>`;
  }).join('');
}

export function smoked(x1, y1, x2, y2) {
  if (!G.smoke.length) return false;
  for (let i = 0; i <= 8; i++) {
    const p = i / 8;
    if (inSmoke(x1 + (x2 - x1) * p, y1 + (y2 - y1) * p)) return true;
  }
  return false;
}

export function smokeAt(x, y) {
  const s = G.sides[0];
  if (s.gunReload > 0 || s.shells < 1) {
    toast('The gun is reloading or has no shells');
    return;
  }
  s.shells--;
  s.gunReload = SHELL_RELOAD;
  s.cool.smoke = SHELL_RELOAD;
  const spread = (100 - s.equipment) * .32 * (1 + (G.fog || 0));
  x += rnd(-spread, spread);
  y = clamp(y + rnd(-spread, spread), 10, 510);
  const ox = -42,
    oy = 274,
    sh = {
      x: ox,
      y: oy,
      ox,
      oy,
      tx: x,
      ty: y,
      flight: Math.max(.7, Math.hypot(x - ox, y - oy) / 540),
      elapsed: 0,
      arc: 48,
      side: 0,
      idx: 0,
      kind: 'ground',
      smoke: true
    };
  G.ui.aiming = '';
  G.ui.pointer = null;
  msg('Smoke ordered. The gun crew is preparing the shell; watch the wind, the screen will drift.');
  later(4 + rearDelay() * 2, 'gun', {
    shell: sh,
    message: 'The smoke shell is away.'
  });
  draw();
}

export function smokeSvg() {
  return G.smoke.map(cloud => mwOrdnanceCloudMarkup({
    cloud,
    kind: 'smoke'
  })).join('');
}

export function dawnPost() {
  const s = G.sides[0],
    item = isScriptedCampaign() ? NEWS[G.dayCount] : null;
  if (item) {
    G.news.unshift({
      day: G.dayCount,
      text: item
    });
    msg(`News from battalion: ${item}`);
  }
  if (G.patrolDue && G.dayCount > G.patrolDue.day) {
    s.morale = clamp(s.morale - 4);
    const e = G.calendarEvents.find(e => e.type === 'patrolDue' && e.status === 'ordered');
    if (e) e.status = 'missed';
    G.patrolDue = null;
    msg('Battalion notes that the raid it ordered was never sent. Confidence in the company has suffered.');
  }
  if (G.dayCount % 3 === 0) {
    if (G.F > 0 && isolated(G.F)) {
      msg('The post has come up as far as the dump, but the route forward is cut. Nobody gets his letters today.');
      G.mail.unshift({
        day: G.dayCount,
        text: 'Post held at the dump: the route forward was cut.'
      });
    } else {
      const men = shuffle(G.men.filter(x => x.alive && x.side === 0 && x.role !== 'recon')).slice(0, 2);
      for (const x of men) {
        x.letter = pick(LETTERS);
        G.mail.unshift({
          day: G.dayCount,
          text: `${label(x)} has ${x.letter}.`
        });
      }
      if (men.length) {
        s.morale = clamp(s.morale + 1);
        msg(`The post comes up with the rations. ${men.map(label).join(' and ')} ${men.length > 1 ? 'have' : 'has'} word from home.`);
      }
    }
    G.mail.length = Math.min(30, G.mail.length);
  }
}

export function patrolReport(done) {
  if (!G.patrolDue) return;
  const s = G.sides[0],
    e = G.calendarEvents.find(e => e.type === 'patrolDue' && e.status === 'ordered');
  if (e) e.status = 'done';
  G.patrolDue = null;
  if (done) {
    s.morale = clamp(s.morale + 4);
    s.ammo += 3;
    msg('Battalion is pleased with the raid it ordered: a word of commendation, and three extra munitions sent up.');
  } else msg('Battalion accepts that the ordered raid was attempted. No more is said.');
}

// ---------- enemy gas and enemy night raids ----------

export function write_smokeAt(value) { return smokeAt = value; }
export function write_completeRaid(value) { return completeRaid = value; }
export function write_raidStep(value) { return raidStep = value; }
export function write_finishRaid(value) { return finishRaid = value; }

export function install_friendly_raids() {
  inSmoke = (x, y) => G.smoke.some(c => ((x - c.x) / 72) ** 2 + ((y - c.y) / 115) ** 2 < 1);
  NEWS = {
    3: 'The Grand Fleet has met the German High Seas Fleet off Jutland (31 May to 1 June). Both sides have lost heavily in ships and men.',
    5: 'In the east, Russian armies under General Brusilov have opened a great offensive against the Austrians (4 June).',
    7: 'Lord Kitchener is dead. HMS Hampshire, carrying him to Russia, struck a mine off Orkney on 5 June.',
    9: 'At Verdun the French garrison of Fort Vaux has surrendered (7 June) after a week of fighting inside the fort.',
    24: 'The guns have opened along the Somme front. The preliminary bombardment has begun (24 June).',
    25: 'At Verdun the Germans have attacked behind a new gas shell and taken the village of Fleury (23 June).',
    28: 'The attack on the Somme, set for the 29th, has been put back two days because of the weather.'
  };
  LETTERS = ['a letter from his mother: the hay is in early and his sister has started at the munitions works', 'a parcel from home: socks, a tin of cocoa and a cake that survived the journey', 'a letter from his wife, with a pencil drawing from their eldest', 'a postcard from his brother, still in training at home', 'a letter from his father, who writes mostly about the allotment', 'word from home that the baby has been christened and named after him', 'a letter from his sweetheart, which he reads twice and puts away in his paybook', 'a newspaper from his home town, three weeks old, which goes round the whole bay', 'a letter from his old foreman: his place at the mill is being kept for him', 'a parcel of cigarettes from the chapel at home, shared out along the trench'];
}
