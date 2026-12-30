class_name StartScreen
extends CenterContainer
## New-game screen: game mode and difficulty.

signal begin(mode: String, difficulty: String, map: String)
signal load_requested
signal training_requested
signal settings_requested

var mode := "classic"
var difficulty := "line"
## The battlefield: a choice in the sandbox only, for now.
var map := Config.FIRST_MAP
var _maps: HBoxContainer
var _groups := {}
var _load: Button
var _message: Label


## Behind the menu: the front at last light, in the battlefield's own browns.
## A low glow over the far trenches, broken trees and the wire before them.
const SKY := Color("#15171a")
const GLOW := Color("#4d3826")
const RIDGE := Color("#241d17")
const NEAR := Color("#12110d")


func _draw() -> void:
	var line := size.y * 0.72
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, line), Vector2(0, line)]),
		PackedColorArray([SKY, SKY, GLOW, GLOW]))
	draw_rect(Rect2(0, line - 1.0, size.x, size.y - line + 1.0), GLOW)
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	var far := _ridge(random, line, 14.0, RIDGE)
	for i in 9:
		_stump(random, far, size.x * (i + random.randf_range(0.2, 0.8)) / 9.0, size.y * random.randf_range(0.05, 0.13), RIDGE)
	var front := size.y * 0.86
	var close := _ridge(random, front, 20.0, NEAR)
	for i in 4:
		_stump(random, close, size.x * [0.05, 0.17, 0.85, 0.95][i], size.y * random.randf_range(0.16, 0.3), NEAR)
	_wire(random, close)


## Broken ground from one side of the window to the other, filled to the foot.
## Gives back its height at every STEP, for what stands on it.
const STEP := 22.0

func _ridge(random: RandomNumberGenerator, y: float, rough: float, colour: Color) -> PackedFloat32Array:
	var heights := PackedFloat32Array([y])
	var a := Vector2(0, y)
	while a.x < size.x:
		var b := Vector2(a.x + STEP, y + random.randf_range(-rough, rough))
		draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, size.y + 1.0), Vector2(a.x, size.y + 1.0)]), colour)
		heights.append(b.y)
		a = b
	return heights


## The height of a ridge at x.
static func _ground(heights: PackedFloat32Array, x: float) -> float:
	var at := clampf(x / STEP, 0.0, heights.size() - 1.0)
	var i := int(at)
	return lerpf(heights[i], heights[mini(i + 1, heights.size() - 1)], at - i)


## A shelled tree: a tapering trunk, snapped off, with a limb or two left.
## It stands on the ridge at x: the trunk goes on below the ground, whose colour
## it shares, and spreads into roots, so that no slope shows under it.
func _stump(random: RandomNumberGenerator, ground: PackedFloat32Array, x: float, high: float, colour: Color) -> void:
	var lean := random.randf_range(-0.12, 0.12) * high
	var wide := high * 0.07 + 2.0
	var foot := Vector2(x, _ground(ground, x))
	var top := foot + Vector2(lean, -high)
	var deep := foot.y
	for k in range(-5, 6):
		deep = maxf(deep, _ground(ground, x + wide * 0.38 * k))
	deep += 2.0
	for side: float in [-1.0, 1.0]:
		var root := x + side * wide * 1.9
		draw_colored_polygon(PackedVector2Array([Vector2(x, deep), foot + Vector2(0, -wide * 1.6), foot + Vector2(side * wide * 0.85, -wide * 1.6),
			foot + Vector2(side * wide * 1.15, -wide * 0.5), Vector2(root, _ground(ground, root) + 1.0), Vector2(root, deep + 1.0)]), colour)
	draw_colored_polygon(PackedVector2Array([foot + Vector2(-wide, 0), top + Vector2(-wide * 0.5, 4), top + Vector2(-wide * 0.1, -wide),
		top + Vector2(wide * 0.5, 2), foot + Vector2(wide, 0), Vector2(x + wide, deep), Vector2(x - wide, deep)]), colour)
	for k in random.randi_range(1, 3):
		var from := foot.lerp(top, random.randf_range(0.45, 0.85))
		var way := -1.0 if random.randf() < 0.5 else 1.0
		draw_line(from, from + Vector2(way * high * random.randf_range(0.12, 0.26), -high * random.randf_range(0.08, 0.2)), colour, wide * 0.6)


