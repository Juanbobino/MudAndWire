extends Node
## Entry point: start screen, battlefield and interface, plus keyboard controls.
##
## Developer option, for automated visual checks:
##   godot --path godot -- --capture=out.png [--after=2.5]
##     [--select=TRENCH] [--move=TRENCH] [--speed=INDEX] [--menu]
##     [--attack] [--enemy-attack=SECONDS] [--when-firing]
##     [--hour=H] [--rain] [--flare] [--guns] [--shell=he|smoke|gas]
##     [--trench-trees] (whole trees leaning over our supply trench)
##     [--gun-blast=SECONDS] (our front gun blown up so long before the picture)
##     [--when-shelling] [--at-burst] [--burst-delay=SECONDS]
##     [--duties] [--command=stores|works|company|intel|battalion]
##     [--buildup] [--order=capture|raid|recon|hold|wire|op] [--raid=scout|wire|mg|wiring|listen|sap|recover] [--enemy-raid=wire|bomb|snatch] [--grounded]
##     [--scripted] [--day=N] [--journal=PAGE] [--guide=morale|rations] [--scene]
##     [--closing=article|memorial|record] [--settings] [--training]
##     [--sandbox] [--press=ID,ID] (sandbox buttons, see Sandbox.ACTIONS)
##     [--smoke] [--remark] [--briefing] [--object=hq|hospital|cannon] [--standing=0-100] [--water=0-100] [--tab=TAB] [--speed-menu] [--paused] [--game-menu]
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
	start_screen.load_requested.connect(_load_saved)
	start_screen.training_requested.connect(_start_training)
	start_screen.settings_requested.connect(func(): hud.show_settings(true))
	hud.journal_panel.tutorial_requested.connect(_start_training)
	hud.tutorial.campaign_requested.connect(func(): _begin(start_screen.mode, start_screen.difficulty))
	battlefield.remark_requested.connect(func(kind, _id):
		if kind == "trench" and hud.tutorial.active:
			hud.tutorial.note("flag"))
	hud.tutorial.finished.connect(func():
		if Game.G.result == "":
			_show_start())
	hud.new_battle_requested.connect(_show_start)
	hud.leave_requested.connect(_leave_battle)
	battlefield.rig.steered = _steered
	hud.aim_requested.connect(func(kind): battlefield.set_aim("" if battlefield.aiming == kind else kind))
	hud.battle_bar.camera = battlefield.battle_camera
	hud.orders.sight_toggled.connect(func(on): battlefield.sight.enabled = on)
	battlefield.aim_changed.connect(hud.set_aiming)
	battlefield.remark_requested.connect(hud.company_remark)
	battlefield.guns_clicked.connect(hud.show_guns)
	battlefield.command_clicked.connect(hud.show_object)
	battlefield.object_shown = func() -> String: return hud.orders.object if hud.orders.visible else ""
	_parse_capture_args()
	# A capture keeps the view it was given, unless it is of this.
	battlefield.battle_camera.enabled = _capture.is_empty() or "--cinema" in OS.get_cmdline_user_args()


func _begin(mode: String, difficulty: String) -> void:
	start_screen.visible = false
	hud.visible = true
	Game.new_game(mode, difficulty)
	# The original opens the Orders of the Week as every battle begins.
	Game.G.ui.briefing = true
	_set_view()


func _load_saved() -> void:
	var data = Game.campaign.read_save()
	if data == null:
		start_screen.set_message("There is no saved game, or it was made by an older version.")
		return
	start_screen.visible = false
	hud.visible = true
	Game.restore(data.game, data.sid, data.namePool)
	Game.G.running = Game.G.result == ""
	_set_view()
	Game.toast("Resumed on Day %d, %s" % [Game.G.dayCount, Game.clock_text()])


func _start_training() -> void:
	start_screen.visible = false
	hud.visible = true
	hud.show_journal(false)
	hud.tutorial.start()
	_set_view()


## Out of a running battle to the main menu, which it stands still behind.
func _leave_battle() -> void:
	Game.G.running = false
	battlefield.set_aim("")
	Game.set_selection([])
	hud.orders.close_panel()
	hud.sandbox_panel.visible = false
	battlefield.rig.recenter()
	_show_start()


func _show_start() -> void:
	hud.tutorial.active = false
	hud.tutorial.visible = false
	hud.show_journal(false)
	hud.show_command(false)
	start_screen.refresh()
	hud.visible = false
	start_screen.visible = true


## The battlefield is always seen at the 2.5D angle.
func _set_view() -> void:
	battlefield.set_view("angled")


## The raid key held keeps a night raid flat on the ground (raidGround). Taken
## before the interface so a focused button never swallows it.
## The journal key (Tab in the original) is taken here too, before Godot uses
## Tab to move focus between buttons.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo or hud.settings_panel.visible or hud.menu.visible:
		return
	var action := UserSettings.action_for(event.keycode)
	if action == "raidGround" and not Game.G.is_empty() and Game.G.raid != null:
		Game.raids.set_grounded(event.pressed)
		get_viewport().set_input_as_handled()
	elif action == "journal" and event.pressed and _battle_live():
		hud.show_journal(not hud.journal_panel.visible)
		get_viewport().set_input_as_handled()


func _battle_live() -> bool:
	return not Game.G.is_empty() and Game.G.started and hud.visible and Game.G.result == ""


## Whether the arrow keys move the view: nothing lies over the field.
func _steered() -> bool:
	return _battle_live() and not (hud.menu.visible or hud.settings_panel.visible or hud.journal_panel.visible or hud.command_panel.visible \
		or hud.orders_paper.visible or hud.dispatch.visible)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_escape()
		return
	if event.keycode == KEY_F9 and Sandbox.active() and hud.visible:
		hud.sandbox_panel.toggle()
		return
	var action := UserSettings.action_for(event.keycode)
	if action == "settings":
		hud.show_settings(not hud.settings_panel.visible)
		return
	if not _battle_live() or hud.menu.visible:
		return
	match action:
		"pause":
			if not hud.dispatch.visible and not hud.menu.visible:
				Game.toggle_pause()
		"calendar":
			_toggle_command("stores")
		"works":
			_toggle_command("works")
		"deployment":
			_toggle_command("company")
		"watch":
			hud.time_bar.toggle_fast()
		"dispatches":
			if hud.journal_panel.visible and hud.journal_panel.tab == "dispatches":
				hud.show_journal(false)
			else:
				hud.show_journal(true, "dispatches" if Game.G.tour != null else "orders")
		"flare":
			Game.artillery.order_very_light()
		"recenter":
			battlefield.rig.recenter()
		"cannon":
			battlefield.set_aim("" if battlefield.aiming != "" else "he")
		"battleCamera":
			battlefield.battle_camera.toggle()


