// enemy actions. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { XS, clamp, difficultyConfig, pick, rnd, shuffle } from './configuration.js';
import { mk } from './initial-state.js';
import { alive, byId, crewAll, fogHit, inT, isNight, isRain, linkState, mgActive, msg, tn } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { posOf, startMove } from './movement-and-work.js';
import { launch } from './assaults.js';
import { fireRifleRound } from './simulation.js';
import { machineGunMuzzle } from './aiming-and-tour-end.js';
import { regionalPressure } from './company-events.js';
import { mwPrepareShell } from './emplacements-and-wire.js';
import { mwGunCanSee, mwVisionGunFired } from './soldier-vision.js';

export let raidX;

// ---------- enemy gas and enemy night raids ----------
export function enemyGasCheck(step) {
  const A = G.ai;
  A.gasCool = (A.gasCool ?? 1800) - step;
  if (A.gasCool > 0 || G.dayCount < 3 || G.wind !== -1 || isRain() || G.F < 0 || G.assault.some(Boolean) || G.attackPending) return;
  if (Math.random() >= .002 * step) return;
  A.gasCool = rnd(1800, 2700);
  const t = G.F,
    y = rnd(150, 370);
  G.shells.push(mwPrepareShell({
    x: 1000,
    y,
    ty: y,
    tx: XS[t] + rnd(15, 45),
    side: 1,
    kind: 'ground',
    idx: t,
    gas: true
  }));
  G.timeSpeed = 1;
  msg(`Gas shells! The enemy is firing gas onto your ${tn(t)} with the wind behind it. Masks are ${Math.round(G.sides[0].gasMasks)}% serviceable; men may need to clear the trenches it drifts through.`);
  toast('GAS ALARM · masks on');
}

export function enemyRaidCheck(step) {
  const A = G.ai,
    ft = G.F + 1;
  A.raidCool = (A.raidCool ?? 1200) - step * regionalPressure();
  if (G.eraid || A.raidCool > 0 || !isNight() || A.phase !== 'wait' || G.assault.some(Boolean) || G.attackPending || G.raid || G.F < 0 || ft > 5) return;
  if (Math.random() >= .0015 * step * ((G.fog || 0) > .3 ? 2 : 1)) return;
  const pool = inT(ft, 1).filter(s => s.role === 'line' && !s.wounded);
  if (pool.length < 4) return;
  const ids = shuffle(pool).slice(0, Math.min(3, pool.length - 2)).map(s => s.id),
    slot = {};
  ids.forEach((id, i) => {
    slot[id] = i;
    const s = byId(id);
    s.role = 'raid';
    s.job = null;
  });
  G.eraid = {
    ids,
    slot,
    obj: pick(['wire', 'bomb', 'snatch']),
    from: ft,
    to: G.F,
    pos: 0,
    phase: 'out',
    work: 0,
    spotted: false,
    done: false,
    n: ids.length
  };
  A.raidCool = rnd(1800, 2700);
}

export function spotEnemyRaid(raid) {
  if (raid.spotted) return;
  raid.spotted = true;
  raid.phase = 'back';
  G.timeSpeed = 1;
  const t = raid.to,
    trench = G.trenches[t];
  const riflemen = inT(t, 0).filter(s => !s.wounded && s.role === 'line' && s.rounds > 0);
  const targets = raid.ids.map(byId).filter(s => s?.alive);
  const gunTargets = targets.filter(target => mwGunCanSee(t, 0, target));
  const gunReady = mgActive(t) && trench.mgClock <= 0 && gunTargets.length > 0;
  const response = riflemen.length && gunReady ? ' Rifles and the machine gun open fire.' : gunReady ? ' The machine gun opens fire.' : riflemen.length ? ' Rifles open fire.' : ' No loaded weapons are ready.';
  msg(`Sentries in your ${tn(t)} spot enemy raiders${raid.done ? ' slipping away' : ' at the wire'}.${response}`);
  toast('Enemy raiders spotted');
  G.sides[0].morale = clamp(G.sides[0].morale + 2);
  if (!G.flare) G.flare = {
    age: 1.25,
    lit: true,
    ours: true,
    checked: true,
    x: raidX(raid),
    y: rnd(200, 320)
  };
  targets.forEach((target, i) => {
    const shooter = riflemen[i];
    if (shooter) fireRifleRound(shooter, target);
  });
  if (gunReady) {
    trench.mgAmmo -= 5;
    mwVisionGunFired(t, 0);
    trench.mgClock = 4;
    const muzzle = machineGunMuzzle(t),
      target = pick(gunTargets),
      point = posOf(target);
    const dx = point.x - muzzle.x,
      dy = point.y - muzzle.y,
      length = Math.hypot(dx, dy) || 1;
    G.bullets.push({
      x: muzzle.x,
      y: muzzle.y,
      tx: point.x,
      ty: point.y,
      vx: dx / length * 1300,
      vy: dy / length * 1300,
      ux: dx / length,
      uy: dy / length,
      id: target.id,
      side: 0,
      machineGun: true,
      originX: muzzle.x,
      originY: muzzle.y,
      visionValidated: true,
      hit: Math.random() < .45 * fogHit()
    });
  }
}

