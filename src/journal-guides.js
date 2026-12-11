import { battlefieldProject } from './battlefield-camera.js';
// journal guides. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { MW_SETTINGS_UI, bindingLabel } from './settings.js';
import { OFF_MAP, difficultyConfig, difficultyMoraleLoss } from './configuration.js';
import { byId, foodRecovery, inT, isolated, label, msg, pendingSupplyText, rationForecast, rationRate, soldierMorale, tn, write_msg } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { ncoEffect } from './casualties-and-rotation.js';
import { posOf } from './movement-and-work.js';
import { doAct, write_doAct } from './orders.js';
import { loop } from './simulation.js';
import { campaignDate } from './aiming-and-tour-end.js';
import { companyMarkup, write_companyMarkup } from './captain-intelligence.js';
import { draw, renderBattleApp, renderUiExtra, updateScene, write_draw, write_renderBattleApp, write_updateScene } from './scene-and-interface.js';
import { TUTORIAL_LESSONS } from './tutorial.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { companyOverviewMarkup, write_companyOverviewMarkup } from './company-journal.js';

export let mwGuideCompanyBase, mwGuideOverviewBase, mwGuideDoActBase, mwGuideDrawBase, mwGuideSceneBase, MW_TUTORIAL_POSITION_KEY, mwTutorialDrag, mwTutorialSaved, mwRationMsgBase, mwRationRenderBase;

// Captain's reference notes, stores ledger and temporary attention highlights.
export function mwRationNumber(value) {
  return Number(value || 0).toFixed(1);
}

export function mwLedgerDay() {
  if (!G) return null;
  G.rationLedger ||= [];
  let entry = G.rationLedger.find(e => e.day === G.dayCount);
  if (!entry) {
    entry = {
      day: G.dayCount,
      opening: G.sides[0].rations,
      sources: {},
      closing: G.sides[0].rations
    };
    G.rationLedger.push(entry);
  }
  return entry;
}

export function mwRationChange(amount, source = 'Other recorded stores change') {
  if (!G || !Number.isFinite(amount)) return 0;
  const p = G.sides[0],
    entry = mwLedgerDay(),
    before = p.rations;
  p.rations = Math.max(0, before + amount);
  const actual = p.rations - before;
  if (actual) {
    entry.sources[source] = (entry.sources[source] || 0) + actual;
    entry.closing = p.rations;
  }
  return actual;
}

export function mwRationLedgerMarkup() {
  mwLedgerDay();
  return '<section class="mw-ration-ledger"><h4>Daily ration ledger</h4><p>One decimal is used for all displayed ration figures. Changes are measured from stores actually received or spent. Consumption continues during fighting, when a calendar day lasts longer.</p>' + G.rationLedger.slice(-8).reverse().map(day => {
    const sources = Object.entries(day.sources),
      total = day.closing - day.opening,
      roundedTotal = Math.round(total * 10) / 10,
      roundedSources = sources.reduce((sum, [, amount]) => sum + Math.round(amount * 10) / 10, 0),
      rounding = Math.round((roundedTotal - roundedSources) * 10) / 10;
    const signed = n => (n < 0 ? '−' : '+') + mwRationNumber(Math.abs(n));
    return '<article><h5>Day ' + day.day + ' · ' + campaignDate(day.day).toLocaleDateString('en-GB', {
      weekday: 'short',
      day: 'numeric',
      month: 'short'
    }) + '</h5><p>Opening ' + mwRationNumber(day.opening) + ' · Closing ' + mwRationNumber(day.closing) + '</p><dl>' + sources.map(([name, amount]) => '<div><dt>' + tourEscape(name) + '</dt><dd>' + signed(amount) + '</dd></div>').join('') + (rounding ? '<div><dt>Display rounding</dt><dd>' + signed(rounding) + '</dd></div>' : '') + '<div class="mw-ledger-total"><dt>Total change</dt><dd>' + signed(total) + '</dd></div></dl></article>';
  }).join('') + '</section>';
}

