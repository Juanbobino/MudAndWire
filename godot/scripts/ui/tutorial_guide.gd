class_name TutorialGuide
extends PanelContainer
## Field training: a practice company and eight short lessons, each finished by
## doing it. Captain Mercer says a word, one line says what to do next, and a
## glow (TutorialGlow) shows where. Everything else the game holds is told in
## the field, the first time it comes up (FieldTips).
##
## A lesson is an entry in LESSONS, what must stand ready for it (_setup), what
## to do next and where to point (_now), and when it is learnt (_learnt). The
## practice company is made ready before every lesson, so each can be taken on
## its own, gone back to, or tried again after a defeat.

## Into a fresh regular campaign, or back to the main menu.
signal campaign_requested
signal menu_requested

const LESSONS := [
	{"id": "look", "title": "Look around",
		"line": "Captain Mercer. I’ll show you the sector. You get the men, the mud and the paperwork; command has generously kept the dry office.",
		"text": "Your three trenches are on the left, the enemy’s on the right. What lies behind his front line is hidden in fog.",
		"feedback": "That is all of it. It looks better from a distance; most things here do."},
	{"id": "select", "title": "Pick your men",
		"line": "Start with their names. Every grand plan down here eventually becomes a job for particular tired men.",
		"text": "Orders go to the men you have selected. A flag stands for every free rifleman of its trench.",
		"feedback": "Good. Battalion calls them manpower; try not to pick up the habit."},
	{"id": "move", "title": "Send them up the line",
		"line": "Take the communication trench. A shortcut over the top saves a minute, a splendid bargain if you were not planning to use the rest of your life.",
		"text": "Men walk through the trenches that join your lines. A trench holds ten.",
		"feedback": "They have arrived. A runner with good boots beats a captain pointing furiously from a distance."},
	{"id": "relief", "title": "Relieve tired men",
		"line": "A man left at the front indefinitely becomes part of the trench. We prefer to rotate him before the maps start including him.",
		"text": "The front line wears men out, and tired men fight badly. Rotate swaps them with rested men from the trench behind.",
		"feedback": "Fresh men up, tired men back to their tea. Do it before they need it."},
	{"id": "shell", "title": "Fire the cannons",
		"line": "Do not shell your own line. I managed it drunk one night, which is why I am showing you around instead of being trusted with the guns.",
		"text": "Each shot costs a shell, and shells come up slowly. The circle shows how far a shell may stray.",
		"feedback": "On its way and down again. We cannot count the dead from here, but they will not have enjoyed it."},
	{"id": "hold", "title": "Hold the line",
		"line": "That gun requires a gunner. An obvious detail, you would think. We once had an entire inspection devoted to discovering it.",
		"text": "Your men shoot by themselves when the enemy comes over. Your part is to see that they are there, rested, loaded, and that the machine gun has a crew.",
		"feedback": "Still our trench. Write down who is missing before you write down that we won."},
	{"id": "night", "title": "Work in the dark",
		"line": "By day we shoot at each other. By night we go out and mend what we shot at. Do keep the hammering down.",
		"text": "After dark, two to four men can go out in front to mend the wire, dig, fetch the wounded or raid the enemy. When a flare goes up, they must lie flat.",
		"feedback": "In again, and the wire is up. The enemy will find it in the morning, preferably with his trousers."},
	{"id": "assault", "title": "Go over the top",
		"line": "The whistle is easier to blow than to take back. Make certain you want the men out there before giving it the benefit of your lungs.",
		"text": "A rush suits a weakly held trench, a cautious advance a strong one. This one is held by a handful, and its wire is cut.",
		"feedback": "The trench is ours. Holding it is another matter: dig in, bring men forward, and expect them back."},
]
const POSITION_PATH := "user://tutorial_position.cfg"
const WIDTH := 372.0
## The front line at the start, and the enemy's across from it.
const FRONT := 2
const THEIRS := 3
## The hour each lesson is held at, in minutes.
const DAYLIGHT := 600.0
const DARK := 1350.0

