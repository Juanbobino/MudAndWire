class_name TutorialGuide
extends PanelContainer
## Field training: a practice company with one lesson at a time, each finished
## by doing what it describes. Ports tutorial.js: the eighteen lessons, Captain
## Mercer's guidance with its question and answer, the practice casualty and
## the practice enemy attack. The panel is dragged by its top bar and snaps to
## a corner near the screen's edge; its place is remembered
## (journal-guides.js mwTutorialPosition).

signal finished
## Finish · Begin campaign: a fresh regular campaign.
signal campaign_requested

const LESSONS := [
	{"id": "company", "title": "Your company",
		"text": "Your job is to keep the company supplied, rested and able to hold its trenches. Your three starting lines are on the left; the enemy is across the wire. Click one soldier, then hold {multiSelect} and click another to select a group. Selection costs nothing.",
		"goal": "Select at least two soldiers with {multiSelect}.",
		"line": "Your first command, then? Captain Mercer. I’ll show you the sector. You get the men, the mud and the paperwork; command has generously kept the dry office.",
		"question": "What should I learn first?",
		"answer": "Start with their names. Select a couple of riflemen. Every grand plan down here eventually becomes a job for particular tired men.",
		"feedback": "Good. Two men, two names. Battalion calls them manpower; try not to pick up the habit."},
	{"id": "lines", "title": "Select a trench",
		"text": "Click a friendly flag to select the available riflemen in that line. From left to right, your starting positions are the supply line, second line and front line. The flags show ownership and flap with the wind. Their colours change with accessibility settings. Gunners and wounded men are excluded from flag selection.",
		"goal": "Click a friendly trench flag.",
		"line": "Three lines: front, support and supply. The farther back you go, the better the tea is alleged to be. I am still investigating.",
		"question": "Which line am I responsible for?",
		"answer": "All of ours. The forward line takes the strain, but the men and stores behind it keep it alive. Click a friendly flag to inspect that line.",
		"feedback": "There you are. A flag selects the available riflemen, not every soul sheltering beneath it."},
	{"id": "movement", "title": "Move through the trenches",
		"text": "Select a rifleman in the leftmost trench. Choose Move in the bottom orders panel, then click the highlighted adjacent trench or choose its name. Men walk through the communication trench. Each line holds ten men: groups are reduced to the available places, and a full destination blocks ordinary movement. Use Rotate to exchange men between full lines.",
		"goal": "Send a soldier to an adjacent line and wait for him to arrive.",
		"line": "Take the communication trench. A shortcut over the top saves a minute, which is a splendid bargain if you were not planning to use the rest of your life.",
		"question": "What if the next trench is full?",
		"answer": "An ordinary move needs an empty place. Rotate exchanges men between lines, even when both are full. The ones who cannot be matched stay put.",
		"feedback": "They have arrived. A runner with good boots beats a captain pointing furiously from a distance."},
	{"id": "routes", "title": "Keep the routes open",
		"text": "Top and bottom connections have independent damage. Men, supplies and wounded use whichever route is open; if both are cut, transfers stop until one is repaired. Select available riflemen on either side, open More, and choose Repair rear connection or Repair forward connection. They stop firing while they dig. After a capture, consolidation gradually builds the sap across no-man’s-land. Wire stays across the planned route until the sap is built.",
		"goal": "Read the route rules, then continue.",
		"line": "That connection is our road, telephone and occasionally river. If it becomes all three at once, send a digging party.",
		"question": "Will they use the other connection?",
		"answer": "Yes. Top and bottom routes are separate. Men use an open route if there is one; two cut connections leave that crossing blocked until repaired.",
		"feedback": ""},
	{"id": "journal", "title": "Company Journal",
		"text": "Press {journal} for the Company Journal. Its Company Overview shows morale, strength, rations, ammunition, masks, wounded men and urgent sector problems. There is no permanent morale display on the battlefield. Front-line duty drains individual morale; experienced soldiers and nearby NCOs endure it better. Fatigue weakens fighting strength. Check each line, then rotate worn men to the rear. Opening the journal pauses the simulation. Close it to restore the previous speed; a game already paused stays paused. Use the Morale and Rations guides for rules and the daily stores ledger. Click a warning to mark the men who need attention.",
		"goal": "Open the journal with {journal}; press it again to close.",
		"line": "This is the Company Journal. It knows where the food went. The quartermaster has been trying to discredit it for weeks.",
		"question": "What am I looking for?",
		"answer": "Warnings first: hungry men, empty rifles, damaged masks and tired garrisons. The journal pauses the line while you read; closing it restores the previous speed.",
		"feedback": "Keep that habit. A company can look perfectly respectable from above while being one meal from an argument."},
	{"id": "relief", "title": "Relieve the front line",
		"text": "Select a soldier or friendly flag, then choose Rotate. The panel says who goes back, who comes up and why anyone must stay. A replacement needs fatigue below 70 and at least 40 morale; he fills his pouches from the trench stock. If something is in the way, order it anyway: the relief waits and sets off by itself. It can swap men even when both lines are full. Press {deployment} for Troop Deployment: choosing a formation automatically moves fit men toward its percentage shares. Opening either plan spends nothing.",
		"goal": "Open Rotate or Troop Deployment to inspect a plan. Confirming movement is optional.",
		"line": "A man left at the front indefinitely becomes part of the trench. We prefer to rotate him before the maps start including him.",
		"question": "Does a relief spend ammunition?",
		"answer": "Opening the plan costs nothing. A confirmed relief swaps suitable men along usable routes; the loaded, rested replacements still need time to walk.",
		"feedback": "That is the plan. Read who is going where before signing it; the men will notice if your relief looks suspiciously like more front-line duty."},
	{"id": "calendar", "title": "Company Command and calendar",
		"text": "Press {calendar} for Company Command with Calendar selected. Choose Trench work, Deployment, Calendar or Reconnaissance on the left; read and scroll their contents on the right. The journal and game-speed controls stay separate. Monday orders list requirements, deadlines and rewards. Calendar entries give current expected dates for deliveries and patrol returns. Reports explain changed dates. Weather forecasts cover only the next two days and may be wrong. Enemy plans appear only as sourced intelligence, with uncertain timing. Wind is read from battlefield flags.",
		"goal": "Open Calendar with {calendar}; use {close} to return to the battlefield.",
		"line": "Command sends everything in writing, so there is documentary evidence that the wagon was supposed to arrive on Tuesday.",
		"question": "Can I trust the dates?",
		"answer": "They are the current expected dates, not promises. Read the reports when a route is shelled or an order changes. Enemy plans only appear when we have intelligence.",
		"feedback": "Good. Check it each morning. Yesterday’s excellent plan may have met today’s damaged road."},
	{"id": "time", "title": "Time, pause and settings",
		"text": "The controls at the top right hold the clock, run it and run it fast. Rest the pointer on the last to set how fast, from ×2 to ×8; {watch} switches it on and off. The slip at the top left gives the day and the hour. Game speed also accelerates travel, work and pending orders; attacks return to ×1. Company Command stays live; the Company Journal pauses the simulation and restores the previous speed when closed. Pause at the top right or with {pause} before reading. Dispatches and rotation planning hold the battlefield clock. Press {close} for the menu, or {settings}, to reach Settings, where you can rebind keys, adjust sound and choose colour accessibility options.",
		"goal": "Run the clock fast, then pause and resume.",
		"line": "You may hurry the clock. It will not make the men less tired. I have tried shouting at a watch; the watch remained entirely unhelpful.",
		"question": "Does speeding up make work finish sooner?",
		"answer": "In your time, yes: travel, repairs and pending orders all advance with the simulation. An attack returns the game to ×1. Pause when you need a proper look.",
		"feedback": "There. Time under control. If you discover how to do that outside training, tell me before you tell battalion."},
	{"id": "supplies", "title": "Rations, rounds and requests",
		"text": "Click Officers → Support to open the allocation conference. Choose rations and replacement soldiers, and optionally a standard ammunition and filter wagon. Send a proposal, then accept battalion’s offer to schedule it for dawn two days later. Countering may improve the allocation, but repeated demands cost trust and can leave you with nothing. Victories build High Command trust; confirmed deaths and lost trenches reduce it. Replacements still require 45 company morale and available battalion reserves. The agreed manifest and expected date appear in the calendar. Riflemen carry ten rounds; send empty men to a safe rear crate, then forward again yourself. Ration use rises with company size.",
		"goal": "Agree a food or stores allocation through Officers → Support.",
		"line": "The guns eat ammunition and the men eat rations. Send the wrong parcel to either and you will get a remarkably similar complaint.",
		"question": "Will support arrive straight away?",
		"answer": "Requests are negotiated, not guaranteed. Accept an offer before planning around it; an unsigned counteroffer is not a delivery. High trust and an honest shortage help. Do not argue away a wagon you actually need.",
		"feedback": "Allocation agreed. You have successfully ordered something you cannot eat yet. That is most of command work."},
	{"id": "hospital", "title": "Care for the wounded",
		"text": "A practice casualty has been added. Lightly wounded men walk to the Hospital; seriously wounded men need a bearer, who is unavailable while assigned. Patients disappear inside the tent during treatment. Recovery normally takes 90 seconds for a light wound or 180 for a serious one after admission; hunger slows it. Hospital → Recovery and the journal show travel and recovery countdowns. Men lying out need a selected front-line party: More → Stretcher party. Daylight rescue is dangerous.",
		"goal": "Open the journal to inspect the practice casualty. You need not wait for recovery.",
		"line": "The hospital orderly has a cleaner floor than the colonel and considerably firmer views about who is allowed on it.",
		"question": "Who brings the wounded in?",
		"answer": "A lightly wounded man can walk. A seriously wounded man needs a bearer, who is then unavailable for other jobs. Treatment starts inside the tent after arrival.",
		"feedback": "You have found the casualty return. The recovery clock begins at the hospital, not when you first notice the wound."},
	{"id": "works", "title": "Prepare the position",
		"text": "Press {works} for Trench work. Choose a friendly line and inspect its condition, costs and crew requirement. Upgrade trench needs three available riflemen, eight work munitions and five rations, and takes 120 simulation seconds. Its button shows time remaining. Each level reduces shell damage by 12%. Repairs restore condition; drainage limits flooding; dugouts protect men. Captured trenches can be repaired after consolidation. Workers leave ordinary duty until the job ends.",
		"goal": "Start one trench-work project. You may continue while the party works.",
		"line": "A shovel is a defensive weapon with an unusually persuasive argument. The argument is six feet of earth between you and the shell.",
		"question": "Why do I need spare riflemen?",
		"answer": "The working party leaves ordinary duty, walks to the job and stays until it is done. Check the men, stores and time before ordering the work.",
		"feedback": "Working party detailed. Now leave someone to watch the parapet; the enemy rarely waits for our improvements to dry."},
	{"id": "machinegun", "title": "Use the machine guns",
		"text": "Manned machine guns fire automatically when a crew is assigned, ammunition is available and the weapon is ready. Select fit riflemen in a trench and click an empty gun to man it. Use Rotate crew to relieve tired gunners. Each burst uses five rounds; guns can hit attackers in the open but cannot hit soldiers protected inside a trench.",
		"goal": "Inspect a machine gun, or man an empty one.",
		"line": "That gun requires a gunner. An obvious detail, you would think. We once had an entire inspection devoted to discovering it.",
		"question": "Can I fire into the enemy trench?",
		"answer": "You may rake the parapet and suppress it, but protected occupants cannot be killed by machine-gun fire. Visible men in the open are a different matter.",
		"feedback": "Crew and ammunition noted. The gun will answer attacks on its own; rotate tired gunners when relief is ready."},
	{"id": "artillery", "title": "Call the field guns",
		"text": "Click Cannons, choose Shell, then click a suspected position. It uses one artillery shell, separate from rifle rounds, machine-gun belts and work munitions. Preparation normally takes four seconds and reload takes 20; disrupted rear routes add delay. A wagon automatically replenishes one shell every 180 seconds, up to twelve. The projectile leaves the gun and its impact is visible. A faint target circle shows possible scatter: darkness and poor weather widen it; returned scout reports improve aim. Artillery can harm hidden defenders, but you receive no confirmed kill count.",
		"goal": "Order one shell. You may continue while the gun crew prepares it.",
		"line": "Do not shell your own line. I managed it drunk one night, which is why I am showing you around today instead of being trusted with the guns.",
		"question": "How do I know what I hit?",
		"answer": "Watch where the shell lands. We can see the impact, but we cannot count concealed casualties from here. Check your own positions before choosing the aim point.",
		"feedback": "Order sent to the battery. We shall allow the gun crew to prepare it without a second captain leaning over their shoulders."},
	{"id": "gas", "title": "Gas, smoke and bad weather",
		"text": "Cannons also fire gas and smoke. Flags streaming toward your side mean the wind can bring gas back onto your men. Masks reduce risk but do not make anyone immune; check readiness in the journal. Hospital → Gas masks services them for two work munitions over 90 seconds, and supply requests bring filters. Smoke obscures firing lines. Rain brings overcast light, mud and flooding that slow travel and recovery. Drainage helps the trench cope.",
		"goal": "Read the precautions. Firing gas during practice is optional.",
		"line": "I once had a man piss over the parapet to judge the wind. Use the flags; it produces the same report with considerably fewer complaints.",
		"question": "Will our masks make gas safe?",
		"answer": "Safer, never safe. Check the flags and mask readiness before using it. Gas drifts with the wind, including back across your own line.",
		"feedback": ""},
	{"id": "patrols", "title": "Reconnaissance and night raids",
		"text": "Officers → Recon accepts a one-soldier patrol order by day or night. Departure waits for a quiet night watch (19:00 onward); two rations are issued only when he leaves. A front-line scout first exchanges billets with a fit support rifleman, walking through usable communication trenches. Attacks postpone departure. Expected return is first light (06:00); he is unavailable only while away and may not return. Reports remain estimates. For a visible night raid, select two to four fit men in the front line, then More → Night raid. Scout gathers reports; Cut wire opens a lasting gap; Bomb the machine gun throws a grenade and destroys an emplacement. Hold {raidGround} to lie flat; release it to move or work. Flare light makes moving raiders easier to spot. Wire cutting takes 42 seconds and can make noise. Abort recalls the party; first light exposes raiders still outside.",
		"goal": "Read the patrol options. No patrol or raid is required in training.",
		"line": "Reconnaissance is finding out what the enemy is doing without letting him know you have taken an interest. The second part is often where the evening goes wrong.",
		"question": "Will a scout reveal every defender?",
		"answer": "No. He brings uncertain reports, if he comes back. Night raiders can cut real wire or destroy a gun, but light, movement and noise may give them away.",
		"feedback": ""},
	{"id": "routine", "title": "Company reports and conversations",
		"text": "Visit Officers → Reports for battalion orders and delivery updates. In a scripted campaign, press {dispatches} for dated dispatches, company conversations and the campaign save. Read the effect under each answer: a writing or rest detail removes its soldier from ordinary duty for 100 simulation seconds, then reduces fatigue by ten. Some replies only record information. Rat hunts spend two work munitions and take 120 seconds; ignoring an infestation continues to cost food and morale. Tired riflemen sleep in turns. Front-line sleep is brief and exposed; rear dugouts allow deeper rest. Click a dugout for its roster. An order to a sleeping man waits while he wakes and walks out; alerts interrupt sleep.",
		"goal": "Read how reports and duty details affect readiness, then continue.",
		"line": "Speak to the men. A captain who only appears to order an assault develops a remarkably unpopular silhouette.",
		"question": "Do conversations affect duty?",
		"answer": "Read the effect before answering. A letter or rest detail takes its man off ordinary duty for a time. Other replies only record information; not every conversation spends a resource.",
		"feedback": ""},
	{"id": "assault", "title": "Commit an assault",
		"text": "Select fit riflemen in the front line, choose Assault, read the prospects, pick a pace, then Order assault. A rush crosses fast and suits a thinly held trench; a cautious advance goes from cover to cover and suits a strongly held one; scouting tells you which you face. Assembly normally takes 8–14 seconds, longer with disrupted communications. Men use their carried rounds; empty rifles cannot shoot. To recall them early in the crossing, click the assault party and choose More → Recall assault. In the enemy trench the men pair off with the bayonet. A side runs once half the men it began with are down and it is outnumbered, or when nobody is left standing: the bar at the top counts both sides and shows where each breaks. Fresh, confident and experienced men win more of their fights, and shelling the trench first helps them. Only defenders in the contacted line become visible. Riflemen provide short supporting exchanges of fire; every shot spends a carried round, so prepare loaded relief before committing. Riflemen carry a few hand grenades. They throw automatically while closing on a trench or defending against a visible assault, when they judge their own side clear. A throw can still land short and harm friends. Grenades are issued only at a safe ammunition stock; order men back there yourself.",
		"goal": "Optional: order an assault, or continue without spending men.",
		"line": "The whistle is easier to blow than to take back. Make certain you want the men out there before giving it the benefit of your lungs.",
		"question": "Can I call them back?",
		"answer": "Early in the crossing, select the assault party and use More → Recall assault. Reaching the enemy line starts a fight, not a change of flag. You can pass this lesson without risking men.",
		"feedback": "They are committed. Watch the crossing and the fight. Put down half of them and outnumber the rest, and they will run."},
	{"id": "holding", "title": "Hold what you take",
		"text": "Keep a captured line manned and supplied while it consolidates; another assault waits until consolidation finishes. Other enemy lines remain concealed. There is no automatic advance alert for an enemy assault: watch the approaches and keep loaded rifles, a manned gun and reserves ready. After dark, a Very light from the front-line orders or {flare} costs one work munition, has a 45-second cooldown and can expose either side’s raiders. Taking the final trench wins. Classic has no end date; the Scripted Campaign lasts 30 days.",
		"goal": "Optional: start a practice enemy attack. Finish or skip to begin a fresh regular campaign.",
		"line": "Taking a trench earns congratulations. Holding it earns another list of jobs. If the congratulations arrive first, keep them dry; they may be useful for lighting the stove.",
		"question": "What do I do after a capture?",
		"answer": "Keep the captured line manned and supplied while it consolidates. The next enemy line stays hidden. Finish or skip this tour when you are ready; your regular company starts fresh.",
		"feedback": ""},
]
const FINAL := "holding"
const POSITION_PATH := "user://tutorial_position.cfg"

