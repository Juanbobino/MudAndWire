class_name Hud
extends Control
## Battle interface, laid out as the original's (scene-and-interface.js): the
## status line top left with Pause beside it on the right, the game-speed menu,
## the journal hint bottom left and the latest event bottom right, one orders
## panel at the foot, the night-raid bar, the Orders of the Week, the pause
## menu, short notices and the end-of-battle report.

signal new_battle_requested
signal leave_requested
## The recenter hint was clicked.
signal recenter_requested
## The player chose a shell for the field gun ("he", "smoke" or "gas"), or "" to cancel.
signal aim_requested(kind: String)

var status: Label
## The colonel's face: his temper is your standing with Battalion.
var colonel: ColonelFace
## The order in hand, beside his face.
var order_line: Label
## "Press H to recenter", shown when the view has wandered off the battle.
var recenter_hint: PanelContainer
var _recenter_label: Label
var _lost_for := 0.0
var _order_chip: PanelContainer
var pause_button: Button
var settings_button: Button
var orders: OrdersPanel
var orders_paper: OrdersPaper
var dispatch: EveningDispatch
var tour: FirstDayTour
var command_panel: CommandPanel
var journal_panel: JournalPanel
var settings_panel: SettingsPanel
var closing_report: ClosingReport
var tutorial: TutorialGuide
var remarks := CompanyRemarks.new()
var speed_menu: PanelContainer
var pause_menu: PanelContainer
var journal_hint: Label
var battle_event: Label
var toast_panel: PanelContainer
var toast_label: Label
var aim_hint: PanelContainer
var aim_label: Label
var raid_panel: PanelContainer
## Prisoners taken: send them back or shoot them.
var prisoner_panel: PanelContainer
var sandbox_panel: SandboxPanel
var sandbox_button: Button
var prisoner_label: RichTextLabel
var raid_label: RichTextLabel
var raid_down: Button
var raid_abort: Button
var _speed_buttons: Array[Button] = []
var _speed_note: Label
var _speed_title: Label
var _pause_title: Label
var _pause_detail: Label
var _pause_message: Label
var _pause_load: Button
var _pause_confirm: HBoxContainer
var _pause_leave: VBoxContainer
var _pause_leave_note: Label
var _toast_time := 0.0
var _aiming := ""