## The calendar (C), works (R) and deployment (D) keys open their page of the
## officers' tent, or close it if that page is already showing.
func _toggle_command(page: String) -> void:
	if hud.command_panel.visible and hud.command_panel.tab == page:
		hud.show_command(false)
	else:
		hud.show_command(true, page)


## Escape closes what is open, topmost first, then clears the selection; with
## nothing left it opens the game menu, and closes it again.
func _escape() -> void:
	if hud.settings_panel.visible:
		hud.show_settings(false)
	elif not hud.visible or Game.G.is_empty():
		return
	elif hud.menu.visible:
		hud.menu.close()
	elif hud.sandbox_panel.visible:
		hud.sandbox_panel.visible = false
	elif battlefield.aiming != "":
		battlefield.set_aim("")
	elif hud.orders_paper.visible:
		return
	elif hud.journal_panel.visible:
		hud.show_journal(false)
	elif hud.command_panel.visible:
		hud.show_command(false)
	elif hud.orders.visible:
		hud.orders.close_panel()
	elif not Game.G.selection.is_empty():
		Game.set_selection([])
	elif _battle_live() and not hud.dispatch.visible:
		hud.menu.open(hud.tutorial.active)


func _parse_capture_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture.path = arg.get_slice("=", 1)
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
		elif arg.begins_with("--aim="):
			_capture.aim = arg.get_slice("=", 1)
		elif arg.begins_with("--shell="):
			_capture.shell = arg.get_slice("=", 1)
		elif arg.begins_with("--command="):
			_capture.command = arg.get_slice("=", 1)
		elif arg.begins_with("--raid="):
			_capture.raid = arg.get_slice("=", 1)
		elif arg.begins_with("--enemy-raid="):
			_capture.eraid = arg.get_slice("=", 1)
		elif arg.begins_with("--journal="):
			_capture.journal = arg.get_slice("=", 1)
		elif arg.begins_with("--day="):
			_capture.day = int(arg.get_slice("=", 1))
		elif arg.begins_with("--guide="):
			_capture.guide = arg.get_slice("=", 1)
		elif arg.begins_with("--object="):
			_capture.object = arg.get_slice("=", 1)
		elif arg.begins_with("--tab="):
			_capture.tab = arg.get_slice("=", 1)
		elif arg == "--sandbox":
			_capture.sandbox = true
		elif arg.begins_with("--closing="):
			_capture.closing = arg.get_slice("=", 1)
	if not _capture.has("path"):
		return
	var args := OS.get_cmdline_user_args()
	if "--training" in args:
		_start_training()
		for arg in args:
			if arg.begins_with("--lesson="):
				# Jump to a lesson, with Mercer's answer open.
				hud.tutorial.step = int(arg.get_slice("=", 1))
				hud.tutorial._asked = hud.tutorial.lesson().id
				hud.tutorial._key = ""
	elif not "--menu" in args:
		_begin("scripted" if "--scripted" in args else ("sandbox" if "--sandbox" in args else "classic"), "line")
		if "--sandbox" in args:
			Game.G.ui.briefing = false
			hud.sandbox_panel.toggle()
			for arg in args:
				if arg.begins_with("--press="):
					# --press=night,assault: sandbox buttons pressed in turn.
					for id in arg.trim_prefix("--press=").split(","):
						hud.sandbox_panel._press(id)
		Game.G.ui.briefing = "--briefing" in args
	if _capture.has("day"):
		_stage_campaign(_capture.day)
	if "--settings" in args:
		hud.show_settings(true)
	if _capture.has("guide"):
		hud.journal_panel.guide = _capture.guide
	if "--tired" in args:
		# Three men of the front line are tired, and the journal marks them.
		for s in Game.in_t(Game.G.F, 0).slice(0, 3):
			s.fat = 50.0
		if "--attention" in args:
			hud.journal_panel.focus_attention(Game.G.F, "tired")
	if _capture.has("journal"):
		hud.show_journal(true, _capture.journal)
	if "--smoke" in args:
		# Three men of the support line light up; one walks along the trench.
		Game.G.ai.timer = 100000.0
		Game.G.nextShell = 100000.0
		Game.G.standTo = false
		Game.G.dayMinute = 720.0
		for s in Game.in_t(1, 0).filter(func(x): return x.role == "line").slice(0, 3):
			Game.life.set_idle(s, "smoke", 60.0)
			s.idle.sit = "--sit" in args
	if "--remark" in args:
		var man: Dictionary = Game.in_t(Game.G.F, 0).filter(func(x): return x.role == "line")[0]
		Game.set_selection([man.id])
		hud.company_remark("soldier", man.id)
	if "--scene" in args and Game.G.tour != null:
		hud.journal_panel.open_scene(Game.campaign.add_scene("letter", Game.in_t(Game.G.F, 0)[0]).id)
	if _capture.has("closing"):
		_stage_closing()
	if _capture.has("select"):
		Game.select_trench(_capture.select)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--zoom="):
			# --zoom=Z,X,Y: zoom the camera in on map point (X, Y).
			var part := arg.get_slice("=", 1).split(",")
			battlefield.rig.zoom = float(part[0])
			if part.size() >= 3:
				battlefield.rig.focus = TrenchTerrain.world(float(part[1]), float(part[2]))
			battlefield.rig._apply()
		if arg.begins_with("--walk-strip="):
			_save_walk_strip(arg.get_slice("=", 1))
		if arg == "--casualties":
			_stage_casualties()
		if arg == "--trench-trees":
			# Whole trees right up against our supply trench, and one near the camp.
			for at in [[-30.0, 40.0, 85.0], [-34.0, 190.0, 70.0], [34.0, 330.0, 90.0]]:
				Game.landscape.trees().append({"x": Config.XS[0] + at[0], "y": at[1], "kind": "tree", "h": at[2], "lean": 0.1, "seed": 77 + int(at[1])})
			battlefield.rebuild()
		if arg == "--wreckage":
			_stage_wreckage()
		if arg.begins_with("--fall-strip="):
			_save_fall_strip(arg.get_slice("=", 1))
		if arg.begins_with("--cover-strip="):
			_save_cover_strip(arg.get_slice("=", 1))
		if arg.begins_with("--melee-strip="):
			_save_melee_strip(arg.get_slice("=", 1))
		if arg.begins_with("--climb-strip="):
			_save_climb_strip(arg.get_slice("=", 1))
		if arg.begins_with("--hover="):
			# --hover=X,Y: the hover text at screen point (X, Y).
			var at := arg.get_slice("=", 1).split(",")
			get_tree().create_timer(0.6).timeout.connect(battlefield._show_hover.bind(Vector2(float(at[0]), float(at[1]))))
		if arg.begins_with("--work-strip="):
			_save_work_strip(arg.get_slice("=", 1))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--upgrades="):
			for T in Game.G.trenches:
				T.upgrade = int(arg.get_slice("=", 1))
	for arg in OS.get_cmdline_user_args():
		if arg != "--captured" and not arg.begins_with("--captured="):
			continue
		# The enemy front line taken: its garrison gone, our front moved up.
		for e in Game.G.men:
			if e.side == 1 and e.t == 3:
				e.alive = false
		Game.G.trenches[3].captured = true
		Game.G.F = 3
		if arg.contains("="):
			# --captured=PERCENT: only so far consolidated, its links as far dug.
			Game.G.trenches[3].consol = float(arg.get_slice("=", 1))
			for kind in ["top", "bottom"]:
				Game.G.links[2].routes[kind].hp = Game.G.trenches[3].consol
			Game.G.links[2].hp = Game.G.trenches[3].consol
			# The men who took it, from the lines behind.
			for man in (Game.in_t(1, 0) + Game.in_t(0, 0)).filter(func(m): return m.role == "line").slice(0, 5):
				man.t = 3
				man.fixedSpot = null
				Game.place_in_friendly_trench(man, 3)
	if _capture.has("move"):
		Game.order_move(_capture.move, "--over" in OS.get_cmdline_user_args())
	if "--pinned" in OS.get_cmdline_user_args():
		# The front line under machine-gun fire: heads down.
		for m in Game.in_t(Game.G.F, 0):
			m.pinnedUntil = 1e9
	if "--dispatch" in OS.get_cmdline_user_args():
		# The evening dispatch, as it is read at seven.
		Game.G.ui.dispatch = true
	if "--tour" in OS.get_cmdline_user_args():
		hud.tour.begin()
	if "--veterans" in OS.get_cmdline_user_args():
		# Two front-line men who have come through several actions.
		for m in Game.in_t(Game.G.F, 0).slice(0, 2):
			m.actions = 4
	if "--garrison" in OS.get_cmdline_user_args():
		Game.raids.note_garrison("Scouts", 4)
	for arg in OS.get_cmdline_user_args():
		# The next assault goes over at this pace.
		if arg.begins_with("--pace="):
			Game.G.attackPace = arg.get_slice("=", 1)
	if "--lost" in OS.get_cmdline_user_args():
		# Our front line taken by the enemy: its garrison gone, our front back a line.
		for m in Game.G.men:
			if m.side == 0 and m.t == 2:
				m.alive = false
		Game.G.F = 1
	if "--idle" in OS.get_cmdline_user_args():
		# The support line off watch: two men at cards, one looking about, one
		# writing home and one cleaning his rifle.
		var men: Array = Game.in_t(1, 0).filter(func(s): return s.role == "line")
		men.sort_custom(func(a, b): return Game.pos_of(a).y < Game.pos_of(b).y)
		Game.life.begin_cards(men[1], men[2])
		for s in [men[1], men[2]]:
			s.idle.start -= 3.0
		Game.life.set_idle(men[4], "look", 60.0)
		Game.life.set_idle(men[0], "letter", 60.0)
		if men.size() > 5:
			Game.life.set_idle(men[5], "clean", 60.0)
	if "--quiet" in OS.get_cmdline_user_args():
		# Quiet-time life: a brew and a doze in the support line, and sentries
		# on the periscope in the front line, one about to be sniped at.
		var men: Array = Game.in_t(1, 0).filter(func(s): return s.role == "line")
		Game.life.set_idle(men[0], "brew", 90.0)
		Game.life.set_idle(men[2], "doze", 90.0)
		Game.life.set_idle(men[4], "brew", 90.0)
		var front: Array = Game.in_t(Game.G.F, 0).filter(func(s): return s.role == "line")
		for i in mini(2, front.size()):
			Game.life.set_idle(front[i * 2], "watch", 90.0)
			front[i * 2].idle.ping = Game.G.seconds + 4.0 + i * 30.0
	if "--wildlife" in OS.get_cmdline_user_args():
		# A hard gust blowing, a flock over the lines and a dogfight far off.
		var sky := battlefield.atmosphere
		sky._next_gust = sky.clock
		battlefield.field_life.flock_now(300.0)
		sky.dogfights.append({"at": sky.clock - 6.0, "duration": 30.0, "x": 0.5, "y": 0.15, "spin": 1.0, "loser": true})
	if "--plane" in OS.get_cmdline_user_args():
		# The spotter plane halfway across the sky.
		var sky := battlefield.atmosphere
		sky.planes.append({"at": sky.clock - 10.0, "duration": 22.0, "direction": 1, "height": 0.3})
	if "--wounded" in OS.get_cmdline_user_args():
		# Wounded men lying out in no man's land and one sitting in the front trench.
		var men: Array = Game.in_t(Game.G.F, 0)
		for i in 4:
			var w: Dictionary = men[i]
			w.wounded = true
			if i < 3:
				w.injury = {"x": 330.0 + i * 40.0, "y": 230.0 + i * 25.0}
		for i in 3:
			Game.G.dead.append({"x": 360.0 + i * 45.0, "y": 300.0 + i * 20.0, "side": i % 2, "witnessed": true, "id": 900 + i})
	if "--rats" in OS.get_cmdline_user_args():
		Game.campaign.start_rats()
	if "--rumours" in OS.get_cmdline_user_args():
		# An old look into the enemy rear: its rumours stand in the fog.
		Game.raids.note_rear()
		for r in Game.G.rumours:
			r.at = Game.G.seconds - 600.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--standing="):
			Game.G.standing = float(arg.trim_prefix("--standing="))
		if arg.begins_with("--water="):
			# Every trench this deep in water; the front line drained.
			for T in Game.G.trenches:
				T.water = float(arg.trim_prefix("--water="))
			Game.G.trenches[Game.G.F].water *= 0.5
		if arg.begins_with("--order="):
			# A binding battalion order in hand.
			Game.G.standing = 38.0
			Game.campaign.receive_order(arg.trim_prefix("--order="))
			Game.campaign.acknowledge_order()
	if "--buildup" in OS.get_cmdline_user_args():
		# A patrol has seen the enemy getting ready to come over.
		var rate: float = Config.DIFFICULTY_LEVELS[Game.G.difficulty].enemyRate
		Game.G.ai.timer = 6.0 + 250.0 * rate
		Game.buildup.begin()
		Game.G.buildup.gas = true
		Game.G.buildup.signs.append({"kind": "gas", "x": Game.trench_x_at(Game.G.F + 1, 330.0) + 4.0, "y": 330.0})
		Game.G.buildup.ladders = true
		Game.buildup.learn("patrol")
	if "--scouted" in OS.get_cmdline_user_args():
		# Fresh scouting: the fog over the enemy rear lifted.
		Game.G.intel = Game.G.seconds + Raids.INTEL_TIME
	if "--chase" in OS.get_cmdline_user_args():
		# A man of the support line after the rat in his trench.
		for s in Game.in_t(1, 0):
			if s.role == "line" and Game.life.begin_chase(s):
				s.idle.start -= 3.0
				break
	if "--digging" in OS.get_cmdline_user_args():
		# Two men of the second line rebuild its parapet.
		Game.G.trenches[1].cond = 60.0
		Game.set_selection(Game.in_t(1, 0).filter(func(s): return s.role == "line").slice(0, 2).map(func(s): return s.id))
		Game.duties.order_selection_work("parapet")
	if "--filling" in OS.get_cmdline_user_args():
		# Two men sent to fill two shell holes in the second line.
		for y in [190.0, 330.0]:
			Game.artillery.add_crater(Game.trench_x_at(1, y), y)
		Game.G.trenches[1].cond = 60.0
		Game.set_selection(Game.in_t(1, 0).filter(func(s): return s.role == "line").slice(0, 2).map(func(s): return s.id))
		if not "--select-only" in OS.get_cmdline_user_args():
			Game.duties.order_selection_work("parapet")
	if "--dugouts" in OS.get_cmdline_user_args():
		for t in [0, 1, 2]:
			Game.G.trenches[t].dugout = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sap="):
			Game.G.sap = float(arg.get_slice("=", 1))
	if "--attack" in OS.get_cmdline_user_args():
		Game.G.dayMinute = 720.0
		Game.select_trench(Game.G.F)
		Game.combat.order_attack()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assault="):
			# --assault=SIDE,PACE,POS[,MEN,FOES]: that side's assault already so
			# far across, with so many men against so many.
			var part := arg.get_slice("=", 1).split(",")
			var side := int(part[0])
			var men: Array = Game.in_t(Game.G.F + side, side).filter(func(s): return s.role == "line")
			if part.size() > 4:
				var foes: Array = Game.G.men.filter(func(s): return s.side != side and s.role in ["line", "mg"])
				for k in foes.size():
					foes[k].t = Game.G.F + 1 - side if k < int(part[4]) else (5 if side == 0 else 0)
				men = Game.G.men.filter(func(s): return s.side == side and s.role == "line").slice(0, int(part[3]))
				for s in men:
					s.t = Game.G.F + side
			Game.G.dayMinute = 720.0
			Game.G.ai.timer = 100000.0
			Game.combat.launch(side, men.map(func(s): return s.id), null, part[1])
			Game.G.assault[side].pos = float(part[2])
	if _capture.has("enemy"):
		Game.G.dayMinute = 720.0
		Game.G.ai.timer = _capture.enemy
	if _capture.has("hour"):
		Game.G.dayMinute = _capture.hour * 60.0
	if "--fog" in OS.get_cmdline_user_args():
		Game.G.fog = 0.9
		Game.G.fogTarget = 0.9
	if "--rain" in OS.get_cmdline_user_args() or "--storm" in OS.get_cmdline_user_args():
		Game.G.weather = "Heavy rain"
		Game.G.weatherLeft = 600.0
		Game.G.storm = "--storm" in OS.get_cmdline_user_args()
		# A stroke of lightning three seconds in.
		battlefield.atmosphere._next_stroke = battlefield.atmosphere.clock + 3.0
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
	if "--prisoners" in OS.get_cmdline_user_args():
		Game.prisoners.surrender(Game.in_t(Game.G.F + 1, 1).slice(0, 3).map(func(s): return s), Game.G.F + 1, [])
		if Game.G.prisonerChoice == null:
			Game.G.prisonerChoice = {"n": 1, "t": Game.G.F + 1, "at": Game.G.seconds, "capturers": [], "spots": [{"x": 690.0, "y": 250.0}]}
	if "--pow" in OS.get_cmdline_user_args():
		for s in Game.in_t(Game.G.F, 0).filter(func(x): return x.role == "line").slice(0, 3):
			Game.prisoners.taken(s, Game.G.F)
		Game.G.enemyMarches[0].gather = 3.0
		Game.G.enemyMarches[0].dist = 150.0
	if "--march" in OS.get_cmdline_user_args():
		var spots: Array = []
		for i in 5:
			spots.append({"x": Game.trench_x_at(Game.G.F, 230.0 + i * 12.0) + 4.0, "y": 230.0 + i * 12.0})
		Game.G.prisonerChoice = {"n": 5, "t": Game.G.F, "at": Game.G.seconds, "capturers": [], "spots": spots}
		Game.prisoners.send_back()
		Game.G.prisonerMarch.gather = 3.0
		Game.G.prisonerMarch.dist = 95.0
	if _capture.has("raid") or _capture.has("eraid"):
		_stage_raids()
	if _capture.has("command"):
		hud.show_command(true, _capture.command)
	if _capture.has("speed"):
		Game.set_speed(_capture.speed)
	if _capture.has("object"):
		hud.show_object(_capture.object)
	if _capture.has("tab"):
		hud.orders.tab = _capture.tab
	if "--sight" in OS.get_cmdline_user_args():
		hud.orders.sight_shown = true
		battlefield.sight.enabled = true
	if "--mutiny" in OS.get_cmdline_user_args():
		# Four broken men in the front line and one in the support trench.
		var front: Array = Game.in_t(Game.G.F, 0).filter(func(s): return s.role == "line")
		var support: Array = Game.in_t(Game.G.F - 1, 0).filter(func(s): return s.role == "line")
		for s in front.slice(0, 4) + support.slice(0, 1):
			s.morale = 5.0
		Game.G.mutinyForce = true
		Game.G.mutinyClock = 1.0
	if _capture.has("aim"):
		# Aiming the field gun, the pointer at the middle of the screen.
		battlefield.set_aim(str(_capture.aim))
		Input.warp_mouse(get_viewport().get_visible_rect().size / 2.0)
	if "--speed-menu" in OS.get_cmdline_user_args():
		hud.time_bar._left = 1000.0
	if "--game-menu" in OS.get_cmdline_user_args():
		hud.menu.open()
	if "--paused" in OS.get_cmdline_user_args():
		Game.toggle_pause()
	await get_tree().create_timer(_capture.get("after", 2.0)).timeout
	if "--when-firing" in OS.get_cmdline_user_args():
		var waited := 0.0
		while Game.G.bullets.is_empty() and waited < 20.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
	if "--at-shot" in OS.get_cmdline_user_args():
		# Waits for one of our riflemen (or guns, with --at-shot-mg) to fire,
		# then holds the battle a moment later so the round is just out of the muzzle.
		var mg := "--at-shot-mg" in OS.get_cmdline_user_args()
		var waited := 0.0
		while waited < 40.0 and not Game.G.bullets.any(func(b): return b.side == 0 and bool(b.machineGun) == mg \
				and Vector2(b.x - b.originX, b.y - b.originY).length() < 40.0):
			await get_tree().process_frame
			waited += get_process_delta_time()
		await get_tree().process_frame
		Game.G.running = false
	if "--enemy-rise" in OS.get_cmdline_user_args():
		# Waits for an enemy rifleman to start rising over his parapet to fire,
		# and zooms in on him (with --series to watch him come up and go down).
		var waited := 0.0
		var man = null
		while man == null and waited < 60.0:
			var plan := Game.combat.shooter_plan(1)
			if plan >= 0:
				var s = Game.by_id(plan)
				var threat = Game.G.assault[0]
				if s != null and s.side == 1 and s.role == "line" and s.t >= 0 and (threat == null or threat.to != s.t or threat.engaged) \
						and float(s.get("aimAt", -100.0)) - Game.G.seconds <= Battlefield.RISE_BEFORE:
					man = s
			await get_tree().process_frame
			waited += get_process_delta_time()
		if man != null:
			var at: Vector2 = TrenchTerrain.across(man.t, Game.pos_of(man).y, 19.0).p
			battlefield.rig.zoom = 0.22
			battlefield.rig.focus = TrenchTerrain.world(at.x, at.y)
			battlefield.rig._apply()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gun-blast="):
			Game.combat.destroy_gun(2)
			await get_tree().create_timer(float(arg.get_slice("=", 1))).timeout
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
	if "--melee" in OS.get_cmdline_user_args():
		# The assault (with --attack) carried into the enemy front trench at
		# once: the hand-to-hand fight for it.
		var waited := 0.0
		while Game.G.assault[0] == null and waited < 30.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		var a = Game.G.assault[0]
		if a != null:
			a.pos = 1.0
			Game.combat.begin_trench_fight(0, a)
	if "--at-shot-near" in OS.get_cmdline_user_args():
		# The frames just after a gun's round leaves, close up: NAME_g0.png, …
		await _capture_gun_rounds()
	if "--enemy-gunner" in OS.get_cmdline_user_args():
		# Close up on an enemy gunner once our men can see him at his gun.
		var waited := 0.0
		var found := false
		while not found and waited < 45.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
			for s in Game.G.men:
				var view: SoldierView = battlefield.soldiers.get(s.id)
				if s.side == 1 and s.alive and s.role == "mg" and view != null and view.presence > 0.9 and view.at_gun >= 1.0:
					battlefield.rig.zoom = 0.14
					battlefield.rig.focus = view.position
					battlefield.rig._apply()
					found = true
					break
		await get_tree().process_frame
		print("Enemy gunner %s after %.1f s" % ["seen" if found else "not seen", waited])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--falls="):
			# --falls=0|1: men of that side hit on their way over: NAME_falls.png.
			await _capture_falls(int(arg.get_slice("=", 1)))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--enemy-down="):
			# --enemy-down=prone|kneel[,hit]: one of the attackers taking cover.
			await _capture_enemy_down(arg.get_slice("=", 1))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bearer="):
			# --bearer=trench|field: a bearer's whole trip, close up.
			await _capture_bearer(arg.get_slice("=", 1))
	if "--when-decided" in OS.get_cmdline_user_args():
		# The fight for the trench, run on fast until somebody breaks.
		for i in 1200:
			if Game.G.get("fightReport") != null:
				break
			Game.tick(0.05)
	var series := 0
	var gap := 0.25
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--series="):
			series = int(arg.get_slice("=", 1))
		if arg.begins_with("--series-gap="):
			gap = float(arg.get_slice("=", 1))
		if arg.begins_with("--series-after=") and series > 0:
			await get_tree().create_timer(float(arg.get_slice("=", 1))).timeout
	# A run of frames a quarter second apart, NAME_0.png, NAME_1.png, …
	for i in series:
		# Drawn by force: a window with another over it draws nothing by itself.
		await get_tree().process_frame
		RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_png(_capture.path.get_basename() + "_%d.png" % i)
		await get_tree().create_timer(gap).timeout
	await get_tree().process_frame
	RenderingServer.force_draw()
	var image := get_viewport().get_texture().get_image()
	image.save_png(_capture.path)
	print("Saved capture to ", _capture.path)
	get_tree().quit()


