// tutorial. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { MW_CONTROL_DEFS, bindingLabel } from './settings.js';
import { NEW_GAME_OPTIONS, normalizeGameOptions, startNewGame } from './configuration.js';
import { init } from './initial-state.js';
import { byId, inT, msg } from './supplies-and-calendar.js';
import { start } from './lighting-and-lifecycle.js';
import { wound } from './casualties-and-rotation.js';
import { posOf } from './movement-and-work.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { cannonAt, write_cannonAt } from './aiming-and-tour-end.js';
import { draw, renderUiExtra, write_draw } from './scene-and-interface.js';
import { tourEscape, tourPlate } from './scripted-campaign-and-saves.js';

export let tutorial, TUTORIAL_LESSONS, TUTORIAL_CAPTAIN, tutorialDrawBase, tutorialActBase, tutorialCannonBase, tutorialTickBase;

export function tutorialCaptainMarkup(lesson, done) {
  const speech = TUTORIAL_CAPTAIN[lesson.id];
  if (!speech) return '';
  const asked = tutorial.captainQuestion === lesson.id;
  return `<section class="tutorial-captain" aria-label="Captain Mercer’s guidance"><div class="tutorial-captain-dialogue">${tourPlate(23, 'captain')}<div><small>YOUR SECTOR GUIDE</small><b>Capt. Arthur Mercer</b><blockquote>“${tutorialCopy(speech.line)}”</blockquote></div></div><button class="tutorial-question" data-act="tutorialAsk" aria-expanded="${asked}" aria-controls="tutorial-captain-answer">${tourEscape(speech.question)}</button>${asked ? `<p class="tutorial-captain-answer" id="tutorial-captain-answer"><b>Mercer:</b> ${tutorialCopy(speech.answer)}</p>` : ''}${done && speech.feedback ? `<p class="tutorial-captain-feedback"><b>Mercer:</b> ${tutorialCopy(speech.feedback)}</p>` : ''}</section>`;
}

export function tutorialCopy(text) {
  return tourEscape(text).replace(/\{(\w+)\}/g, (token, control) => Object.hasOwn(MW_CONTROL_DEFS, control) ? `<kbd data-tutorial-control="${control}">${tourEscape(bindingLabel(control))}</kbd>` : token);
}

export function tutorialClosePanels() {
  G.selection = [];
  Object.assign(G.ui, {
    radial: null,
    ordersTab: null,
    aiming: '',
    pointer: null,
    status: false,
    calendar: false,
    watch: false,
    briefing: false,
    briefingPending: false,
    trenchMenu: false,
    reconSetup: false,
    deployment: false,
    rotationMenu: false,
    tourPanel: false
  });
}

export function tutorialStart() {
  const returnOptions = normalizeGameOptions(G || NEW_GAME_OPTIONS);
  if (G?.frameId) cancelAnimationFrame(G.frameId);
  if (G) G.running = false;
  init({
    mode: 'classic',
    difficulty: 'line'
  });
  tutorial = {
    step: 0,
    returnOptions
  };
  G.seconds = .001;
  tutorialClosePanels();
  start();
}

export function tutorialFinish() {
  const options = tutorial?.returnOptions || NEW_GAME_OPTIONS;
  if (G?.frameId) cancelAnimationFrame(G.frameId);
  G.running = false;
  tutorial = null;
  startNewGame(options.mode, options.difficulty);
}

export function tutorialNext() {
  if (tutorial.step >= TUTORIAL_LESSONS.length - 1) {
    tutorialFinish();
    return;
  }
  tutorialClosePanels();
  G.timeSpeed = 1;
  tutorial.step++;
  tutorial.compact = false;
  TUTORIAL_LESSONS[tutorial.step].setup?.();
  draw();
}

