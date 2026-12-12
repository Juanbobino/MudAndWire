extends Node
## Entry point: start screen, battlefield and interface, plus keyboard controls.
##
## Developer option, for automated visual checks:
##   godot --path godot -- --capture=out.png [--view=angled] [--after=2.5]
##     [--select=TRENCH] [--move=TRENCH] [--speed=INDEX] [--menu]
##     [--attack] [--enemy-attack=SECONDS] [--when-firing]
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
			Game.set_selection([])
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
	if _capture.has("speed"):
		Game.set_speed(_capture.speed)
	await get_tree().create_timer(_capture.get("after", 2.0)).timeout
	if "--when-firing" in OS.get_cmdline_user_args():
		var waited := 0.0
		while Game.G.bullets.is_empty() and waited < 20.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_capture.path)
	print("Saved capture to ", _capture.path)
	get_tree().quit()