var active := false
var step := 0
var _seen := {}
var _asked := ""
var _counter: Label
var _content: VBoxContainer
var _fold: Button
var _bar: HBoxContainer
var _key := ""
var _drag = null
## Saved place: {"corner": "top-left"} or {"x":, "y":}.
var _place: Dictionary = {}
static var _plate: Texture2D


func _ready() -> void:
	custom_minimum_size = Vector2(430, 0)
	visible = false
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.13, 0.13, 0.1, 0.96), Color("#847959"), 4, 14.0, 12.0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	add_child(box)
	_bar = HBoxContainer.new()
	_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_bar.gui_input.connect(_bar_input)
	box.add_child(_bar)
	_counter = UiTheme.heading("", 11)
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter.mouse_filter = Control.MOUSE_FILTER_PASS
	_bar.add_child(_counter)
	_fold = Button.new()
	_fold.text = "Hide lesson"
	_fold.flat = true
	_fold.pressed.connect(func():
		_content.visible = not _content.visible
		_fold.text = "Hide lesson" if _content.visible else "Show lesson"
		reset_size()
		call_deferred("_position"))
	_bar.add_child(_fold)
	var skip := Button.new()
	skip.text = "Skip tutorial"
	skip.flat = true
	skip.pressed.connect(func():
		# tutorialFinish(): skipping also begins a fresh regular campaign.
		active = false
		visible = false
		campaign_requested.emit())
	_bar.add_child(skip)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 7)
	box.add_child(_content)
	_load_place()
	get_viewport().size_changed.connect(_position)