var active := false
var step := 0
## Set by Main: where things stand on the screen.
var field: Node3D
var glow: TutorialGlow
var _hud: Hud
## What the player has done in this lesson, and whether that was all of it.
var _seen := {}
var _learnt := false
## The player asked to leave the training.
var _leaving := false
var _counter: Label
var _content: VBoxContainer
var _goal: Label
var _fold: Button
var _bar: HBoxContainer
var _key := ""
var _drag = null
## Saved place: {"corner": "top-left"} or {"x":, "y":}.
var _place: Dictionary = {}
static var _plate: Texture2D


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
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
	_fold = _plain("Hide", func():
		_content.visible = not _content.visible
		_fold.text = "Hide" if _content.visible else "Show"
		reset_size()
		call_deferred("_position"), _bar)
	_plain("Leave", func():
		_leaving = true
		_content.visible = true
		_fold.text = "Hide"
		_key = "", _bar)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 8)
	box.add_child(_content)
	_load_place()
	get_viewport().size_changed.connect(_position)


## A button that is only its words.
func _plain(text: String, action: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


# ---------- the lessons ----------

func start() -> void:
	active = true
	visible = true
	_content.visible = true
	_fold.text = "Hide"
	_fresh()
	go(0)


func stop() -> void:
	active = false
	visible = false
	if glow != null:
		glow.point(null)


## After the last lesson: how the war is won and lost.
func over() -> bool:
	return step >= LESSONS.size()


func lesson() -> Dictionary:
	return LESSONS[mini(step, LESSONS.size() - 1)]


func next() -> void:
	go(step + 1)


## To a lesson, with the company made ready for it.
func go(to: int) -> void:
	step = clampi(to, 0, LESSONS.size())
	_seen = {}
	_learnt = false
	_leaving = false
	_key = ""
	if field != null:
		field.set_aim("")
		field.rig.recenter()
	if _hud != null:
		_hud.orders.close_panel()
	if not over():
		_ready_company()
		_setup(lesson().id)
	call_deferred("_position")


## A calm battle with nobody hurt.
func _fresh() -> void:
	Game.new_game("classic", "line")
	Game.G.tutorial = true
	Game.G.dayMinute = DAYLIGHT
	if Game.G.week != null:
		Game.G.week.objectives.clear()
	_quiet()


## The same company goes on from lesson to lesson, rested and made up to
## strength; after a defeat, or with something still going on, a fresh one.
func _ready_company() -> void:
	if Game.G.is_empty() or not Game.G.get("tutorial", false) or Game.G.result != "" or Game.G.F != FRONT or not Game._calm() \
			or Game.G.rotation != null or not Game.G.moves.is_empty() or not Game.G.shells.is_empty() or not Game.G.pending.is_empty():
		_fresh()
	var G := Game.G
	Game.set_selection([])
	G.running = true
	G.timeSpeed = 1
	G.dayMinute = DAYLIGHT
	G.weather = "Clear"
	G.fog = 0.0
	G.prisonerChoice = null
	var side: Dictionary = G.sides[0]
	side.shells = maxi(side.shells, 4)
	side.gunReload = 0.0
	side.cool.attack = 0.0
	side.morale = 75.0
	side.ammo = maxf(side.ammo, 30.0)
	side.rations = maxf(side.rations, 30.0)
	for s in G.men:
		if s.alive and s.side == 0:
			s.fat = 5.0
			s.morale = 75.0
			s.rounds = 10
	_strength(FRONT, 3)
	_strength(1, 4)


## At least so many fit riflemen in one of our trenches.
func _strength(t: int, n: int) -> void:
	for i in maxi(0, n - _riflemen(t).size()):
		Game.mk(0, t)
	Game.settle_friendly_billets()


## So many fit men of the enemy in his front trench, besides his gunner.
func _enemy_strength(n: int) -> void:
	var men: Array = Game.in_t(THEIRS, 1).filter(func(s): return s.role == "line")
	for i in maxi(0, n - men.size()):
		Game.mk(1, THEIRS)
	for s in men.slice(n):
		s.alive = false


static func _riflemen(t: int) -> Array:
	return Game.in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded)


func _setup(id: String) -> void:
	var G := Game.G
	match id:
		"look":
			if field != null:
				_seen.from = field.rig.FIELD.get_center()
		"move":
			_strength(0, 3)
			_seen.where = _places()
		"relief":
			for s in _riflemen(FRONT):
				s.fat = 82.0
		"hold":
			_strength(FRONT, 7)
			for s in Game.gun_crew(FRONT, 0):
				Game.gun_crews.unman(FRONT, 0)
				break
			_enemy_strength(7)
		"night":
			_strength(FRONT, 4)
			G.trenches[FRONT].wire = 40.0
			Game.combat.sync_wire(FRONT)
		"assault":
			_ready_assault()


