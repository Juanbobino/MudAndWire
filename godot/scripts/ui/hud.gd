class_name Hud
extends Control
## Battle interface: status line, speed and view controls, the message feed,
## the selection panel with move and assault orders, short notices and the
## end-of-battle report.

signal view_requested(view: String)
signal new_battle_requested
## The player chose a shell for the field gun ("he", "smoke" or "gas").
signal aim_requested(kind: String)

var status: Label
var combat_status: Label
var recall_button: Button
var flare_button: Button
var guns_panel: PanelContainer
var command_panel: CommandPanel
var command_button: Button
var guns_detail: Label
var gun_buttons: Array[Button] = []
var feed: Label
var toast_label: Label
var selection_panel: PanelContainer
var selection_title: Label
var remark_label: Label
var remarks := CompanyRemarks.new()
var selection_detail: Label
var move_buttons: HFlowContainer
var raid_panel: PanelContainer
var journal_button: Button
var journal_panel: JournalPanel
var settings_panel: SettingsPanel
var closing_report: ClosingReport
var tutorial: TutorialGuide
var raid_label: Label
var raid_down: Button
var raid_abort: Button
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
	journal_button = Button.new()
	journal_button.text = "Journal"
	journal_button.tooltip_text = "Orders, dispatches, reports, the field book and saved games (J; O for dispatches)"
	journal_button.pressed.connect(func(): show_journal(not journal_panel.visible))
	controls.add_child(journal_button)
	command_button = Button.new()
	command_button.text = "Officers' tent"
	command_button.tooltip_text = "Stores, trench works, the company and battalion (C)"
	command_button.pressed.connect(func(): show_command(not command_panel.visible))
	controls.add_child(command_button)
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

	flare_button = Button.new()
	flare_button.text = "Fire a Very light"
	flare_button.tooltip_text = "The forward sentry lights up no man's land (F). Costs one work munition; 45 s to reload."
	flare_button.visible = false
	flare_button.pressed.connect(Game.artillery.order_very_light)
	add_child(flare_button)
	flare_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	flare_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	flare_button.position.y += 88

	guns_panel = PanelContainer.new()
	guns_panel.custom_minimum_size = Vector2(300, 0)
	guns_panel.visible = false
	add_child(guns_panel)
	guns_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	guns_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	guns_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	var guns_box := VBoxContainer.new()
	guns_box.add_theme_constant_override("separation", 6)
	guns_panel.add_child(guns_box)
	var guns_head := HBoxContainer.new()
	guns_box.add_child(guns_head)
	var guns_title := UiTheme.heading("FIELD GUNS")
	guns_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guns_head.add_child(guns_title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.pressed.connect(func(): guns_panel.visible = false)
	guns_head.add_child(close)
	guns_detail = UiTheme.muted("")
	guns_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guns_box.add_child(guns_detail)
	var shells := HBoxContainer.new()
	shells.add_theme_constant_override("separation", 6)
	guns_box.add_child(shells)
	for choice in [["he", "High explosive", "Smashes parapets, wire and guns; kills men in the open."],
			["smoke", "Smoke", "A grey screen that drifts on the wind; nobody can shoot straight through it."],
			["gas", "Gas", "A cloud that drifts with the wind. Check which way it blows."]]:
		var b := Button.new()
		b.text = choice[1]
		b.tooltip_text = choice[2]
		b.toggle_mode = true
		var kind: String = choice[0]
		b.pressed.connect(func(): aim_requested.emit(kind))
		b.set_meta("kind", kind)
		shells.add_child(b)
		gun_buttons.append(b)

	command_panel = CommandPanel.new()
	command_panel.visible = false
	add_child(command_panel)
	command_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	command_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	command_panel.position.y += 132

	journal_panel = JournalPanel.new()
	journal_panel.visible = false
	add_child(journal_panel)
	journal_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	journal_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	journal_panel.position.y += 132
	journal_panel.settings_requested.connect(func(): show_settings(true))

	tutorial = TutorialGuide.new()
	add_child(tutorial)
	tutorial.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tutorial.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	tutorial.position.y += 52

	var feed_panel := PanelContainer.new()
	feed_panel.custom_minimum_size = Vector2(360, 0)
	add_child(feed_panel)
	feed_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	feed_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	feed = Label.new()
	feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Keep the log short so it never hides the aid post and the rear routes.
	feed.max_lines_visible = 6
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
	remark_label = Label.new()
	remark_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	remark_label.add_theme_font_size_override("font_size", 13)
	remark_label.visible = false
	sel.add_child(remark_label)
	move_buttons = HFlowContainer.new()
	move_buttons.add_theme_constant_override("h_separation", 8)
	move_buttons.add_theme_constant_override("v_separation", 6)
	sel.add_child(move_buttons)

	# The night raid's own status bar (mwUpdateRaidHud).
	raid_panel = PanelContainer.new()
	raid_panel.custom_minimum_size = Vector2(440, 0)
	raid_panel.visible = false
	add_child(raid_panel)
	raid_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	raid_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 96)
	# Left of centre, clear of the officers' tent on the right.
	raid_panel.position.x -= 100
	var raid_box := VBoxContainer.new()
	raid_panel.add_child(raid_box)
	raid_label = Label.new()
	raid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	raid_label.add_theme_font_size_override("font_size", 13)
	raid_box.add_child(raid_label)
	var raid_row := HBoxContainer.new()
	raid_row.add_theme_constant_override("separation", 8)
	raid_box.add_child(raid_row)
	raid_down = Button.new()
	raid_down.text = "Hold to stay down · Space"
	raid_down.tooltip_text = "Hold the button or Space: the party lies flat and work pauses. Release to move and work."
	raid_down.button_down.connect(func(): Game.raids.set_grounded(true))
	raid_down.button_up.connect(func(): Game.raids.set_grounded(false))
	raid_row.add_child(raid_down)
	raid_abort = Button.new()
	raid_abort.text = "Abort raid"
	raid_abort.pressed.connect(Game.raids.abort_raid)
	raid_row.add_child(raid_abort)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	toast_label.add_theme_constant_override("outline_size", 6)
	add_child(toast_label)
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 64)


	closing_report = ClosingReport.new()
	add_child(closing_report)
	closing_report.grow_horizontal = Control.GROW_DIRECTION_BOTH
	closing_report.grow_vertical = Control.GROW_DIRECTION_BOTH
	closing_report.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	closing_report.new_battle_requested.connect(func():
		closing_report.visible = false
		new_battle_requested.emit())

	settings_panel = SettingsPanel.new()
	add_child(settings_panel)
	settings_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

	Game.toast_requested.connect(_toast)
	Game.game_over.connect(_game_over)
	Game.selection_changed.connect(_refresh_selection)
	Game.game_started.connect(_refresh_selection)
	Game.game_started.connect(func():
		closing_report.visible = false
		if not Game.G.result.is_empty():
			_game_over(Game.G.result, Game.G.won))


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
	recall_button.visible = Game.combat.can_recall() and G.result == ""
	flare_button.visible = Game.is_night() and G.F >= 0 and G.F < 5 and G.result == ""
	var flare_blocker: String = Game.artillery.flare_blocker()
	flare_button.disabled = flare_blocker != ""
	flare_button.tooltip_text = flare_blocker if flare_blocker != "" else "The forward sentry lights up no man's land (F). Costs one work munition; 45 s to reload."
	if guns_panel.visible:
		_refresh_guns()
	_refresh_raid()
	_auto_open()
	var notice := ""
	if G.tour != null:
		var unread := Game.campaign.unread()
		notice = " · new orders" if G.tour.briefingUnread else (" · %d unread" % unread if unread else "")
	elif G.hqOrder != null:
		notice = " · order waiting"
	if G.tour != null and G.hqOrder != null and notice == "":
		notice = " · order waiting"
	journal_button.text = "Journal" + (notice if G.result == "" else "")
	if tutorial.active:
		tutorial.observe(self)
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
	parts.append("Rations %.1f days%s" % [Game.command.ration_days(), " · HUNGRY" if G.hunger > 0 else ""])
	if G.standTo:
		parts.append("STAND-TO")
	if not G.gas.is_empty():
		parts.append("GAS")
	parts.append("Wind → enemy" if G.wind == 1 else "Wind → our line")
	return " · ".join(parts)