# ---------- lessons (tutorialStart, tutorialNext, tutorialObserve) ----------

## Ports tutorialStart(): a calm classic battle at normal difficulty.
func start() -> void:
	Game.new_game("classic", "line")
	Game.G.tutorial = true
	active = true
	step = 0
	_asked = ""
	_seen = {"paused": false, "resumed": false, "supply": _supply_count()}
	_quiet()
	visible = true
	_content.visible = true
	_fold.text = "Hide lesson"
	_key = ""
	_show()
	call_deferred("_position")


func stop() -> void:
	active = false
	visible = false
	finished.emit()


func lesson() -> Dictionary:
	return LESSONS[step]


## Ports tutorialNext().
func next() -> void:
	if lesson().id == FINAL:
		active = false
		visible = false
		campaign_requested.emit()
		return
	Game.set_selection([])
	Game.set_speed(0)
	step += 1
	_asked = ""
	_setup(lesson().id)
	_key = ""
	_show()


func _setup(id: String) -> void:
	match id:
		"hospital":
			# A practice casualty from the supply line.
			var men: Array = Game.in_t(0, 0).filter(func(s): return s.role == "line" and not s.wounded)
			if not men.is_empty():
				var p := Game.pos_of(men[0])
				Game.combat.wound(men[0], p.x, p.y, "in a practice incident")
		"supplies":
			_seen.supply = _supply_count()