func _ready_assault() -> void:
	var G := Game.G
	_strength(FRONT, 9)
	for s in _riflemen(FRONT):
		s.fat = 5.0
		s.morale = 80.0
		s.rounds = 10
		s.grenades = 2
	_enemy_strength(3)
	G.trenches[THEIRS].wire = 0.0
	Game.combat.sync_wire(THEIRS)
	Game.combat.destroy_gun(THEIRS, 0, true, "our guns")
	G.sides[0].cool.attack = 0.0


## Where every one of our riflemen is now.
func _places() -> Dictionary:
	var out := {}
	for s in Game.G.men:
		if s.alive and s.side == 0 and s.role == "line":
			out[s.id] = s.t
	return out


## Nothing happens in training but what a lesson asks for: no shells, gas,
## raids, rats, weather or orders, and no assault before its time.
func _quiet() -> void:
	var G := Game.G
	G.dayMinute = DARK if not over() and lesson().id == "night" else DAYLIGHT
	for key in ["nextEvent", "nextShell", "nextHQOrder"]:
		G[key] = 1.0e9
	G.companyEvents.nextRatAt = INF
	G.ai.reinf = 1.0e9
	G.ai.raidCool = 1.0e9
	G.ai.gasCool = 1.0e9
	if not _seen.get("enemy", false) or _seen.get("met", false):
		if G.ai.phase == "wait" or G.assault[1] == null:
			G.ai.phase = "wait"
			G.ai.timer = 1.0e9


## Every frame: what has been done, what comes next, where to point.
func observe(hud: Hud) -> void:
	_hud = hud
	_quiet()
	if over() or _leaving:
		glow.point(null)
		_show("")
		return
	var now := _now(lesson().id)
	if not _learnt and now.is_empty():
		_learnt = true
		Game.G.timeSpeed = 1
	var clear := not (hud.journal_panel.visible or hud.command_panel.visible or hud.menu.visible or hud.settings_panel.visible)
	glow.point(now[1] if clear and not _learnt and Game.G.running else null)
	_show("" if _learnt else now[0])


# ---------- what to do next ----------

## [what to do now, where to point], or [] once the lesson is learnt.
func _now(id: String) -> Array:
	var G := Game.G
	var men := Game.selected_men()
	match id:
		"look":
			return _now_look()
		"select":
			_seen.one = _seen.get("one", false) or men.size() > 0
			if men.size() >= 3:
				return []
			if not _seen.one:
				return ["Click one of your soldiers.", _man(_riflemen(1))]
			return ["Now take several: click the flag of the second line, or hold Shift and drag a box round them.", _flag(1)]
		"move":
			for s in G.men:
				if s.alive and s.role == "line" and _seen.where.has(s.id) and s.t != _seen.where[s.id]:
					return []
			var going: Array = G.moves.filter(func(m): return m.side == 0)
			if not going.is_empty():
				return ["They are on their way. Watch them go.", _man(going[0].ids.map(func(i): return Game.by_id(i)))]
			if men.is_empty() or men.any(func(s): return s.t != 0):
				return ["Click the flag of the supply line, the trench farthest back.", _flag(0)]
			return ["Right-click the second line to send them there.", _flag(1)]
		"relief":
			return _now_relief(men)
		"shell":
			return _now_shell()
		"hold":
			return _now_hold(men)
		"night":
			return _now_night(men)
		"assault":
			return _now_assault(men)
	return []


func _now_look() -> Array:
	if field == null:
		return []
	var rig: CameraRig = field.rig
	if rig.recentering():
		return ["Drag the ground with the mouse to look along the line. The arrow keys do it too.", null]
	if TrenchTerrain.map_point(rig.focus).distance_to(_seen.from) > 60.0:
		_seen.moved = true
	if not _seen.has("moved"):
		return ["Drag the ground with the mouse to look along the line. The arrow keys do it too.", null]
	if not _seen.has("zoom"):
		_seen.zoom = rig.zoom
	if rig.zoom < minf(_seen.zoom, 0.97) - 0.08:
		return []
	return [copy("Now turn the mouse wheel to look closer. {recenter} brings the whole field back."), null]