export function mwMoraleGuideMarkup() {
  const d = difficultyConfig(),
    v = n => mwRationNumber(difficultyMoraleLoss(n));
  const live = [];
  for (let t = 0; t <= G.F; t++) {
    const men = inT(t, 0),
      fit = men.filter(s => !s.wounded),
      front = t === G.F,
      pressure = G.assault.some(Boolean) ? 1.6 : 1;
    const changes = men.map(s => {
      const frontDuty = s.role === 'assault' || s.t === G.F && !OFF_MAP.includes(s.role);
      return frontDuty ? -difficultyMoraleLoss(.03 * ([1, .65, .4][s.xp] ?? 1) * pressure * ncoEffect(s).drain) : s.t < G.F || s.role === 'hospital' ? .055 * foodRecovery() * (s.role === 'hospital' ? 1 : ncoEffect(s).rest) : 0;
    });
    const avg = men.length ? men.reduce((sum, s) => sum + soldierMorale(s), 0) / men.length : 0,
      delta = changes.length ? changes.reduce((a, b) => a + b, 0) / changes.length * 60 : 0;
    live.push('<article><h4>' + tn(t) + ' · ' + (men.length ? Math.round(avg) + '% average' : 'empty') + '</h4><p>' + men.length + ' men · ' + fit.filter(s => s.fat >= 70).length + ' exhausted. ' + (front ? 'Front duty: individual morale wears down; experience and a section NCO reduce that loss.' : 'Rear rest restores individual morale; hunger slows it.') + '</p><p>Current average rate: ' + (delta >= 0 ? '+' : '−') + mwRationNumber(Math.abs(delta)) + ' points per 60 simulation seconds' + (pressure > 1 && front ? ' · battle pressure ×1.6' : '') + '.' + (isolated(t) ? ' Rear route cut: isolation threatens company morale.' : '') + (G.trenches[t].water >= 30 ? ' Water slows rest and adds fatigue.' : '') + '</p></article>');
  }
  return '<h3>Morale reference · ' + tourEscape(d.label) + '</h3><p>Company morale controls battalion support and overall fighting strength. Each soldier also has his own morale. Losses marked below use the current difficulty multiplier ×' + d.moraleLoss + '.</p><table><thead><tr><th>Pressure</th><th>Actual effect</th></tr></thead><tbody>' + '<tr><td>Shell hits</td><td>−' + v(2) + ' company points on sound parapets, −' + v(4) + ' below 40% condition, to the shelling morale floor.</td></tr>' + '<tr><td>Casualties</td><td>Wounding: −' + v(1) + ' company point. Death: −' + v(2) + '; loss of a veteran NCO: −' + v(4) + '. Loss of the last section NCO also increases front-line wear.</td></tr>' + '<tr><td>Gas</td><td>Casualty penalties apply, with another −' + v(2) + ' for a gas death.</td></tr>' + '<tr><td>Hunger</td><td>Recovery slows immediately. After 240s, fatigue rises; after 480s, −' + v(2) + ' company points per 180s of continued hunger.</td></tr>' + '<tr><td>Rats</td><td>−' + v(1) + ' per 480s of an active infestation. Accepting losses costs 1 company point; scripted escalation may cost another 2.</td></tr>' + '<tr><td>Front-line duty</td><td>−' + v(1.8) + ' personal points per 60s for a recruit; ×0.65 for experienced men, ×0.4 for veterans. Battle pressure ×1.6; a nearby NCO reduces the drain.</td></tr>' + '<tr><td>Rain, mud, fatigue, sickness</td><td>Rain and water slow recovery and increase fatigue. Fatigue reduces fighting strength; there is no separate universal rain or fatigue morale deduction. Illness and campaign conversations apply the consequence stated in their report.</td></tr>' + '<tr><td>Isolation, lost trench, failed attack</td><td>Cut-off front: −' + v(1) + ' per 180s. Losing a trench: −' + v(12) + '. An attack failure causes casualty penalties; it has no extra fixed failure deduction.</td></tr>' + '<tr><td>Rest and rotation</td><td>Rear/hospital rest restores up to +3.3 personal points per 60s, scaled by meals and NCO support. Rotation enables rest; it grants no instant company bonus.</td></tr>' + '<tr><td>Good rations and mail</td><td>With food, no hunger and no enemy assault: +1 company point per 180s, up to 75. Post usually grants +1 every third day if the route is open.</td></tr>' + '<tr><td>Victory and raids</td><td>Capture: +10 company points. Repulse: +6, with the existing battle resolution bonus. Successful raid: +3 company points and +4 personal points to survivors. Ordered raids can also earn battalion commendation.</td></tr>' + '<tr><td>Trench improvements</td><td>Better protection reduces future casualties and shell damage. Upgrades do not grant a direct fixed morale bonus unless a weekly order rewards one. Conversation and weekly rewards are stated on the order.</td></tr></tbody></table>' + '<h4>Thresholds and consequences</h4><p>Company morale below 45 blocks reinforcement requests; at 0 the company mutinies. Personal morale below 20 blocks assault participation. Rifle hit chance and personal fighting strength use ×(0.35 + 0.65 × morale/100). Company morale also scales trench combat strength. Fatigue 35–69 reduces strength to 85%, and 70+ to 60%; shock multiplies it by 75%. Morale does not directly alter rifle reload or trench-work duration; gun crew fatigue/morale effects are shown in each gun’s orders.</p><h4>Live trench breakdown</h4><div class="mw-guide-sectors">' + live.join('') + '</div>';
}

