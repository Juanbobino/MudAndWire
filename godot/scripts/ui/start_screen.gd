class_name StartScreen
extends CenterContainer
## New-game screen: battlefield view, game mode and difficulty.

signal begin(view: String, mode: String, difficulty: String)

var view := "top"
var mode := "classic"
var difficulty := "line"
var _groups := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "HOLD THE LINE"
	title.add_theme_color_override("font_color", UiTheme.ACCENT)
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	var intro := UiTheme.muted("Keep the company supplied, rested and ready. Select soldiers, then right-click a neighbouring line to send them there. Click a friendly flag to select that line's riflemen.")
	intro.custom_minimum_size = Vector2(600, 0)
	box.add_child(intro)
	box.add_child(_choice("Battlefield view", "view", [["top", "2D · Top-down", ""], ["angled", "2.5D · Angled", ""]]))
	var modes := []
	for key in Config.MODE_ORDER:
		modes.append([key, Config.GAME_MODES[key].label, Config.GAME_MODES[key].detail])
	box.add_child(_choice("Game mode", "mode", modes))
	var levels := []
	for key in Config.DIFFICULTY_ORDER:
		var d: Dictionary = Config.DIFFICULTY_LEVELS[key]
		levels.append([key, "%s · %s" % [d.label, d.subtitle], d.description])
	box.add_child(_choice("Difficulty", "difficulty", levels))
	var start := Button.new()
	start.text = "Begin battle"
	start.custom_minimum_size = Vector2(160, 40)
	start.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	start.pressed.connect(func(): begin.emit(view, mode, difficulty))
	box.add_child(start)
	_sync()


func _choice(title: String, field: String, options: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_child(UiTheme.heading(title))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_groups[field] = []
	for option in options:
		var button := Button.new()
		button.toggle_mode = true
		button.text = option[1]
		button.tooltip_text = option[2]
		button.custom_minimum_size = Vector2(290, 36)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_meta("value", option[0])
		button.pressed.connect(func():
			set(field, option[0])
			_sync())
		grid.add_child(button)
		_groups[field].append(button)
	return box


func _sync() -> void:
	for field in _groups:
		for button in _groups[field]:
			button.button_pressed = button.get_meta("value") == get(field)