## A dark chip like the original's corner labels (.battle-hud, .battle-event).
static func _chip(fill: Color, border: Color, radius: int, pad_x: float, pad_y: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(fill, border, radius, pad_x, pad_y, 1 if border.a > 0 else 0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## The fight for a trench: who is winning, and why (TrenchFight).
var fight_panel: PanelContainer
## The black bars and the cannons while the camera follows a battle.
var battle_bar: BattleBar
var fight_label: RichTextLabel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# First, so that everything else lies over its black bars.
	battle_bar = BattleBar.new()
	add_child(battle_bar)
	battle_bar.aim_requested.connect(func(kind): aim_requested.emit(kind))

	# Status line (.live) and the header buttons.
	var live := _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.79), Color(0, 0, 0, 0), 4, 9, 6)
	add_child(live)
	live.position = Vector2(14, 15)
	status = UiTheme.text_label("", 12, UiTheme.LIVE, null, false)
	live.add_child(status)
	_order_chip = _chip(Color(40 / 255.0, 26 / 255.0, 20 / 255.0, 0.82), Color("#8a5a40"), 4, 9, 5)
	add_child(_order_chip)
	_order_chip.position = Vector2(76, 62)
	colonel = ColonelFace.new()
	add_child(colonel)
	colonel.position = Vector2(14, 48)
	order_line = UiTheme.text_label("", 11, Color("#f0c9a8"), null, false)
	_order_chip.add_child(order_line)
	recenter_hint = _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.88), Color("#c5ac66"), 5, 14, 8)
	recenter_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	recenter_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	recenter_hint.visible = false
	add_child(recenter_hint)
	recenter_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	recenter_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	_recenter_label = UiTheme.text_label("", 13, Color("#eee3c9"), null, false)
	recenter_hint.add_child(_recenter_label)
	recenter_hint.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			recenter_requested.emit())
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	add_child(header)
	header.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	header.position.y = 12
	sandbox_button = UiTheme.make_button("F9 · Sandbox", "small", func(): sandbox_panel.toggle())
	sandbox_button.focus_mode = Control.FOCUS_NONE
	header.add_child(sandbox_button)
	settings_button = UiTheme.make_button("Settings", "small", func(): show_settings(true))
	header.add_child(settings_button)
	pause_button = UiTheme.make_button("Pause", "small", Game.toggle_pause)
	header.add_child(pause_button)

	_build_speed_menu()
	_build_pause_menu()

	# Bottom corners: the journal hint and the latest event.
	var hint := _chip(UiTheme.CHIP, UiTheme.CHIP_BORDER, 6, 12, 8)
	hint.mouse_filter = Control.MOUSE_FILTER_STOP
	hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hint.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			show_journal(not journal_panel.visible))
	add_child(hint)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	journal_hint = UiTheme.text_label("", 12, UiTheme.CHIP_TEXT, null, false)
	hint.add_child(journal_hint)
	var event := _chip(UiTheme.CHIP, UiTheme.CHIP_BORDER, 6, 12, 8)
	event.custom_minimum_size = Vector2(0, 0)
	add_child(event)
	event.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	event.grow_vertical = Control.GROW_DIRECTION_BEGIN
	event.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	battle_event = UiTheme.text_label("", 12, UiTheme.CHIP_TEXT, null, false)
	battle_event.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	battle_event.custom_minimum_size = Vector2(0, 0)
	event.add_child(battle_event)

	orders = OrdersPanel.new(remarks)
	add_child(orders)
	orders.grow_horizontal = Control.GROW_DIRECTION_BOTH
	orders.grow_vertical = Control.GROW_DIRECTION_BEGIN
	orders.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	orders.journal_requested.connect(func(page): show_journal(true, page))
	orders.command_requested.connect(func(page): show_command(true, page))
	orders.recon_requested.connect(func(id):
		command_panel.recon_soldier = id
		show_command(true, "intel"))
	orders.aim_requested.connect(func(kind): aim_requested.emit(kind))

	# Aiming and raid bars (.aim-hint, .raid-hud).
	aim_hint = _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.91), Color("#c5ac66"), 5, 14, 9)
	aim_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	aim_hint.visible = false
	add_child(aim_hint)
	var aim_row := HBoxContainer.new()
	aim_row.add_theme_constant_override("separation", 8)
	aim_hint.add_child(aim_row)
	aim_label = UiTheme.text_label("", 14, Color("#f4e7be"), UiTheme.bold(), false)
	aim_row.add_child(aim_label)
	aim_row.add_child(UiTheme.make_button("Cancel", "small", func(): aim_requested.emit("")))
	raid_panel = _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.91), Color("#c5ac66"), 5, 14, 9)
	raid_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	raid_panel.visible = false
	add_child(raid_panel)
	var raid_row := HBoxContainer.new()
	raid_row.add_theme_constant_override("separation", 8)
	raid_panel.add_child(raid_row)
	raid_label = UiTheme.rich("", 13, Color("#f4e7be"))
	raid_label.fit_content = true
	raid_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	raid_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	raid_row.add_child(raid_label)
	raid_down = UiTheme.make_button("Go to ground · Space", "small")
	raid_down.tooltip_text = "Hold the button or Space: the party lies flat and work pauses. Release to move and work."
	raid_down.button_down.connect(func(): Game.raids.set_grounded(true))
	raid_down.button_up.connect(func(): Game.raids.set_grounded(false))
	raid_row.add_child(raid_down)
	raid_abort = UiTheme.make_button("Abort", "small", Game.raids.abort_raid)
	raid_row.add_child(raid_abort)

	prisoner_panel = _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.94), Color("#b8603f"), 5, 14, 9)
	prisoner_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	prisoner_panel.visible = false
	add_child(prisoner_panel)
	var prisoner_row := HBoxContainer.new()
	prisoner_row.add_theme_constant_override("separation", 8)
	prisoner_panel.add_child(prisoner_row)
	prisoner_label = UiTheme.rich("", 13, Color("#f4e7be"))
	prisoner_label.fit_content = true
	prisoner_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	prisoner_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prisoner_row.add_child(prisoner_label)
	var send := UiTheme.make_button("Send back", "small", func(): Game.prisoners.send_back())
	send.tooltip_text = "Escorted to the rear for questioning: Battalion is pleased, and their interrogation reports what the enemy is preparing."
	prisoner_row.add_child(send)
	var shoot := UiTheme.make_button("Shoot", "small", func(): Game.prisoners.execute())
	shoot.tooltip_text = "Company morale falls hard, the men who do it never forget it, Battalion may hear of it, and for a week the enemy gives no quarter."
	prisoner_row.add_child(shoot)

	fight_panel = _chip(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.94), Color("#c5ac66"), 5, 16, 9)
	fight_panel.visible = false
	add_child(fight_panel)
	fight_label = UiTheme.rich("", 14, Color("#f4e7be"))
	fight_label.fit_content = true
	fight_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	fight_panel.add_child(fight_label)

	command_panel = CommandPanel.new()
	command_panel.visible = false
	add_child(command_panel)

	journal_panel = JournalPanel.new()
	add_child(journal_panel)
	journal_panel.settings_requested.connect(func(): show_settings(true))
	journal_panel.object_requested.connect(func(kind): orders.open_object(kind))
	journal_panel.command_requested.connect(func(page): show_command(true, page))
	journal_panel.sector_requested.connect(func(t): Game.select_trench(t))

	tutorial = TutorialGuide.new()
	add_child(tutorial)

	# Notices (.toast): centred under the header.
	toast_panel = _chip(Color("#23271ddd"), Color("#8e895f"), 5, 12, 8)
	toast_panel.modulate.a = 0.0
	add_child(toast_panel)
	toast_label = UiTheme.text_label("", 14, UiTheme.TEXT, null, false)
	toast_panel.add_child(toast_label)

	orders_paper = OrdersPaper.new()
	add_child(orders_paper)
	dispatch = EveningDispatch.new()
	add_child(dispatch)
	tour = FirstDayTour.new()
	add_child(tour)
	tour.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 64)
	orders_paper.acknowledged.connect(func(): Game.G.ui.briefing = false)

	closing_report = ClosingReport.new()
	add_child(closing_report)
	closing_report.grow_horizontal = Control.GROW_DIRECTION_BOTH
	closing_report.grow_vertical = Control.GROW_DIRECTION_BOTH
	closing_report.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	closing_report.new_battle_requested.connect(func():
		closing_report.visible = false
		new_battle_requested.emit())

	sandbox_panel = SandboxPanel.new()
	add_child(sandbox_panel)

	settings_panel = SettingsPanel.new()
	add_child(settings_panel)
	settings_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	settings_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

	Game.toast_requested.connect(_toast)
	Game.game_over.connect(_game_over)
	Game.selection_changed.connect(func(): orders.selection_changed())
	Game.game_started.connect(func():
		orders.object = ""
		orders.tab = ""
		speed_menu.visible = false
		orders_paper.visible = false
		dispatch.visible = false
		tour.visible = false
		closing_report.visible = false
		if not Game.G.result.is_empty():
			_game_over(Game.G.result, Game.G.won))


