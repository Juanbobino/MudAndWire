class_name TutorialGuide
extends PanelContainer
## Field training: a practice battle with one lesson at a time, each finished
## by doing what it describes. Ports tutorial.js (tutorialStart, tutorialNext,
## tutorialObserve and the lesson list), with lessons written for this port's
## controls.

signal finished

## id, title, text and what finishes it (see _done()).
const LESSONS := [
	["company", "Your company", "Keep the company supplied, rested and able to hold its trenches. Your three lines are on the left; the enemy is across the wire. Click one soldier, then Shift-click another to select a group."],
	["lines", "Select a line", "Click a friendly flag to select the fit riflemen in that line. From left to right your lines are the supply line, the second line and the front line."],
	["movement", "Move through the trenches", "With men selected, right-click a neighbouring line, or open Move in the orders panel and choose a destination. They walk along the communication trenches. Each line holds ten men."],
	["journal", "The company journal", "Press {journal} (or More, then Company Journal, in the orders panel) for battalion and weekly orders, company reports, the post, the field book of every man, and the Guides: the rules of morale and rations, with the daily ration ledger. The battlefield clock is held while it is open."],
	["command", "The officers' tent", "Click the Officers' tent in the rear for reports, support from battalion and reconnaissance. {calendar} opens the calendar and stores, {works} the trench works and {deployment} the troop deployment."],
	["time", "Time and pause", "Press {watch} for the game speed menu and choose ×2, ×4 or ×8; attacks drop back to ×1. Press {pause} to pause and again to resume."],
	["works", "Prepare the position", "Press {works} (or select riflemen, then More and Trench works) and order a work on one of your trenches: repairs, upgrades, wire, a dugout, an observation post or drainage. Work costs stores and takes men out of the firing line."],
	["hospital", "Care for the wounded", "A practice casualty is on his way to the aid post. The lightly wounded walk; the badly wounded need a stretcher bearer. Men lying out in no man's land need a stretcher party from the front line."],
	["guns", "Call the field guns", "Click the cannons in the rear, choose Shell, Gas or Smoke, then click a target. Each costs an artillery shell; a wagon brings more."],
	["night", "Flares, raids and patrols", "After dark, a Very light ({flare}) lights no man's land. Select 2–4 fit riflemen in the front line and choose More, then Night raid, and hold {raidGround} to keep them flat under a flare. One fit man can go out on reconnaissance."],
	["assault", "Commit an assault", "Select fit riflemen in the front line, choose Assault, then Order assault. The party forms up, then crosses; More, then Recall assault, turns them back early in the crossing."],
	["holding", "Hold what you take", "A captured line must be manned and supplied while it consolidates. Watch the approaches: keep loaded rifles, a manned gun and reserves ready. That is the end of field training."],
]

var active := false
var step := 0
var _seen := {}
var _title: Label
var _counter: Label
var _text: Label
var _status: Label
var _next: Button
var _content: VBoxContainer
var _fold: Button


func _ready() -> void:
	custom_minimum_size = Vector2(380, 0)
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	_counter = UiTheme.heading("", 11)
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_counter)
	_fold = Button.new()
	_fold.text = "Hide"
	_fold.flat = true
	_fold.pressed.connect(func():
		_content.visible = not _content.visible
		_fold.text = "Hide" if _content.visible else "Show lesson")
	bar.add_child(_fold)
	var skip := Button.new()
	skip.text = "Skip training"
	skip.flat = true
	skip.pressed.connect(stop)
	bar.add_child(skip)
	_content = VBoxContainer.new()
	box.add_child(_content)
	_title = UiTheme.heading("", 16)
	_content.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(350, 0)
	_text.add_theme_font_size_override("font_size", 13)
	_content.add_child(_text)
	_status = UiTheme.muted("", 12)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(350, 0)
	_content.add_child(_status)
	_next = Button.new()
	_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	_next.pressed.connect(next)
	_content.add_child(_next)


## Ports tutorialStart(): a calm classic battle at normal difficulty.
func start() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	active = true
	step = 0
	_seen = {"speed": false, "paused": false, "resumed": false}
	visible = true
	_content.visible = true
	_show()


func stop() -> void:
	active = false
	visible = false
	finished.emit()


## Ports tutorialNext().
func next() -> void:
	if step >= LESSONS.size() - 1:
		stop()
		return
	step += 1
	Game.set_selection([])
	Game.set_speed(0)
	_setup(LESSONS[step][0])
	_show()


func _setup(id: String) -> void:
	var G := Game.G
	match id:
		"hospital":
			var men: Array = Game.in_t(1, 0).filter(func(s): return s.role == "line" and not s.wounded)
			if not men.is_empty():
				men[0].wounded = true
				Game.duties.queue_hospital_evac(men[0])
		"assault":
			G.dayMinute = maxf(G.dayMinute, 600.0) if G.dayMinute < 1080 else 600.0


func _show() -> void:
	var lesson: Array = LESSONS[step]
	_counter.text = "FIELD TRAINING · %d / %d" % [step + 1, LESSONS.size()]
	_title.text = lesson[1]
	var text: String = lesson[2]
	for action in UserSettings.CONTROLS:
		text = text.replace("{%s}" % action, UserSettings.key_label(action))
	_text.text = text
	_next.text = "Finish training" if step == LESSONS.size() - 1 else "Next lesson"


## Ports tutorialObserve(): notes what the player has done.
func observe(hud: Hud) -> void:
	var G := Game.G
	var id: String = LESSONS[step][0]
	var sel := Game.selected_men()
	if sel.size() >= 2:
		_seen.group = true
	if sel.size() >= 3 and sel.all(func(s): return s.t == sel[0].t):
		_seen.line = true
	if G.moves.any(func(m): return m.side == 0):
		_seen.moved = true
	if hud.journal_panel.visible:
		_seen.journal = true
	if hud.command_panel.visible or hud.orders.object == "hq":
		_seen.command = true
	if G.timeSpeed > 1:
		_seen.speed = true
	if not G.running:
		_seen.paused = true
	elif _seen.paused:
		_seen.resumed = true
	if G.trenches.any(func(t): return t.get("project") != null):
		_seen.works = true
	if G.serviceRecord.shells.shell + G.serviceRecord.shells.gas + G.serviceRecord.shells.smoke > 0 or not G.pending.filter(func(p): return p.kind == "gun").is_empty():
		_seen.guns = true
	if G.attackPending or G.assault[0] != null:
		_seen.assault = true
	var done := _done(id)
	_next.disabled = not done
	_status.text = "Done. Continue when you are ready." if done else "To continue: " + _todo(id)


func _done(id: String) -> bool:
	match id:
		"company":
			return _seen.get("group", false)
		"lines":
			return _seen.get("line", false)
		"movement":
			return _seen.get("moved", false)
		"journal":
			return _seen.get("journal", false)
		"command":
			return _seen.get("command", false)
		"time":
			return _seen.speed and _seen.paused and _seen.resumed
		"works":
			return _seen.get("works", false)
		"guns":
			return _seen.get("guns", false)
		"assault":
			return _seen.get("assault", false)
	return true


func _todo(id: String) -> String:
	match id:
		"company":
			return "select two soldiers."
		"lines":
			return "click a friendly flag."
		"movement":
			return "send men to a neighbouring line."
		"journal":
			return "open the company journal."
		"command":
			return "open the officers' tent."
		"time":
			return "change the game speed, then pause and resume."
		"works":
			return "order a trench work."
		"guns":
			return "fire a field gun."
		"assault":
			return "order an assault."
	return ""