func _now_relief(men: Array) -> Array:
	var G := Game.G
	if G.rotation != null or G.get("reliefOrder") != null:
		_seen.relief = true
		if G.timeSpeed == 1:
			return ["They are changing places. Speed up the clock while they walk: the double arrow, top right.", _hud.time_bar.fast]
		return ["Fresh men come up, tired men go back. A fight always brings the clock back to normal.", null]
	if _seen.has("relief"):
		return []
	if men.is_empty() or men.any(func(s): return s.t != FRONT):
		return ["The men in the front line are worn out. Click its flag.", _flag(FRONT)]
	if _hud.orders.tab != "rotate":
		return ["Choose Rotate, at the foot of the screen.", _button("Rotate")]
	return ["The plan says who goes and who comes. Press Swap to order it.", _button("Swap")]


func _now_shell() -> Array:
	var G := Game.G
	var flying: bool = G.shells.any(func(s): return s.side == 0) or G.pending.any(func(p): return p.kind == "gun")
	if flying:
		_seen.shot = true
		return ["The crew lays the gun. Watch for the burst.", null]
	if _seen.has("shot"):
		return []
	if _hud._aiming != "":
		return ["Click the enemy’s front trench, across the wire.", _their_trench()]
	if _hud.orders.object != "cannon":
		return ["Click your cannons, in the camp behind the trenches.", _place_at(RearArea.GUNS, 44.0)]
	return ["Choose Shell. Gas and smoke are fired the same way.", _button("Shell")]


func _now_hold(men: Array) -> Array:
	var G := Game.G
	if not _seen.has("enemy"):
		if not Game.gun_crew(FRONT, 0).is_empty():
			# The gun is manned: over they come.
			_seen.enemy = true
			G.ai.phase = "warned"
			G.ai.timer = 7.0
			G.ai.pace = "steady"
			G.timeSpeed = 1
			return ["Good. And not a moment too soon.", null]
		if men.is_empty() or men.any(func(s): return s.t != FRONT):
			return ["The front line’s machine gun has nobody to fire it. Click the front line’s flag.", _flag(FRONT)]
		if _hud.orders.tab != "more":
			return ["Choose More.", _button("More")]
		return ["Choose Crew machine gun. Two of them take it over.", _button("Crew machine gun")]
	if G.assault[1] != null:
		_seen.came = true
		return ["Here they come. The men know what to do. If any get in, the bar at the top shows who is winning.", null]
	if not _seen.has("came"):
		return ["Whistles, across the wire. They are coming over.", null]
	_seen.met = true
	if G.F < FRONT:
		return _again("They took the trench. It happens to better captains.")
	return []


func _now_night(men: Array) -> Array:
	var G := Game.G
	var r = G.raid
	if r != null:
		_seen.out = true
		var lit: bool = G.flare != null and G.flare.get("lit", false)
		if r.frozen:
			return [copy("Good. Stay down until the light is out." if lit else "Dark again. Let go of {raidGround}, and on they go."), null]
		if lit and r.phase != "back":
			return [copy("A flare! Hold {raidGround} so they lie flat, and let go when it is dark again."), _hud.raid_down]
		if r.phase == "back":
			return ["They are coming home.", null]
		if r.phase == "work":
			return [copy("They are mending the wire. When a flare goes up, hold {raidGround} until it is dark."), null]
		return ["They crawl out to the wire. The bar at the top shows how the job goes, and how alert the enemy is.", null]
	if _seen.has("out"):
		return []
	var ready: bool = men.size() >= 2 and men.size() <= 4 and men.all(func(s): return s.t == FRONT and s.role == "line" and not s.wounded)
	if not ready:
		if men.size() > 4:
			return ["Too many. Click one man in the front line, then hold Shift and click another.", _man(_riflemen(FRONT))]
		if men.size() == 1 and men[0].t == FRONT:
			return ["Hold Shift and click a second man.", _man(_riflemen(FRONT).filter(func(s): return s.id != men[0].id))]
		return ["The wire in front of us is shot to pieces. Click a man in the front line.", _man(_riflemen(FRONT))]
	match _hud.orders.tab:
		"more":
			return ["Choose Night work.", _button("Night work")]
		"work":
			return ["Choose Wiring party.", _button("Wiring party")]
	return ["Choose More.", _button("More")]


