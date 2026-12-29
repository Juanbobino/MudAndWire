class_name SettingsPanel
extends PanelContainer
## Settings: sound levels, background effects, colour accessibility and key
## bindings. Ports settingsMarkup() and mwSettingsAction() of settings.js.

signal colours_changed

var _box: VBoxContainer
var _waiting := ""
var _message: Label
var _key_buttons := {}
## The sound controls and colour menu, so Reset all can show the defaults.
var _sound_controls := {}
var _colours: OptionButton


var _follow: CheckBox
var _tips: CheckBox


func _ready() -> void:
	UserSettings.ensure_loaded()
	custom_minimum_size = Vector2(474, 0)
	visible = false
	var outer := VBoxContainer.new()
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := UiTheme.heading("Settings")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.pressed.connect(func(): visible = false)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 8)
	var clear := MarginContainer.new()
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear.add_theme_constant_override("margin_right", 14)
	scroll.add_child(clear)
	clear.add_child(_box)

	_box.add_child(UiTheme.heading("Sound", 12))
	_slider("Ambient sound", "ambientVolume")
	_slider("Battle sounds", "combatVolume")
	_slider("Interface sounds", "interfaceVolume")
	_check("Ambient sound on", "ambientEnabled")
	_check("Background effects (aircraft overhead)", "backgroundEffects")
	_check("Mute all sound", "muted")

	_box.add_child(UiTheme.heading("Colour accessibility", 12))
	var colours := OptionButton.new()
	for i in UserSettings.COLOUR_ORDER.size():
		var mode: String = UserSettings.COLOUR_ORDER[i]
		colours.add_item(UserSettings.COLOUR_MODES[mode].label, i)
		if mode == UserSettings.colour_mode:
			colours.select(i)
	_colours = colours
	colours.item_selected.connect(func(i):
		UserSettings.colour_mode = UserSettings.COLOUR_ORDER[i]
		UserSettings.save()
		colours_changed.emit())
	_box.add_child(colours)
	_box.add_child(_note("Changes the friendly and enemy flag colours. Flags also differ in shape and side, so colour is never the only cue."))

	_follow = CheckBox.new()
	_follow.text = "Follow attacks with the camera"
	_follow.button_pressed = UserSettings.battle_camera
	_follow.toggled.connect(func(on):
		UserSettings.battle_camera = on
		UserSettings.save())
	_box.add_child(_follow)
	_box.add_child(_note("The view goes to the fighting when a side attacks, and back when it is over. Scroll or drag to take it over yourself."))

	_box.add_child(UiTheme.heading("Tips", 12))
	_tips = CheckBox.new()
	_tips.text = "Explain new things the first time they happen"
	_tips.button_pressed = UserSettings.tips
	_tips.toggled.connect(func(on):
		UserSettings.tips = on
		UserSettings.save())
	_box.add_child(_tips)
	var again := Button.new()
	again.text = "Show every tip again"
	again.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	again.pressed.connect(func():
		UserSettings.tips_seen = {}
		_tips.button_pressed = true
		UserSettings.save()
		again.text = "They will come again")
	_box.add_child(again)

	_box.add_child(UiTheme.heading("Keys", 12))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	_box.add_child(grid)
	for action in UserSettings.CONTROLS:
		var label := Label.new()
		label.text = UserSettings.CONTROLS[action].label
		label.custom_minimum_size = Vector2(260, 0)
		grid.add_child(label)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 0)
		b.pressed.connect(func():
			_waiting = action
			_refresh_keys())
		grid.add_child(b)
		_key_buttons[action] = b
	for fixed in UserSettings.FIXED:
		var label := Label.new()
		label.text = fixed[0]
		grid.add_child(label)
		var key := UiTheme.muted(fixed[1])
		key.add_theme_font_override("font", UiTheme.label_font())
		grid.add_child(key)
	var reset := Button.new()
	reset.text = "Restore default keys"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func():
		UserSettings.reset_keys()
		_message.text = "Default keys restored."
		_refresh_keys())
	var reset_all := Button.new()
	reset_all.text = "Reset all settings"
	reset_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset_all.tooltip_text = "Sound, colours and keys back to their defaults"
	reset_all.pressed.connect(_reset_all)
	var resets := HBoxContainer.new()
	resets.add_theme_constant_override("separation", 8)
	_box.add_child(resets)
	resets.add_child(reset)
	resets.add_child(reset_all)
	_message = UiTheme.muted("", 12)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(420, 0)
	_box.add_child(_message)
	_box.add_child(_note("Drag the ground to move the view, or use the arrow keys. Shift-click adds soldiers to a selection; Shift-drag draws a box round several. Escape closes menus, or opens the game menu, and cannot be rebound."))
	_refresh_keys()


func _note(text: String) -> Label:
	var label := UiTheme.muted(text, 12)
	label.custom_minimum_size = Vector2(420, 0)
	return label


func _slider(text: String, key: String) -> void:
	var row := HBoxContainer.new()
	_box.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(170, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Sound.settings[key]
	_sound_controls[key] = slider
	slider.custom_minimum_size = Vector2(240, 0)
	slider.value_changed.connect(func(v):
		Sound.settings[key] = v
		UserSettings.save())
	row.add_child(slider)


func _check(text: String, key: String) -> void:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = Sound.settings[key]
	_sound_controls[key] = box
	box.toggled.connect(func(on):
		Sound.settings[key] = on
		UserSettings.save())
	_box.add_child(box)


## Ports the resetAll action: every setting back to its default.
func _reset_all() -> void:
	UserSettings.reset_all()
	for key in _sound_controls:
		var control = _sound_controls[key]
		if control is HSlider:
			control.set_value_no_signal(Sound.settings[key])
		else:
			control.set_pressed_no_signal(Sound.settings[key])
	_follow.set_pressed_no_signal(UserSettings.battle_camera)
	_tips.set_pressed_no_signal(UserSettings.tips)
	_colours.select(UserSettings.COLOUR_ORDER.find(UserSettings.colour_mode))
	colours_changed.emit()
	_waiting = ""
	_message.text = "All settings restored to their defaults."
	_refresh_keys()


func _refresh_keys() -> void:
	for action in _key_buttons:
		_key_buttons[action].text = "Press a key…" if action == _waiting else UserSettings.key_label(action)


## Takes the next key press while a binding is being changed.
func _input(event: InputEvent) -> void:
	if _waiting == "" or not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	if event.keycode == KEY_ESCAPE:
		_message.text = "Binding unchanged."
	else:
		var note := UserSettings.set_binding(_waiting, event.keycode)
		_message.text = note if note != "" else "%s bound to %s." % [UserSettings.CONTROLS[_waiting].label, UserSettings.key_label(_waiting)]
	_waiting = ""
	_refresh_keys()
