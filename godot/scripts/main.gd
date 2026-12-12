extends Node
## Entry point: start screen, battlefield and interface, plus keyboard controls.
##
## Developer option, for automated visual checks:
##   godot --path godot -- --capture=out.png [--view=angled] [--after=2.5]
##     [--select=TRENCH] [--move=TRENCH] [--speed=INDEX] [--menu]
##     [--attack] [--enemy-attack=SECONDS] [--when-firing]
##     [--hour=H] [--rain] [--flare] [--guns] [--shell=he|smoke|gas]
##     [--when-shelling] [--at-burst] [--burst-delay=SECONDS]
##     [--duties] [--command=stores|works|company|battalion]
## starts a battle (or stays on the start screen with --menu), waits, saves a
## screenshot and quits.

var battlefield: Battlefield
var ui: CanvasLayer
var hud: Hud
var start_screen: StartScreen
var _capture := {}


func _ready() -> void:
	battlefield = Battlefield.new()
	add_child(battlefield)
	ui = CanvasLayer.new()
	ui.layer = 1
	add_child(ui)
	var root := Control.new()
	root.theme = UiTheme.build()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	hud = Hud.new()
	hud.visible = false
	root.add_child(hud)
	start_screen = StartScreen.new()
	root.add_child(start_screen)
	start_screen.begin.connect(_begin)
	hud.view_requested.connect(_set_view)
	hud.new_battle_requested.connect(_show_start)
	hud.aim_requested.connect(func(kind): battlefield.set_aim("" if battlefield.aiming == kind else kind))
	battlefield.aim_changed.connect(hud.set_aiming)
	battlefield.guns_clicked.connect(hud.show_guns)
	battlefield.command_clicked.connect(func(page): hud.show_command(true, page))
	_parse_capture_args()


func _begin(view: String, mode: String, difficulty: String) -> void:
	start_screen.visible = false
	hud.visible = true
	Game.new_game(mode, difficulty)
	_set_view(view)


func _show_start() -> void:
	hud.visible = false
	start_screen.visible = true


func _set_view(view: String) -> void:
	battlefield.set_view(view)
	hud.set_view(view)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or Game.G.is_empty() or not Game.G.started:
		return
	match event.keycode:
		KEY_P:
			Game.toggle_pause()
		KEY_ESCAPE:
			if battlefield.aiming != "":
				battlefield.set_aim("")
			elif hud.guns_panel.visible:
				hud.show_guns(false)
			elif hud.command_panel.visible:
				hud.show_command(false)
			else:
				Game.set_selection([])
		KEY_G:
			hud.show_guns(not hud.guns_panel.visible)
		KEY_C:
			hud.show_command(not hud.command_panel.visible)
		KEY_F:
			Game.artillery.order_very_light()
		KEY_M:
			Sound.settings.muted = not Sound.settings.muted
			Game.toast("Sound off" if Sound.settings.muted else "Sound on")
		KEY_T:
			Game.set_speed((Game.SPEEDS.find(Game.G.timeSpeed) + 1) % Game.SPEEDS.size())
		KEY_V:
			_set_view("angled" if battlefield.rig.view == "top" else "top")


func _parse_capture_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture.path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			_capture.view = arg.get_slice("=", 1)
		elif arg.begins_with("--after="):
			_capture.after = float(arg.get_slice("=", 1))
		elif arg.begins_with("--select="):
			_capture.select = int(arg.get_slice("=", 1))
		elif arg.begins_with("--move="):
			_capture.move = int(arg.get_slice("=", 1))
		elif arg.begins_with("--speed="):
			_capture.speed = int(arg.get_slice("=", 1))
		elif arg.begins_with("--enemy-attack="):
			_capture.enemy = float(arg.get_slice("=", 1))
		elif arg.begins_with("--hour="):
			_capture.hour = float(arg.get_slice("=", 1))
		elif arg.begins_with("--burst-delay="):
			_capture.burst = float(arg.get_slice("=", 1))
		elif arg.begins_with("--shell="):
			_capture.shell = arg.get_slice("=", 1)
		elif arg.begins_with("--command="):
			_capture.command = arg.get_slice("=", 1)
	if not _capture.has("path"):
		return
	if not "--menu" in OS.get_cmdline_user_args():
		_begin(_capture.get("view", "top"), "classic", "line")
	if _capture.has("select"):
		Game.select_trench(_capture.select)
	if _capture.has("move"):
		Game.order_move(_capture.move)
	if "--attack" in OS.get_cmdline_user_args():
		Game.G.dayMinute = 720.0
		Game.select_trench(Game.G.F)
		Game.combat.order_attack()
	if _capture.has("enemy"):
		Game.G.dayMinute = 720.0
		Game.G.ai.timer = _capture.enemy
	if _capture.has("hour"):
		Game.G.dayMinute = _capture.hour * 60.0
	if "--rain" in OS.get_cmdline_user_args():
		Game.G.weather = "Heavy rain"
		Game.G.weatherLeft = 600.0
	if "--flare" in OS.get_cmdline_user_args():
		Game.artillery.order_very_light()
	if "--guns" in OS.get_cmdline_user_args():
		hud.show_guns()
	if _capture.has("shell"):
		# Fire the field gun at the enemy front line, plus craters from an earlier bombardment.
		for i in 6:
			Game.artillery.add_crater(Game.rnd(380, 620), Game.rnd(60, 470))
		Game.artillery.cannon_at(Config.XS[3] - 10.0, 250.0, _capture.shell)
	if "--duties" in OS.get_cmdline_user_args():
		_stage_duties()
	if _capture.has("command"):
		hud.show_command(true, _capture.command)
	if _capture.has("speed"):
		Game.set_speed(_capture.speed)
	await get_tree().create_timer(_capture.get("after", 2.0)).timeout
	if "--when-firing" in OS.get_cmdline_user_args():
		var waited := 0.0
		while Game.G.bullets.is_empty() and waited < 20.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
	if "--when-shelling" in OS.get_cmdline_user_args():
		var waited := 0.0
		while Game.G.shells.is_empty() and waited < 20.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		if "--at-burst" in OS.get_cmdline_user_args():
			while not Game.G.shells.is_empty() and waited < 30.0:
				await get_tree().process_frame
				waited += get_process_delta_time()
			await get_tree().create_timer(_capture.get("burst", 0.12)).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_capture.path)
	print("Saved capture to ", _capture.path)
	get_tree().quit()


## For captures: a working party, a sleeper, wounded on the way to the aid post,
## a stores party on the rear route and a route repair.
func _stage_duties() -> void:
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.trenches[1].cond = 55.0
	Game.duties.start_trench_work("upgrade", 1)
	var front: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	Game.duties.begin_rest(front[0])
	front[1].wounded = true
	front[1].severe = true
	Game.duties.queue_hospital_evac(front[1])
	var walker: Dictionary = Game.in_t(0, 0).filter(func(s): return s.role == "line")[0]
	walker.wounded = true
	Game.duties.queue_hospital_evac(walker)
	G.links[0].routes.bottom.hp = 40.0
	Game.duties.order_route_repair(0, "bottom")
	G.calendarEvents.append({"day": G.dayCount, "type": "ammunition", "rations": 7.0, "ammo": 6, "rifleRounds": 120,
		"mgReserve": 120, "grenades": 12, "maskFilters": 25, "status": "expected"})
	Game.command.process_calendar_events(G.dayCount)