export function mwRationsGuideMarkup() {
  const d = difficultyConfig(),
    rate = rationRate() * 960,
    p = G.sides[0];
  return '<h3>Rations reference · ' + tourEscape(d.label) + '</h3><p>On hand: <b>' + mwRationNumber(p.rations) + '</b> · ' + rationForecast() + '.</p><p>Every living company soldier, including wounded and men away on duties, draws food at a base rate of one ration per four men per quiet day, scaled by the current difficulty multiplier ×' + d.rationUse + '. Current company total: <b>' + mwRationNumber(rate) + ' per quiet day</b>. Battles slow the calendar clock while ration use continues. The game has no temperature-based extra consumption, so cold weather is not charged separately.</p><p>A requested wagon normally arrives at dawn two days after approval. ' + tourEscape(d.label) + ' scales battalion’s usual ration allowance by ×' + d.rationDelivery + '. You negotiate the final ration count at Officers. Signed allocations are not scaled again; events can still delay or reduce the manifest, and the calendar shows its current expected quantity and date. Rewards and reserve exchanges can also add food.</p><p>Active rats consume stores continuously; damp stores, scripted inspections and some conversations can spoil food. Trench works and reconnaissance spend the exact costs displayed before confirmation. Shelling and cut communication routes obstruct distribution and relief; they do not silently deduct an additional fixed amount of food. Rain slows recovery and can delay routes, without a separate universal food charge.</p><p>At zero rations, recovery falls to 65%. After 240s of hunger it falls to 50% and fatigue increases by 0.025/s; after 480s it falls to 35% and company morale loses ' + mwRationNumber(difficultyMoraleLoss(2)) + ' points per 180s. Once meals resume, accumulated hunger clears at half speed, so recovery takes time.</p><h4>Expected food deliveries</h4><p>' + pendingSupplyText() + '</p>' + mwRationLedgerMarkup();
}

export function mwGuidesMarkup() {
  if (!G.ui.companyGuide) return '';
  const type = G.ui.companyGuide;
  return '<section class="mw-company-guide" role="dialog" aria-label="Captain reference"><header><h2>Captain’s reference</h2><button data-act="mwGuideClose">' + bindingLabel('close') + '</button></header><nav><button data-act="mwGuide" data-arg="morale" aria-pressed="' + (type === 'morale') + '">Morale</button><button data-act="mwGuide" data-arg="rations" aria-pressed="' + (type === 'rations') + '">Rations & ledger</button></nav>' + (type === 'morale' ? mwMoraleGuideMarkup() : mwRationsGuideMarkup()) + '</section>';
}

export function mwGuideButtons() {
  return '<div class="overview-actions mw-guide-links"><button data-act="mwGuide" data-arg="morale">Morale guide</button><button data-act="mwGuide" data-arg="rations">Rations guide & daily ledger</button></div>';
}

export function mwAttentionKind(text) {
  if (/fatigue of 70|exhausted/i.test(text)) return 'exhausted';
  if (/fatigue of 35|tired/i.test(text)) return 'tired';
  if (/below 20|worn down/i.test(text)) return 'morale';
  if (/empty rifle|rifles.*empty/i.test(text)) return 'empty';
  if (/1–2 rounds|running low/i.test(text)) return 'low';
  if (/wound|recover/i.test(text)) return 'wounded';
  return '';
}

export function mwAttentionText(text, t) {
  const kind = mwAttentionKind(text);
  return kind ? '<button class="mw-attention-link" data-act="mwAttention" data-arg="' + (t ?? 'all') + ':' + kind + '" title="Find the men concerned; click again to cycle">' + tourEscape(text) + '</button>' : text;
}

export function mwAttentionMen(t, kind) {
  return G.men.filter(s => s.alive && s.side === 0 && (t === 'all' || s.t === Number(t)) && (kind === 'exhausted' ? !s.wounded && s.fat >= 70 : kind === 'tired' ? !s.wounded && s.fat >= 35 && s.fat < 70 : kind === 'morale' ? soldierMorale(s) < 20 : kind === 'empty' ? !s.wounded && s.role === 'line' && s.rounds <= 0 : kind === 'low' ? !s.wounded && s.role === 'line' && s.rounds > 0 && s.rounds <= 2 : kind === 'wounded' ? s.wounded : false));
}