func _now_assault(men: Array) -> Array:
	var G := Game.G
	if G.F >= THEIRS:
		return []
	if G.attackPending:
		_seen.went = true
		return ["They form up at the ladders and wait for the whistle.", null]
	if G.assault[0] != null:
		_seen.went = true
		return ["They are over. In the trench it is the bayonet: put down half of the enemy and the rest run.", null]
	if _seen.has("went"):
		return _again("Thrown back. In a real fight, shell the trench before you go.")
	if men.is_empty() or men.any(func(s): return s.t != FRONT):
		return ["Click the front line’s flag to take every rifleman there.", _flag(FRONT)]
	if _hud.orders.tab != "assault":
		return ["Choose Assault.", _button("Assault")]
	return ["Pick a pace, then press Order assault.", _button("Order assault")]


## A lesson lost: the same one again, with a fresh company.
func _again(why: String) -> Array:
	Game.toast(why + " Once more, with a fresh company.")
	_fresh()
	go(step)
	return ["Once more.", null]


# ---------- where to point ----------

func _place_at(p: Vector2, r: float) -> Variant:
	if field == null:
		return null
	var rig: CameraRig = field.rig
	return {"at": rig.camera.unproject_position(TrenchTerrain.world(p.x, p.y, field._ground(p) + 0.3)), "r": r / sqrt(rig.zoom)}


## A stretch of the enemy's front trench that this panel does not cover.
func _their_trench() -> Variant:
	var at: Variant = null
	for y: float in [250.0, 330.0, 400.0, 460.0]:
		at = _place_at(Vector2(Game.trench_x_at(THEIRS, y), y), 34.0)
		if at == null or not get_global_rect().grow(at.r + 6.0).has_point(at.at):
			break
	return at


func _man(men: Array) -> Variant:
	for s in men:
		if s != null and s.alive:
			var p := Game.pos_of(s)
			return _place_at(Vector2(p.x, p.y), 26.0)
	return null


func _flag(t: int) -> Variant:
	if field == null:
		return null
	for f: TrenchFlag in field.flags:
		if f.trench == t:
			var top := f.global_position + f.global_transform.basis.y * TrenchFlag.POLE_HEIGHT * 0.8 \
				+ f.global_transform.basis.x * 0.6 * (1.0 if Game.G.wind >= 0 else -1.0)
			return {"at": field.rig.camera.unproject_position(top), "r": 28.0 / sqrt(field.rig.zoom)}
	return null


## A button of the orders panel by the start of its words.
func _button(words: String, under: Node = null) -> Variant:
	for child in (under if under != null else _hud.orders).get_children():
		if child is Button and child.is_visible_in_tree() and child.text.begins_with(words):
			return child
		var found: Variant = _button(words, child)
		if found != null:
			return found
	return null


## {control} becomes the key it is bound to.
static func copy(text: String) -> String:
	for action in UserSettings.CONTROLS:
		text = text.replace("{%s}" % action, UserSettings.key_label(action))
	return text


# ---------- the panel ----------

func _show(goal: String) -> void:
	var key := str([step, _learnt, _leaving, Game.G.running])
	if key != _key:
		_key = key
		for child in _content.get_children():
			_content.remove_child(child)
			child.queue_free()
		_goal = null
		if _leaving:
			_leave_card()
		elif over():
			_end_card()
		else:
			_lesson_card()
		UiTheme.settle(self)
		reset_size()
		call_deferred("_position")
	if _goal != null and goal != "" and _goal.text != goal:
		_goal.text = goal
		UiTheme.settle(self)
		reset_size()
		call_deferred("_position")


