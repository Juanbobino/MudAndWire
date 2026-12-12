class_name Hud
extends Control
## Battle interface: status line, speed and view controls, the message feed,
## the selection panel with move and assault orders, short notices and the
## end-of-battle report.

signal view_requested(view: String)
signal new_battle_requested

var status: Label
var combat_status: Label
var recall_button: Button
var end_panel: PanelContainer
var end_title: Label
var end_text: Label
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
	var status_box := VBoxContainer.new()
	top.add_child(status_box)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 13)
	status_box.add_child(status)
	combat_status = UiTheme.muted("")
	combat_status.add_theme_font_size_override("font_size", 12)
	status_box.add_child(combat_status)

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

	recall_button = Button.new()
	recall_button.text = "Sound the recall"
	recall_button.tooltip_text = "Turn the assault wave back to its own trench"
	recall_button.visible = false
	recall_button.pressed.connect(Game.combat.order_recall)
	add_child(recall_button)
	recall_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	recall_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	recall_button.position.y += 44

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

	end_panel = PanelContainer.new()
	end_panel.custom_minimum_size = Vector2(460, 0)
	end_panel.visible = false
	add_child(end_panel)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	end_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 10)
	end_panel.add_child(end_box)
	end_title = UiTheme.heading("")
	end_box.add_child(end_title)
	end_text = Label.new()
	end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_box.add_child(end_text)
	var again := Button.new()
	again.text = "New battle"
	again.pressed.connect(func(): new_battle_requested.emit())
	end_box.add_child(again)

	Game.toast_requested.connect(_toast)
	Game.game_over.connect(_game_over)
	Game.selection_changed.connect(_refresh_selection)
	Game.game_started.connect(_refresh_selection)
	Game.game_started.connect(func(): end_panel.visible = false)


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
	combat_status.text = _combat_text()
	recall_button.visible = Game.combat.can_recall()
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_label.modulate.a = clampf(_toast_time, 0.0, 1.0)
	if not G.selection.is_empty():
		_refresh_selection()


## One line on the fighting: who holds the front, company morale, and any assault.
func _combat_text() -> String:
	var G := Game.G
	var parts := ["Front: %s" % Game.tn(G.F).capitalize(), "Morale %d%%" % roundi(G.sides[0].morale)]
	var ours = G.assault[0]
	var theirs = G.assault[1]
	if G.attackPending:
		parts.append("Assault forming at the parapet")
	elif ours != null:
		if ours.engaged:
			parts.append("Fighting in the %s" % Game.tn(ours.to))
		elif ours.returning:
			parts.append("Assault falling back")
		else:
			parts.append("Assault %d%% across" % roundi(ours.pos * 100))
	if theirs != null:
		parts.append("ENEMY IN YOUR TRENCH" if theirs.engaged else "ENEMY ASSAULT INCOMING")
	elif G.ai.phase == "warned":
		parts.append("Enemy preparing to attack")
	elif G.sides[0].cool.attack > 0 and ours == null:
		parts.append("Next assault in %ds" % ceili(G.sides[0].cool.attack))
	return " · ".join(parts)


func _game_over(text: String, won: bool) -> void:
	end_title.text = "VICTORY" if won else "DEFEAT"
	var G := Game.G
	end_text.text = "%s\n\nDay %d · %d of your men killed · %d still with the company." % [
		text, G.dayCount, G.campaignLosses, G.men.filter(func(s): return s.alive and s.side == 0).size()]
	end_panel.visible = true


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
			_role_note(s)]
	else:
		var rounds := 0
		var morale := 0.0
		for s in men:
			rounds += s.rounds
			morale += Game.soldier_morale(s)
		selection_detail.text = "%d selected · %d rounds · %d%% morale" % [men.size(), rounds, roundi(morale / men.size())]
	var destinations := Game.move_destinations()
	var front_line := men.any(func(s): return s.role == "line" and s.t == Game.G.F)
	var blocker := Game.combat.attack_blocker() if front_line else ""
	var key := "%s|%s|%s" % [destinations, front_line, blocker]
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
	if front_line and Game.G.F < 5:
		var attack := Button.new()
		attack.text = "Over the top → " + Game.tn(Game.G.F + 1).capitalize()
		attack.disabled = blocker != ""
		attack.tooltip_text = blocker if blocker != "" else "Blow the whistle: the selected riflemen assault the enemy line."
		attack.pressed.connect(Game.combat.order_attack)
		move_buttons.add_child(attack)
	if destinations.is_empty() and not front_line:
		move_buttons.add_child(UiTheme.muted("Select riflemen in one line to give move orders."))


func _role_note(s: Dictionary) -> String:
	if s.wounded:
		return " · wounded"
	match s.role:
		"move":
			return " · on the move"
		"mg":
			return " · machine gun crew"
		"assault":
			return " · in the assault"
		"retreat":
			return " · falling back"
	return ""
