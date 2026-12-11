// patrol integration. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { MW_CONTROL_DEFS, MW_SETTINGS, MW_SETTINGS_UI, bindingLabel, mwHeldKeys, normalBinding, write_mwCaptureKeyHook } from './settings.js';
import { RAIDS, XS, clamp, pick, rnd } from './configuration.js';
import { byId, isNight, isRain, mgActive, msg } from './supplies-and-calendar.js';
import { casualty } from './casualties-and-rotation.js';
import { posOf } from './movement-and-work.js';
import { addCrater } from './artillery-and-gas.js';
import { completeRaid, finishRaid, inSmoke, raidRecord, write_completeRaid, write_finishRaid, write_raidStep } from './friendly-raids.js';
import { raidX } from './enemy-actions.js';
import { troopSvg, write_troopSvg } from './soldier-rendering.js';
import { machineGunPosition } from './trench-and-map-rendering.js';
import { machineGunMuzzle } from './aiming-and-tour-end.js';
import { captainEnemySituation, captainIntelligence, captainNotes, reportCaptainPreparations, write_reportCaptainPreparations } from './captain-intelligence.js';
import { draw, updateScene, write_draw, write_updateScene } from './scene-and-interface.js';
import { soundPlay } from './atmosphere-and-audio.js';
import { completeEnemyRaid, enemyRaidRecord, enemyRaidStep, flareLightAt, flareSvg, launchVeryLight, nightWatchInit, write_completeEnemyRaid, write_enemyRaidStep, write_flareStep, write_flareSvg } from './night-watch.js';
import { mwDestroyGun, mwGunPosition, mwGuns, mwSyncWire, mwWithGun } from './emplacements-and-wire.js';

export let RAID_TASK_TIMING, mwRaidPointerDown, mwCompleteNightRaid, mwFinishNightRaid, mwEnemyRaidBomb, mwAdvanceEnemyPatrol, mwPatrolTroopSvg, mwPatrolFlareSvg, mwPatrolUpdateScene, mwPatrolLastPaint, mwDrawPatrol;

export function mwRaidGrounded(r = G?.raid) {
  return !!r && !r.fast && (mwRaidPointerDown || mwHeldKeys.has(MW_SETTINGS.bindings.raidGround));
}

export function mwRaidNoiseRisk() {
  const shelling = G.shells.some(s => !s.gas && !s.smoke) || G.blasts.length > 0 || !!G.grenadeBursts?.length;
  const gust = Math.abs(Number(G.windSpeed ?? G.windStrength ?? G.wind ?? 0));
  return shelling ? .04 : isRain() ? .08 : gust > 0 ? .13 : .25;
}

export function mwRaidBombTarget(r) {
  const guns = typeof mwGuns === 'function' ? mwGuns(r.to) : [],
    gun = guns.find(g => !g.mgDestroyed);
  if (gun && typeof mwGunPosition === 'function') return {
    ...mwGunPosition(gun),
    index: gun.index ?? guns.indexOf(gun)
  };
  return {
    ...machineGunPosition(r.to),
    index: 0
  };
}

export function mwRaidThrow(r, enemy = false) {
  const target = mwRaidBombTarget(r),
    thrower = byId(r.ids.find(id => byId(id)?.alive)),
    origin = thrower ? posOf(thrower) : {
      x: raidX(r),
      y: target.y
    };
  r.bomb = {
    at: G.seconds,
    ox: origin.x,
    oy: origin.y,
    tx: target.x,
    ty: target.y,
    index: target.index,
    enemy,
    exploded: false
  };
}

export function mwRaidBombBurst(r) {
  const b = r.bomb;
  if (!b || b.exploded) return;
  b.exploded = true;
  addCrater(b.tx, b.ty, {
    grenade: true
  });
  G.grenadeBursts ||= [];
  G.grenadeBursts.push({
    x: b.tx,
    y: b.ty,
    at: G.seconds,
    seed: Math.round((b.tx * 13 + b.ty * 7 + b.at * 11) % 10000)
  });
  G.smoke.push({
    x: b.tx,
    y: b.ty,
    age: 0,
    wind: G.wind
  });
  if (typeof soundPlay === 'function') soundPlay('grenade');
}