## For captures: a company some days into the campaign, with a battalion order,
## post and reports on file.
func _stage_campaign(day: int) -> void:
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	for d in range(G.dayCount, day):
		G.dayMinute = 1439.9
		Game.tick(0.2)
	G.dayMinute = 600.0
	G.ui.briefing = false
	G.ui.openScene = ""
	Game.campaign.receive_order("raid")
	Game.campaign.start_rats()


## For captures: the end of a scripted tour with dead and missing on the roll.
func _stage_closing() -> void:
	var G := Game.G
	for s in Game.in_t(G.F, 0).slice(0, 3):
		Game.combat.casualty(s, 400, 260, "by shellfire")
		if s.alive:
			Game.combat.casualty(s, 400, 260, "by shellfire")
	G.fallen.append("Pte. Albert Rowe — missing, believed taken prisoner in an enemy raid")
	if G.tour != null:
		G.tour.chapter = 4
		G.dayCount = 30
		G.dayMinute = 1439.9
		Game.tick(0.2)
		Game.tick(0.2)
	else:
		# A classic tour run its course: relief, and Battalion's grade.
		G.standing = 58.0
		G.ordersHistory = [{"status": "met"}, {"status": "met"}, {"status": "failed"}]
		Game.campaign.finish_tour()
	hud.closing_report.show_page(_capture.closing)


