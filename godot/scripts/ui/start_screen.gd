class_name StartScreen
extends CenterContainer
## New-game screen: game mode and difficulty.

signal begin(view: String, mode: String, difficulty: String)
signal load_requested
signal training_requested
signal settings_requested

## Battlefield view: "top" (2D top-down) or "angled" (2.5D).
var view := "angled"
var mode := "classic"
var difficulty := "line"
var _groups := {}
var _load: Button
var _message: Label


## Behind the menu: dark, like the battlefield at night, rather than the empty scene.
const BACKDROP := Color("#171914")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)


## The original's difficulty descriptions (newGameSetupMarkup).
const DESCRIPTIONS := {
	"reserve": "Slower morale wear · rare, smaller attacks · generous, reliable food.",
	"line": "Current balance for morale, attacks and rations.",
	"front": "Faster morale wear · larger, more frequent attacks · two enemy machine guns per held trench · tighter food.",
	"verdun": "Severe morale wear · heavy, frequent attacks · three enemy machine guns per held trench · scarce food and disrupted wagons.",
}

var _selected: Label
var _keys: RichTextLabel
var _saved: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SETUP_BOX, UiTheme.SETUP_BORDER, 7, 24, 24))
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(670, 0)
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := UiTheme.text_label("HOLD THE LINE", 28, UiTheme.ACCENT, UiTheme.bold(), false)
	title.add_theme_constant_override("outline_size", 0)
	box.add_child(_spaced(title, 3))
	box.add_child(UiTheme.text_label("Keep the company supplied, rested and ready. Select a soldier for orders, a field gun for shells or gas, and Officers for reports and support.", 14, UiTheme.SOFT))
	UserSettings.ensure_loaded()
	view = UserSettings.battlefield_view
	box.add_child(_choice("Battlefield view", "view", [["top", "2D · Top-down", ""], ["angled", "2.5D · Angled", ""]]))
	var modes := []
	for key in Config.MODE_ORDER:
		modes.append([key, Config.GAME_MODES[key].label, Config.GAME_MODES[key].detail])
	box.add_child(_choice("Game mode", "mode", modes))
	var levels := []
	for key in Config.DIFFICULTY_ORDER:
		levels.append([key, Config.DIFFICULTY_LEVELS[key].label, DESCRIPTIONS.get(key, "")])
	box.add_child(_choice("Difficulty", "difficulty", levels))
	_selected = UiTheme.text_label("", 14, UiTheme.ACCENT, UiTheme.bold())
	box.add_child(_selected)
	_keys = UiTheme.rich("", 14, UiTheme.SOFT)
	box.add_child(_keys)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(UiTheme.make_button("Begin battle", "primary", func(): begin.emit(view, mode, difficulty)))
	var training := UiTheme.make_button("Play Tutorial", "primary", func(): training_requested.emit())
	training.tooltip_text = "A guided practice battle, one lesson at a time"
	row.add_child(training)
	var settings := UiTheme.make_button("Settings", "primary", func(): settings_requested.emit())
	settings.tooltip_text = "Settings · %s" % UserSettings.key_label("settings")
	row.add_child(settings)
	_saved = UiTheme.text_label("", 14, UiTheme.SOFT)
	box.add_child(_saved)
	_load = UiTheme.make_button("Load saved game", "primary", func(): load_requested.emit())
	_load.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(_load)
	_message = UiTheme.text_label("", 14, UiTheme.SOFT)
	box.add_child(_message)
	_sync()
	refresh()


## Letter spacing, as the original's h1 (letter-spacing: 3px).
static func _spaced(label: Label, spacing: int) -> Label:
	var f := FontVariation.new()
	f.base_font = label.get_theme_font("font")
	f.spacing_glyph = spacing
	label.add_theme_font_override("font", f)
	return label


## Shows the start screen again, offering the saved game if there is one.
func refresh() -> void:
	visible = true
	UserSettings.ensure_loaded()
	view = UserSettings.battlefield_view
	_sync()
	var save = Game.campaign.read_save()
	_load.visible = save != null
	_saved.visible = save != null
	if save != null:
		var g: Dictionary = save.game
		_saved.text = "Saved game: %s · %s" % [Config.GAME_MODES[g.mode].label, Config.DIFFICULTY_LEVELS[g.difficulty].label]
	_message.text = ""
	_message.visible = false
	_keys.text = "[b]%s[/b] Company Journal · [b]%s[/b] Calendar · [b]%s[/b] Trench works · [b]%s[/b] Deployment · [b]%s[/b] Game speed · [b]Space[/b] Pause" % [
		UserSettings.key_label("journal"), UserSettings.key_label("calendar"), UserSettings.key_label("works"),
		UserSettings.key_label("deployment"), UserSettings.key_label("watch")]


func set_message(text: String) -> void:
	_message.text = text
	_message.visible = text != ""


## A fieldset with a gold legend and two columns of choices.
func _choice(title: String, field: String, options: Array) -> Control:
	var frame := PanelContainer.new()
	var b := UiTheme.box(Color(0, 0, 0, 0), UiTheme.FIELDSET, 0, 10, 10)
	b.content_margin_top = 16
	frame.add_theme_stylebox_override("panel", b)
	var holder := Control.new()
	var box := VBoxContainer.new()
	frame.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_groups[field] = []
	for option in options:
		var card := OptionCard.new(option[1], option[2])
		card.set_meta("value", option[0])
		card.pressed.connect(func():
			set(field, option[0])
			if field == "view":
				UserSettings.set_view(option[0])
			_sync())
		grid.add_child(card)
		_groups[field].append(card)
	# The legend sits on the frame's top border.
	var wrap := MarginContainer.new()
	wrap.add_theme_constant_override("margin_top", 9)
	wrap.add_child(frame)
	holder.queue_free()
	var legend_box := PanelContainer.new()
	legend_box.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SETUP_BOX, Color(0, 0, 0, 0), 0, 6, 0, 0))
	legend_box.add_child(UiTheme.text_label(title, 14, UiTheme.LEGEND, UiTheme.bold(), false))
	legend_box.position = Vector2(11, -10)
	legend_box.top_level = false
	var stack := Control.new()
	stack.custom_minimum_size = Vector2.ZERO
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(legend_box)
	wrap.add_child(stack)
	stack.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return wrap


func _sync() -> void:
	for field in _groups:
		for card in _groups[field]:
			card.selected = card.get_meta("value") == get(field)
	if _selected != null:
		_selected.text = "%s · %s" % [Config.GAME_MODES[mode].label, Config.DIFFICULTY_LEVELS[difficulty].label]