export function tutorialObserve() {
  if (!tutorial) return;
  const t = tutorial,
    lesson = TUTORIAL_LESSONS[t.step];
  if (G.selection.length >= 2) t.group = true;
  if (G.ui.status) {
    t.journal = true;
    if (lesson.id === 'hospital') t.careRead = true;
  }
  if (G.ui.rotationMenu || G.ui.deployment) t.reliefRead = true;
  if (G.ui.calendar) t.calendar = true;
  if (G.ui.watch) t.watch = true;
  if (G.timeSpeed === 2) t.speed = true;
  if (!G.running) t.paused = true;else if (t.paused) t.resumed = true;
  if (G.trenches.some(trench => trench.project)) t.works = true;
  if (t.moveIds?.some(id => {
    const soldier = byId(id);
    return soldier?.alive && soldier.role === 'line' && soldier.t === t.moveTo;
  })) t.moved = true;
  if (G.attackPending || G.assault[0]) t.assault = true;
}

export function tutorialMarkup() {
  if (!tutorial) return '';
  const t = tutorial,
    l = TUTORIAL_LESSONS[t.step],
    done = l.done();
  return '<aside class="tutorial-guide" data-ui-view="' + l.id + '" role="region" aria-label="Battlefield tutorial"><div class="tutorial-toolbar"><b>FIELD INDUCTION · ' + (t.step + 1) + ' / ' + TUTORIAL_LESSONS.length + '</b><button data-act="tutorialFold">' + (t.compact ? 'Show lesson' : 'Hide lesson') + '</button><button data-act="tutorialSkip">Skip tutorial</button></div>' + (t.compact ? '' : '<h2>' + l.title + '</h2>' + tutorialCaptainMarkup(l, done) + (G.running ? '' : '<p class="tutorial-task">' + tutorialCopy('Paused · use Resume at the top right or {pause} to try battlefield actions.') + '</p>') + '<p>' + tutorialCopy(l.text) + '</p><p class="tutorial-task">' + (done ? '✓ ' : '') + tutorialCopy(l.goal) + '</p><div class="tutorial-actions">' + (l.enemyPractice ? '<button data-act="tutorialEnemy" ' + (G.assault.some(Boolean) || G.attackPending || t.enemyDemo ? 'disabled' : '') + '>Practice enemy attack</button>' : '') + '<button data-act="tutorialNext">' + (l.final ? 'Finish · Begin campaign' : done ? 'Next lesson' : 'Continue without practice') + '</button></div><small>Practice uses a separate company. Finish or skip to start with normal campaign stocks and soldiers.</small>') + '</aside>';
}

export function write_tutorial(value) { return tutorial = value; }