## For captures: a night raid going out from the front line and/or an enemy
## raid creeping toward it, with a few reports in the journal.
func _stage_raids() -> void:
	var G := Game.G
	if not Game.is_night():
		G.dayMinute = 23.0 * 60.0
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextFlare = 4.0
	if _capture.has("raid"):
		var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line").slice(0, 1 if _capture.raid == "listen" else 3)
		if _capture.raid == "wiring":
			G.trenches[G.F].wire = 35.0
		if _capture.raid in ["sap", "recover"]:
			G.sap = 0.36
		if _capture.raid == "recover":
			var hurt: Dictionary = men.pop_back()
			hurt.wounded = true
			hurt.role = "down"
			hurt.injury = {"x": Config.XS[G.F] + 150.0, "y": 230.0}
			G.dead.append({"x": Config.XS[G.F] + 175.0, "y": 300.0, "side": 0, "witnessed": true, "id": -1, "at": G.seconds})
			men.append(Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not men.has(s))[0])
		Game.raids.start_raid(_capture.raid, men)
		G.raid.pos = minf(0.55, Raids.reach(G.raid))
		if Raids.is_work(G.raid.obj):
			G.raid.phase = "work"
		G.raid.alert = 35.0
		G.raid.held = "--grounded" in OS.get_cmdline_user_args()
	if _capture.has("eraid"):
		var pool: Array = Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line")
		Game.raids.start_enemy_raid(pool.slice(0, mini(3, pool.size() - 1)), _capture.eraid)
		G.eraid.pos = 0.7
		Game.raids.spot_enemy_raid(G.eraid)
	Game.raids.intelligence({"source": "Observation post", "reliability": "Probable",
		"text": "Assembly and movement have been observed beyond the enemy parapet. An assault may be preparing.",
		"timing": "within 1–3 days", "minDays": 1, "maxDays": 3})
	Game.raids.notes("Night-raid scout", ["Enemy support trench: signs suggest 4–8 defenders.", "Supply activity appears serviceable."])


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