export function mwRaidNoiseBurst(r) {
  const t = r.to,
    T = G.trenches[t];
  if (!mgActive(t) || T.mgClock > 0) return;
  const s = byId(pick(r.ids));
  if (!s) return;
  const target = posOf(s),
    muzzle = machineGunMuzzle(t),
    length = Math.hypot(target.x - muzzle.x, target.y - muzzle.y) || 1,
    ux = (target.x - muzzle.x) / length,
    uy = (target.y - muzzle.y) / length;
  T.mgAmmo = Math.max(0, T.mgAmmo - 5);
  T.mgClock = 6;
  for (let i = 0; i < 3; i++) G.bullets.push({
    x: muzzle.x,
    y: muzzle.y,
    originX: muzzle.x,
    originY: muzzle.y,
    machineGun: true,
    side: 1,
    tx: target.x,
    ty: target.y,
    ux,
    uy,
    vx: ux * 1300,
    vy: uy * 1300,
    startAt: G.seconds + i * .045,
    id: s.id,
    hit: Math.random() < .08
  });
}

export function mwRaidGrenadeSvg() {
  const parts = [];
  for (const r of [G.raid, G.eraid]) {
    const b = r?.bomb;
    if (!b) continue;
    const age = G.seconds - b.at,
      p = clamp(age / RAID_TASK_TIMING.grenadeFlight, 0, 1);
    if (!b.exploded) {
      const x = b.ox + (b.tx - b.ox) * p,
        y = b.oy + (b.ty - b.oy) * p - Math.sin(p * Math.PI) * 28;
      parts.push(r === G.eraid ? `<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${(p * 150).toFixed(1)})"><path d="M0 0v7" stroke="#9b7a4e" stroke-width="1.7"/><rect x="-2.6" y="-4" width="5.2" height="5" fill="#36382e" stroke="#b0a17b" stroke-width=".6"/></g>` : `<g transform="translate(${x.toFixed(1)} ${y.toFixed(1)}) rotate(${(p * 180).toFixed(1)})"><rect x="-2.5" y="-3.5" width="5" height="7" rx="1" fill="#373b2e" stroke="#c2b58a" stroke-width=".7"/><path d="M-2 -1h4M-2 1h4" stroke="#687057" stroke-width=".6"/></g>`);
    }
    // The impact itself is drawn by the shared hand-grenade burst artwork.
  }
  return parts.join('');
}

export function mwUpdateRaidHud() {
  const hud = app.querySelector('.raid-hud'),
    r = G?.raid;
  if (!hud || !r) return;
  const total = RAID_TASK_TIMING[r.obj] || 20,
    task = r.done ? 'Task complete' : r.phase === 'work' ? `${Math.ceil(Math.max(0, total - r.work))}s of work remaining` : r.phase === 'out' ? 'Approaching objective' : 'Withdrawing';
  const noise = r.obj === 'wire' && r.phase === 'work' ? ` · noise risk ${Math.round(mwRaidNoiseRisk() * 100)}% per cut` : '';
  hud.innerHTML = `<b>NIGHT RAID</b> · ${RAIDS[r.obj]} · ${r.spotted ? 'Spotted · running home' : task}${r.frozen ? ' · <b>Flat on the ground · task paused</b>' : ''}<br>Enemy alert ${Math.round(r.alert)}% <span class="alertbar"><i style="width:${r.alert}%"></i></span> · Task ${Math.floor(Math.min(1, (r.work || 0) / total) * 100)}% <span class="alertbar"><i style="width:${Math.min(100, (r.work || 0) / total * 100)}%"></i></span>${noise}${G.flare?.lit ? ' · <b class="flarewarn">FLARE LIGHT</b>' : ''} <button data-act="raidFreeze" ${r.fast ? 'disabled' : ''} title="Hold the button or ${bindingLabel('raidGround')}; release to move and work">Hold to stay down · ${bindingLabel('raidGround')}</button> <button data-act="raidAbort" ${r.phase === 'back' ? 'disabled' : ''}>Abort</button>`;
}