// ---------- enemy ----------
export function ai(step) {
  const A = G.ai,
    e = G.sides[1],
    ft = G.F + 1;
  if (G.F < 0 || ft > 5) return;
  enemyGasCheck(step);
  enemyRaidCheck(step);
  A.shuffle -= step;
  if (A.shuffle <= 0) {
    A.shuffle = 45;
    for (let t = ft; t <= 5; t++) {
      const here = inT(t, 1);
      if (!crewAll(t).length && here.length > 1) {
        const c = here.find(s => s.role === 'line');
        if (c) c.role = 'mg';
      }
    }
    for (let t = ft; t < 5; t++) {
      const here = inT(t, 1).filter(s => s.role === 'line').length,
        want = t === ft ? difficultyConfig().enemyFrontTarget : 3,
        back = inT(t + 1, 1).filter(s => s.role === 'line');
      if (here < want && back.length > (t + 1 === 5 ? 0 : 1) && linkState(t) !== 'cut' && !G.moves.some(m => m.side === 1 && m.to === t)) startMove(back.slice(0, Math.min(2, want - here)).map(s => s.id), t + 1, t, 1);
    }
  }
  A.reinf -= step;
  if (A.reinf <= 0) {
    A.reinf = rnd(600, 900);
    if (e.reserve > 0 && alive(1).length < 18) {
      const n = Math.min(3, e.reserve);
      e.reserve -= n;
      for (let i = 0; i < n; i++) mk(1, 5);
    }
  }
  if (G.assault[1]) return;
  A.timer -= step * (A.phase === 'wait' ? difficultyConfig().enemyRate : 1);
  const ready = inT(ft, 1).filter(s => s.role === 'line' && !s.wounded);
  if (A.phase === 'wait' && (G.fog || 0) > .5 && A.timer > 6 && A.timer < 720 * difficultyConfig().enemyRate && ready.length >= 4 && !G.assault[0] && !G.attackPending && !G.eraid) A.timer = 6;
  if (A.phase === 'wait' && A.timer <= 6) {
    if (ready.length < difficultyConfig().enemyMin || G.assault[0] || G.attackPending || G.eraid) {
      A.timer = 180;
      return;
    }
    A.phase = 'warned';
    A.timer = G.trenches[G.F].op ? 55 : 35;
    G.shells.push(mwPrepareShell({
      x: 1000,
      y: 240,
      tx: XS[G.F],
      side: 1,
      kind: 'trench',
      idx: G.F
    }));
  } else if (A.phase === 'warned' && A.timer <= 0) {
    if (G.assault[0] || G.attackPending) {
      A.timer = 90;
      return;
    }
    if (ready.length < difficultyConfig().enemyMin) {
      A.phase = 'wait';
      A.timer = 240;
      if (G.captainKnowledge?.reports.some(report => G.dayCount <= report.expiresDay)) msg('The reported enemy preparations have not resulted in an assault this watch.');
      return;
    }
    const n = Math.max(difficultyConfig().enemyMin, Math.ceil(ready.length * difficultyConfig().enemyShare));
    launch(1, ready.slice(0, n).map(s => s.id));
  }
}

// ---------- simulation ----------

export function write_spotEnemyRaid(value) { return spotEnemyRaid = value; }

export function install_enemy_actions() {
  raidX = r => XS[r.from] + (XS[r.to] - XS[r.from]) * r.pos;
}