## For checking the walker: one stride of every gait, both sides, side by side.
func _save_climb_strip(path: String) -> void:
	var out := Image.create(SoldierView.CLIMB_PHASES * 80, 2 * 110, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	var row := 0
	for team in ["blue", "red"]:
		for i in SoldierView.CLIMB_PHASES:
			var img: Image = SoldierView.frame("%s-climb%d" % [team, i]).texture.get_image()
			img.convert(Image.FORMAT_RGBA8)
			out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i * 80 + 5, row * 110 + 3))
		row += 1
	out.resize(out.get_width() * 3, out.get_height() * 3, Image.INTERPOLATE_NEAREST)
	out.save_png(path)


func _save_work_strip(path: String) -> void:
	var out := Image.create(8 * 90, 4 * 100, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	var row := 0
	for team in ["blue", "red"]:
		for task in ["dig", "hammer"]:
			for i in 8:
				var img: Image = SoldierView.work_frame(team, task, i * 4).texture.get_image()
				img.convert(Image.FORMAT_RGBA8)
				out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i * 90 + 5, row * 100 + 3))
			row += 1
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)


## For captures: men hit in the open and in the line, a second apart: killed,
## lightly and badly wounded on our side, and an enemy killed in his trench.
## For captures: shell holes in the trenches and at their lips, and the
## connection trenches at each stage of damage.
func _stage_wreckage() -> void:
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	for hit in [[2, 180.0, 0.0], [2, 330.0, 14.0], [2, 385.0, -26.0], [1, 200.0, 4.0], [1, 340.0, -10.0], [1, 360.0, 6.0], [0, 260.0, 0.0]]:
		Game.artillery.add_crater(Game.trench_x_at(hit[0], hit[1]) + hit[2], hit[1])
	for t in [1, 2, 3]:
		Game.combat.destroy_gun(t)
	for hit in [[1, "top", 100.0], [1, "bottom", 60.0], [0, "top", 45.0], [0, "bottom", 100.0]]:
		Game.artillery.damage_route(hit[0], hit[1], hit[2])
		var at := Combat.route_point(Game.connection_travel_points(hit[0], hit[0] + 1, hit[1]), 0.53)
		Game.artillery.add_crater(at.x, at.y)
		print("route %s %s at %s" % [hit[0], hit[1], at])


