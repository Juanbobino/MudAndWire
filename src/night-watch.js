// night watch. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { XS, clamp, difficultyMoraleLoss, pick, rnd } from './configuration.js';
import { BATTLE_OUTLINE_DEFS, GUNNER_SPRITE_DEFS, MACHINE_GUN_DEFS, SOLDIER_FRAME_DEFS } from './sprite-definitions.js';
import { fieldArt } from './terrain-art.js';
import { byId, inT, isNight, isRain, label, msg, tn, wireX } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { casualty, leaveParty } from './casualties-and-rotation.js';
import { posOf } from './movement-and-work.js';
import { spotEnemyRaid, write_spotEnemyRaid } from './enemy-actions.js';
import { workSpriteDefs } from './soldier-rendering.js';
import { draw } from './scene-and-interface.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { soundPlay } from './atmosphere-and-audio.js';

export let spotEnemyRaidBeforeWatch;

// Night-watch records belong to the saved campaign; illumination remains local to a flare.
export function nightWatchInit() {
  G.nightWatch ||= {
    records: [],
    nextFlareAt: 0,
    dazzledUntil: 0,
    serial: 0
  };
  G.nightWatch.records ||= [];
  return G.nightWatch;
}

export function flareLightAt(x, y, flare = G.flare) {
  if (!flare?.lit) return false;
  return ((x - flare.x) / 170) ** 2 + ((y - flare.y) / 122) ** 2 <= 1;
}

export function launchVeryLight(ours, x, y, manual = false) {
  const n = nightWatchInit();
  G.flare = {
    age: 0,
    lit: false,
    ours,
    x,
    y,
    manual,
    checked: false
  };
  n.dazzledUntil = G.seconds + 3.5;
  if (!ours) {
    msg('An enemy Very light rises over no man’s land. Go to ground if your raiders are under it.');
    toast('ENEMY FLARE · raiders risk discovery');
  }
  if (typeof soundPlay === 'function') soundPlay('flare');
}

export function orderVeryLight() {
  if (!G?.running || G.result) {
    toast('Resume the line before firing a flare.');
    return;
  }
  const n = nightWatchInit();
  if (!isNight() || G.F < 0 || G.F >= 5) {
    toast('Very lights are available from the forward trench after dark.');
    return;
  }
  if (G.seconds < n.nextFlareAt) {
    toast('Flare pistol reloading · ' + Math.ceil(n.nextFlareAt - G.seconds) + 's');
    return;
  }
  if (G.flare) {
    toast('Wait until the current Very light falls.');
    return;
  }
  if (G.sides[0].ammo < 1) {
    toast('A Very light requires 1 work munition.');
    return;
  }
  if (!inT(G.F, 0).some(s => !s.wounded && ['line', 'mg'].includes(s.role))) {
    toast('The forward trench needs an available sentry.');
    return;
  }
  G.sides[0].ammo -= 1;
  n.nextFlareAt = G.seconds + 45;
  const x = (XS[G.F] + XS[G.F + 1]) / 2,
    y = G.eraid?.hinted ? 250 : 260;
  launchVeryLight(true, x, y, true);
  G.ui.radial = null;
  msg('The forward sentry fires a Very light. One munition used; 45s reload. Looking out briefly dazzles the watch. Friendly raiders inside its light will also be exposed.');
  draw();
}

export function flareStep(dt) {
  const n = nightWatchInit();
  if (G.flare) {
    const f = G.flare;
    f.age += dt;
    f.lit = f.age >= 1.2 && f.age < 8.8;
    if (f.lit && G.raid && !G.raid.spotted && G.raid.ids.some(id => {
      const s = byId(id),
        p = s && posOf(s);
      return p && flareLightAt(p.x, p.y, f);
    })) {
      if (!G.raid.frozen || G.raid.fast) {
        G.raid.alert = 100;
        if (!f.friendlyWarned) {
          f.friendlyWarned = true;
          msg('The Very light exposes your moving raiding party. Enemy sentries have seen movement.');
        }
      } else if (!f.groundedWarned) {
        f.groundedWarned = true;
        msg('The Very light sweeps over your grounded raiders. Keep still; enemy alert continues to rise slowly.');
      }
    }
    if (f.age >= 8.8) G.flare = null;
    return;
  }
  if (isNight() && (G.raid || G.rescues.length || G.eraid) && G.F < 5 && G.F >= 0) {
    G.nextFlare -= dt;
    if (G.nextFlare <= 0) {
      G.nextFlare = G.raid || G.rescues.length ? rnd(18, 32) : rnd(24, 45);
      const ours = !!G.eraid && !(G.raid || G.rescues.length);
      launchVeryLight(ours, (XS[G.F] + XS[G.F + 1]) / 2 + rnd(-80, 80), rnd(180, 340));
    }
  }
}