## The battle stays quiet in training: no events, shells, orders or enemy
## assault until the practice attack is asked for.
func _quiet() -> void:
	var G := Game.G
	for key in ["nextEvent", "nextShell", "nextHQOrder"]:
		if G.has(key):
			G[key] = 1000000000.0
	G.ai.reinf = 1000000000.0
	if not _seen.get("enemyDemo", false):
		G.ai.timer = 1000000000.0


func _supply_count() -> int:
	return Game.G.calendarEvents.filter(func(e): return e.type in ["ammunition", "arrival", "reinforcements"]).size()


## Ports the tutorialEnemy action.
func practice_attack() -> void:
	var G := Game.G
	if G.assault.any(func(a): return a != null) or G.attackPending or _seen.get("enemyDemo", false):
		return
	_seen.enemyDemo = true
	G.ai.phase = "warned"
	G.ai.timer = 55.0 if G.trenches[G.F].op else 35.0
	G.timeSpeed = 1
	Game.msg("Training exercise started. Watch the approaches and keep the machine gun manned; regular assaults have no advance alert.")
	_key = ""


## A friendly flag was clicked (the selT action).
func note(what: String) -> void:
	_seen[what] = true


## Ports tutorialObserve(): notes what the player has done.
func observe(hud: Hud) -> void:
	var G := Game.G
	_quiet()
	var sel := Game.selected_men()
	if sel.size() >= 2:
		_seen.group = true
	if hud.journal_panel.visible:
		_seen.journal = true
		if lesson().id == "hospital":
			_seen.careRead = true
	if hud.orders.visible and hud.orders.tab == "rotate":
		_seen.reliefRead = true
	if hud.command_panel.visible:
		if hud.command_panel.tab == "company":
			_seen.reliefRead = true
		if hud.command_panel.tab == "stores":
			_seen.calendar = true
	if G.timeSpeed > 1:
		_seen.speed = true
	if not G.running:
		_seen.paused = true
	elif _seen.paused:
		_seen.resumed = true
	if G.trenches.any(func(t): return t.get("project") != null):
		_seen.works = true
	for m in G.moves:
		if m.side == 0 and not _seen.has("moveIds"):
			_seen.moveIds = m.ids.duplicate()
			_seen.moveTo = m.to
	if _seen.has("moveIds") and _seen.moveIds.any(func(id):
			var s = Game.by_id(id)
			return s != null and s.alive and s.role == "line" and s.t == _seen.moveTo):
		_seen.moved = true
	if hud.orders.object.begins_with("mg:"):
		_seen.mg = true
	if _supply_count() > int(_seen.get("supply", 0)):
		_seen.supplyRequested = true
	if G.sides[0].shells < int(_seen.get("shells", G.sides[0].shells)):
		_seen.shell = true
	_seen.shells = G.sides[0].shells
	if G.attackPending or G.assault[0] != null:
		_seen.assault = true
	_show()