func _lesson_card() -> void:
	var l := lesson()
	_counter.text = "TRAINING · %d / %d" % [step + 1, LESSONS.size()]
	_content.add_child(UiTheme.heading(l.title, 17))
	_captain(l.feedback if _learnt else l.line)
	if _learnt:
		_goal = null
	else:
		_content.add_child(_words(l.text, 14, Color("#e6dcc0")))
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.32, 0.27, 0.13, 0.55), Color("#c9ab5c"), 3, 10.0, 8.0))
		_content.add_child(box)
		_goal = _words("", 15, Color("#f3dc9c"))
		_goal.add_theme_font_override("font", UiTheme.bold())
		_goal.custom_minimum_size.x = WIDTH - 50.0
		box.add_child(_goal)
		if not Game.G.running:
			_content.add_child(_words(copy("The clock is stopped. Press play, top right, or {pause}."), 13, Color("#e7a98a")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	if step > 0:
		_plain("Back", func():
			_fresh()
			go(step - 1), row)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	if _learnt:
		row.add_child(UiTheme.make_button("Next lesson" if step < LESSONS.size() - 1 else "Finish", "go", next))
	else:
		_plain("Skip this lesson", next, row)


func _end_card() -> void:
	_counter.text = "TRAINING · DONE"
	_content.add_child(UiTheme.heading("The company is yours", 17))
	_captain("That is all I can teach you in the dry. The rest you will learn the way we all did, only I hope with fewer letters to write.")
	_content.add_child(_words("You win by taking the enemy’s last trench or breaking his company. Hold out for the thirty days of your tour and Battalion grades what you did.", 14, Color("#cfdcae")))
	_content.add_child(_words("You lose if he takes your last trench, if the company’s morale gives out, or if Battalion loses faith in you and sends another captain.", 14, Color("#e7b79c")))
	_content.add_child(_words(copy("New things are explained in a short note the first time they happen. {journal} opens the Company Journal, which tells you what needs seeing to."), 14, Color("#e6dcc0")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	_plain("Main menu", _to_menu.bind(true), row)
	row.add_child(UiTheme.make_button("Begin the campaign", "go", _to_campaign.bind(true)))


func _leave_card() -> void:
	_counter.text = "TRAINING"
	_content.add_child(UiTheme.heading("Leave the training?", 17))
	_content.add_child(_words("The practice company stays behind. You can come back to the training from the main menu at any time.", 14, Color("#e6dcc0")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	_content.add_child(row)
	_plain("Stay", func():
		_leaving = false
		_key = "", row)
	row.add_child(UiTheme.make_button("Main menu", "order", _to_menu.bind(false)))
	row.add_child(UiTheme.make_button("Begin a campaign", "order", _to_campaign.bind(false)))


## The first-day notes say again what the training has taught.
func _taught(whole: bool) -> void:
	if whole:
		UserSettings.ensure_loaded()
		UserSettings.toured = true
		UserSettings.save()
	stop()


func _to_menu(whole: bool) -> void:
	_taught(whole)
	menu_requested.emit()


func _to_campaign(whole: bool) -> void:
	_taught(whole)
	campaign_requested.emit()


func _words(text: String, size: int, colour: Color) -> Label:
	var label := UiTheme.text_label(text, size, colour)
	label.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	return label


## Captain Mercer's portrait and what he has to say.
func _captain(said: String) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_content.add_child(top)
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
	speech.add_child(UiTheme.text_label("Capt. Arthur Mercer", 13, Color("#efe6cc"), UiTheme.bold()))
	var quote := _words("“%s”" % said, 13, Color("#d8cdaf"))
	quote.add_theme_font_override("font", UiTheme.italic())
	quote.custom_minimum_size = Vector2(WIDTH - 95.0, 0)
	speech.add_child(quote)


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


## Places the panel at its saved spot or corner, inside the screen: top right,
## under the clock, where only the enemy's fogged rear lies behind it.
func _position() -> void:
	if not visible:
		return
	size = get_combined_minimum_size()
	var view := get_viewport_rect().size
	var margin := 12.0
	var top := 56.0
	var max_x := maxf(margin, view.x - size.x - margin)
	var max_y := maxf(top, view.y - size.y - margin)
	var at := Vector2(max_x, top)
	if _place.has("corner"):
		at = Vector2(max_x if String(_place.corner).ends_with("right") else margin, max_y if String(_place.corner).begins_with("bottom") else top)
	elif _place.has("x"):
		at = Vector2(clampf(_place.x, margin, max_x), clampf(_place.y, margin, max_y))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	global_position = at


## The key is new: a place kept for the old, larger panel does not suit this one.
func _load_place() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(POSITION_PATH) == OK:
		_place = cfg.get_value("training", "place", {})


func _save_place() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("training", "place", _place)
	cfg.save(POSITION_PATH)