export function flareSvg() {
  const f = G.flare;
  if (!f) return '';
  const source = f.ours ? XS[Math.max(0, G.F)] : XS[Math.min(5, G.F + 1)],
    rise = Math.min(1, f.age / 1.2),
    descent = Math.max(0, f.age - 1.2) * 6;
  const x = f.age < 1.2 ? source + (f.x - source) * rise : f.x + Math.sin(f.age * .7) * 5,
    y = f.age < 1.2 ? f.y + 80 * (1 - rise) : f.y - 25 + descent;
  const fade = f.age > 6.8 ? Math.max(0, (8.8 - f.age) / 2) : Math.min(1, f.age / .25),
    flicker = .91 + .09 * Math.sin(f.age * 23),
    parts = [];
  if (f.lit) {
    parts.push(`<ellipse cx="${f.x}" cy="${f.y}" rx="190" ry="145" fill="url(#flareg)" opacity="${(fade * flicker).toFixed(3)}" style="mix-blend-mode:screen"/>`);
    // Light moves over existing obstacles; these are visual shadows, never visibility data.
    for (const wx of [wireX(Math.max(0, G.F)), wireX(Math.min(5, G.F + 1))]) for (const yy of [150, 230, 310, 390]) {
      const dx = wx - x,
        dy = yy - y,
        len = Math.hypot(dx, dy) || 1,
        scale = 10 + descent * .35;
      parts.push(`<path d="M${wx} ${yy}l${(dx / len * scale).toFixed(1)} ${(dy / len * scale).toFixed(1)}" stroke="#171914" stroke-width="2" opacity="${(.34 * fade).toFixed(2)}"/>`);
    }
    for (const crater of [...G.craters, {
      x: 548,
      y: 149
    }, {
      x: 457,
      y: 217
    }, {
      x: 525,
      y: 274
    }, {
      x: 401,
      y: 317
    }, {
      x: 477,
      y: 401
    }].filter(c => flareLightAt(c.x, c.y, f)).slice(-8)) {
      const dx = crater.x - x,
        dy = crater.y - y,
        len = Math.hypot(dx, dy) || 1;
      parts.push(`<ellipse cx="${(crater.x + dx / len * (9 + descent * .15)).toFixed(1)}" cy="${(crater.y + dy / len * (9 + descent * .15)).toFixed(1)}" rx="12" ry="4" fill="#171914" opacity="${(.3 * fade).toFixed(2)}"/>`);
    }
  }
  parts.push(`<path d="M${x.toFixed(1)} ${(y - 9).toFixed(1)}L${(x + Math.sin(f.age) * 3).toFixed(1)} ${(y - 27).toFixed(1)}" stroke="#cfcbbf" stroke-width="1" opacity="${(.4 * fade).toFixed(2)}"/><circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${f.age < 1.2 ? 2 : 3}" fill="#fffbe6" opacity="${fade.toFixed(2)}"/>`);
  return `<g class="very-light" pointer-events="none">${parts.join('')}</g>`;
}

export function enemyRaidRecord(r) {
  const n = nightWatchInit();
  r.memberIds ||= r.ids.slice();
  r.uid ||= 'enemy-raid-' + ++n.serial;
  let record = n.records.find(x => x.id === r.uid);
  if (!record) {
    record = {
      id: r.uid,
      day: G.dayCount,
      task: r.obj,
      from: r.from,
      to: r.to,
      strength: r.n || r.memberIds.length,
      effects: [],
      visible: false,
      finished: false
    };
    n.records.push(record);
  }
  return record;
}

export function enemyRaidVisible(s) {
  const r = G.eraid;
  if (!r || !r.ids.includes(s.id)) return false;
  const p = posOf(s);
  return flareLightAt(p.x, p.y) || r.spotted && G.seconds < (r.revealedUntil || 0);
}