## Ports each lesson's done().
func done(id: String) -> bool:
	match id:
		"company":
			return _seen.get("group", false)
		"lines":
			return _seen.get("flag", false)
		"movement":
			return _seen.get("moved", false)
		"journal":
			return _seen.get("journal", false)
		"relief":
			return _seen.get("reliefRead", false)
		"calendar":
			return _seen.get("calendar", false)
		"time":
			return _seen.get("speed", false) and _seen.paused and _seen.resumed
		"supplies":
			return _seen.get("supplyRequested", false)
		"hospital":
			return _seen.get("careRead", false)
		"works":
			return _seen.get("works", false)
		"machinegun":
			return _seen.get("mg", false)
		"artillery":
			return _seen.get("shell", false)
		"assault":
			return _seen.get("assault", false)
	return true


## The original's tutorialCopy(): {control} becomes the bound key.
static func copy(text: String) -> String:
	for action in UserSettings.CONTROLS:
		text = text.replace("{%s}" % action, UserSettings.key_label(action))
	return text.replace("{multiSelect}", "Shift").replace("{close}", "Esc")


# ---------- the panel (tutorialMarkup, tutorialCaptainMarkup) ----------

func _show() -> void:
	var G := Game.G
	var l := lesson()
	var is_done := done(l.id)
	var key := str([step, is_done, _asked, G.running, _content.visible, _seen.get("enemyDemo", false), G.attackPending or G.assault.any(func(a): return a != null)])
	if key == _key:
		return
	_key = key
	_counter.text = "FIELD INDUCTION · %d / %d" % [step + 1, LESSONS.size()]
	for child in _content.get_children():
		child.queue_free()
		_content.remove_child(child)
	_content.add_child(UiTheme.heading(l.title, 17))
	_captain(l, is_done)
	if not G.running:
		_content.add_child(_task(copy("Paused · press play at the top right or {pause} to try battlefield actions.")))
	_content.add_child(_words(copy(l.text), 13, Color("#e6dcc0")))
	_content.add_child(_task(("✓ " if is_done else "") + copy(l.goal)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	if l.id == FINAL:
		var busy: bool = G.assault.any(func(a): return a != null) or G.attackPending or _seen.get("enemyDemo", false)
		var practice := UiTheme.make_button("Practice enemy attack", "order", practice_attack)
		practice.disabled = busy
		row.add_child(practice)
	var label := "Finish · Begin campaign" if l.id == FINAL else ("Next lesson" if is_done else "Continue without practice")
	row.add_child(UiTheme.make_button(label, "order", next))
	_content.add_child(_words("Practice uses a separate company. Finish or skip to start with normal campaign stocks and soldiers.", 11, Color("#a59c80")))
	UiTheme.settle(self)
	reset_size()
	call_deferred("_position")


func _words(text: String, size: int, colour: Color) -> Label:
	var label := UiTheme.text_label(text, size, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(400, 0)
	return label


func _task(text: String) -> Label:
	var label := _words(text, 12, Color("#e7cf8a"))
	label.add_theme_font_override("font", UiTheme.bold())
	return label


## Ports tutorialCaptainMarkup(): Mercer's portrait and line, a question to
## ask him, his answer, and his remark once the lesson is done.
func _captain(l: Dictionary, is_done: bool) -> void:
	if l.line == "":
		return
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.2, 0.19, 0.14, 0.9), Color("#5d553f"), 3, 10.0, 8.0))
	_content.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	box.add_child(top)
	var portrait := TextureRect.new()
	portrait.texture = captain_plate()
	portrait.custom_minimum_size = Vector2(55, 58)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(portrait)
	var speech := VBoxContainer.new()
	speech.add_theme_constant_override("separation", 2)
	top.add_child(speech)
	speech.add_child(UiTheme.heading("YOUR SECTOR GUIDE", 9))
	speech.add_child(UiTheme.text_label("Capt. Arthur Mercer", 13, Color("#efe6cc"), UiTheme.bold()))
	var quote := _words("“%s”" % copy(l.line), 12, Color("#d8cdaf"))
	quote.custom_minimum_size = Vector2(320, 0)
	speech.add_child(quote)
	var ask := Button.new()
	ask.text = ("▾ " if _asked == l.id else "▸ ") + l.question
	ask.flat = true
	ask.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ask.add_theme_color_override("font_color", Color("#e7cf8a"))
	ask.pressed.connect(func():
		_asked = "" if _asked == l.id else l.id
		_key = ""
		_show())
	box.add_child(ask)
	if _asked == l.id:
		box.add_child(_words("Mercer: " + copy(l.answer), 12, Color("#e6dcc0")))
	if is_done and l.feedback != "":
		box.add_child(_words("Mercer: " + copy(l.feedback), 12, Color("#b9d0a0")))


