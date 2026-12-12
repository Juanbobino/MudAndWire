class_name Hud
extends Control
## Battle interface: status line, speed and view controls, the message feed,
## the selection panel with move orders, and short notices.

signal view_requested(view: String)

var status: Label
var feed: Label
var toast_label: Label
var selection_panel: PanelContainer
var selection_title: Label
var selection_detail: Label
var move_buttons: HBoxContainer
var pause_button: Button
var view_button: Button
var speed_buttons: Array[Button] = []
var _toast_time := 0.0
var _view := "top"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := PanelContainer.new()
	add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 13)
	top.add_child(status)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	add_child(controls)
	controls.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	for i in Game.SPEEDS.size():
		var b := Button.new()
		b.text = "×%d" % Game.SPEEDS[i]
		b.toggle_mode = true
		b.tooltip_text = "Game speed"
		b.pressed.connect(func(): Game.set_speed(i))
		controls.add_child(b)
		speed_buttons.append(b)
	view_button = Button.new()
	view_button.pressed.connect(func(): view_requested.emit("angled" if _view == "top" else "top"))
	controls.add_child(view_button)
	pause_button = Button.new()
	pause_button.pressed.connect(Game.toggle_pause)
	controls.add_child(pause_button)

	var feed_panel := PanelContainer.new()
	feed_panel.custom_minimum_size = Vector2(360, 0)
	add_child(feed_panel)
	feed_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	feed = Label.new()
	feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feed.add_theme_font_size_override("font_size", 12)
	feed.add_theme_color_override("font_color", UiTheme.MUTED)
	feed_panel.add_child(feed)

	selection_panel = PanelContainer.new()
	selection_panel.custom_minimum_size = Vector2(440, 0)
	add_child(selection_panel)
	selection_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	selection_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	selection_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	var sel := VBoxContainer.new()
	selection_panel.add_child(sel)
	selection_title = UiTheme.heading("")
	sel.add_child(selection_title)
	selection_detail = UiTheme.muted("")
	sel.add_child(selection_detail)
	move_buttons = HBoxContainer.new()
	move_buttons.add_theme_constant_override("separation", 8)
	sel.add_child(move_buttons)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	toast_label.add_theme_constant_override("outline_size", 6)
	add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 64)

	Game.toast_requested.connect(_toast)
	Game.selection_changed.connect(_refresh_selection)
	Game.game_started.connect(_refresh_selection)


func set_view(view: String) -> void:
	_view = view
	view_button.text = "View · 2.5D" if view == "angled" else "View · 2D"


func _toast(text: String) -> void:
	toast_label.text = text
	_toast_time = 3.5


func _process(delta: float) -> void:
	if Game.G.is_empty():
		return
	var G := Game.G
	var state := "LIVE BATTLE" if G.running else "PAUSED"
	status.text = "● %s · %s · %s · DAY %d" % [state, String(G.weather).to_upper(), Game.clock_text(), G.dayCount]
	pause_button.text = "Pause" if G.running else "Resume"
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(Game.SPEEDS[i] == G.timeSpeed)
	var lines := []
	for entry in G.feed.slice(0, 4):
		var minute := int(entry.minute)
		lines.append("%02d:%02d · %s" % [minute / 60, minute % 60, entry.text])
	feed.text = "\n".join(lines)
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time, 0.0, 1.0)
	if not G.selection.is_empty():
		_refresh_selection()


func _refresh_selection() -> void:
	var men := Game.selected_men()
	selection_panel.visible = not men.is_empty()
	if men.is_empty():
		return
	var trenches := {}
	for s in men:
		trenches[s.t] = true
	var place: String = Game.tn(men[0].t).capitalize() if trenches.size() == 1 else "Several lines"
	selection_title.text = place.to_upper()
	if men.size() == 1:
		var s: Dictionary = men[0]
		selection_detail.text = "%s %s · %s · %d/10 rounds · %d%% morale%s" % [
			Config.RANK[s.xp], s.name, Config.XPN[s.xp], s.rounds, roundi(Game.soldier_morale(s)),
			" · on the move" if s.role == "move" else (" · machine gun crew" if s.role == "mg" else "")]
	else:
		var rounds := 0
		var morale := 0.0
		for s in men:
			rounds += s.rounds
			morale += Game.soldier_morale(s)
		selection_detail.text = "%d selected · %d rounds · %d%% morale" % [men.size(), rounds, roundi(morale / men.size())]
	var destinations := Game.move_destinations()
	var key := str(destinations)
	if move_buttons.get_meta("key", "") == key:
		return
	move_buttons.set_meta("key", key)
	for child in move_buttons.get_children():
		child.queue_free()
	for t in destinations:
		var b := Button.new()
		b.text = ("← " if t < men[0].t else "→ ") + Game.tn(t).capitalize()
		b.pressed.connect(func(): Game.order_move(t))
		move_buttons.add_child(b)
	if destinations.is_empty():
		move_buttons.add_child(UiTheme.muted("Select riflemen in one line to give move orders."))