export function completeEnemyRaid(r) {
  if (r.done) return;
  const t = r.to,
    T = G.trenches[t],
    record = enemyRaidRecord(r),
    p = G.sides[0];
  r.done = true;
  r.phase = 'back';
  if (r.obj === 'wire') {
    const before = T.wire || 0;
    T.wire = Math.max(0, before - 50);
    record.effects.push(`Wire at ${tn(t)} reduced from ${Math.round(before)}% to ${Math.round(T.wire)}%.`);
  } else if (r.obj === 'bomb') {
    T.cond = Math.max(0, T.cond - 15);
    T.mgJam = Math.max(T.mgJam || 0, G.seconds + 240);
    record.effects.push(`Parapet condition reduced by 15; machine gun disabled for 240s from the raid.`);
    record.gunUntil = T.mgJam;
    const front = inT(t, 0).filter(s => !s.wounded && s.role === 'line');
    if (front.length && Math.random() < .6) {
      const victim = pick(front),
        position = posOf(victim);
      casualty(victim, position.x, position.y, 'by a bomb thrown by enemy raiders');
    }
  } else {
    const victim = inT(t, 0).find(s => !s.wounded && s.role === 'line');
    if (victim) {
      record.prisoner = {
        id: victim.id,
        name: label(victim)
      };
      victim.alive = false;
      leaveParty(victim);
      G.selection = G.selection.filter(id => id !== victim.id);
      G.dayLosses++;
      G.campaignLosses++;
      G.fallen.push(`${record.prisoner.name} — missing, believed taken prisoner in an enemy raid`);
      G.mail.unshift({
        day: G.dayCount,
        text: `${record.prisoner.name} is missing, believed taken prisoner. His family must be informed.`
      });
      record.effects.push(`${record.prisoner.name} missing, believed taken prisoner. Company strength reduced by one.`);
    } else record.effects.push('The raiders found no available prisoner.');
  }
  p.morale = clamp(p.morale - difficultyMoraleLoss(3));
  record.effects.push(`Company morale −${difficultyMoraleLoss(3)}; casualty penalties apply separately.`);
  if (r.spotted) {
    record.visible = true;
    msg('Enemy night raid: ' + record.effects.join(' '));
  }
}

export function endEnemyRaid(r, why) {
  const record = enemyRaidRecord(r),
    home = G.F + 1;
  for (const id of r.ids) {
    const s = byId(id);
    if (!s?.alive) continue;
    if (home > 5) {
      s.alive = false;
      continue;
    }
    s.role = 'line';
    s.t = home;
    s.job = null;
  }
  record.finished = true;
  record.endDay = G.dayCount;
  record.spotted = !!r.spotted;
  record.losses = Math.max(0, record.strength - r.ids.filter(id => byId(id)?.alive).length);
  record.status = r.done ? r.spotted ? 'Task completed under fire' : 'Undetected raid' : r.spotted ? 'Driven off' : why === 'abort' ? 'Withdrew' : 'Repulsed';
  if (r.spotted && !r.done) {
    G.sides[0].morale = clamp(G.sides[0].morale + 2);
    record.effects.push('Garrison morale +2 for driving the party off.');
  }
  if (record.losses && r.spotted) record.effects.push(`${record.losses} enemy raiders were brought down during the withdrawal.`);
  if (!record.effects.length) record.effects.push('No damage to the company was confirmed.');
  record.visible = record.visible || r.spotted;
  record.morningPending = !record.visible;
  G.eraid = null;
  if (record.visible) msg(`Night-watch report: ${record.status}. ${record.effects.join(' ')}`);
}

