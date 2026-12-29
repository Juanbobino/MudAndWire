class_name GameMenu
extends PaperSheet
## The menu behind Escape: the battle stands still while it is open. Settings,
## saving and loading, and the way back to the main menu.

signal settings_requested
signal journal_requested
## Out of the battle, saved or not.
signal leave_requested(save: bool)

var _was_running := false
var _message: Label
var _asked: VBoxContainer
var _training := false


func _init() -> void:
	super(400.0, 30.0)


func open(training := false) -> void:
	if visible:
		return
	_training = training
	_was_running = Game.G.running
	Game.G.running = false
	_build()
	visible = true
	UiTheme.settle(self)


## Back to the battle, as it was going before.
func close() -> void:
	if visible:
		visible = false
		Game.G.running = _was_running


func _build() -> void:
	clear()
	body.add_theme_constant_override("separation", 8)
	var G := Game.G
	var top := kicker("THE BATTLE WAITS")
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title("Day %d · %s" % [G.dayCount, Game.clock_text()], 26)
	var under := para("Training" if _training else "%s · %s" % [Config.GAME_MODES[G.mode].label, Config.DIFFICULTY_LEVELS[G.difficulty].label], null, 13, UiTheme.PAPER_MUTED)
	under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_entry("Resume", close, true)
	_entry("Settings", func(): settings_requested.emit())
	if not _training:
		if not Game.billets.resting():
			_entry("Company Journal", func():
				close()
				journal_requested.emit())
		_entry("Save game", func(): say(Game.campaign.save_game()))
		if Game.campaign.has_save():
			_entry("Load saved game", func(): _ask("Give up this position for the saved game?", [["Load it", _load]]))
	_entry("Main menu", func():
		if _training:
			_leave(false)
		else:
			_ask("Leave this battle?" + (" Saving replaces your earlier saved game." if Game.campaign.has_save() else ""),
				[["Save and leave", _leave.bind(true)], ["Leave without saving", _leave.bind(false)]]))
	_asked = VBoxContainer.new()
	_asked.add_theme_constant_override("separation", 8)
	_asked.visible = false
	body.add_child(_asked)
	_message = para("", null, 13)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.visible = false


func _entry(text: String, action: Callable, first := false) -> void:
	var b := UiTheme.make_button(text, "paper" if first else "paper_line", action)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.focus_mode = Control.FOCUS_NONE
	body.add_child(b)


func _ask(question: String, answers: Array) -> void:
	_message.visible = false
	for child in _asked.get_children():
		_asked.remove_child(child)
		child.queue_free()
	_asked.add_child(rule())
	para(question, _asked, 13).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_asked.add_child(row)
	for a in answers:
		paper_button(a[0], a[1], row)
	for b in row.get_children():
		UiTheme.style(b, "paper_small")
	_asked.visible = true
	UiTheme.settle(self)


func say(text: String) -> void:
	_asked.visible = false
	_message.text = text
	_message.visible = text != ""
	UiTheme.settle(self)


func _load() -> void:
	var said: String = Game.campaign.load_game()
	if said.begins_with("There is no"):
		say(said)
		return
	visible = false
	Game.G.running = Game.G.result == ""
	Game.toast(said)


func _leave(save: bool) -> void:
	leave_requested.emit(save)