## Leaning pickets with wire looped between them.
func _wire(random: RandomNumberGenerator, ground: PackedFloat32Array) -> void:
	var last := Vector2.INF
	var x := -20.0
	while x < size.x + 80.0:
		var foot := Vector2(x, _ground(ground, x) + 6.0)
		var head := foot + Vector2(random.randf_range(-8, 8), -random.randf_range(44, 58))
		draw_line(foot, head, NEAR, 3.0)
		if last != Vector2.INF:
			for drop: float in [8.0, 20.0]:
				var points := PackedVector2Array()
				for k in 13:
					var f := k / 12.0
					points.append(last.lerp(head, f) + Vector2(0, drop + 12.0 * sin(PI * f)))
				draw_polyline(points, NEAR, 1.4, true)
		last = head
		x += random.randf_range(62, 96)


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
	box.custom_minimum_size = Vector2(880, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := UiTheme.text_label("HOLD THE LINE", 28, UiTheme.ACCENT, UiTheme.bold(), false)
	title.add_theme_constant_override("outline_size", 0)
	box.add_child(_spaced(title, 3))
	box.add_child(UiTheme.text_label("Keep the company supplied, rested and ready. Select a soldier for orders, a field gun for shells or gas, and Officers for reports and support.", 14, UiTheme.SOFT))
	var modes := []
	for key in Config.MODE_ORDER:
		modes.append([key, Config.GAME_MODES[key].label, Config.GAME_MODES[key].detail])
	box.add_child(_choice("Game mode", "mode", modes))
	var levels := []
	for key in Config.DIFFICULTY_ORDER:
		levels.append([key, Config.DIFFICULTY_LEVELS[key].label, DESCRIPTIONS.get(key, "")])
	box.add_child(_choice("Difficulty", "difficulty", levels))
	_maps = HBoxContainer.new()
	_maps.add_theme_constant_override("separation", 8)
	_maps.add_child(UiTheme.text_label("Battlefield", 14, UiTheme.LEGEND, UiTheme.bold(), false))
	for key in Config.MAPS:
		var sector: FieldMap = load(Config.MAPS[key])
		var pick := func():
			map = key
			_sync()
		var b := UiTheme.make_button(sector.label, "small", pick)
		b.tooltip_text = sector.detail
		b.set_meta("value", key)
		_maps.add_child(b)
	box.add_child(_maps)
	_selected = UiTheme.text_label("", 14, UiTheme.ACCENT, UiTheme.bold())
	box.add_child(_selected)
	_keys = UiTheme.rich("", 14, UiTheme.SOFT)
	box.add_child(_keys)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(UiTheme.make_button("Begin battle", "go", func(): begin.emit(mode, difficulty, map if mode == "sandbox" else Config.FIRST_MAP)))
	var training := UiTheme.make_button("Play Tutorial", "order", func(): training_requested.emit())
	training.tooltip_text = "A guided practice battle, one lesson at a time"
	row.add_child(training)
	var settings := UiTheme.make_button("Settings", "order", func(): settings_requested.emit())
	settings.tooltip_text = "Settings · %s" % UserSettings.key_label("settings")
	row.add_child(settings)
	_saved = UiTheme.text_label("", 14, UiTheme.SOFT)
	box.add_child(_saved)
	_load = UiTheme.make_button("Load saved game", "order", func(): load_requested.emit())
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
	_sync()
	var save = Game.campaign.read_save()
	_load.visible = save != null
	_saved.visible = save != null
	if save != null:
		var g: Dictionary = save.game
		_saved.text = "Saved game: %s · %s" % [Config.GAME_MODES[g.mode].label, Config.DIFFICULTY_LEVELS[g.difficulty].label]
	_message.text = ""
	_message.visible = false
	_keys.text = "[b]%s[/b] Company Journal · [b]%s[/b] Calendar · [b]%s[/b] Trench works · [b]%s[/b] Deployment · [b]%s[/b] Game speed · [b]%s[/b] Pause · [b]Esc[/b] Menu" % [
		UserSettings.key_label("journal"), UserSettings.key_label("calendar"), UserSettings.key_label("works"),
		UserSettings.key_label("deployment"), UserSettings.key_label("watch"), UserSettings.key_label("pause")]


func set_message(text: String) -> void:
	_message.text = text
	_message.visible = text != ""


## A fieldset with a gold legend and its choices side by side.
func _choice(title: String, field: String, options: Array) -> Control:
	var frame := PanelContainer.new()
	var b := UiTheme.box(Color(0, 0, 0, 0), UiTheme.FIELDSET, 0, 10, 10)
	b.content_margin_top = 16
	frame.add_theme_stylebox_override("panel", b)
	var holder := Control.new()
	var box := VBoxContainer.new()
	frame.add_child(box)
	var grid := GridContainer.new()
	# The difficulties, with a line or two each, stand in one row.
	grid.columns = 4 if field == "difficulty" else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	_groups[field] = []
	for option in options:
		var card := OptionCard.new(option[1], option[2])
		card.set_meta("value", option[0])
		card.pressed.connect(func():
			set(field, option[0])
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
	if _maps != null:
		_maps.visible = mode == "sandbox"
		for b in _maps.get_children():
			if b is Button:
				b.text = ("✓ " if b.get_meta("value") == map else "") + (load(Config.MAPS[b.get_meta("value")]) as FieldMap).label
	if _selected != null:
		_selected.text = "%s · %s" % [Config.GAME_MODES[mode].label, Config.DIFFICULTY_LEVELS[difficulty].label]
		if mode == "sandbox":
			_selected.text += " · " + (load(Config.MAPS[map]) as FieldMap).detail