export function enemyRaidStep(dt) {
  const r = G.eraid;
  if (!r) return;
  const record = enemyRaidRecord(r),
    watch = nightWatchInit();
  r.ids = r.ids.filter(id => {
    const s = byId(id);
    return s?.alive && s.role === 'raid';
  });
  if (!r.ids.length) {
    endEnemyRaid(r, 'lost');
    return;
  }
  if (r.from !== G.F + 1 || r.to !== G.F) {
    endEnemyRaid(r, 'abort');
    return;
  }
  const trench = G.trenches[r.to],
    dazzled = watch.dazzledUntil > G.seconds;
  if (!r.hinted && r.pos > (trench.op ? .18 : .55)) {
    r.hinted = true;
    if (trench.op || Math.random() < .6) {
      msg(trench.op ? 'Observation post: low shapes moving near the wire. A patrol may be approaching.' : 'Sentry: noises in the wire. It may be a patrol; nothing is confirmed.');
      toast('Night watch · movement suspected');
    }
  }
  const exposed = r.ids.some(id => {
    const s = byId(id),
      p = s && posOf(s);
    return p && flareLightAt(p.x, p.y);
  });
  if (!r.spotted) {
    if (exposed || !isNight()) spotEnemyRaid(r);else {
      const sentries = inT(r.to, 0).filter(s => !s.wounded && ['line', 'mg'].includes(s.role)).length;
      const chance = .0008 * Math.min(sentries, 8) * (trench.op ? 2 : 1) * (dazzled ? .2 : 1) * (1 - .5 * (G.fog || 0)) * (isRain() ? .7 : 1) * (r.phase === 'work' ? 1.6 : 1);
      if (Math.random() < chance * dt) spotEnemyRaid(r);
    }
  }
  const speed = .86 / 40 * (isRain() ? .8 : 1);
  if (r.phase === 'out') {
    if (!exposed) r.pos += speed * (r.pos > .6 ? 1 / (1 + (trench.wire || 0) / 100) : 1) * dt;
    if (r.pos >= .86) {
      r.pos = .86;
      r.phase = 'work';
    }
  } else if (r.phase === 'work') {
    if (!exposed) r.work += dt;
    if (r.work >= 14) completeEnemyRaid(r);
  } else {
    r.pos -= speed * (r.spotted ? 3 : 1) * dt;
    if (r.pos <= 0) endEnemyRaid(r, 'home');
  }
}

export function nightWatchDawn() {
  for (const record of nightWatchInit().records) if (record.morningPending) {
    record.morningPending = false;
    record.visible = true;
    record.reportDay = G.dayCount;
    msg(`Morning night-watch report: ${record.status}. ${record.effects.join(' ')}`);
  }
}

export function nightWatchJournalMarkup() {
  const records = nightWatchInit().records.filter(r => r.visible && r.finished);
  return `<section class="casualty-register sector-log"><h3>Night watch</h3><p>${G.seconds < nightWatchInit().dazzledUntil ? 'Sentries briefly dazzled by the Very light. ' : ''}Very lights: 1 work munition, 45s reload; illumination lasts several seconds and exposes either side.</p>${records.length ? records.slice().reverse().map(r => `<article><h3>${tourEscape(r.status)} · Day ${r.day}</h3>${r.effects.map(text => `<p>${tourEscape(text)}</p>`).join('')}</article>`).join('') : '<p>No confirmed enemy raid report.</p>'}</section>`;
}

export function write_flareStep(value) { return flareStep = value; }
export function write_completeEnemyRaid(value) { return completeEnemyRaid = value; }
export function write_enemyRaidStep(value) { return enemyRaidStep = value; }
export function write_flareSvg(value) { return flareSvg = value; }

export function install_night_watch() {
  spotEnemyRaidBeforeWatch = spotEnemyRaid;
  write_spotEnemyRaid(function (r) {
    if (r.spotted) return;
    const morale = G.sides[0].morale,
      first = G.bullets.length,
      previousLight = G.flare;
    spotEnemyRaidBeforeWatch(r);
    if (!previousLight && G.flare) {
      const light = G.flare;
      launchVeryLight(true, light.x, light.y);
    }
    G.sides[0].morale = morale;
    for (const bullet of G.bullets.slice(first)) if (!bullet.rifle) {
      bullet.machineGun = true;
      bullet.originX = bullet.x;
      bullet.originY = bullet.y;
    }
    r.revealedUntil = G.seconds + 2.5;
    enemyRaidRecord(r).visible = true;
    // Morale recognition is given for driving them off, rather than merely seeing them.
  });
  document.body.insertAdjacentHTML('afterbegin', '<svg class="sprite-defs" width="0" height="0" style="position:absolute;overflow:hidden" aria-hidden="true" focusable="false"><defs>' + BATTLE_OUTLINE_DEFS + SOLDIER_FRAME_DEFS + GUNNER_SPRITE_DEFS + MACHINE_GUN_DEFS + workSpriteDefs() + fieldArt() + '</defs></svg>');
  // Initialization runs after all integrated systems have registered.
  
  // Overflow billets: keep surplus men off the rear of the map and let the captain decide their use.
}
