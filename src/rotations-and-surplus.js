// rotations and surplus. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { clamp } from './configuration.js';
import { byId, later, msg, tn } from './supplies-and-calendar.js';
import { playAttackWhistle, toast } from './lighting-and-lifecycle.js';
import { queueHospitalEvac, rotationMenuMarkup, startRotation } from './casualties-and-rotation.js';
import { placeInFriendlyTrench, settleFriendlyBillets, trenchXAt } from './movement-and-work.js';
import { doAct, sel, write_doAct } from './orders.js';
import { draw, renderUiExtra, write_draw } from './scene-and-interface.js';
import { mwRationChange } from './journal-guides.js';

export let drawBeforeRotation, actBeforeRotation, drawBeforeSurplus, doActBeforeSurplus;

// Initialization runs after all integrated systems have registered.

// Overflow billets: keep surplus men off the rear of the map and let the captain decide their use.
export function canCommitSurplus() {
  return !!G.tour && G.running && !G.result && G.F >= 0 && G.F < 5 && !G.attackPending && !G.assault.some(Boolean) && !G.raid && G.trenches[G.F].consol >= 100;
}

export function surplusMarkup() {
  const offer = G.surplusOffer;
  if (!offer) return '';
  const n = offer.ids.length;
  const survivors = offer.reason?.includes('survivors');
  const opening = survivors ? 'The assault party has returned, but there are no open billets for ' + n + ' survivors.' : 'Battalion has sent ' + n + ' men as support. The trenches are well manned and have no room for them.';
  const attackAvailable = !!G.tour && G.F < 5;
  const briefing = opening + ' We can send the men elsewhere and have stores issued to you.' + (attackAvailable ? ' Or commit them to a full assault. This may be the moment to strike the enemy where it hurts.' : '');
  const canAttack = canCommitSurplus();
  return `<section class="surplus-screen" role="dialog" aria-modal="true" aria-label="Officers’ support dispatch">
    <article class="surplus-card"><small>OFFICERS’ TENT · SUPPORT DISPATCH</small><h2>Message from the officers</h2>
    <p>${briefing}</p><div class="surplus-options">
    ${attackAvailable ? `<button data-act="surplusAttack" ${canAttack ? '' : 'disabled'}><b>Launch a full assault</b>
      <small>${canAttack ? `Commit all ${n} men against the ${tn(G.F + 1)}. The order will form at your forward trench.` : 'Available when the line is live, consolidated, and no other attack is underway.'}</small></button>` : ''}
    <button data-act="surplusTrade"><b>Send the men elsewhere · take the stores</b>
      <small>The reserve depot takes the surplus detail · company receives +${n} ration${n === 1 ? '' : 's'} and +${n * 2} munitions.</small></button>
    </div></article></section>`;
}


export function install_rotations_and_surplus() {
  drawBeforeRotation = draw;
  write_draw(function () {
    drawBeforeRotation();
    if (G?.ui.rotationMenu) renderUiExtra('rotation', rotationMenuMarkup());
  });
  actBeforeRotation = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'rotationMenu') {
      const selected = sel().t;
      G.ui.rotationFrom = clamp(selected >= 0 ? selected : G.ui.radial?.type === 'trench' ? G.ui.radial.arg : G.F, 0, G.F);
      G.ui.rotationTo = G.ui.rotationFrom > 0 ? G.ui.rotationFrom - 1 : G.ui.rotationFrom + 1;
      G.ui.rotationMenu = true;
      G.ui.radial = null;
      draw();
      return;
    }
    if (action === 'rotationLine') {
      const to = Number(arg);
      if (to >= 0 && to <= G.F && Math.abs(to - G.ui.rotationFrom) === 1) G.ui.rotationTo = to;
      draw();
      return;
    }
    if (action === 'rotationClose') {
      G.ui.rotationMenu = false;
      G.lastFrame = performance.now();
      draw();
      return;
    }
    if (action === 'rotationConfirm') {
      startRotation();
      return;
    }
    actBeforeRotation(action, arg, event);
  });
  window.addEventListener('keydown', event => {
    if (G?.ui.rotationMenu && event.key === 'Escape') {
      event.preventDefault();
      event.stopImmediatePropagation();
      doAct('rotationClose');
    }
  }, true);
  drawBeforeSurplus = draw;
  write_draw(function () {
    if (!G) return;
    settleFriendlyBillets();
    G.ui.surplusPanel = false;
    const blocked = G.result || G.ui.rotationMenu || G.ui.tourPanel || G.ui.briefing || G.ui.calendar || G.ui.status || G.ui.trenchMenu || G.ui.reconSetup || G.ui.deployment || G.ui.radial || G.ui.aiming || G.ui.watch || G.assault.some(Boolean) || G.raid || G.attackPending;
    let markup = '';
    if (G.surplusOffer && !blocked) {
      G.surplusOffer.ids = G.surplusOffer.ids.filter(id => {
        const soldier = byId(id);
        if (!soldier?.alive || soldier.role !== 'reserve') return false;
        if (soldier.wounded) {
          queueHospitalEvac(soldier);
          return false;
        }
        return !placeInFriendlyTrench(soldier, soldier.reserveOrigin ?? 0);
      });
      if (G.surplusOffer.ids.length) markup = surplusMarkup();else G.surplusOffer = null;
    }
    drawBeforeSurplus();
    if (markup) {
      renderUiExtra('surplus', markup);
      G.ui.surplusPanel = true;
    }
  });
  doActBeforeSurplus = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'surplusTrade') {
      if (!G.ui.surplusPanel) return;
      const ids = G.surplusOffer?.ids || [],
        n = ids.length;
      const redirected = new Set(ids);
      G.men = G.men.filter(s => !redirected.has(s.id));
      mwRationChange(n, 'Surplus reinforcement exchange');
      G.sides[0].ammo += n * 2;
      G.surplusOffer = null;
      G.ui.surplusPanel = false;
      msg(`The surplus detail returns to the depot. Stores issue ${n} ration${n === 1 ? '' : 's'} and ${n * 2} munitions in exchange.`);
      draw();
      return;
    }
    if (action === 'surplusAttack') {
      const offer = G.surplusOffer,
        ids = (offer?.ids || []).filter(id => {
          const s = byId(id);
          return s?.alive && s.role === 'reserve';
        });
      if (!G.ui.surplusPanel || !ids.length || !canCommitSurplus()) return;
      const from = G.F,
        to = from + 1,
        starts = {};
      for (let i = 0; i < ids.length; i++) {
        const s = byId(ids[i]);
        s.t = from;
        s.role = 'assaultAssembly';
        s.fixedSpot = null;
        s.rearWait = false;
        const y = 85 + i % 10 * 40;
        starts[ids[i]] = {
          x: trenchXAt(from, y) + 36,
          y
        };
      }
      G.surplusOffer = null;
      G.ui.surplusPanel = false;
      G.selection = [];
      G.attackStage = {
        ids: ids.slice(),
        starts,
        from,
        age: 0,
        dur: 1.8
      };
      G.attackPending = true;
      G.timeSpeed = 1;
      playAttackWhistle();
      later(2.2, 'assault', {
        ids,
        from,
        to
      });
      msg(`${ids.length} surplus men report to the ${tn(from)} and form for an assault on the ${tn(to)}.`);
      toast('Reserve assault forming at the parapet');
      draw();
      return;
    }
    doActBeforeSurplus(action, arg, event);
  });
  
  // Selection orders sit at the bottom of the battlefield and open details only on request.
}