## Ports tourPlate(23, "captain"): the stylised portrait print.
static func captain_plate() -> Texture2D:
	if _plate != null:
		return _plate
	var seed := 23
	var face: String = ["#baa47d", "#a68c69", "#c1ab86", "#8d755a"][seed % 4]
	var collar := "M25 74L42 88 53 76 68 88 83 73" if seed % 2 else "M26 75L51 90 60 82 72 90 86 75"
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 110 116\" width=\"220\" height=\"232\" shape-rendering=\"crispEdges\">"
	svg += "<rect width=\"110\" height=\"116\" fill=\"#a08d66\"/><path d=\"M8 0V116M18 0V116M92 0V116M102 0V116\" stroke=\"#93805c\" stroke-width=\"2\"/>"
	svg += "<path d=\"M10 116V102L25 81 42 73H68L87 81 100 101V116\" fill=\"#514d39\"/><path d=\"%s\" fill=\"none\" stroke=\"#252a23\" stroke-width=\"5\"/>" % collar
	svg += "<path d=\"M36 44H75V63L66 76H47L35 63Z\" fill=\"%s\"/><path d=\"M39 46V61L48 69V74H54V63L46 55V44Z\" fill=\"#816b51\"/>" % face
	svg += "<path d=\"M30 27L39 21H71L80 27V38H30Z\" fill=\"#474b38\" stroke=\"#252a23\" stroke-width=\"2\"/><path d=\"M29 36H81V41L65 46H43L29 42Z\" fill=\"#252a23\"/><path d=\"M31 35H79\" stroke=\"#927c52\" stroke-width=\"2\"/><path d=\"M53 27H58V32H53Z\" fill=\"#ae9763\"/>"
	svg += "<path d=\"M25 85L40 80M70 80L85 85\" stroke=\"#252a23\" stroke-width=\"5\"/><path d=\"M28 84L37 81M73 81L82 84\" stroke=\"#b6a16f\" stroke-width=\"2\" stroke-dasharray=\"2 2\"/>"
	svg += "<path d=\"M44 51H49M62 51H67\" stroke=\"#34291d\" stroke-width=\"2\"/><path d=\"M50 66H63\" stroke=\"#4d3e2c\" stroke-width=\"2\"/>"
	svg += "<path d=\"M55 89V116M31 105H47M66 105H82\" stroke=\"#312d23\" stroke-width=\"2\"/><circle cx=\"59\" cy=\"98\" r=\"2\" fill=\"#af9661\"/></svg>"
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	_plate = ImageTexture.create_from_image(image)
	return _plate