## Opens the officers' tent (clicking the tent, or C) at a page.
func show_command(open := true, page := "") -> void:
	if not open:
		command_panel.visible = false
		return
	journal_panel.visible = false
	command_panel.open(page if page != "" else command_panel.tab)


## Ports the mood note of remarks-and-radio.js: a man or a trench may answer
## when picked out with a click.
func company_remark(kind: String, id: int) -> void:
	remarks.choose(CompanyRemarks.target(kind, id))
	_refresh_selection()


## Opens the company journal (J), or a page of it (O opens the dispatches).
func show_journal(open := true, page := "") -> void:
	if not open or Game.G.is_empty():
		journal_panel.visible = false
		return
	command_panel.visible = false
	journal_panel.open(page if page != "" else journal_panel.tab)


func show_settings(open := true) -> void:
	settings_panel.visible = open


## Opens the Monday orders or a new company conversation once the line is quiet.
func _auto_open() -> void:
	var G := Game.G
	if G.result != "" or G.attackPending or G.assault[0] != null or G.assault[1] != null or G.raid != null or tutorial.active:
		return
	if G.ui.get("openScene", "") != "":
		var id: String = G.ui.openScene
		G.ui.openScene = ""
		command_panel.visible = false
		journal_panel.open_scene(id)
	elif G.ui.get("briefing", false):
		G.ui.briefing = false
		show_journal(true, "orders")