export function install_patrol_integration() {
  RAID_TASK_TIMING = Object.freeze({
    scout: 20,
    wire: 42,
    mg: 12,
    grenadeFlight: .9,
    grenadeFuse: .7
  });
  mwRaidPointerDown = false;
  MW_CONTROL_DEFS.raidGround.label = 'Raid: hold to stay down';
  MW_CONTROL_DEFS.raidGround.held = true;
  write_mwCaptureKeyHook(function (event) {
    if (!MW_SETTINGS_UI.open && G?.raid && normalBinding(event.key) === MW_SETTINGS.bindings.raidGround && !event.target.matches?.('input,select,textarea,[contenteditable="true"]')) {
      event.preventDefault();
      event.stopImmediatePropagation();
      mwHeldKeys.add(normalBinding(event.key));
      if (!G.raid.fast) {
        G.raid.frozen = true;
        if (!event.repeat) draw();
      }
      return true;
    }
    return false;
  });
  window.addEventListener('keyup', event => {
    if (G?.raid && normalBinding(event.key) === MW_SETTINGS.bindings.raidGround) {
      G.raid.frozen = mwRaidPointerDown && !G.raid.fast;
      draw();
    }
  }, false);
  window.addEventListener('blur', () => {
    mwRaidPointerDown = false;
    if (G?.raid) G.raid.frozen = false;
  });
  window.addEventListener('pointerdown', event => {
    if (!event.target.closest?.('[data-act="raidFreeze"]') || !G?.raid) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    mwRaidPointerDown = true;
    G.raid.frozen = !G.raid.fast;
    draw();
  }, true);
  window.addEventListener('pointerup', () => {
    if (!mwRaidPointerDown) return;
    mwRaidPointerDown = false;
    if (G?.raid) {
      G.raid.frozen = mwRaidGrounded();
      draw();
    }
  }, true);
  window.addEventListener('pointercancel', () => {
    mwRaidPointerDown = false;
    if (G?.raid) G.raid.frozen = mwRaidGrounded();
  }, true);
  mwCompleteNightRaid = completeRaid;
  write_completeRaid(function (r) {
    if (r.done) return;
    const wireBefore = G.trenches[r.to]?.wire;
    const priorIntel = G.intel,
      reportFunction = reportCaptainPreparations;
    if (r.obj === 'scout') write_reportCaptainPreparations(function (source, reliability, key) {
      const situation = captainEnemySituation();
      if (!situation.signs) return null;
      r.scoutWarning = {
        source,
        reliability: 'Probable',
        text: situation.op ? 'Concentrations and transport suggest a larger enemy operation; strength and plans remain uncertain.' : 'Assembly was observed beyond the parapet; an assault may be preparing.',
        timing: situation.nearAttack ? 'during the next watch' : 'within 2–3 days',
        minDays: situation.nearAttack ? 0 : 1,
        maxDays: situation.nearAttack ? 1 : 3,
        key
      };
      return r.scoutWarning;
    });
    try {
      if (r.obj === 'mg' && typeof mwWithGun === 'function') mwWithGun(r.to, r.bomb?.index || 0, () => mwCompleteNightRaid(r));else mwCompleteNightRaid(r);
    } finally {
      write_reportCaptainPreparations(reportFunction);
    }
    if (r.obj === 'scout') {
      G.intel = priorIntel;
      const rec = raidRecord(r);
      rec.effects = rec.effects.filter(s => !s.startsWith('Scout observations'));
      rec.effects.push('Observations gathered; intelligence must be brought back by a survivor before it can inform the company.');
    }
    if (r.obj === 'wire' && typeof mwSyncWire === 'function') {
      // A deliberate cutting patrol keeps its established broad assault benefit; artillery cuts one local section.
      mwSyncWire(r.to);
      const rec = raidRecord(r);
      rec.wireAfter = G.trenches[r.to].wire;
      rec.effects = rec.effects.filter(s => !s.startsWith('Enemy wire reduced'));
      rec.effects.unshift(`Enemy wire reduced from ${Math.round(wireBefore)}% to ${Math.round(rec.wireAfter)}% by the cutting patrol. The obstacle to the next assault is reduced until repaired.`);
    }
    if (r.obj === 'mg' && typeof mwDestroyGun === 'function') {
      const guns = typeof mwGuns === 'function' ? mwGuns(r.to) : [],
        idx = r.bomb?.index ?? Math.max(0, guns.findIndex(g => !g.mgDestroyed));
      mwDestroyGun(r.to, idx, true, 'observed night-raid bombing');
      const rec = raidRecord(r);
      rec.effects = rec.effects.filter(s => !s.startsWith('Enemy machine gun disabled'));
      rec.effects.push('A grenade destroyed the observed machine-gun emplacement. That gun is silent until rebuilt; other enemy guns may remain.');
    }
  });
  write_raidStep(function (dt) {
    const r = G.raid;
    if (!r) return;
    const record = raidRecord(r);
    if (r.bomb && !r.bomb.exploded && G.seconds - r.bomb.at >= RAID_TASK_TIMING.grenadeFlight + RAID_TASK_TIMING.grenadeFuse) {
      mwRaidBombBurst(r);
      completeRaid(r);
    }
    r.ids = r.ids.filter(id => {
      const s = byId(id);
      return s?.alive && !s.wounded && s.role === 'raid';
    });
    if (!r.ids.length) {
      if (r.bomb && !r.bomb.exploded) return;
      finishRaid(r, 'No fit raider remains');
      return;
    }
    r.frozen = mwRaidGrounded(r);
    if (r.from > G.F || r.to !== r.from + 1) {
      r.reason = 'The front changed during the patrol';
      r.phase = 'back';
      r.fast = true;
      r.frozen = false;
    }
    const lit = r.ids.some(id => {
      const p = posOf(byId(id));
      return flareLightAt(p.x, p.y);
    });
    // Being still sharply reduces exposure; a lit moving patrol is endangered, not instantly discovered.
    const gain = r.frozen ? lit ? .32 : .025 : (.15 * r.ids.length + (lit ? 8 : 0)) * (r.phase === 'work' && r.obj === 'mg' ? 1.2 : 1);
    r.alert = clamp((r.alert || 0) + gain * (isRain() ? .6 : 1) * (1 - .4 * (G.fog || 0)) * (inSmoke(raidX(r), 250) ? .4 : 1) * dt);
    if (!isNight() && !r.spotted) {
      r.alert = 100;
      r.reason = 'Caught by daybreak';
      record.dawnExposed = true;
      msg('First light exposes the raiding party. They must run for home; intelligence returns only with survivors.');
    }
    if (r.alert >= 100 && !r.spotted) {
      r.spotted = true;
      r.fast = true;
      r.frozen = false;
      msg(r.done ? 'The task is complete, but sentries discover the withdrawal. Its battlefield effect remains.' : 'Sentries discover the patrol before the task is finished. The men retreat under fire.');
      const chance = record.dawnExposed ? .45 : r.done ? .2 : .35;
      for (const id of r.ids.slice()) if (Math.random() < chance) {
        const s = byId(id);
        if (s) {
          const p = posOf(s);
          casualty(s, p.x, p.y, record.dawnExposed ? 'caught by first light on patrol' : 'when the raid was discovered');
        }
      }
      r.phase = 'back';
    }
    r.ids = r.ids.filter(id => {
      const s = byId(id);
      return s?.alive && !s.wounded && s.role === 'raid';
    });
    if (!r.ids.length) {
      finishRaid(r, 'The party was lost under fire');
      return;
    }
    if (r.bomb && !r.bomb.exploded && G.seconds - r.bomb.at >= RAID_TASK_TIMING.grenadeFlight + RAID_TASK_TIMING.grenadeFuse) {
      mwRaidBombBurst(r);
      completeRaid(r);
    }
    if (r.frozen && !r.fast) return;
    const speed = .86 / 40 * (isRain() ? .8 : 1);
    if (r.phase === 'out') {
      r.pos = Math.min(.86, r.pos + speed * dt);
      if (r.pos >= .86) {
        r.phase = 'work';
        r.noiseClock = 0;
        msg('The raiders reach their objective. Work begins; keep them down while a flare burns.');
      }
    } else if (r.phase === 'work') {
      r.work = (r.work || 0) + dt;
      if (r.obj === 'wire') {
        r.noiseRisk = mwRaidNoiseRisk();
        r.noiseClock = (r.noiseClock || 0) + dt;
        if (r.noiseClock >= 3.5) {
          r.noiseClock -= 3.5;
          if (Math.random() < r.noiseRisk) {
            r.alert = clamp(r.alert + 14);
            r.lastNoiseAt = G.seconds;
            msg('Wire cutters snap against a stake. Enemy sentries listen toward the noise.');
            if (Math.random() < .5 && !G.flare) launchVeryLight(false, raidX(r), 232);else mwRaidNoiseBurst(r);
          }
        }
      }
      if (r.work >= RAID_TASK_TIMING[r.obj]) {
        if (r.obj === 'mg') {
          if (!r.bomb) {
            mwRaidThrow(r);
            msg('A raider throws a grenade into the machine-gun emplacement.');
          }
        } else completeRaid(r);
      }
    } else if (r.phase === 'back') {
      r.pos = Math.max(0, r.pos - speed * (r.fast ? 3 : 1) * dt);
      if (r.pos <= 0) finishRaid(r, r.reason || 'returned');
    }
  });
  mwFinishNightRaid = finishRaid;
  write_finishRaid(function (r, reason) {
    const record = raidRecord(r),
      hasSurvivor = r.ids.some(id => byId(id)?.alive && !byId(id).wounded);
    if (r.obj === 'scout' && r.done && !hasSurvivor) {
      record.reports = [];
      record.effects = record.effects.filter(s => !s.startsWith('Scout observations'));
      record.effects.push('No scout survived the withdrawal to deliver the observations.');
    }
    if (r.obj === 'scout' && r.done && hasSurvivor) {
      G.intel = G.seconds + 900;
      if (r.scoutWarning) captainIntelligence(r.scoutWarning);
      captainNotes('Night-raid scout', record.reports);
      record.effects.push('Survivors delivered the observations to the Company Journal; recent scouting improves artillery aim for 900 seconds.');
    }
    mwFinishNightRaid(r, reason);
    mwRaidPointerDown = false;
  });
  // The flare's ground circle and swinging shadows already follow its descent; detection now accumulates in raidStep.
  write_flareStep(function (dt) {
    nightWatchInit();
    if (G.flare) {
      const f = G.flare;
      f.age += dt;
      f.lit = f.age >= 1.2 && f.age < 8.8;
      if (f.lit && G.raid && !G.raid.spotted && G.raid.ids.some(id => {
        const s = byId(id),
          p = s && posOf(s);
        return p && flareLightAt(p.x, p.y, f);
      })) {
        if (!G.raid.frozen && !f.friendlyWarned) {
          f.friendlyWarned = true;
          msg('The flare lights your moving patrol. Hold ' + bindingLabel('raidGround') + ' to stay flat while it passes.');
        } else if (G.raid.frozen && !f.groundedWarned) {
          f.groundedWarned = true;
          msg('Light sweeps over the grounded patrol. Staying still sharply lowers detection.');
        }
      }
      if (f.age >= 8.8) G.flare = null;
      return;
    }
    if (isNight() && (G.raid || G.rescues.length || G.eraid) && G.F < 5 && G.F >= 0) {
      G.nextFlare -= dt;
      if (G.nextFlare <= 0) {
        G.nextFlare = G.raid || G.rescues.length ? rnd(18, 32) : rnd(24, 45);
        launchVeryLight(!!G.eraid && !(G.raid || G.rescues.length), (XS[G.F] + XS[G.F + 1]) / 2 + rnd(-80, 80), rnd(180, 340));
      }
    }
  });
  mwEnemyRaidBomb = completeEnemyRaid;
  write_completeEnemyRaid(function (r) {
    if (r.done) return;
    if (r.obj === 'bomb' && !r.bomb) {
      mwRaidThrow(r, true);
      return;
    }
    if (r.obj === 'bomb' && G.seconds - r.bomb.at < RAID_TASK_TIMING.grenadeFlight + RAID_TASK_TIMING.grenadeFuse) return;
    const before = G.trenches[r.to]?.wire;
    if (r.bomb) mwRaidBombBurst(r);
    if (r.obj === 'bomb' && typeof mwWithGun === 'function') mwWithGun(r.to, r.bomb?.index || 0, () => mwEnemyRaidBomb(r));else mwEnemyRaidBomb(r);
    if (r.obj === 'wire' && typeof mwSyncWire === 'function') mwSyncWire(r.to);
    if (r.obj === 'bomb' && typeof mwDestroyGun === 'function') {
      mwDestroyGun(r.to, r.bomb?.index || 0, true, 'enemy night-raid bombing');
      enemyRaidRecord(r).effects.push('The bomb destroyed a machine-gun emplacement; trench works can rebuild it.');
    }
  });
  mwAdvanceEnemyPatrol = enemyRaidStep;
  write_enemyRaidStep(function (dt) {
    const r = G.eraid;
    if (r?.bomb && !r.bomb.exploded) {
      if (G.seconds - r.bomb.at >= RAID_TASK_TIMING.grenadeFlight + RAID_TASK_TIMING.grenadeFuse) completeEnemyRaid(r);else if (!r.ids.some(id => byId(id)?.alive)) return;
    }
    mwAdvanceEnemyPatrol(dt);
  });
  mwPatrolTroopSvg = troopSvg;
  write_troopSvg(function (s) {
    let html = mwPatrolTroopSvg(s);
    if (s.side === 0 && s.role === 'raid') html = html.replace('class="troop ', 'class="troop night-patrol ').replace('<g class="flipper">', '<g class="flipper" style="filter:brightness(.66) drop-shadow(1px 0 #c8c3a1) drop-shadow(-1px 0 #c8c3a1);opacity:.95">');
    return html;
  });
  mwPatrolFlareSvg = flareSvg;
  write_flareSvg(function () {
    return `<g class="patrol-light-layer" pointer-events="none">${mwPatrolFlareSvg()}${mwRaidGrenadeSvg()}</g>`;
  });
  mwPatrolUpdateScene = updateScene;
  mwPatrolLastPaint = 0;
  write_updateScene(function () {
    mwPatrolUpdateScene();
    const now = performance.now();
    if (now - mwPatrolLastPaint < 34) return;
    mwPatrolLastPaint = now;
    const layer = app.querySelector('.patrol-light-layer');
    if (layer) {
      const html = mwPatrolFlareSvg() + mwRaidGrenadeSvg();
      if (layer.dataset.liveArt !== html) {
        layer.innerHTML = html;
        layer.dataset.liveArt = html;
      }
    }
  });
  mwDrawPatrol = draw;
  write_draw(function () {
    mwDrawPatrol();
    mwUpdateRaidHud();
  });
  
  // A headquarters reconnaissance patrol leaves after dark and is due at the next first-light watch.
}