export function install_tutorial() {
  tutorial = null;
  TUTORIAL_LESSONS = [{
    id: "company",
    title: "Your company",
    text: "Your job is to keep the company supplied, rested and able to hold its trenches. Your three starting lines are on the left; the enemy is across the wire. Click one soldier, then hold {multiSelect} and click another to select a group. Selection costs nothing.",
    goal: "Select at least two soldiers with {multiSelect}.",
    done: () => tutorial.group
  }, {
    id: "lines",
    title: "Select a trench",
    text: "Click a friendly flag to select the available riflemen in that line. From left to right, your starting positions are the supply line, second line and front line. The flags show ownership and flap with the wind. Their colours change with accessibility settings. Gunners and wounded men are excluded from flag selection.",
    goal: "Click a friendly trench flag.",
    done: () => tutorial.flag
  }, {
    id: "movement",
    title: "Move through the trenches",
    text: "Select a rifleman in the leftmost trench. Choose Move in the bottom orders panel, then click the highlighted adjacent trench or choose its name. Men walk through the communication trench. Each line holds ten men: groups are reduced to the available places, and a full destination blocks ordinary movement. Use Rotate to exchange men between full lines.",
    goal: "Send a soldier to an adjacent line and wait for him to arrive.",
    done: () => tutorial.moved
  }, {
    id: "routes",
    title: "Keep the routes open",
    text: "Damaged connections slow travel; cut connections block transfers and interrupt supply access. Select available riflemen on either side, open More, and choose Repair rear connection or Repair forward connection. They stop firing while they dig. After a capture, consolidation gradually builds the sap across no-man’s-land. Wire stays across the planned route until the sap is built.",
    goal: "Read the route rules, then continue.",
    done: () => true
  }, {
    id: "journal",
    title: "Company Journal",
    text: "Press {journal} for the Company Journal. Its Company Overview shows morale, strength, rations, ammunition, masks, wounded men and urgent sector problems. There is no permanent morale display on the battlefield. Front-line duty drains individual morale; experienced soldiers and nearby NCOs endure it better. Fatigue weakens fighting strength. Check each line, then rotate worn men to the rear.",
    goal: "Open the journal with {journal}; press it again to close.",
    done: () => tutorial.journal
  }, {
    id: "relief",
    title: "Relieve the front line",
    text: "Select a soldier or friendly flag, then choose Rotate. The relief plan exchanges available riflemen with men in an adjacent line who carry ten rounds, have at least 40 morale and fatigue below 70. It can swap men even when both lines are full; unmatched men remain. Press {deployment} for Troop Deployment: choosing a formation automatically moves fit men toward its percentage shares. Opening either plan spends nothing.",
    goal: "Open Rotate or Troop Deployment to inspect a plan. Confirming movement is optional.",
    done: () => tutorial.reliefRead
  }, {
    id: "calendar",
    title: "Company Command and calendar",
    text: "Press {calendar} for Company Command with Calendar selected. Choose Trench work, Deployment, Calendar or Reconnaissance on the left; read and scroll their contents on the right. The journal and game-speed controls stay separate. Monday orders list requirements, deadlines and rewards. Calendar entries give current expected dates for deliveries and patrol returns. Reports explain changed dates. Weather forecasts cover only the next two days and may be wrong. Enemy plans appear only as sourced intelligence, with uncertain timing. Wind is read from battlefield flags.",
    goal: "Open Calendar with {calendar}; use {close} to return to the battlefield.",
    done: () => tutorial.calendar
  }, {
    id: "time",
    title: "Time, pause and settings",
    text: "Press {watch} for game speed and choose ×1, ×2, ×4 or ×8. The current day and time are shown in Company Command. Game speed also accelerates travel, work and pending orders; attacks return to ×1. Company Command and the journal stay live. Use the top-right Pause button or {pause} before reading. Dispatches and rotation planning hold the battlefield clock. Press {settings} for Settings, where you can rebind keys, adjust sound and choose colour accessibility options.",
    goal: "Open game speed, choose ×2, then pause and resume.",
    done: () => tutorial.watch && tutorial.speed && tutorial.paused && tutorial.resumed
  }, {
    id: "supplies",
    title: "Rations, rounds and requests",
    text: "Click Officers in the rear, choose Support, then Request supplies. Supplies and six-man reinforcement requests normally arrive at dawn two days later; reports can revise that date. Reinforcements need at least 45 company morale and six reserves. Riflemen carry ten rounds. Order empty men back to a safe rear stock, then send them forward yourself. Click a crate for stored, carried and machine-gun ammunition. Ration use rises with company size; the journal shows days remaining.",
    goal: "Submit a supply request through Officers → Support.",
    done: () => tutorial.supplyRequested
  }, {
    id: "hospital",
    title: "Care for the wounded",
    text: "A practice casualty has been added. Lightly wounded men walk to the Hospital; seriously wounded men need a bearer, who is unavailable while assigned. Patients disappear inside the tent during treatment. Recovery normally takes 90 seconds for a light wound or 180 for a serious one after admission; hunger slows it. Hospital → Recovery and the journal show travel and recovery countdowns. Men lying out need a selected front-line party: More → Stretcher party. Daylight rescue is dangerous.",
    goal: "Open the journal to inspect the practice casualty. You need not wait for recovery.",
    done: () => tutorial.careRead,
    setup: () => {
      const s = inT(0, 0).find(x => x.role === 'line' && !x.wounded);
      if (s) {
        const p = posOf(s);
        wound(s, p.x, p.y, 'in a practice incident', false);
      }
    }
  }, {
    id: "works",
    title: "Prepare the position",
    text: "Press {works} for Trench work. Choose a friendly line and inspect its condition, costs and crew requirement. Upgrade trench needs three available riflemen, eight work munitions and five rations, and takes 120 simulation seconds. Its button shows time remaining. Each level reduces shell damage by 12%. Repairs restore condition; drainage limits flooding; dugouts protect men. Captured trenches can be repaired after consolidation. Workers leave ordinary duty until the job ends.",
    goal: "Start one trench-work project. You may continue while the party works.",
    done: () => tutorial.works
  }, {
    id: "machinegun",
    title: "Use the machine guns",
    text: "Manned machine guns fire automatically when a crew is assigned, ammunition is available and the weapon is ready. Select fit riflemen in a trench and click an empty gun to man it. Use Rotate crew to relieve tired gunners. Each burst uses five rounds; guns can hit attackers in the open but cannot hit soldiers protected inside a trench.",
    goal: "Inspect a machine gun, or man an empty one.",
    done: () => tutorial.mg
  }, {
    id: "artillery",
    title: "Call the field guns",
    text: "Click Cannons, choose Shell, then click a suspected position. It uses one artillery shell, separate from rifle rounds, machine-gun belts and work munitions. Preparation normally takes four seconds and reload takes 20; disrupted rear routes add delay. A wagon automatically replenishes one shell every 180 seconds, up to twelve. The projectile leaves the gun and its impact is visible. A faint target circle shows possible scatter: darkness and poor weather widen it; returned scout reports improve aim. Artillery can harm hidden defenders, but you receive no confirmed kill count.",
    goal: "Order one shell. You may continue while the gun crew prepares it.",
    done: () => tutorial.shell
  }, {
    id: "gas",
    title: "Gas, smoke and bad weather",
    text: "Cannons also fire gas and smoke. Flags streaming toward your side mean the wind can bring gas back onto your men. Masks reduce risk but do not make anyone immune; check readiness in the journal. Hospital → Gas masks services them for two work munitions over 90 seconds, and supply requests bring filters. Smoke obscures firing lines. Rain brings overcast light, mud and flooding that slow travel and recovery. Drainage helps the trench cope.",
    goal: "Read the precautions. Firing gas during practice is optional.",
    done: () => true
  }, {
    id: "patrols",
    title: "Reconnaissance and night raids",
    text: "Officers → Recon opens a patrol plan: one soldier, two rations, and an expected return in three days. He is unavailable while away and may not return. Intelligence gives estimates, never visible hidden garrisons. After dark, select two to four fit men in the front line, then More → Night raid. Scout gathers reports; Cut their wire reduces real wire; Bomb the machine gun disables it temporarily. Use {raidGround} to halt or resume; Abort recalls the party.",
    goal: "Read the patrol options. No patrol or raid is required in training.",
    done: () => true
  }, {
    id: "routine",
    title: "Company reports and conversations",
    text: "Visit Officers → Reports for battalion orders and delivery updates. In a scripted campaign, press {dispatches} for dated dispatches, company conversations and the campaign save. Read the effect under each answer: a writing or rest detail removes its soldier from ordinary duty for 100 simulation seconds, then reduces fatigue by ten. Some replies only record information. Rat hunts spend two work munitions and take 120 seconds; ignoring an infestation continues to cost food and morale.",
    goal: "Read how reports and duty details affect readiness, then continue.",
    done: () => true
  }, {
    id: "assault",
    title: "Commit an assault",
    text: "Select fit riflemen in the front line, choose Assault, read the prospects, then Order assault. Assembly normally takes 8–14 seconds, longer with disrupted communications. Men use their carried rounds; empty rifles cannot shoot. To recall them early in the crossing, click the assault party and choose More → Recall assault. Reaching the enemy trench starts a visible fight; ownership changes only when fighting resolves. Only defenders in the contacted line become visible.",
    goal: "Optional: order an assault, or continue without spending men.",
    done: () => tutorial.assault
  }, {
    id: "holding",
    title: "Hold what you take",
    text: "Keep a captured line manned and supplied while it consolidates; another assault waits until consolidation finishes. Other enemy lines remain concealed. There is no automatic advance alert for an enemy assault: watch the approaches and keep loaded rifles, a manned gun and reserves ready. After dark, a Very light from the front-line orders or {flare} costs one work munition, has a 45-second cooldown and can expose either side’s raiders. Taking the final trench wins. Classic has no end date; the Scripted Campaign lasts 30 days.",
    goal: "Optional: start a practice enemy attack. Finish or skip to begin a fresh regular campaign.",
    done: () => true,
    final: true,
    enemyPractice: true
  }];
  TUTORIAL_CAPTAIN = {
    "company": {
      "line": "Your first command, then? Captain Mercer. I’ll show you the sector. You get the men, the mud and the paperwork; command has generously kept the dry office.",
      "question": "What should I learn first?",
      "answer": "Start with their names. Select a couple of riflemen. Every grand plan down here eventually becomes a job for particular tired men.",
      "feedback": "Good. Two men, two names. Battalion calls them manpower; try not to pick up the habit."
    },
    "lines": {
      "line": "Three lines: front, support and supply. The farther back you go, the better the tea is alleged to be. I am still investigating.",
      "question": "Which line am I responsible for?",
      "answer": "All of ours. The forward line takes the strain, but the men and stores behind it keep it alive. Click a friendly flag to inspect that line.",
      "feedback": "There you are. A flag selects the available riflemen, not every soul sheltering beneath it."
    },
    "movement": {
      "line": "Take the communication trench. A shortcut over the top saves a minute, which is a splendid bargain if you were not planning to use the rest of your life.",
      "question": "What if the next trench is full?",
      "answer": "An ordinary move needs an empty place. Rotate exchanges men between lines, even when both are full. The ones who cannot be matched stay put.",
      "feedback": "They have arrived. A runner with good boots beats a captain pointing furiously from a distance."
    },
    "routes": {
      "line": "That connection is our road, telephone and occasionally river. If it becomes all three at once, send a digging party.",
      "question": "Will they use the other connection?",
      "answer": "Yes. Top and bottom routes are separate. Men use an open route if there is one; two cut connections leave that crossing blocked until repaired."
    },
    "journal": {
      "line": "This is the Company Journal. It knows where the food went. The quartermaster has been trying to discredit it for weeks.",
      "question": "What am I looking for?",
      "answer": "Warnings first: hungry men, empty rifles, damaged masks and tired garrisons. The journal pauses the line while you read; closing it restores the previous speed.",
      "feedback": "Keep that habit. A company can look perfectly respectable from above while being one meal from an argument."
    },
    "relief": {
      "line": "A man left at the front indefinitely becomes part of the trench. We prefer to rotate him before the maps start including him.",
      "question": "Does a relief spend ammunition?",
      "answer": "Opening the plan costs nothing. A confirmed relief swaps suitable men along usable routes; the loaded, rested replacements still need time to walk.",
      "feedback": "That is the plan. Read who is going where before signing it; the men will notice if your relief looks suspiciously like more front-line duty."
    },
    "calendar": {
      "line": "Command sends everything in writing, so there is documentary evidence that the wagon was supposed to arrive on Tuesday.",
      "question": "Can I trust the dates?",
      "answer": "They are the current expected dates, not promises. Read the reports when a route is shelled or an order changes. Enemy plans only appear when we have intelligence.",
      "feedback": "Good. Check it each morning. Yesterday’s excellent plan may have met today’s damaged road."
    },
    "time": {
      "line": "You may hurry the clock. It will not make the men less tired. I have tried shouting at a watch; the watch remained entirely unhelpful.",
      "question": "Does speeding up make work finish sooner?",
      "answer": "In your time, yes: travel, repairs and pending orders all advance with the simulation. An attack returns the game to ×1. Pause when you need a proper look.",
      "feedback": "There. Time under control. If you discover how to do that outside training, tell me before you tell battalion."
    },
    "supplies": {
      "line": "The guns eat ammunition and the men eat rations. Send the wrong parcel to either and you will get a remarkably similar complaint.",
      "question": "Will support arrive straight away?",
      "answer": "No. Submit requests at Officers and check the expected dawn arrival in the calendar. Keep enough in hand to survive a delayed wagon.",
      "feedback": "Request sent. You have successfully ordered something you cannot eat yet. That is most of command work."
    },
    "hospital": {
      "line": "The hospital orderly has a cleaner floor than the colonel and considerably firmer views about who is allowed on it.",
      "question": "Who brings the wounded in?",
      "answer": "A lightly wounded man can walk. A seriously wounded man needs a bearer, who is then unavailable for other jobs. Treatment starts inside the tent after arrival.",
      "feedback": "You have found the casualty return. The recovery clock begins at the hospital, not when you first notice the wound."
    },
    "works": {
      "line": "A shovel is a defensive weapon with an unusually persuasive argument. The argument is six feet of earth between you and the shell.",
      "question": "Why do I need spare riflemen?",
      "answer": "The working party leaves ordinary duty, walks to the job and stays until it is done. Check the men, stores and time before ordering the work.",
      "feedback": "Working party detailed. Now leave someone to watch the parapet; the enemy rarely waits for our improvements to dry."
    },
    "machinegun": {
      "line": "That gun requires a gunner. An obvious detail, you would think. We once had an entire inspection devoted to discovering it.",
      "question": "Can I fire into the enemy trench?",
      "answer": "You may rake the parapet and suppress it, but protected occupants cannot be killed by machine-gun fire. Visible men in the open are a different matter.",
      "feedback": "Crew and ammunition noted. The gun will answer attacks on its own; rotate tired gunners when relief is ready."
    },
    "artillery": {
      "line": "Do not shell your own line. I managed it drunk one night, which is why I am showing you around today instead of being trusted with the guns.",
      "question": "How do I know what I hit?",
      "answer": "Watch where the shell lands. We can see the impact, but we cannot count concealed casualties from here. Check your own positions before choosing the aim point.",
      "feedback": "Order sent to the battery. We shall allow the gun crew to prepare it without a second captain leaning over their shoulders."
    },
    "gas": {
      "line": "I once had a man piss over the parapet to judge the wind. Use the flags; it produces the same report with considerably fewer complaints.",
      "question": "Will our masks make gas safe?",
      "answer": "Safer, never safe. Check the flags and mask readiness before using it. Gas drifts with the wind, including back across your own line."
    },
    "patrols": {
      "line": "Reconnaissance is finding out what the enemy is doing without letting him know you have taken an interest. The second part is often where the evening goes wrong.",
      "question": "Will a scout reveal every defender?",
      "answer": "No. He brings uncertain reports, if he comes back. Night raiders can cut real wire or destroy a gun, but light, movement and noise may give them away."
    },
    "routine": {
      "line": "Speak to the men. A captain who only appears to order an assault develops a remarkably unpopular silhouette.",
      "question": "Do conversations affect duty?",
      "answer": "Read the effect before answering. A letter or rest detail takes its man off ordinary duty for a time. Other replies only record information; not every conversation spends a resource."
    },
    "assault": {
      "line": "The whistle is easier to blow than to take back. Make certain you want the men out there before giving it the benefit of your lungs.",
      "question": "Can I call them back?",
      "answer": "Early in the crossing, select the assault party and use More → Recall assault. Reaching the enemy line starts a fight, not a change of flag. You can pass this lesson without risking men.",
      "feedback": "They are committed. Watch the crossing and the fight. A place reached is not yet a place held."
    },
    "holding": {
      "line": "Taking a trench earns congratulations. Holding it earns another list of jobs. If the congratulations arrive first, keep them dry; they may be useful for lighting the stove.",
      "question": "What do I do after a capture?",
      "answer": "Keep the captured line manned and supplied while it consolidates. The next enemy line stays hidden. Finish or skip this tour when you are ready; your regular company starts fresh."
    }
  };
  tutorialDrawBase = draw;
  write_draw(function () {
    tutorialObserve();
    if (tutorial) G.ui.briefing = false;
    tutorialDrawBase();
    document.body.classList.toggle('tutorial-active', !!tutorial);
    if (tutorial) {
      app.querySelector('.intro')?.remove();
      renderUiExtra('tutorial', tutorialMarkup());
    } else if (!G.seconds && !G.running && !G.result) {
      const startButton = app.querySelector('.intro [data-act="start"]');
      if (startButton) renderUiExtra('tutorial-start', '<button data-act="tutorialStart">Play Tutorial</button>', startButton.parentElement);
    }
  });
  tutorialActBase = doAct;
  write_doAct(function (a, arg, ev) {
    if (a === 'tutorialStart') {
      tutorialStart();
      return;
    }
    if (a === 'tutorialSkip') {
      tutorialFinish();
      return;
    }
    if (a === 'tutorialNext') {
      tutorialNext();
      return;
    }
    if (a === 'tutorialFold') {
      tutorial.compact = !tutorial.compact;
      draw();
      return;
    }
    if (a === 'tutorialAsk') {
      if (tutorial) {
        const id = TUTORIAL_LESSONS[tutorial.step].id;
        tutorial.captainQuestion = tutorial.captainQuestion === id ? null : id;
        draw();
      }
      return;
    }
    if (a === 'tutorialEnemy') {
      if (tutorial && !G.assault.some(Boolean) && !G.attackPending) {
        tutorial.enemyDemo = true;
        G.ai.phase = 'warned';
        G.ai.timer = G.trenches[G.F].op ? 55 : 35;
        G.timeSpeed = 1;
        msg('Training exercise started. Watch the approaches and keep the machine gun manned; regular assaults have no advance alert.');
        draw();
      }
      return;
    }
    const moveCount = G.moves.length,
      supplyCount = G.calendarEvents.filter(e => e.type === 'ammunition').length;
    tutorialActBase(a, arg, ev);
    if (tutorial) {
      if (a === 'supply' && G.calendarEvents.filter(e => e.type === 'ammunition').length > supplyCount) tutorial.supplyRequested = true;
      if (a === 'selT') tutorial.flag = true;
      if ((a === 'fwd' || a === 'back') && G.moves.length > moveCount) {
        const m = G.moves.at(-1);
        tutorial.moveIds = m.ids.slice();
        tutorial.moveTo = m.to;
      }
      draw();
    }
  });
  tutorialCannonBase = cannonAt;
  write_cannonAt(function (x, y, kind) {
    const stock = G.sides[0].shells;
    tutorialCannonBase(x, y, kind);
    if (tutorial && G.sides[0].shells < stock) {
      tutorial.shell = true;
      draw();
    }
  });
  tutorialTickBase = tick;
  write_tick(function (dt) {
    if (tutorial) {
      G.nextEvent = 1e9;
      G.nextShell = 1e9;
      G.nextHQOrder = 1e9;
      G.ai.reinf = 1e9;
      if (!tutorial.enemyDemo) G.ai.timer = 1e9;
    }
    tutorialTickBase(dt);
    tutorialObserve();
  });
  
  // Selecting a posture starts automatic redistribution through connected trench routes.
}