## Opens the field-gun orders (clicking the guns, or G).
func show_guns(open := true) -> void:
	guns_panel.visible = open
	if open:
		_refresh_guns()


func _refresh_guns() -> void:
	var G := Game.G
	var s: Dictionary = G.sides[0]
	var state := "Gun ready" if s.gunReload <= 0 else "Reloading · %ds" % ceili(s.gunReload)
	guns_detail.text = "%d/%d shells · %s · shell wagon in %ds\n%s. Shells scatter around the aim point; range, rain, fog and darkness widen it." % [
		s.shells, s.shellCapacity, state, ceili(Game.artillery.SHELL_INTERVAL - G.shellSupply),
		"The wind blows toward the enemy" if G.wind == 1 else "The wind blows back toward our line"]
	var blocker: String = Game.artillery.gun_blocker()
	for b in gun_buttons:
		b.disabled = blocker != ""


## Marks which shell is being aimed.
func set_aiming(kind: String) -> void:
	for b in gun_buttons:
		b.set_pressed_no_signal(b.get_meta("kind") == kind)


func _game_over(text: String, won: bool) -> void:
	journal_panel.visible = false
	command_panel.visible = false
	guns_panel.visible = false
	closing_report.open(tutorial.active)
	if tutorial.active:
		tutorial.active = false
		tutorial.visible = false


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
	var remark := remarks.text()
	remark_label.text = remark
	remark_label.visible = remark != ""
	if men.size() == 1:
		var s: Dictionary = men[0]
		selection_detail.text = "%s %s · %s · %d/10 rounds · %d%% morale · %d%% fatigue%s" % [
			Config.RANK[s.xp], s.name, Config.XPN[s.xp], s.rounds, roundi(Game.soldier_morale(s)),
			roundi(s.fat), _role_note(s)]
	else:
		var rounds := 0
		var morale := 0.0
		var fatigue := 0.0
		for s in men:
			rounds += s.rounds
			morale += Game.soldier_morale(s)
			fatigue += s.fat
		selection_detail.text = "%d selected · %d rounds · %d%% morale · %d%% fatigue" % [
			men.size(), rounds, roundi(morale / men.size()), roundi(fatigue / men.size())]
	var destinations := Game.move_destinations()
	var front_line := men.any(func(s): return s.role == "line" and s.t == Game.G.F)
	var blocker := Game.combat.attack_blocker() if front_line else ""
	var duties := _duty_orders(men)
	var key := "%s|%s|%s|%s" % [destinations, front_line, blocker, duties.map(func(d): return d[0] + d[2])]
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
	for d in duties:
		var b := Button.new()
		b.text = d[0]
		b.disabled = d[2] != ""
		b.tooltip_text = d[2] if d[2] != "" else d[3]
		b.pressed.connect(d[1])
		move_buttons.add_child(b)
	if destinations.is_empty() and not front_line and duties.is_empty():
		move_buttons.add_child(UiTheme.muted("Select riflemen in one line to give move orders."))