func _stage_casualties() -> void:
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	for i in 6:
		Game.place_in_friendly_trench(Game.mk(0, G.F), G.F)
	var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
	Game.combat.launch(0, men.slice(0, 6).map(func(s): return s.id))
	await get_tree().create_timer(16.0).timeout
	var out: Array = men.slice(0, 6).filter(func(s): return s.alive and s.role == "assault")
	for i in out.size():
		var s: Dictionary = out[i]
		var p := Game.pos_of(s)
		if i % 3 == 0:
			s.wounded = true
			Game.combat.casualty(s, p.x, p.y, "by rifle fire")
		else:
			# Until the wound asked for turns up.
			while true:
				s.role = "assault"
				Game.combat.wound(s, p.x, p.y, "by rifle fire")
				if s.severe == (i % 3 == 2):
					break
	print("casualties at ", out.map(func(s): return [s.id, s.alive, s.severe, s.role, Game.pos_of(s).get("frame", "")]))


func _look_at(at: Vector2, zoom: float) -> void:
	battlefield.rig.zoom = zoom
	battlefield.rig.focus = TrenchTerrain.world(at.x, at.y)
	battlefield.rig._apply()


func _save_frame(suffix: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_capture.path.get_basename() + "_%s.png" % suffix)


func _capture_gun_rounds() -> void:
	var fired := func(b): return bool(b.machineGun) and b.side == 0
	var waited := 0.0
	if "--gun-now" in OS.get_cmdline_user_args():
		# A round fired for the picture, whatever the gunner can see.
		var F: int = Game.G.F
		var gun := Vector2(Config.XS[F] + 40.0, 258.0)
		for g in Game.G.trenches[F].get("guns", []):
			if g is Dictionary and g.has("x"):
				gun = Vector2(g.x, g.y)
		Game.combat._gun_bullet(0, gun, Vector2(Config.XS[F + 1] - 20.0, 240.0), 0, false)
	while waited < 30.0 and not Game.G.bullets.any(fired):
		await get_tree().process_frame
		waited += get_process_delta_time()
	if not Game.G.bullets.any(fired):
		print("no gun fired")
		return
	var round_: Dictionary = Game.G.bullets.filter(fired)[0]
	_look_at(Vector2(round_.originX + 60.0, round_.originY), 0.45)
	for i in 6:
		# Held still while each frame is written.
		Game.G.running = false
		await get_tree().process_frame
		print("gun frame %d: %s" % [i, Game.G.bullets.filter(fired).map(func(b): return Vector2(b.x - b.originX, b.y - b.originY).length())])
		await _save_frame("g%d" % i)
		Game.G.running = true
		for k in 3:
			await get_tree().process_frame