export function mwFocusAttention(arg) {
  const [t, kind] = String(arg).split(':'),
    men = mwAttentionMen(t, kind);
  if (!men.length) {
    toast('Those men no longer need this attention.');
    return;
  }
  const previous = G.ui.attention,
    cycle = previous?.key === arg ? ((previous.cycle ?? -1) + 1) % men.length : -1;
  G.ui.attention = {
    key: arg,
    kind,
    t,
    ids: men.map(s => s.id),
    cycle,
    until: performance.now() + 6500
  };
  // Keep the journal open and paused, so the same warning can be clicked repeatedly.
  G.ui.companyGuide = null;
  draw();
  const state = G,
    expiry = G.ui.attention.until;
  setTimeout(() => {
    if (G === state && G.ui.attention?.until === expiry) draw();
  }, 6600);
}

export function mwAttentionMarkup() {
  const a = G.ui.attention;
  if (!a || performance.now() > a.until) return '';
  const men = a.ids.map(byId).filter(s => s?.alive),
    chosen = a.cycle >= 0 ? men[a.cycle] : null;
  return '<aside class="mw-attention-list" aria-live="polite"><b>' + tourEscape(chosen ? label(chosen) : men.length + ' men marked') + '</b><div>' + men.map(s => '<button data-act="mwAttentionOne" data-arg="' + s.id + '" class="' + (chosen?.id === s.id ? 'current' : '') + '">' + tourEscape(label(s)) + ' · ' + Math.round(soldierMorale(s)) + '% morale · ' + Math.round(s.fat) + ' fatigue</button>').join('') + '</div><button data-act="mwAttention" data-arg="' + a.key + '">Next soldier</button><button data-act="mwAttentionField">Show battlefield</button></aside>';
}

export function mwAttentionVisuals() {
  const a = G?.ui?.attention,
    active = a && performance.now() < a.until;
  document.querySelectorAll('.troop[data-id]').forEach(el => {
    const id = Number(el.dataset.id),
      highlight = active && a.ids.includes(id) && (a.cycle < 0 || a.ids[a.cycle] === id);
    el.classList.toggle('mw-needs-attention', !!highlight);
  });
  const svg = document.querySelector('svg.map');
  if (!svg) return;
  if (active && a.cycle >= 0) {
    const soldier = byId(a.ids[a.cycle]);
    if (soldier && soldier.t >= 0 && !OFF_MAP.includes(soldier.role)) {
      const world = posOf(soldier),
        p = battlefieldProject(world.x, world.y),
        box = svg.viewBox.baseVal,
        w = box.width,
        h = box.height;
      svg.setAttribute('viewBox', `${p.x - w / 2} ${p.y - h / 2} ${w} ${h}`);
    }
  }
}

export function mwJournalOpen() {
  if (G.ui.status) return;
  G.ui.journalPause = {
    running: !!G.running,
    speed: G.timeSpeed || 1
  };
  G.ui.status = true;
  G.ui.radial = null;
  if (G.running) {
    G.running = false;
    if (G.frameId) cancelAnimationFrame(G.frameId);
    G.frameId = null;
  }
  draw();
}

export function mwJournalClose(redraw = true) {
  const previous = G.ui.journalPause;
  G.ui.status = false;
  G.ui.companyGuide = null;
  delete G.ui.journalPause;
  if (previous) {
    G.timeSpeed = previous.speed;
    if (previous.running && !G.result) {
      G.running = true;
      G.lastFrame = performance.now();
      if (!G.frameId) G.frameId = requestAnimationFrame(loop);
    }
  }
  if (redraw) draw();
}

export function mwReadTutorialPosition() {
  try {
    const p = JSON.parse(localStorage.getItem(MW_TUTORIAL_POSITION_KEY));
    if (p && (['top-right', 'top-left', 'bottom-right', 'bottom-left'].includes(p.corner) || Number.isFinite(p.x) && Number.isFinite(p.y))) return p;
  } catch {}
  return {
    corner: 'top-right'
  };
}

export function mwSaveTutorialPosition() {
  try {
    localStorage.setItem(MW_TUTORIAL_POSITION_KEY, JSON.stringify(mwTutorialSaved));
  } catch {}
}