## Ports mwUpdateRaidHud(): task, enemy alert and what the party is doing.
func _refresh_raid() -> void:
	var r = Game.G.raid
	raid_panel.visible = r != null
	if r == null:
		return
	var total: float = Raids.TASK_TIME[r.obj]
	var task := "Task complete" if r.done else ("%ds of work remaining" % ceili(maxf(0.0, total - r.work)) if r.phase == "work" \
		else ("Approaching objective" if r.phase == "out" else "Withdrawing"))
	var noise := " · noise risk %d%% per cut" % roundi(Game.raids.noise_risk() * 100) if r.obj == "wire" and r.phase == "work" else ""
	raid_label.text = "NIGHT RAID · %s · %s%s\nEnemy alert %d%% %s · Task %d%%%s%s" % [
		Raids.RAIDS[r.obj], "Spotted · running home" if r.spotted else task,
		" · FLAT ON THE GROUND · task paused" if r.frozen else "",
		roundi(r.alert), _bar(r.alert / 100.0), floori(minf(1.0, r.work / total) * 100), noise,
		" · FLARE LIGHT" if Game.G.flare != null and Game.G.flare.get("lit", false) else ""]
	raid_label.add_theme_color_override("font_color", UiTheme.ACCENT if r.alert >= 60 or r.spotted else UiTheme.TEXT)
	raid_down.disabled = r.fast
	raid_abort.disabled = r.phase == "back"


static func _bar(f: float) -> String:
	var n := clampi(roundi(f * 12), 0, 12)
	return "▮".repeat(n) + "▯".repeat(12 - n)


func _route_sound(i: int) -> bool:
	var routes: Dictionary = Game.G.links[i].routes
	return routes.top.hp >= 100 and routes.bottom.hp >= 100


## Work, rest and stretcher orders for the selection: [label, action, blocker, tooltip].
func _duty_orders(men: Array) -> Array:
	var G := Game.G
	var D := Game.duties
	var R := Game.raids
	var out: Array = []
	if men.size() == 1 and men[0].side == 0:
		var s: Dictionary = men[0]
		if G.reconPlan != null and G.reconPlan.soldierId == s.id:
			out.append(["Cancel recon", func(): R.cancel_recon(), "", "He stays with the company tonight."])
		elif s.role == "line" or Duties.rest_role(s):
			out.append(["Send on recon", func(): R.plan_recon(s), R.recon_blocker(s),
				"A one-man night patrol: leaves after dark with 2 rations, due back at first light (06:00). 10% full report · 30% one part missing · 40% two missing · 20% lost."])
	if men.any(func(s): return s.role == "work" or Duties.rest_role(s)):
		out.append(["Back to duty", D.order_back_to_line, "", "Working parties walk back; sleepers wake and return."])
	var line: Array = men.filter(func(s): return s.role == "line" and not s.wounded)
	if line.is_empty() or line.any(func(s): return s.t != line[0].t):
		return out
	var t: int = line[0].t
	var T: Dictionary = G.trenches[t]
	out.append(["Rebuild parapet (%d%%)" % roundi(T.cond), func(): D.order_selection_work("parapet"),
		"The parapet is sound" if T.cond >= 100 else "", "The party digs until the parapet is whole, out of the firing line."])
	if t > 0:
		out.append(["Dig route ←", func(): D.order_selection_work("linkRear"),
			"The route to the rear is sound" if _route_sound(t - 1) else "", "Repair the weaker communication trench toward the rear."])
	if t < G.F:
		out.append(["Dig route →", func(): D.order_selection_work("linkFwd"),
			"The route forward is sound" if _route_sound(t) else "", "Repair the weaker communication trench toward the front."])
	out.append(["Rest", D.order_rest, "" if D.rest_danger(line[0]) == "" else "Too dangerous to rest: " + D.rest_danger(line[0]),
		"Stand the men down to sleep — in the dugout if the trench has one."])
	if t == G.F and G.F < 5 and Game.is_night():
		var why := R.raid_blocker(men)
		for obj in Raids.RAID_ORDER:
			out.append(["Raid: " + Raids.RAIDS[obj], func(): R.start_raid(obj, Game.selected_men()), why,
				"%d s of work at the objective. Hold Space to lie flat under flares." % roundi(Raids.TASK_TIME[obj])])
	if t == G.F and G.F < 5:
		var down: bool = G.men.any(func(s): return s.alive and s.side == 0 and s.role == "down" and s.get("rescuedBy") == null)
		out.append(["Stretcher party", D.order_stretcher, "" if down else "Nobody is lying out in no man's land",
			"Climb out and bring in the wounded. Dangerous in daylight."])
	return out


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
		"work":
			return " · on a working party"
		"sleep", "waking", "restTravel":
			return " · " + Game.duties.rest_description(s).to_lower()
		"rotation":
			return " · on relief"
		"medic":
			return " · stretcher bearer"
		"rescue":
			return " · out with a stretcher"
		"raid":
			return " · on a night raid"
		"tourRest":
			return " · on a short detail off duty"
	if Game.G.reconPlan != null and Game.G.reconPlan.soldierId == s.id:
		return " · detailed for tonight's recon patrol"
	return ""