## For captures: up to five attackers of a side hit in the open, a row each:
## just before, then as they fall and after.
func _capture_falls(side: int) -> void:
	var men: Array = []
	var clock := 0.0
	while men.is_empty() and clock < 40.0:
		await get_tree().process_frame
		clock += get_process_delta_time()
		men = Game.G.men.filter(func(s): return s.side == side and s.alive and not s.wounded and s.role == "assault" \
			and not Game.pos_of(s).has("climb") and not Game.pos_of(s).get("ladder", false) \
			and battlefield.soldiers.has(s.id) and battlefield.soldiers[s.id].presence > 0.3).slice(0, 5)
	var times := [0.0, 0.6, 1.0, 1.4, 1.6, 1.8, 2.0, 2.3, 3.0]
	var sheet := Image.create(420 * times.size(), 300 * maxi(1, men.size()), false, Image.FORMAT_RGB8)
	battlefield.rig.zoom = 0.4
	battlefield.rig.focus = battlefield.soldiers[men[men.size() / 2].id].position if not men.is_empty() else Vector3.ZERO
	battlefield.rig._apply()
	var camera: Camera3D = battlefield.rig.camera
	var spots := men.map(func(s): return battlefield.soldiers[s.id].position)
	await RenderingServer.frame_post_draw
	clock = 0.0
	for k in times.size():
		while clock < times[k]:
			await RenderingServer.frame_post_draw
			clock += get_process_delta_time()
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var scale: float = shot.get_width() / get_viewport().get_visible_rect().size.x
		for i in men.size():
			var at: Vector2 = camera.unproject_position(spots[i]) * scale
			var crop := Image.create(210, 150, false, Image.FORMAT_RGB8)
			crop.blit_rect(shot, Rect2i(int(at.x) - 105, int(at.y) - 115, 210, 150), Vector2i.ZERO)
			crop.resize(420, 300, Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(crop, Rect2i(0, 0, 420, 300), Vector2i(k * 420, i * 300))
		if k == 0:
			for i in men.size():
				var p: Dictionary = Game.pos_of(men[i])
				if "--only-wounded" in OS.get_cmdline_user_args():
					Game.combat.wound(men[i], p.x, p.y, "by rifle fire")
				else:
					Game.combat.casualty(men[i], p.x, p.y, "by rifle fire")
	for s in men:
		print("Hit: %d alive=%s role=%s severe=%s" % [s.id, s.alive, s.role, s.severe])
	sheet.save_png(_capture.path.get_basename() + "_falls.png")


## For captures: once the attackers are out of their trench, one of them is given
## a way that takes him to a snag or stump, by the game's own choice of cover.
func _steer_to_stump(a: Dictionary) -> bool:
	var best: Array = []
	var best_lane := {}
	for id in a.lanes:
		var lane: Dictionary = a.lanes[id]
		var man = Game.by_id(id)
		if not lane.has("cover") or man == null or not man.alive:
			continue
		var p: Dictionary = Game.pos_of(man)
		for k in 60:
			var stops: Array = Game.landscape.plan_cover(Vector2(p.x, p.y), Vector2(lane.targetX, lane.y), 1000 + k,
				int(Combat.PACES[a.pace].stops))
			if not stops.is_empty() and stops[0][3] == "kneel" and (best.is_empty() or stops[0][0] > best[0][0]):
				best = stops
				best_lane = lane
	if not best.is_empty():
		best_lane.cover = best
		print("Steered to the stump at %.0f, %.0f" % [best[0][0], best[0][1]])
	return not best.is_empty()


## For captures: an attacker followed close up as he gets down into cover and
## up again (or, with ",hit", is hit while down), as a sheet: NAME_down.png.
## The attack itself comes from --sandbox --press=assault_cautious.
func _capture_enemy_down(what: String) -> void:
	var kind := what.get_slice(",", 0)
	var hit := what.ends_with(",hit")
	var man = null
	var clock := 0.0
	var steered := false
	# Two men left to watch from our front line, so the attackers live to do it.
	for s in Game.in_t(Game.G.F, 0).slice(2):
		s.alive = false
	while man == null and clock < 60.0:
		await get_tree().process_frame
		clock += get_process_delta_time()
		if kind == "kneel" and not steered and Game.G.assault[1] != null:
			steered = _steer_to_stump(Game.G.assault[1])
		for s in Game.G.men:
			if s.side == 1 and s.alive and s.role == "assault":
				var pose: Dictionary = Game.pos_of(s)
				if pose.get("cover", false) and pose.get("frame", "") == kind:
					man = s
					break
	if man == null:
		print("No enemy got down (%s): enemy %s, assault %s, %d enemy alive" % [kind, Game.G.ai.phase,
			"none" if Game.G.assault[1] == null else str(Game.G.assault[1].pos), Game.G.men.filter(func(s): return s.side == 1 and s.alive).size()])
		return
	var shots: Array[Image] = []
	var p: Dictionary = Game.pos_of(man)
	var next_shot := 0.0
	var stage := "down"
	var since := 0.0
	clock = 0.0
	while clock < 60.0 and shots.size() < 24:
		if man.alive:
			p = Game.pos_of(man)
		battlefield.rig.zoom = 0.2
		battlefield.rig.focus = TrenchTerrain.world(p.x, p.y)
		battlefield.rig._apply()
		await RenderingServer.frame_post_draw
		var dt := get_process_delta_time()
		clock += dt
		since += dt
		next_shot -= dt
		if stage == "down" and since > 1.0:
			stage = "lying"
			if hit:
				Game.combat.casualty(man, p.x, p.y, "by rifle fire")
				stage = "up"
				since = 0.0
		elif stage == "lying" and (not man.alive or not Game.pos_of(man).get("cover", false)):
			stage = "up"
			since = 0.0
			next_shot = 0.0
		if stage != "lying" and next_shot <= 0.0:
			next_shot = 0.1
			var image := get_viewport().get_texture().get_image()
			var size := image.get_size()
			shots.append(image.get_region(Rect2i(size.x / 2 - 300, size.y / 2 - 260, 600, 420)))
			var view: SoldierView = battlefield.soldiers.get(man.id)
			print("%d %s t=%.2f key=%s low=%.2f role=%s alive=%s" % [shots.size() - 1, stage, since,
				view._frame_key if view != null else "-", view.low if view != null else 0.0, man.role, man.alive])
	var sheet := Image.create(600 * 6, 420 * 4, false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, 600, 420), Vector2i(i % 6 * 600, i / 6 * 420))
	sheet.save_png(_capture.path.get_basename() + "_down.png")