## The game-speed menu (gameSpeedMarkup), opened with the watch key.
func _build_speed_menu() -> void:
	speed_menu = _chip(Color("#171914eb"), Color("#8b7953"), 5, 12, 12)
	speed_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	speed_menu.custom_minimum_size = Vector2(250, 0)
	speed_menu.visible = false
	add_child(speed_menu)
	speed_menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	speed_menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	speed_menu.position.y = 55
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	speed_menu.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_speed_title = UiTheme.text_label("", 14, UiTheme.ORDERS_TEXT, null, false)
	_speed_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_speed_title)
	head.add_child(UiTheme.make_button("Esc", "close", func(): speed_menu.visible = false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for i in Game.SPEEDS.size():
		var b := Button.new()
		b.text = "×%d" % Game.SPEEDS[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): Game.set_speed(i))
		row.add_child(b)
		_speed_buttons.append(b)
	_speed_note = UiTheme.text_label("", 11, Color("#c6bea9"))
	box.add_child(_speed_note)


## The paused-game menu (pauseMenuMarkup): save, load, and back to the main menu.
func _build_pause_menu() -> void:
	pause_menu = _chip(Color("#29271ff5"), Color("#9a8055"), 0, 15, 15)
	pause_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_menu.custom_minimum_size = Vector2(380, 0)
	pause_menu.visible = false
	add_child(pause_menu)
	pause_menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pause_menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	pause_menu.position.y = 55
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pause_menu.add_child(box)
	_pause_title = UiTheme.text_label("", 12, UiTheme.GOLD, UiTheme.label_font(), false)
	box.add_child(_pause_title)
	_pause_detail = UiTheme.text_label("", 21, Color("#e9dfc7"), UiTheme.heading_font())
	box.add_child(_pause_detail)
	var note := UiTheme.text_label("", 14, Color("#e9dfc7"))
	note.name = "Note"
	box.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(_pause_button("Resume", Game.toggle_pause, true))
	row.add_child(_pause_button("Company Journal", func(): show_journal(true)))
	row.add_child(_pause_button("Save game", func(): _pause_say(Game.campaign.save_game())))
	_pause_load = _pause_button("Load saved game", func(): _pause_ask(_pause_confirm))
	row.add_child(_pause_load)
	row.add_child(_pause_button("Main menu", func(): _pause_ask(_pause_leave)))
	_pause_confirm = HBoxContainer.new()
	_pause_confirm.add_theme_constant_override("separation", 8)
	_pause_confirm.visible = false
	box.add_child(_pause_confirm)
	_pause_confirm.add_child(UiTheme.text_label("Replace this position with the saved game?", 12, Color("#e9dfc7")))
	_pause_confirm.add_child(_pause_button("Load save", func():
		_pause_confirm.visible = false
		_pause_say(Game.campaign.load_game())))
	_pause_confirm.add_child(_pause_button("Cancel", func(): _pause_confirm.visible = false))
	_pause_leave = VBoxContainer.new()
	_pause_leave.add_theme_constant_override("separation", 8)
	_pause_leave.visible = false
	box.add_child(_pause_leave)
	_pause_leave_note = UiTheme.text_label("", 14, Color("#e9dfc7"))
	_pause_leave.add_child(_pause_leave_note)
	var leave := HBoxContainer.new()
	leave.add_theme_constant_override("separation", 8)
	_pause_leave.add_child(leave)
	leave.add_child(_pause_button("Save and leave", func(): _leave(true), true))
	leave.add_child(_pause_button("Leave without saving", func(): _leave(false)))
	leave.add_child(_pause_button("Cancel", func(): _pause_ask(null)))
	_pause_message = UiTheme.text_label("", 14, Color("#e9dfc7"))
	_pause_message.visible = false
	box.add_child(_pause_message)


func _pause_button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		UiTheme.style(b, "primary")
	else:
		UiTheme._states(b, UiTheme.box(Color("#39372d"), Color("#777052"), 0, 12, 8), UiTheme.box(Color("#4a4839"), Color("#777052"), 0, 12, 8), Color("#eee3c9"), 14)
	b.pressed.connect(action)
	return b


## Shows one of the menu's questions, or none.
func _pause_ask(question: Control) -> void:
	_pause_say("")
	_pause_confirm.visible = question == _pause_confirm
	_pause_leave.visible = question == _pause_leave
	_pause_leave_note.text = "Leave this battle?" + (" Saving replaces your earlier saved game." if Game.campaign.has_save() else "")


## Back to the main menu; the battle stays open if it could not be saved.
func _leave(save: bool) -> void:
	if save:
		var said: String = Game.campaign.save_game()
		if said.begins_with("Could not"):
			_pause_ask(null)
			_pause_say(said)
			return
	leave_requested.emit()


func _pause_say(text: String) -> void:
	_pause_message.text = text
	_pause_message.visible = text != ""


func _toast(text: String) -> void:
	toast_label.text = text
	toast_panel.reset_size()
	_toast_time = 3.5


func _process(delta: float) -> void:
	if Game.G.is_empty():
		return
	var G := Game.G
	var on: bool = G.running
	var weather := "THUNDERSTORM" if Game.is_storm() else "HEAVY RAIN" if Game.is_rain() else ("MIST" if G.get("fog", 0.0) > 0.2 else "CLEAR")
	status.text = "● %s%s · %s%s" % ["LIVE BATTLE" if on else ("EVENING DISPATCH" if dispatch.visible else "PAUSED"),
		" · ASSAULT IN PROGRESS" if G.assault[0] != null or G.assault[1] != null else "", weather, (" · STAND-TO" if G.standTo else "") + (" · " + Game.buildup.expected_text() if Game.buildup.expected_text() != "" else "")]
	var order_text: String = Game.standing.hud_text()
	_refresh_recenter(delta)
	if order_line.text != order_text:
		order_line.text = order_text
		_order_chip.reset_size()
	_order_chip.visible = order_text != ""
	pause_button.text = "Pause" if on else "Resume"
	sandbox_button.visible = Sandbox.active()
	if not sandbox_button.visible:
		sandbox_panel.visible = false
	# The dispatch holds the battle until it is read: Carry On resumes it.
	pause_button.visible = not dispatch.visible
	settings_button.visible = not on and not dispatch.visible
	journal_hint.text = "%s · Company Journal" % UserSettings.key_label("journal")
	var latest: String = "Select soldiers or a battlefield position to issue orders."
	if not G.feed.is_empty():
		var entry: Dictionary = G.feed[0]
		var minute := int(entry.minute)
		latest = "%02d:%02d · %s" % [minute / 60, minute % 60, entry.text]
	battle_event.text = latest
	battle_event.custom_minimum_size.x = minf(battle_event.get_theme_font("font").get_string_size(latest, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 2, minf(520.0, size.x * 0.38))
	_refresh_speed()
	_refresh_pause()
	_refresh_raid()
	_refresh_fight()
	_refresh_prisoners()
	aim_hint.visible = _aiming != ""
	if aim_hint.visible:
		aim_label.text = {"he": "Click the battlefield to place the shell", "gas": "Click the battlefield to place the gas shell",
			"smoke": "Click the battlefield to place the smoke screen", "barrage": "Click the stretch of line to bombard"}.get(_aiming, "Click a target")
		aim_hint.reset_size()
		aim_hint.position = Vector2((size.x - aim_hint.size.x) / 2.0, 58)
	_auto_open()
	JournalPanel.record_snapshot()
	orders.refresh()
	# The panel hugs its contents at the foot of the screen, and the corner
	# labels give way to it, as in the original.
	if orders.visible:
		var fit := orders.get_combined_minimum_size()
		if fit != orders.size:
			# Rebuilt: give the new text its width before asking its height.
			orders.size = Vector2(fit.x, orders.size.y)
			UiTheme.settle(orders)
			orders.size = orders.get_combined_minimum_size()
			UiTheme.settle(orders)
		orders.position = Vector2(round((size.x - orders.size.x) / 2.0), size.y - orders.size.y - 14)
	battle_bar.refresh(_aiming, not orders.visible and not dispatch.visible)
	# The colonel stands aside for the battle.
	colonel.modulate.a = 1.0 - battle_bar.shown()
	_order_chip.modulate.a = colonel.modulate.a
	journal_hint.get_parent().visible = not orders.visible
	battle_event.get_parent().visible = not orders.visible
	if tutorial.active:
		tutorial.observe(self)
	_toast_time = maxf(0.0, _toast_time - delta)
	toast_panel.modulate.a = clampf(_toast_time / 0.3, 0.0, 1.0)
	# Under whichever bar stands there already.
	var top := 60.0
	for bar: Control in [raid_panel, fight_panel, prisoner_panel, aim_hint, tour, recenter_hint]:
		if bar.visible:
			top = maxf(top, bar.position.y + bar.size.y + 8.0)
	toast_panel.position = Vector2((size.x - toast_panel.size.x) / 2.0, top)


## Shown after the view has been off the battle for a moment: which key brings it back.
var view_lost := false


func _refresh_recenter(delta: float) -> void:
	_lost_for = _lost_for + delta if view_lost else 0.0
	var show := _lost_for > 1.2
	if show:
		_recenter_label.text = "You are far from the line · press %s to recenter" % UserSettings.key_label("recenter")
	if show != recenter_hint.visible:
		recenter_hint.visible = show
		recenter_hint.reset_size()
		recenter_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)


func toggle_speed_menu() -> void:
	speed_menu.visible = not speed_menu.visible


func _refresh_speed() -> void:
	if not speed_menu.visible:
		return
	var G := Game.G
	var locked: bool = G.assault[0] != null or G.assault[1] != null or G.raid != null or G.attackPending
	_speed_title.text = "Game speed  ×%d" % G.timeSpeed
	for i in _speed_buttons.size():
		var on: bool = Game.SPEEDS[i] == G.timeSpeed
		UiTheme.style(_speed_buttons[i], "order_on" if on else "order")
		_speed_buttons[i].disabled = locked
	_speed_note.text = "Fighting in progress · speed held at ×1" if locked else "Attacks automatically return to ×1."


func _refresh_pause() -> void:
	var G := Game.G
	var show: bool = not G.running and G.started and G.result == "" and not tutorial.active and not journal_panel.visible \
		and not command_panel.visible and not orders_paper.visible and not dispatch.visible and not speed_menu.visible and not orders.visible \
		and _aiming == "" and not settings_panel.visible
	if show and not pause_menu.visible:
		_pause_ask(null)
	pause_menu.visible = show
	if not show:
		return
	_pause_title.text = "PAUSED · DAY %d · %02d:%02d" % [G.dayCount, int(G.dayMinute) / 60 % 24, int(G.dayMinute) % 60]
	_pause_detail.text = "%s · %s" % [Config.GAME_MODES[G.mode].label, Config.DIFFICULTY_LEVELS[G.difficulty].label]
	(pause_menu.find_child("Note", true, false) as Label).text = "Authored tour · 30 days" if G.tour != null else "No end date · take every enemy trench to win"
	_pause_load.visible = Game.campaign.has_save()


## Opens the officers' tent pages at one of them.
func show_command(open := true, page := "") -> void:
	if not open:
		command_panel.visible = false
		return
	journal_panel.visible = false
	speed_menu.visible = false
	command_panel.open(page if page != "" else command_panel.tab)


## Ports the mood note of remarks-and-radio.js: a man or a trench may answer
## when picked out with a click.
func company_remark(kind: String, id: int) -> void:
	remarks.choose(CompanyRemarks.target(kind, id))


## Opens the company journal (Tab), or a page of it (O opens the dispatches).
func show_journal(open := true, page := "") -> void:
	if not open or Game.G.is_empty():
		journal_panel.visible = false
		return
	command_panel.visible = false
	speed_menu.visible = false
	journal_panel.open(page if page != "" else journal_panel.tab)


func show_settings(open := true) -> void:
	settings_panel.visible = open


## Shows the Orders of the Week, or a new company conversation, once the line is quiet.
func _auto_open() -> void:
	var G := Game.G
	if G.result != "" or G.attackPending or G.assault[0] != null or G.assault[1] != null or G.raid != null or tutorial.active:
		return
	if G.ui.get("openScene", "") != "" and not orders_paper.visible:
		var id: String = G.ui.openScene
		G.ui.openScene = ""
		command_panel.visible = false
		journal_panel.open_scene(id)
	elif G.ui.get("briefing", false) and not orders_paper.visible:
		journal_panel.visible = false
		command_panel.visible = false
		orders_paper.open()
	elif G.ui.get("dispatch", false) and not orders_paper.visible and not dispatch.visible:
		G.ui.dispatch = false
		journal_panel.visible = false
		command_panel.visible = false
		# The tour gives way to the dispatch and starts again once it is read.
		tour.visible = false
		dispatch.open()
	elif not UserSettings.toured and not tour.visible and not orders_paper.visible and not dispatch.visible and G.started \
			and not " ".join(OS.get_cmdline_user_args()).contains("--capture"):
		UserSettings.ensure_loaded()
		if not UserSettings.toured:
			tour.begin()


## Opens the field guns in the orders panel (clicking the guns).
func show_guns(open := true) -> void:
	if open:
		orders.open_object("cannon")
	elif orders.object == "cannon":
		orders.close_panel()


## Opens the officers' tent ("hq") or the hospital in the orders panel.
func show_object(kind: String) -> void:
	orders.open_object(kind)


## Marks which shell is being aimed.
func set_aiming(kind: String) -> void:
	_aiming = kind
	orders.aiming = kind
	orders._key = ""


func _game_over(_text: String, _won: bool) -> void:
	journal_panel.visible = false
	command_panel.visible = false
	orders_paper.visible = false
	speed_menu.visible = false
	orders.visible = false
	closing_report.open(tutorial.active)
	if tutorial.active:
		tutorial.active = false
		tutorial.visible = false


func _refresh_prisoners() -> void:
	var c = Game.G.get("prisonerChoice")
	prisoner_panel.visible = c != null
	if c == null:
		return
	prisoner_label.text = "[b]%s[/b] · taken in the %s · sent back in %ds unless you decide" % [
		"1 PRISONER" if c.n == 1 else "%d PRISONERS" % c.n, Game.tn(c.t), ceili(maxf(0.0, Prisoners.DECIDE - (Game.G.seconds - float(c.at))))]
	prisoner_panel.reset_size()
	prisoner_panel.position = Vector2((size.x - prisoner_panel.size.x) / 2.0, maxf(104.0, fight_panel.position.y + fight_panel.size.y + 8.0) if fight_panel.visible else (150.0 if raid_panel.visible else 104.0))


const OURS := "#a9bd6a"
const THEIRS := "#c9826a"

## The fight for a trench: the men left on both sides, where each will break,
## our chances and what they rest on; then, for a while, how it ended.
func _refresh_fight() -> void:
	var a = Game.fight.going_on()
	var r = Game.G.get("fightReport")
	var text := ""
	if a != null and a.began[0] > 0 and a.began[1] > 0:
		text = fight_text(a)
	elif r != null and Game.G.seconds - float(r.at) < TrenchFight.REPORTED:
		text = outcome_text(r)
	fight_panel.visible = text != "" and not dispatch.visible
	if text == "":
		return
	if fight_label.text != text:
		fight_label.text = text
		UiTheme.settle(fight_panel)
		fight_panel.reset_size()
	fight_panel.position = Vector2((size.x - fight_panel.size.x) / 2.0, 104.0 if raid_panel.visible else 58.0)


static func fight_text(a: Dictionary) -> String:
	var left := [Game.fight.of_side(a, 0).size(), Game.fight.of_side(a, 1).size()]
	var chance := roundi(Game.fight.odds(a) * 100.0)
	var why := Game.fight.reasons(a)
	var points: Array[String] = []
	points.append_array(why.good.map(func(w): return "[color=%s]+ %s[/color]" % [OURS, w]))
	points.append_array(why.bad.map(func(w): return "[color=%s]– %s[/color]" % [THEIRS, w]))
	return "[center][b]FIGHT FOR %s %s[/b]\n[font_size=18][color=%s]Our men %d  %s[/color]      [color=%s]%s  %d Enemy[/color][/font_size]\n%s\n[font_size=12]Man to man, ours win %d in 100%s[/font_size][/center]" % [
		"THE" if a.side == 0 else "OUR", Game.tn(a.to).to_upper(), OURS, left[0], _pips(left[0], a.began[0], false), THEIRS, _pips(left[1], a.began[1], true), left[1],
		_standing(a, left), chance, "" if points.is_empty() else "  ·  " + "  ".join(points)]


## A mark for every man a side began with: whole while he stands, hollow once
## he is down, with a bar where the side breaks.
static func _pips(left: int, began: int, mirrored: bool) -> String:
	var marks: Array[String] = []
	var at := TrenchFight.breaking_point(began)
	for k in maxi(began, left):
		if k == at and at > 0:
			marks.append("[color=#f4e7be]|[/color]")
		marks.append("▮" if k < left else "▯")
	if mirrored:
		marks.reverse()
	return "".join(marks)


## What each side still needs, in a sentence.
static func _standing(a: Dictionary, left: Array) -> String:
	var need := [0, 0]
	for side in 2:
		# Losses that would break the other side as things stand.
		var foe := 1 - side
		need[side] = left[foe] - mini(TrenchFight.breaking_point(a.began[foe]), left[side] - 1)
	var them := "They run if they lose %d more" % need[0]
	var us := "ours if we lose %d more" % need[1]
	return "%s  ·  %s" % [them, us]


static func outcome_text(r: Dictionary) -> String:
	var head := ("TRENCH TAKEN" if r.won else "ATTACK FAILED") if r.side == 0 else ("ATTACK THROWN BACK" if r.won else "TRENCH LOST")
	var why := String(r.why)
	return "[center][b][color=%s]%s[/color][/b]\n%s[/center]" % [OURS if r.won else THEIRS, head, why.left(1).to_upper() + why.substr(1)]


## The night raid's bar (the original's .raid-hud): objective, phase, alert and flares.
func _refresh_raid() -> void:
	var r = Game.G.raid
	raid_panel.visible = r != null
	if r == null:
		return
	var total: float = Raids.TASK_TIME[r.obj]
	var work := Raids.is_work(r.obj)
	var phase := "spotted · running home" if r.spotted else (("going out" if work else "approaching enemy wire") if r.phase == "out" \
		else ("working · %ds remaining" % ceili(maxf(0.0, total - r.work)) if r.phase == "work" else "returning to own trench"))
	var flare := ""
	if Game.G.flare != null:
		flare = " [b]%s[/b]" % ("FLARE UP" if Game.G.flare.get("lit", false) else "FLARE RISING")
	raid_label.text = "[b]%s[/b] · %s · %s%s%s · enemy alert %d%% %s%s" % ["NIGHT WORK" if work else "NIGHT RAID", Raids.RAIDS[r.obj], phase,
		" · TASK COMPLETE" if r.done else "", " · [b]gone to ground[/b]" if r.frozen else (" · lying still" if Raids.lying_still(r) else ""), roundi(r.alert), _bar(r.alert / 100.0), flare]
	var still := Raids.lying_still(r)
	raid_down.text = "Lying still" if still else ("Move on" if r.frozen else "Go to ground") + " · " + UserSettings.key_label("raidGround")
	raid_down.disabled = r.fast or still
	raid_abort.disabled = r.phase == "back"
	raid_panel.reset_size()
	raid_panel.position = Vector2((size.x - raid_panel.size.x) / 2.0, 58)


static func _bar(f: float) -> String:
	var n := clampi(roundi(f * 12), 0, 12)
	return "▮".repeat(n) + "▯".repeat(12 - n)
