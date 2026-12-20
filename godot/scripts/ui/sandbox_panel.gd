class_name SandboxPanel
extends PanelContainer
## The sandbox panel (F9, sandbox games only): a button for everything in
## Sandbox.ACTIONS, grouped by section, and the last thing done.

var _said: Label
var _toggles := {}


func _ready() -> void:
	visible = false
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.13, 0.145, 0.11, 0.95), UiTheme.PANEL_BORDER, 5, 12, 10))
	custom_minimum_size = Vector2(340, 0)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	add_child(outer)
	var top := HBoxContainer.new()
	outer.add_child(top)
	var title := UiTheme.heading("SANDBOX", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(UiTheme.make_button("F9 · Close", "close", func(): visible = false))
	_said = UiTheme.text_label("Everything here happens at once. The journal (Tab) keeps the record.", 12, UiTheme.MUTED)
	_said.custom_minimum_size.x = 316
	outer.add_child(_said)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	scroll.add_child(body)
	for section in Sandbox.SECTIONS:
		body.add_child(UiTheme.heading(section.to_upper(), 12))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		body.add_child(flow)
		for id in Sandbox.ACTIONS:
			if Sandbox.ACTIONS[id][0] != section:
				continue
			var b := UiTheme.make_button(Sandbox.ACTIONS[id][1], "small", _press.bind(id))
			b.focus_mode = Control.FOCUS_NONE
			flow.add_child(b)
			if id in Sandbox.TOGGLES:
				_toggles[id] = b


func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()


func _process(_delta: float) -> void:
	if not visible:
		return
	var parent := get_parent() as Control
	if parent != null:
		size = Vector2(custom_minimum_size.x, parent.size.y - 52.0 - 80.0)
		position = Vector2(parent.size.x - size.x - 14.0, 52.0)


func _press(id: String) -> void:
	var said: String = Game.sandbox.run(id)
	if said != "":
		_said.text = said.substr(0, 1).to_upper() + said.substr(1)
	_refresh()


func _refresh() -> void:
	if not Sandbox.active():
		return
	for id in _toggles:
		var on := bool(Game.G.sandbox.get(id, false))
		(_toggles[id] as Button).text = "%s · %s" % [Sandbox.ACTIONS[id][1], "ON" if on else "off"]