## For captures: one badly wounded man fetched, from the trench by a hospital
## bearer or from the open by a rescuer, with the largest step either man is
## drawn taking.
func _capture_bearer(kind: String) -> void:
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	for i in 3:
		Game.place_in_friendly_trench(Game.mk(0, G.F), G.F)
	var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
	var hurt: Dictionary = men[0]
	var p := Game.pos_of(hurt)
	hurt.wounded = true
	hurt.severe = true
	hurt.recovery = 0.0
	if kind == "field":
		hurt.role = "down"
		hurt.t = -1
		hurt.injury = {"x": p.x + 90.0, "y": p.y}
		# The enemy kept off him, so the trip runs to its end.
		for e in G.men:
			if e.side == 1:
				e.alive = false
		Game.set_selection([men[1].id])
		Game.duties.order_stretcher()
	else:
		Game.duties.queue_hospital_evac(hurt)
	var seen := ""
	var last := {}
	var clock := 0.0
	var next_shot := 0.0
	var shots := 0
	var bearer = null
	while clock < 75.0 and shots < 40:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		clock += dt
		next_shot -= dt
		var phase := ""
		for r in G.hospitalRuns:
			if r.patient == hurt.id:
				phase = "run-" + r.phase
				if r.medic >= 0:
					bearer = Game.by_id(r.medic)
		for r in G.rescues:
			phase = "rescue-" + r.phase
			bearer = Game.by_id(r.bearer)
		phase += " patient:%s bearer:%s" % [hurt.role, bearer.role if bearer != null else "-"]
		for s in [hurt, bearer]:
			if s == null or not battlefield.soldiers.has(s.id):
				continue
			var at: Vector3 = battlefield.soldiers[s.id].position
			var key := "%d" % s.id
			if last.has(key) and battlefield.soldiers[s.id].visible:
				var moved: float = at.distance_to(last[key])
				if moved > 0.4 + dt * 6.0:
					print("%.1fs JUMP %s %.2f in %.3fs (%s)" % [clock, "patient" if s == hurt else "bearer", moved, dt, phase])
			last[key] = at
		if phase != seen or next_shot <= 0.0:
			if phase != seen:
				print("%.1fs shot %d: %s" % [clock, shots, phase])
			seen = phase
			next_shot = 2.5
			var who = bearer if bearer != null else hurt
			var q := Game.pos_of(who)
			_look_at(Vector2(q.x, q.y), 0.25)
			await _save_frame("b%02d" % shots)
			shots += 1
		if bearer != null and bearer.role == "line" and clock > 5.0:
			break


func _save_fall_strip(path: String) -> void:
	var out := Image.create(14 * 100, 6 * 90 + 20, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	for i in 14:
		var row := 0
		for f in [SoldierView.fall_frame("blue", "fore", i), SoldierView.fall_frame("red", "fore", i), SoldierView.fall_frame("blue", "back", i),
				SoldierView.crawl_frame("blue", i) if i < 12 else SoldierView.lying_frame("blue"), SoldierView.limp_frame("blue", i % 12),
				SoldierView.carry_frame("blue", 0 if i < 7 else i - 7, mini(i, 6))]:
			var img: Image = f.texture.get_image()
			img.convert(Image.FORMAT_RGBA8)
			out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i * 100 + 3, row * 90 + 3))
			row += 1
	out.save_png(path)


## Every step of diving flat and of going down on one knee, both sides.
func _save_cover_strip(path: String) -> void:
	var out := Image.create(SoldierView.DOWN_FRAMES * 130, 8 * 100, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	var row := 0
	for team in ["blue", "red"]:
		for kind in ["prone", "prone_low", "kneel", "kneel_low"]:
			for i in SoldierView.DOWN_FRAMES:
				var f: Dictionary = SoldierView.down_frame(team, kind, i)
				var img: Image = f.texture.get_image()
				img.convert(Image.FORMAT_RGBA8)
				# Set on one ground line, as in the game.
				var at := Vector2(i * 130 + 60, row * 100 + 85) + Vector2(f.offset.x, -f.offset.y) - Vector2(img.get_size()) * 0.5
				out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(at.round()))
			row += 1
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)


## Every move of the bayonet fight, both sides.
func _save_melee_strip(path: String) -> void:
	var out := Image.create(SoldierView.MELEE_FRAMES * 130, 8 * 100, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	var row := 0
	for team in ["blue", "red"]:
		for move in SoldierView.MELEE:
			for i in SoldierView.MELEE_FRAMES:
				var f: Dictionary = SoldierView.melee_frame(team, move, i)
				var img: Image = f.texture.get_image()
				var at := Vector2(i * 130 + 50, row * 100 + 85) + Vector2(f.offset.x, -f.offset.y) - Vector2(img.get_size()) * 0.5
				out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(at.round()))
			row += 1
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)


func _save_walk_strip(path: String) -> void:
	var out := Image.create(12 * 80, 4 * 100, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.47, 0.39, 0.31))
	var row := 0
	for team in ["blue", "red"]:
		for gait in ["march", "walk"]:
			for i in 12:
				var img: Image = SoldierView.walker_frame(team, gait, i, 2).texture.get_image()
				img.convert(Image.FORMAT_RGBA8)
				out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i * 80 + 5, row * 100 + 3))
			row += 1
	out.resize(out.get_width() * 2, out.get_height() * 2, Image.INTERPOLATE_NEAREST)
	out.save_png(path)