export function mwTutorialPosition() {
  const panel = document.querySelector('.tutorial-guide');
  if (!panel) return;
  panel.style.position = 'fixed';
  panel.style.transform = 'none';
  panel.style.right = 'auto';
  panel.style.bottom = 'auto';
  const bounds = panel.getBoundingClientRect(),
    margin = 12,
    maxX = Math.max(margin, innerWidth - bounds.width - margin),
    maxY = Math.max(margin, innerHeight - bounds.height - margin),
    p = mwTutorialSaved;
  let x = p.corner ? p.corner.endsWith('right') ? maxX : margin : Math.max(margin, Math.min(maxX, p.x));
  let y = p.corner ? p.corner.startsWith('bottom') ? maxY : margin : Math.max(margin, Math.min(maxY, p.y));
  panel.style.removeProperty('max-height');
  // Keep speed controls reachable during the lesson without changing the saved panel position.
  const watch = document.querySelector('.speed-menu');
  if (watch) {
    const w = watch.getBoundingClientRect();
    if (x < w.right && x + bounds.width > w.left && y < w.bottom && y + bounds.height > w.top) {
      if (w.left - bounds.width - margin >= margin) x = w.left - bounds.width - margin;else {
        y = w.bottom + margin;
        panel.style.setProperty('max-height', Math.max(100, innerHeight - y - margin) + 'px', 'important');
      }
    }
  }
  panel.style.left = x + 'px';
  panel.style.top = y + 'px';
  const toolbar = panel.querySelector('.tutorial-toolbar');
  if (toolbar && !toolbar.querySelector('.mw-tutorial-snap')) {
    toolbar.title = 'Drag this heading to move the lesson. Drop near a corner to snap.';
    const select = document.createElement('select');
    select.className = 'mw-tutorial-snap';
    select.setAttribute('aria-label', 'Tutorial panel corner');
    select.innerHTML = '<option value="">Free position</option>' + [['top-right', 'Top right'], ['top-left', 'Top left'], ['bottom-right', 'Bottom right'], ['bottom-left', 'Bottom left']].map(([value, label]) => '<option value="' + value + '">' + label + '</option>').join('');
    select.value = p.corner || '';
    select.addEventListener('change', () => {
      if (select.value) {
        mwTutorialSaved = {
          corner: select.value
        };
        mwSaveTutorialPosition();
        mwTutorialPosition();
      }
    });
    toolbar.appendChild(select);
  }
}

// Normalize ration figures at the common message and interface boundaries.
export function mwRationDisplayText(text) {
  return String(text).replace(/([+−-]?\d+(?:\.\d+)?)\s+(rations?\b)/g, (_, value, item) => {
    const sign = value.startsWith('−') ? '−' : value.startsWith('+') ? '+' : '';
    return sign + mwRationNumber(Number(value.replace('−', '-').replace('+', '')) * (sign === '−' ? -1 : 1)) + ' ' + item;
  });
}