# ---------- dragging and corners (mwTutorialPosition) ----------

func _bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = get_global_mouse_position() - global_position
		elif _drag != null:
			_drag = null
			var view := get_viewport_rect().size
			var r := get_global_rect()
			var near_left := r.position.x < 36
			var near_right := view.x - r.end.x < 36
			var near_top := r.position.y < 36
			var near_bottom := view.y - r.end.y < 36
			if (near_left or near_right) and (near_top or near_bottom):
				_place = {"corner": ("bottom" if near_bottom else "top") + "-" + ("right" if near_right else "left")}
			_save_place()
			_position()
		accept_event()
	elif event is InputEventMouseMotion and _drag != null:
		var p: Vector2 = get_global_mouse_position() - _drag
		_place = {"x": p.x, "y": p.y}
		_position()
		accept_event()


## Places the panel at its saved spot or corner, inside the screen.
func _position() -> void:
	if not visible:
		return
	size = get_combined_minimum_size()
	var view := get_viewport_rect().size
	var margin := 12.0
	var max_x := maxf(margin, view.x - size.x - margin)
	var max_y := maxf(margin, view.y - size.y - margin)
	var x: float
	var y: float
	if _place.has("corner"):
		x = max_x if String(_place.corner).ends_with("right") else margin
		y = max_y if String(_place.corner).begins_with("bottom") else margin
	elif _place.has("x"):
		x = clampf(_place.x, margin, max_x)
		y = clampf(_place.y, margin, max_y)
	else:
		x = (view.x - size.x) / 2.0
		y = 64.0
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	global_position = Vector2(x, y)


func _load_place() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(POSITION_PATH) == OK:
		_place = cfg.get_value("tutorial", "place", {})


func _save_place() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("tutorial", "place", _place)
	cfg.save(POSITION_PATH)