export function install_journal_guides() {
  mwGuideCompanyBase = companyMarkup;
  write_companyMarkup(function () {
    const original = mwGuideCompanyBase();
    if (!original) return original;
    return original.replace('</header>', '</header>' + mwGuideButtons()).replace('</section></section>', '</section>' + mwRationLedgerMarkup() + '</section>');
  });
  mwGuideOverviewBase = companyOverviewMarkup;
  write_companyOverviewMarkup(function () {
    return mwGuideOverviewBase().replace('<h3>Friendly sector returns</h3>', mwGuideButtons() + '<h3>Friendly sector returns</h3>');
  });
  mwGuideDoActBase = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'status') {
      G.ui.status ? mwJournalClose() : mwJournalOpen();
      return;
    }
    if (action === 'mwGuide') {
      G.ui.companyGuide = arg === 'morale' ? 'morale' : 'rations';
      draw();
      return;
    }
    if (action === 'mwGuideClose') {
      G.ui.companyGuide = null;
      draw();
      return;
    }
    if (action === 'mwAttention') {
      mwFocusAttention(arg);
      return;
    }
    if (action === 'mwAttentionOne') {
      const a = G.ui.attention;
      if (a) {
        a.cycle = a.ids.indexOf(Number(arg));
        a.until = performance.now() + 6500;
        draw();
      }
      return;
    }
    if (action === 'mwAttentionField') {
      mwJournalClose(false);
      draw();
      return;
    }
    const wasOpen = G?.ui?.status;
    if (wasOpen && ['journalCommand', 'raidDebriefOpen'].includes(action)) mwJournalClose(false);
    mwGuideDoActBase(action, arg, event);
    if (wasOpen && !G.ui.status && G.ui.journalPause) mwJournalClose(false);
  });
  // Escape is normalized by the existing rebindable control handler before reaching here.
  window.addEventListener('keydown', event => {
    if (!G || MW_SETTINGS_UI.open) return;
    if (event.key === 'Escape' && G.ui.status) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (G.ui.companyGuide) {
        G.ui.companyGuide = null;
        draw();
      } else mwJournalClose();
    }
  }, true);
  mwGuideDrawBase = draw;
  write_draw(function () {
    if (G) mwLedgerDay();
    mwGuideDrawBase();
    if (!G) return;
    const guideMarkup = mwGuidesMarkup(),
      attentionMarkup = mwAttentionMarkup();
    if (guideMarkup) renderUiExtra('company-guides', guideMarkup);else app.querySelector('[data-ui-extra="company-guides"]')?.remove();
    if (attentionMarkup) renderUiExtra('company-attention', attentionMarkup);else app.querySelector('[data-ui-extra="company-attention"]')?.remove();
    mwTutorialPosition();
    mwAttentionVisuals();
  });
  mwGuideSceneBase = updateScene;
  write_updateScene(function () {
    mwGuideSceneBase();
    mwAttentionVisuals();
  });
  MW_TUTORIAL_POSITION_KEY = 'mud-and-wire.tutorial-position.v1';
  mwTutorialDrag = null;
  mwTutorialSaved = mwReadTutorialPosition();
  window.addEventListener('pointerdown', event => {
    const toolbar = event.target.closest?.('.tutorial-toolbar');
    if (!toolbar || event.target.closest('button,select')) return;
    const panel = toolbar.closest('.tutorial-guide'),
      b = panel.getBoundingClientRect();
    mwTutorialDrag = {
      id: event.pointerId,
      dx: event.clientX - b.left,
      dy: event.clientY - b.top
    };
    event.preventDefault();
    toolbar.setPointerCapture?.(event.pointerId);
  }, true);
  window.addEventListener('pointermove', event => {
    if (!mwTutorialDrag || event.pointerId !== mwTutorialDrag.id) return;
    mwTutorialSaved = {
      x: event.clientX - mwTutorialDrag.dx,
      y: event.clientY - mwTutorialDrag.dy
    };
    mwTutorialPosition();
  }, true);
  window.addEventListener('pointerup', event => {
    if (!mwTutorialDrag || event.pointerId !== mwTutorialDrag.id) return;
    mwTutorialDrag = null;
    const panel = document.querySelector('.tutorial-guide');
    if (panel) {
      const b = panel.getBoundingClientRect(),
        nearLeft = b.left < 36,
        nearRight = innerWidth - b.right < 36,
        nearTop = b.top < 36,
        nearBottom = innerHeight - b.bottom < 36;
      if ((nearLeft || nearRight) && (nearTop || nearBottom)) mwTutorialSaved = {
        corner: (nearBottom ? 'bottom' : 'top') + '-' + (nearRight ? 'right' : 'left')
      };
    }
    mwSaveTutorialPosition();
    mwTutorialPosition();
  }, true);
  window.addEventListener('resize', mwTutorialPosition);
  // Update only the lessons whose controls or timing changed in this update.
  for (const lesson of TUTORIAL_LESSONS) {
    if (lesson.id === 'journal') lesson.text += ' Opening the journal pauses the simulation. Close it to restore the previous speed; a game already paused stays paused. Use the Morale and Rations guides for rules and the daily stores ledger. Click a warning to mark the men who need attention.';
    if (lesson.id === 'time') lesson.text = lesson.text.replace('Company Command and the journal stay live.', 'Company Command stays live; the Company Journal pauses the simulation and restores the previous speed when closed.');
    if (lesson.id === 'routes') lesson.text = lesson.text.replace('Damaged connections slow travel; cut connections block transfers and interrupt supply access.', 'Top and bottom connections have independent damage. Men, supplies and wounded use whichever route is open; if both are cut, transfers stop until one is repaired.');
  }
  // Normalize ration figures at the common message and interface boundaries.
  mwRationMsgBase = msg;
  write_msg(function (text) {
    mwRationMsgBase(mwRationDisplayText(text));
  });
  mwRationRenderBase = renderBattleApp;
  write_renderBattleApp(function (markup) {
    return mwRationRenderBase(mwRationDisplayText(markup));
  });
  
  // Combat extension: individual emplacements, physical wire sectors and shared artillery scatter.
}
