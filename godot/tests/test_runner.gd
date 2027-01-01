extends Node
## Headless checks for the ported rules. Run from the repository root:
##   godot --headless --path godot res://tests/test_runner.tscn
## Exits with code 0 when every check passes, 1 otherwise.
##
## Reference numbers come from the original JavaScript (src/movement-and-work.js).

var _failures := 0
var _checks := 0


func _ready() -> void:
	if "--only-sandbox" in OS.get_cmdline_user_args():
		_test_sandbox()
		print("%d checks, %d failed" % [_checks, _failures])
		get_tree().quit(1 if _failures else 0)
		return
	if "--long-soak" in OS.get_cmdline_user_args():
		_test_long_soak()
		print("%d checks, %d failed" % [_checks, _failures])
		get_tree().quit(1 if _failures else 0)
		return
	var tests: Array[Callable] = [
		_test_geometry,
		_test_new_game,
		_test_routes,
		_test_moves,
		_test_terrain,
		_test_landscape,
		_test_panels_keep_still,
		_test_quiet_life,
		_test_combat_rules,
		_test_sight,
		_test_trench_capture,
		_test_trench_fight,
		_test_battle_camera,
		_test_over_the_top,
		_test_link_digging,
		_test_sap_heads,
		_test_rat_chase,
		_test_ground_pieces,
		_test_enemy_assault,
		_test_friendly_assault,
		_test_artillery,
		_test_sound,
		_test_supplies,
		_test_works, _test_work_alarm, _test_cigarette,
		_test_rest,
		_test_hospital,
		_test_rotation,
		_test_relief_orders,
		_test_relief_panel,
		_test_colonel,
		_test_flooding,
		_test_real_effects,
		_test_gun_crews,
		_test_sleep_orders,
		_test_hidden_offensive,
		_test_support,
		_test_deployment,
		_test_stretcher,
		_test_raid,
		_test_raid_outcomes,
		_test_night_work,
		_test_sap_and_stretchers,
		_test_prisoners,
		_test_enemy_raid,
		_test_recon,
		_test_intelligence,
		_test_buildup,
		_test_weekly_orders,
		_test_battalion_orders,
		_test_grade,
		_test_post,
		_test_comforts,
		_test_scripted_tour,
		_test_conversations,
		_test_company_events,
		_test_relief_and_closing,
		_test_saves,
		_test_settings,
		_test_ration_ledger,
		_test_guides,
		_test_trench_life,
		_test_remarks,
		_test_radio,
		_test_parity_additions,
		_test_glyphs,
		_test_camp_crew,
		_test_cannon_mark,
		_test_zoom_at_pointer,
		_test_enemy_peek,
		_test_sandbox, _test_sandbox_results,
		_test_review_fixes,
		_test_broken_works, _test_fill_holes, _test_attack_pace, _test_enemy_pace, _test_kept_in_sight, _test_fall_facing, _test_no_teleport,
		_test_training, _test_field_tips, _test_maps, _test_high_ground, _test_turns, _test_rest_choices, _test_whole_tour, _test_whole_scripted_tour, _test_postings, _test_sectors, _test_whole_run, _test_ruins, _test_marksmen, _test_posting_works, _test_own_ground,
		_test_soak,
	]
	# --only=NAME[,NAME] runs just those, in the suite's order.
	# --shard=I/N runs every Nth test from the Ith, so N copies started
	# together cover the whole suite between them.
	var shard := 0
	var shards := 1
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		if arg.begins_with("--shard="):
			shard = int(arg.trim_prefix("--shard=").get_slice("/", 0))
			shards = int(arg.get_slice("/", 1))
	if only == "_measure_sectors":
		_measure_sectors()
	if only == "_measure_attacks":
		_measure_attacks()
	for k in tests.size():
		# The long soak, last, has a shard to itself.
		var mine: bool = shards == 1 or (shard == shards - 1 if k == tests.size() - 1 else k % (shards - 1) == shard)
		if only != "":
			mine = tests[k].get_method() in only.split(",")
		if mine:
			var began := Time.get_ticks_msec()
			var before := _failures
			await tests[k].call()
			if _failures > before and "--retry" in OS.get_cmdline_user_args():
				# Battles turn on chance: before a build is held back the test is
				# run once more. What is really broken fails again.
				print("::warning::%s failed once and is run again" % tests[k].get_method())
				_failures = before
				await tests[k].call()
			print("TIME %s %.1fs" % [tests[k].get_method(), (Time.get_ticks_msec() - began) / 1000.0])
	print("%d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures else 0)


func check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS ", label)
	else:
		_failures += 1
		printerr("FAIL ", label)
		if OS.has_environment("GITHUB_ACTIONS"):
			# Shown on the run's own page, without opening its log.
			print("::error title=Failed check::", label)


func near(a: float, b: float, label: String, tolerance := 0.001) -> void:
	check(absf(a - b) <= tolerance, "%s (%.4f vs %.4f)" % [label, a, b])


func _test_geometry() -> void:
	Game.new_game()
	near(Game.trench_x_at(2, 100), 333.857142857, "trench_x_at front line y100")
	near(Game.trench_x_at(0, 258), 67.542857142, "trench_x_at supply line y258")
	near(Game.trench_x_at(1, 433), 206.571428571, "trench_x_at second line y433")
	near(Game.trench_x_at(1, 10), Game.trench_x_at(1, 80), "trench_x_at clamps above y80")


func _test_new_game() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	var friendly: Array = G.men.filter(func(s): return s.side == 0)
	var enemy: Array = G.men.filter(func(s): return s.side == 1)
	check(friendly.size() == 16, "16 friendly soldiers")
	check(enemy.size() == 18, "18 enemy soldiers")
	for t in 3:
		check(Game.crew_all(t).size() == 1, "one machine gunner in friendly line %d" % t)
	check(friendly.filter(func(s): return s.xp == 1).size() == 4, "four seasoned soldiers")
	check(friendly.filter(func(s): return s.xp == 2).size() == 1, "one veteran")
	check(G.sides[0].rations == 30, "Line difficulty starts with 30 rations")
	check(G.F == 2, "we hold the first three lines")
	var all_valid := true
	var spots := {}
	for s in friendly:
		if s.role != "line":
			continue
		if not Game.valid_trench_billet(s.fixedSpot, s.t):
			all_valid = false
		var key := "%d:%s" % [s.t, s.fixedSpot.y]
		if spots.has(key):
			all_valid = false
		spots[key] = true
	check(all_valid, "every rifleman has his own valid billet")
	check(Game.link_state(2) == "cut", "no man's land has no communication trench")
	check(Game.link_state(0) == "ok" and Game.link_state(1) == "ok", "friendly communication trenches open")


func _test_routes() -> void:
	Game.new_game()
	var a := Game.make_move_route(Vector2(Game.trench_x_at(2, 188), 188), Vector2(Game.trench_x_at(1, 223), 223), 2, 1)
	near(a.total, 393.916556967, "front-to-second route length")
	check(a.connection == "top" and a.pts.size() == 23, "front-to-second route uses top connection with 23 points")
	var b := Game.make_move_route(Vector2(Game.trench_x_at(0, 398), 398), Vector2(Game.trench_x_at(1, 433), 433), 0, 1)
	near(b.total, 263.886902983, "supply-to-second route length")
	check(b.connection == "bottom" and b.pts.size() == 13, "supply-to-second route uses bottom connection with 13 points")


func _test_moves() -> void:
	Game.new_game()
	var G := Game.G
	var front: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	var ids: Array = front.slice(0, 2).map(func(s): return s.id)
	check(Game.start_move(ids, 2, 0, 0) == 0, "cannot move two lines at once")
	check(Game.start_move(ids, 2, 3, 0) == 0, "cannot move into the enemy line")
	var moved := Game.start_move(ids, 2, 1, 0)
	check(moved == 2, "two riflemen set off for the second line")
	check(Game.by_id(ids[0]).role == "move", "movers are on the move")
	var mid := Game.pos_of(Game.by_id(ids[0]))
	check(mid.walk, "movers walk")
	for i in 60 * 40:
		Game.tick(1.0 / 60.0)
	var arrived := ids.all(func(id): return Game.by_id(id).t == 1 and Game.by_id(id).role == "line")
	check(arrived, "movers arrive in the second line within 40 seconds")
	check(G.moves.is_empty(), "finished moves are cleared")
	var places := {}
	var distinct := true
	for s in Game.in_t(1, 0):
		if s.role != "line":
			continue
		var key := str(s.fixedSpot.y)
		if places.has(key):
			distinct = false
		places[key] = true
	check(distinct, "arrivals do not share a billet")
	# Fill the second line and check the capacity rule.
	Game.new_game()
	var supply: Array = Game.in_t(0, 0).filter(func(s): return s.role == "line")
	var sent := Game.start_move(supply.map(func(s): return s.id), 0, 1, 0)
	check(sent <= Config.CAP - Game.in_t(1, 0).size(), "moves respect trench capacity")


func _test_landscape() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	check(G.trees.size() > 60, "the battlefield has its trees, stumps and bushes")
	check(G.trees.any(func(t): return t.kind in ["snag", "stump", "log"] and t.x > Config.XS[2] and t.x < Config.XS[3]), "shattered trees stand in no man's land")
	check(G.craters.filter(func(c): return c.get("old", false)).size() == 48, "old shell holes pock the ground before the battle")
	var stops: Array = Game.landscape.plan_cover(Vector2(Config.XS[2] + 20, 258), Vector2(Config.XS[3] - 12, 258), 4)
	for k in 12:
		if not stops.is_empty():
			break
		stops = Game.landscape.plan_cover(Vector2(Config.XS[2] + 20, 258), Vector2(Config.XS[3] - 12, 258), 100 + k)
	check(not stops.is_empty() and stops.size() <= Landscape.STOPS, "a man crossing no man's land finds cover on his way")
	var hidden := func(c) -> bool:
		if G.trees.any(func(t): return Vector2(t.x, t.y).distance_to(Vector2(c[0], c[1])) < 12.0):
			return true
		return Game.landscape.holes().any(func(h): return absf(c[0] - h[0]) < h[2] and absf(c[1] - h[1]) < h[3])
	check(stops.all(hidden), "he lies in a hole or behind a trunk, not on bare ground")
	check(stops.all(func(c): return c[0] > Config.XS[2] + 40 and c[0] < Config.XS[3] - 20), "his cover lies between the lines")
	var back: Array = Game.landscape.plan_cover(Vector2(Config.XS[3] - 20, 258), Vector2(Config.XS[2] + 12, 258), 4)
	check(back.size() <= Landscape.STOPS, "an enemy crossing the other way plans cover too")
	var lane := {}
	var seen_cover := false
	for k in 101:
		var p := Game.combat._covered(lane, 4, Vector2(Config.XS[2] + 20, 258), Vector2(Config.XS[3] - 12, 258), k / 100.0, 40.0)
		seen_cover = seen_cover or p.get("cover", false)
	var end := Game.combat._covered(lane, 4, Vector2(Config.XS[2] + 20, 258), Vector2(Config.XS[3] - 12, 258), 1.0, 40.0)
	check(lane.cover.is_empty() or seen_cover, "a man with cover planned goes down in it on the way")
	near(end.x, Config.XS[3] - 12, "and still reaches the far trench on time")


func _test_quiet_life() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	# A thunderstorm is heavy rain with more: the guns shoot wider.
	G.weather = "Heavy rain"
	G.weatherLeft = 100.0
	G.storm = false
	var wet := Game.artillery.scatter(500, 260)
	G.storm = true
	check(Game.is_storm(), "a storm counts as heavy rain with lightning")
	check(Game.artillery.scatter(500, 260) > wet, "the guns shoot wider in a thunderstorm")
	G.weatherLeft = 0.0
	G.nextEvent = 100.0
	Game.artillery._weather_step(0.1)
	check(not Game.is_storm() and not G.storm, "the storm ends with the rain")
	# A sentry on the periscope ducks for a while when the sniper fires, then stands again.
	var s: Dictionary = Game.in_t(G.F, 0).filter(func(x): return x.role == "line")[0]
	Game.life.set_idle(s, "watch", 30.0)
	s.idle.ping = G.seconds + 5.0
	check(not TrenchLife.ducking(s.idle, G.seconds + 4.0), "the sentry watches until the round comes")
	check(TrenchLife.ducking(s.idle, G.seconds + 5.5), "he ducks when it strikes")
	check(not TrenchLife.ducking(s.idle, G.seconds + 8.0), "and is back at the periscope after")
	Game.life.begin_watch(s)
	check(s.idle.kind == "watch" and (s.idle.ping < 0.0 or (s.idle.ping >= s.idle.start and s.idle.ping < s.idle.end)),
		"a sniper's round, if any, comes while he is on watch")
	for kind in ["brew", "doze", "watch"]:
		check(TrenchLife.NAMES.has(kind), "the journal can name '%s'" % kind)


func _test_terrain() -> void:
	Game.new_game("classic", "line")
	TrenchTerrain.build_relief(false)
	var mesh := TrenchTerrain.build()
	check(mesh.get_surface_count() == 1, "terrain mesh builds")
	near(TrenchTerrain.relief_at(Vector2(Game.trench_x_at(2, 258), 258)), -15.0, "trench floor is fifteen units down")
	check(absf(TrenchTerrain.relief_at(Vector2(500, 258))) < TrenchTerrain.LUMPS_FIELD * 1.4, "no man's land is near ground level, rough but not dug")
	check(TrenchTerrain.relief_at(Vector2(Game.trench_x_at(2, 258) - 22, 258)) > 0.5, "trench lips are raised")
	var step := TrenchTerrain.relief_at(TrenchTerrain.across(2, 258, TrenchTerrain.STEP_OFFSET).p)
	check(step > -10.0 and step < -3.0, "the fire step is half way up the enemy-side wall")
	check(TrenchTerrain.relief_at(TrenchTerrain.across(2, 258, 21.0).p) > 0.5, "the enemy-side lip is raised beyond the fire step")
	check(TrenchTerrain.grid_vertices.size() == TrenchTerrain.nx * TrenchTerrain.ny, "the ground's grid is kept for what lies on it")
	var colours: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var land := TrenchTerrain.nx * TrenchTerrain.ny
	check(colours.size() > land and colours[land].r == 0.0 and colours[land - 1].r == 1.0, "the trenches carry their own sheet of water")
	var view := LandscapeView.new()
	add_child(view)
	view.build()
	var standing: int = Game.landscape.trees().filter(func(x): return MapArt.tree_shown(x)).size()
	check(view._standing.mesh.surface_get_array_len(0) == standing * 6, "every tree stands clear of the ground's light and the water")
	view.queue_free()


## Runs the simulation for up to `seconds`, stopping early when `until` returns true.
## The same with our raid neither heard nor seen, for checks of what it does when
## all goes well: a mallet on a stake is a matter of chance.
func _unheard(seconds: float, until: Callable) -> float:
	return run_for(seconds, func():
		var r = Game.G.raid
		if r == null:
			return true
		if not r.spotted:
			r.alert = 0.0
		Game.G.flare = null
		Game.G.nextFlare = 100000.0
		return until.call())


func run_for(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		Game.tick(0.05)
		t += 0.05
		if Game.G.result != "":
			break
		if until.is_valid() and until.call():
			break
	return t


func _test_combat_rules() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	var s: Dictionary = G.men.filter(func(x): return x.side == 0 and x.role == "line" and x.xp == 0)[0]
	near(Game.combat.weight(s), 0.8375, "green rifleman weight (morale 75, full pouch)")
	var e: Dictionary = G.men.filter(func(x): return x.side == 1 and x.role == "line")[0]
	near(Game.combat.weight(e), 1.0, "enemy rifleman weight")
	var cross := maxf(28.0, absf(Config.XS[3] - Config.XS[2]) / 16.0) * 1.5
	near(Game.combat.cross_time(2, 3), cross, "crossing time to the wired enemy front line")
	var gun := Game.combat.gun_position(2, 0)
	near(gun.x, Game.trench_x_at(2, 258) + 14, "front-line gun position x")
	check(Game.combat.guns(3).size() == 1 and Game.combat.guns(5).size() == 1, "Line difficulty: one gun in each enemy line")
	check(Game.combat.gun_active(2) and Game.combat.gun_active(3), "front-line guns are crewed and loaded")
	var cut := Game.combat.cut_wire(3, 100, 22)
	near(cut, 22, "a grenade cuts 22 points of one wire section")
	near(G.trenches[3].wire, 100 - 22.0 / 20.0, "average wire follows its sections")
	s.wounded = true
	var morale: float = G.sides[0].morale
	var dead: int = G.dead.size()
	Game.combat.casualty(s, 300, 200, "by rifle fire")
	check(not s.alive and G.dead.size() == dead + 1, "a wounded soldier hit again is killed")
	near(G.sides[0].morale, morale - 2.0, "a death costs 2 company morale on Line difficulty")


func _test_sight() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.dayMinute = 720.0
	Game.vision.update(true)
	Game.tick(0.5)
	var enemy_line: Array = G.men.filter(func(x): return x.side == 1 and x.t == 3 and x.role == "line")
	check(not enemy_line.any(func(x): return Game.vision.target_detected(0, x)), "enemy riflemen in their trench stay concealed")
	var observer: Dictionary = G.men.filter(func(x): return x.side == 0 and x.t == 2 and x.role == "line")[0]
	var target: Dictionary = enemy_line[0]
	target.visionFiredAt = G.seconds
	Game.vision.invalidate()
	Game.tick(0.3)
	Game.tick(0.3)
	check(Game.vision.target_detected(0, target), "an enemy rifleman who fires is seen")
	G.dayMinute = 0.0
	target.visionFiredAt = -100.0
	Game.vision.invalidate()
	Game.tick(0.3)
	check(Game.vision.sight_range(observer) < 130.0, "night cuts sight to about a third")
	check(Game.vision.smoke_depth({"x": 0, "y": 0}, {"x": 100, "y": 0}) == 0.0, "no smoke on a clear line")
	G.smoke.append({"x": 50.0, "y": 0.0, "age": 0.0, "wind": 0})
	check(Game.vision.smoke_depth({"x": 0, "y": 0}, {"x": 100, "y": 0}) > 1.5, "a smoke cloud blocks sight")


func _test_trench_capture() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	var ids: Array = G.men.filter(func(x): return x.side == 0 and x.t == 2 and x.role == "line").map(func(x): return x.id)
	for x in G.men.filter(func(x): return x.side == 1 and x.t == 3):
		x.alive = false
	Game.purge_dead()
	Game.combat.launch(0, ids)
	check(G.assault[0] != null and G.assault[0].ids.size() == ids.size(), "an assault launches with every selected man")
	var a: Dictionary = G.assault[0]
	a.pos = 1.0
	Game.combat.begin_trench_fight(0, a)
	run_for(5.0, func(): return G.F == 3)
	check(G.F == 3, "an empty enemy trench is taken after the wave reaches it")
	check(G.trenches[3].captured and G.trenches[3].consol < 5.0, "the captured trench must be consolidated")
	check(G.trenches[3].mgDestroyed, "the enemy gun is wrecked in the capture")
	var guns := MachineGuns.new()
	add_child(guns)
	guns.refresh(Color.WHITE)
	check(guns._sprites["3:0"].get_meta("by") == MachineGuns.WRECKED and guns._blasts.is_empty(), "a gun destroyed before we looked lies there as a wreck")
	G.trenches[3].mgDestroyed = false
	guns.refresh(Color.WHITE)
	check(guns._sprites["3:0"].get_meta("by") == -1, "a rebuilt gun stands there whole again")
	G.trenches[3].mgDestroyed = true
	guns.refresh(Color.WHITE, false, 0.1)
	check(guns._blasts.has("3:0") and not guns._sprites["3:0"].visible, "a gun destroyed in sight is blown apart")
	for i in 11:
		guns.refresh(Color.WHITE, false, 0.1)
	check(guns._blasts.is_empty() and guns._sprites["3:0"].visible and guns._sprites["3:0"].get_meta("by") == MachineGuns.WRECKED, "its pieces come down as the wreck")
	guns.queue_free()
	check(G.assault[0] == null and G.sides[0].cool.attack > 0, "the assault ends and the company rests")
	check(G.men.filter(func(x): return x.side == 0 and x.t == 3 and x.role == "line").size() == ids.size(), "the attackers hold the captured line")


## A fight for the enemy front line (or ours), so many against so many, with
## everybody else well out of the way.
func _stage_fight(side: int, men: int, foes: int) -> Dictionary:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	var to: int = 3 if side == 0 else 2
	var others: Array = G.men.filter(func(s): return s.side != side)
	for k in others.size():
		others[k].t = to if k < foes else (5 if side == 0 else 0)
	var party: Array = G.men.filter(func(s): return s.side == side and s.role == "line").slice(0, men)
	for s in party:
		s.t = 2 if side == 0 else 3
	Game.combat.launch(side, party.map(func(s): return s.id))
	var a: Dictionary = G.assault[side]
	a.pos = 1.0
	Game.combat.begin_trench_fight(side, a)
	return a


## The enemy front line newly ours, so far consolidated.
func _stage_captured(consol: float) -> Dictionary:
	Game.new_game("classic", "line")
	var G := Game.G
	for e in G.men:
		if e.side == 1 and e.t == 3:
			e.alive = false
	G.F = 3
	G.trenches[3].captured = true
	G.trenches[3].consol = consol
	for kind in ["top", "bottom"]:
		G.links[2].routes[kind].hp = consol
	G.links[2].hp = consol
	return G


## Men reach the next line over the open ground, with no connection dug, and
## are fired on as they go.
func _test_over_the_top() -> void:
	var G := _stage_captured(0.0)
	G.dayMinute = 720.0
	var men: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	Game.set_selection(men.map(func(s): return s.id))
	check(not (3 in Game.move_destinations()) and 3 in Game.over_destinations(), "no connection yet, but the way over the top is open")
	check(Game.order_move(3) == 0, "nobody goes by a connection that is not there")
	Game.set_selection(men.map(func(s): return s.id))
	check(Game.order_move(3, true) == men.size(), "they go over the top")
	var last := {}
	var worst := 0.0
	var climbed := false
	var opened := false
	var shots := 0
	var hits := 0
	for trial in 6:
		if trial > 0:
			G = _stage_captured(0.0)
			G.dayMinute = 720.0
			men = Game.in_t(2, 0).filter(func(s): return s.role == "line")
			Game.set_selection(men.map(func(s): return s.id))
			Game.order_move(3, true)
			last = {}
		G.nextFlare = 100000.0
		var seen := {}
		for i in 600:
			Game.tick(0.05)
			for b in G.bullets:
				if b.side == 1 and not seen.has(b):
					seen[b] = true
			for s in men:
				if s.alive and s.role == "move":
					var p := Game.pos_of(s)
					climbed = climbed or p.has("climb")
					opened = opened or OverTheTop.in_open(s)
					if last.has(s.id):
						worst = maxf(worst, last[s.id].distance_to(Vector2(p.x, p.y)))
					last[s.id] = Vector2(p.x, p.y)
			if not men.any(func(s): return s.alive and s.role == "move"):
				break
		hits += men.filter(func(s): return not s.alive or s.wounded).size()
		check(men.all(func(s): return not s.alive or s.wounded or s.t == 3), "whoever is not hit gets there")
	check(climbed and opened, "up the ladder and out into the open")
	check(worst < 4.0, "nobody jumps on the way (longest step %.1f)" % worst)
	print("over the top by day: %d hit of %d" % [hits, 6 * men.size()])
	check(hits > 0 and hits < 5 * men.size(), "it is dangerous, not hopeless (%d hit of %d)" % [hits, 6 * men.size()])
	# Hit in the open he is no longer of the party, and lies or crawls there.
	G = _stage_captured(0.0)
	men = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	Game.set_selection(men.map(func(s): return s.id))
	Game.order_move(3, true)
	for i in 1200:
		Game.tick(0.02)
		if OverTheTop.in_open(men[0]) or not men[0].alive or men[0].wounded:
			break
	if OverTheTop.in_open(men[0]):
		var at := Game.pos_of(men[0])
		Game.combat.wound(men[0], at.x, at.y, "by rifle fire")
		var now := Game.pos_of(men[0])
		check(men[0].role in ["down", "retreat"] and Vector2(at.x, at.y).distance_to(Vector2(now.x, now.y)) < 1.0, "hit on the way he falls where he is")
		check(not G.moves.any(func(m): return m.ids.has(men[0].id)), "and the others go on without him")


## The ways through to a captured line are dug from both ends, clear of the
## connections behind, and are open once they meet.
func _test_link_digging() -> void:
	var G := _stage_captured(12.0)
	var parts := Game.raids.link_diggings()
	check(parts.size() == 4, "each way through is dug from both ends")
	var near: Vector2 = parts[0][-1]
	var far: Vector2 = parts[1][-1]
	check(near.x > Config.XS[2] + 30.0 and far.x < Config.XS[3] - 30.0 and near.x < far.x, "the two parties work toward each other")
	check(not Game.central_sap_built() and Game.link_state(2) == "cut", "no way through before they meet")
	G = _stage_captured(31.0)
	check(Game.central_sap_built() and Game.link_state(2) != "cut" and Game.raids.link_diggings().is_empty(), "it is open once they have met")
	for kind in ["top", "bottom"]:
		for p in Game.connection_travel_points(2, 3, kind):
			check(p.y > 150.0 and p.y < 400.0, "the way through is not in line with the connections (row %.0f)" % p.y)
			break
	var t0 := Time.get_ticks_msec()
	TrenchTerrain.build_relief(false)
	print("relief built in %d ms" % (Time.get_ticks_msec() - t0))


## The saps leave the ladders and the wire alone, and men are seen at work at
## every face; they go back to their places when there is danger.
func _test_sap_heads() -> void:
	for consol in [14.0, 40.0]:
		_stage_captured(consol)
		TrenchTerrain.build_relief(Game.central_sap_built())
		var props := TrenchProps.new()
		add_child(props)
		props.refresh()
		for t in [2, 3]:
			for y in Combat.LADDER_ROWS:
				var l: Dictionary = TrenchProps.ladders["%d:%d" % [t, int(y)]]
				var high: float = (l.high - l.low) / TrenchTerrain.S
				check(high > 14.0, "the ladder of trench %d at row %.0f stands its full height (%.0f) at %.0f%%" % [t, y, high, consol])
		props.free()
		var gaps := MapArt.wire_gaps(Game.combat.wire_x(2))
		for row in Raids.LINK_ROWS.values():
			check(gaps.any(func(g): return g.x < row - 24.0 and g.y > row + 24.0), "no wire hangs over the sap at row %.0f" % row)
	TrenchTerrain.build_relief(false)
	var G := _stage_captured(14.0)
	var moved := 0
	for s in Game.in_t(1, 0) + Game.in_t(0, 0):
		if s.role == "line" and moved < 6:
			s.t = 3
			s.fixedSpot = null
			Game.place_in_friendly_trench(s, 3)
			moved += 1
	var last := {}
	var jump := {"most": 0.0}
	var watch := func() -> void:
		for s in G.men:
			if s.side == 0 and s.alive and s.role == "line":
				var p := Game.pos_of(s)
				if last.has(s.id):
					jump.most = maxf(jump.most, last[s.id].distance_to(Vector2(p.x, p.y)))
				last[s.id] = Vector2(p.x, p.y)
	var at_work: Array = []
	for i in 1600:
		Game.tick(0.05)
		watch.call()
		at_work = G.men.filter(func(s): return s.alive and s.side == 0 and TrenchLife.digging(s) and Game.pos_of(s).get("frame", "") == "work/dig")
		if at_work.any(func(s): return s.t == 2) and at_work.any(func(s): return s.t == 3):
			break
	check(at_work.any(func(s): return s.t == 2) and at_work.any(func(s): return s.t == 3), "men dig from both ends (%d at work)" % at_work.size())
	for s in at_work:
		var p := Game.pos_of(s)
		var face: Vector2 = Game.raids.link_faces()[s.idle.face].pts[-1]
		check(Vector2(p.x, p.y).distance_to(face) < 9.0 + TrenchLife.DIG_ROOM + 6.0, "he digs at the head of the sap")
	# Sent off from there, he comes back down the sap first.
	for s in at_work:
		var p := Game.pos_of(s)
		var face: Dictionary = Game.raids.link_faces()[s.idle.face]
		var way: Array = Game.trench_way(s.t, Vector2(p.x, p.y), 128.0)
		check(way.any(func(q): return q.distance_to(face.pts[0]) < 1.0), "his way out is by the mouth of the sap")
	var called: Dictionary = at_work.filter(func(s): return s.t == 2)[0]
	Game.start_move([called.id], 2, 1, 0)
	check(called.role == "move", "a man at the digging takes an order")
	for i in 40:
		Game.tick(0.05)
		watch.call()
		var p := Game.pos_of(called)
		if last.has(called.id):
			jump.most = maxf(jump.most, last[called.id].distance_to(Vector2(p.x, p.y)))
		last[called.id] = Vector2(p.x, p.y)
	G.trenches[2].supp = 5.0
	G.trenches[3].supp = 5.0
	for i in 20:
		Game.tick(0.05)
		watch.call()
	check(not G.men.any(func(s): return s.side == 0 and TrenchLife.digging(s)), "under fire they leave the digging")
	check(jump.most < 6.0, "nobody jumps on the way there or back (%.1f)" % jump.most)


## A man after a rat runs like a man, and goes back on his feet when it is over.
func _test_rat_chase() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	G.standTo = false
	G.dayMinute = 720.0
	var man: Dictionary = {}
	for i in 400:
		Game.tick(0.05)
		for s in Game.in_t(1, 0):
			if man.is_empty() and s.role == "line" and s.get("idle") == null and not s.has("localWalk") and Game.life.begin_chase(s):
				man = s
		if not man.is_empty():
			break
	check(not man.is_empty(), "a man goes after a rat")
	var last := Game.pos_of(man)
	var most := 0.0
	for i in 400:
		Game.tick(0.05)
		if i == 60 and TrenchLife.chasing(man):
			G.trenches[1].supp = 1.0
		var p := Game.pos_of(man)
		most = maxf(most, Vector2(p.x, p.y).distance_to(Vector2(last.x, last.y)))
		last = p
	check(most < 6.0, "he never jumps (%.1f in a twentieth of a second)" % most)
	check(not TrenchLife.chasing(man), "the chase is given up")


## Every kind of piece has its picture and is laid, a change lays again only
## what it touches, and a chosen gun or tent gets its line.
func _test_ground_pieces() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	G.craters.clear()
	TrenchTerrain.build_relief(false)
	TrenchTerrain.build()
	TrenchTerrain.find_breaches()
	TrenchTerrain.set_holes(MapArt.field_holes())
	var pieces := GroundPieces.new()
	add_child(pieces)
	pieces.refresh()
	for name in GroundStyle.MATERIALS + pieces._nodes.keys() + LandscapeView.FRAMES.keys():
		check(ResourceLoader.exists(GroundStyle.FOLDER + name + ".png"), "the picture of %s is there" % name)
	var laid := func(kind: String) -> int:
		var mesh: Mesh = pieces._nodes[kind].mesh
		return 0 if mesh == null or mesh.get_surface_count() == 0 else mesh.surface_get_array_len(0)
	for kind in GroundPieces.CAMP_PIECES.keys() + ["yard", "crater", "crater_wet", "shadow", "duckwalk", "stairs", "boards", "puddle", "pad", "wire", "grass", "litter"]:
		check(laid.call(kind) > 0, "%s is laid" % kind)
	for kind in ["scorch", "pit", "bags"]:
		check(laid.call(kind) == 0, "no %s before the fighting" % kind)
	var before := {}
	for kind in pieces._nodes:
		before[kind] = pieces._nodes[kind].mesh
	var wire_before: int = laid.call("wire")
	Game.combat.cut_wire(2, 260.0, 100.0)
	pieces.refresh()
	check(laid.call("wire") < wire_before, "cut wire is gone from its place")
	Game.combat.destroy_gun(2)
	pieces.refresh()
	check(laid.call("scorch") > 0, "the earth is burnt where a gun was destroyed")
	for kind in GroundPieces.CAMP_PIECES.keys() + ["yard", "crater", "shadow", "boards", "grass"]:
		check(pieces._nodes[kind].mesh == before[kind], "cut wire and a lost gun leave the %s alone" % kind)
	G.trenches[3].captured = true
	G.trenches[3].consol = 100.0
	G.F = 3
	pieces.refresh()
	check(laid.call("bags") > 0, "a captured trench is bagged as it is made ours")
	# In at the tents' doors: the light goes as he does, and no way there
	# crosses a tent or a gun.
	var sill := RearArea.HOSPITAL + Vector2(CampCrew.DOOR.x, CampCrew.SILL)
	check(CampCrew.door_light(sill) == 1.0 and CampCrew.door_light(sill - Vector2(0, 8)) < 0.8 and CampCrew.door_light(Duties.HOSPITAL) == 0.0,
		"a man fades into the dark of the tent as he goes in by its door")
	check(Duties.HOSPITAL == RearArea.HOSPITAL + CampCrew.DOOR, "the wounded are taken in by the door")
	for way in [Duties.REAR_TOP, Duties.REAR_BOTTOM]:
		var clear := true
		for i in range(1, way.size() - 1):
			for k in 21:
				var p: Vector2 = way[i - 1].lerp(way[i], k / 20.0)
				for centre in [RearArea.OFFICERS, RearArea.HOSPITAL]:
					clear = clear and not Rect2(centre - CampCrew.TENT_HALF, CampCrew.TENT_HALF * 2.0).has_point(p)
				for gun in MapArt.FIELD_GUNS:
					clear = clear and not Rect2(gun - Vector2(40, 18), Vector2(68, 36)).has_point(p)
		check(clear, "the way to the hospital goes round the tents and the guns")
	for side in ["top", "bottom"]:
		var path: Array = Game.command.delivery_path(side)
		check(path[0] == Duties.HOSPITAL and path[-1].x > 0.0, "a supply party walks from the hospital to the trenches")
	pieces.highlight(["howitzer"])
	check(pieces._line_nodes.keys() == ["howitzer"], "the chosen guns alone have a line round them")
	pieces.highlight([])
	check(pieces._line_nodes.is_empty(), "the line goes with the choice")
	for t in Game.landscape.trees():
		var drawn := LandscapeView._picture(t)
		check(drawn.top > 0 and drawn.image.get_width() > 4, "a %s has its picture" % t.kind)
		if t.kind == "log":
			break
	pieces.free()


## The camera goes to the fighting by itself, gives way to the player, and
## goes back when it is over.
func _test_battle_camera() -> void:
	var rig := CameraRig.new()
	add_child(rig)
	var cam := BattleCamera.new()
	cam.rig = rig
	add_child(cam)
	cam.set_process(false)
	var was := UserSettings.battle_camera
	UserSettings.battle_camera = true
	for side in 2:
		var a := _stage_fight(side, 8, 6)
		cam.reset()
		rig.reset_focus()
		var home := rig.focus
		for i in 80:
			Game.tick(0.05)
			cam.step(0.05)
		var at := TrenchTerrain.map_point(rig.focus)
		check(cam.active and cam.presence == 1.0, "the camera follows the fight, side %d" % side)
		check(rig.zoom < 0.85 and absf(at.x - Config.XS[a.to]) < 60.0, "it closes in on the trench (zoom %.2f, %.0f off)" % [rig.zoom, at.x - Config.XS[a.to]])
		# Aiming draws it back; it closes in again after.
		cam.aiming = true
		for i in 60:
			cam.step(0.05)
		check(absf(rig.zoom - BattleCamera.AIM_ZOOM) < 0.03, "it draws back while the cannons are aimed")
		cam.aiming = false
		for i in 2400:
			Game.tick(0.05)
			cam.step(0.05)
			if not cam.battle():
				break
		for i in 60:
			rig._process(0.05)
			cam.step(0.05)
		check(not cam.active and cam.presence == 0.0, "the battle over, it lets go")
		check(rig.focus.distance_to(home) < 0.1 and is_equal_approx(rig.zoom, 1.0), "and goes back to where the player was looking")
	# The player's own hand on the view ends it for this battle.
	_stage_fight(0, 8, 6)
	cam.reset()
	cam.step(0.05)
	rig.taken.emit()
	var left := rig.zoom
	for i in 20:
		cam.step(0.05)
	check(not cam.active and rig.zoom == left and cam.battle(), "the view stays with the player who takes it")
	cam.toggle()
	cam.step(0.05)
	check(cam.active, "he can have the battle followed again")
	UserSettings.battle_camera = false
	cam.reset()
	for i in 10:
		cam.step(0.05)
	check(not cam.active and cam.battle(), "turned off in the settings, it stays put")
	cam.toggle()
	cam.step(0.05)
	cam.step(0.05)
	check(cam.active, "but still goes when asked")
	# An enemy nobody has seen is not given away.
	Game.new_game("classic", "line")
	UserSettings.battle_camera = true
	cam.reset()
	cam.seen = func(_s) -> bool: return false
	var men: Array = Game.in_t(Game.G.F + 1, 1).filter(func(s): return s.role == "line")
	Game.G.assault[1] = {"side": 1, "ids": men.map(func(s): return s.id), "to": Game.G.F, "from": Game.G.F + 1, "returning": false, "engaged": false, "pos": 0.3}
	check(cam._subject().is_empty(), "the camera does not give away an unseen enemy")
	cam.seen = func(_s) -> bool: return true
	check(cam._subject().get("kind", "") == "crossing", "it goes to them once they are seen")
	Game.G.assault[1] = null
	UserSettings.battle_camera = was
	cam.queue_free()
	rig.queue_free()
	# The weather mist lies over all the ground there is.
	var mist := GroundMist.new()
	add_child(mist)
	Game.G.fog = 0.9
	mist.refresh(Color.WHITE)
	var whole := true
	for layer in mist._layers:
		whole = whole and layer.scale.x >= TrenchTerrain.REGION.size.x * TrenchTerrain.S - 0.01 and layer.scale.z >= TrenchTerrain.REGION.size.y * TrenchTerrain.S - 0.01
	check(whole and mist.visible, "the mist covers the whole map")
	mist.queue_free()


func _test_trench_fight() -> void:
	check(TrenchFight.breaks(4, 8, 5) and not TrenchFight.breaks(4, 8, 4) and not TrenchFight.breaks(5, 8, 6),
		"a side breaks when half its men are down and it is outnumbered, not before")
	check(not TrenchFight.breaks(1, 1, 3), "a man alone from the start fights to the end")
	for side in 2:
		var a := _stage_fight(side, 8, 6)
		var G := Game.G
		var F0: int = G.F
		check(a.began[side] == 8 and a.began[1 - side] == 6, "both sides are counted as the fight begins")
		# The most at any moment: some are over again within seconds. Two may set
		# upon one, so six defenders make three groups at the least.
		var most := [0]
		run_for(4.0, func():
			most[0] = maxi(most[0], a.bouts.size())
			return false)
		check(most[0] >= 3, "the men pair off (%d)" % most[0])
		var apart := true
		for b in a.bouts:
			for c in a.bouts:
				apart = apart and (b == c or absf(b.y - c.y) > 25.0)
		check(apart, "each pair has its own stretch of trench")
		var floor_ok := true
		var jumped := false
		var last := {}
		for i in 1600:
			Game.tick(0.05)
			if G.F != F0 or a.returning or G.assault[side] == null:
				break
			for s in Game.fight.attackers(a) + Game.fight.defenders(a):
				var p := Game.pos_of(s)
				floor_ok = floor_ok and absf(p.x - Game.trench_x_at(a.to, p.y)) <= 12.5
				if last.has(s.id):
					jumped = jumped or last[s.id].distance_to(Vector2(p.x, p.y)) > 8.0
				last[s.id] = Vector2(p.x, p.y)
		check(floor_ok, "they fight on the floor of the trench")
		check(not jumped, "nobody jumps from place to place in the fight")
		var r = G.fightReport
		check(r != null, "the fight comes to an end, and says why")
		var loser: int = 1 if r.won else 0
		check(r.left[loser] == 0 or TrenchFight.breaks(r.left[loser], r.began[loser], r.left[1 - loser]), "the loser had broken by the rule on the screen")
		check((G.F != F0) == (loser != side), "the trench goes to the side that did not break")
		check(Hud.outcome_text(r).contains("broke") or Hud.outcome_text(r).contains("standing"), "the outcome is put in words")
	# The losers of a trench run for the next.
	for side in 2:
		var a := _stage_fight(side, 8, 6)
		var G := Game.G
		var men := Game.fight.defenders(a)
		G.noQuarterUntil = 999
		for k in men.size():
			men[k].role = "line"
			men[k].melee.y = [100.0, 200.0, 240.0, 280.0, 320.0, 450.0][k]
		Game.combat.capture(side, a, Game.fight.attackers(a))
		var open: Array = G.retreats.filter(func(r): return r.has("scramble"))
		check(G.retreats.size() == 6 and open.size() == 4, "men in the middle run over the open, those at the ends by the connection")
		for r in open:
			check(Combat.path_length_of(r.path) < 260.0, "straight back, not the long way round")
		var from := Game.pos_of(men[1])
		run_for(0.1)
		var after := Game.pos_of(men[1])
		check(Vector2(from.x, from.y).distance_to(Vector2(after.x, after.y)) < 6.0, "he starts from where he fought")
		run_for(14.0)
		var back: int = a.to + (1 if side == 0 else -1)
		check(men.all(func(s): return not s.alive or s.wounded or (s.t == back and s.role in ["line", "mg"])), "they reach the next trench and hold it")
		check(G.men.all(func(s): return not s.alive or s.get("melee") == null), "and the victors go to their places in the one they took")
	# Men who fall back over no man's land run straight home.
	var a := _stage_fight(0, 6, 6)
	var man: Dictionary = Game.fight.attackers(a)[0]
	var p0 := Game.pos_of(man)
	Game.combat.withdraw_from_trench(0, a)
	var p1 := Game.pos_of(man)
	check(Vector2(p0.x, p0.y).distance_to(Vector2(p1.x, p1.y)) < 1.0 and p1.frame == "run", "a beaten attacker turns where he stands and runs")


func _test_enemy_assault() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.dayMinute = 720.0
	G.ai.timer = 6.5
	run_for(2.0, func(): return G.ai.phase == "warned")
	check(G.ai.phase == "warned", "the enemy warns before attacking")
	check(G.shells.size() == 1 and G.shells[0].side == 1, "the warning is a ranging shell from the enemy guns")
	var ready: int = Game.in_t(3, 1).filter(func(x): return x.role == "line" and not x.wounded).size()
	run_for(40.0, func(): return G.assault[1] != null)
	check(G.assault[1] != null, "the enemy launches its assault after the warning")
	if G.assault[1] == null:
		return
	var level: Dictionary = Config.DIFFICULTY_LEVELS.line
	check(G.assault[1].n == maxi(level.enemyMin, ceili(ready * level.enemyShare)), "enemy wave size follows difficulty")
	var fired := [false]
	run_for(240.0, func():
		if not G.bullets.is_empty():
			fired[0] = true
		return G.assault[1] == null)
	check(fired[0], "bullets fly during the enemy assault")
	check(G.assault[1] == null, "the enemy assault is resolved within four minutes")
	check(G.F == 2 or G.F == 1, "the front line holds or falls back one trench")


func _test_friendly_assault() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.dayMinute = 720.0
	G.ai.timer = 100000.0
	Game.set_selection(Game.in_t(2, 0).filter(func(x): return x.role == "line").map(func(x): return x.id))
	check(Game.combat.attack_blocker() == "", "front-line riflemen can be ordered over the top")
	check(Game.combat.order_attack() and G.attackPending, "the whistle forms the assault at the parapet")
	run_for(20.0, func(): return G.assault[0] != null)
	check(G.assault[0] != null, "the wave goes over once the runners return")
	run_for(300.0, func(): return G.assault[0] == null)
	check(G.assault[0] == null, "the friendly assault is resolved within five minutes")
	check(G.F == 3 or G.F == 2, "the assault takes the trench or falls back")


func _test_artillery() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	var A := Game.artillery
	G.dayMinute = 720.0
	G.fog = 0.0
	G.weather = "Clear"
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextEvent = 100000.0
	# Scatter (mwArtilleryScatter): base + range + wind, and enemy guns are less accurate.
	near(A.scatter(500, 260, 0), 10.0 + Vector2(542, -14).length() / 100.0 * 2.7 + 6.0, "friendly scatter at the enemy line", 0.01)
	near(A.scatter(500, 260, 1), (10.0 + Vector2(-500, 20).length() / 100.0 * 2.7 + 6.0) * 1.22, "enemy scatter is 22% wider", 0.01)
	near(A.scatter(-30, 270, 0), 16.32, "scatter has a floor of base and wind", 0.05)
	var sh := {"tx": Config.XS[3], "ty": 260.0}
	A.classify(sh)
	check(sh.kind == "trench" and sh.idx == 3, "a shell on the enemy fire trench is a trench hit")
	sh = {"tx": 500.0, "ty": -250.0}
	A.classify(sh)
	check(sh.kind == "ground", "a shell far from any trench lands in open ground")
	var link: Vector2 = Combat.route_point(Game.connection_travel_points(0, 1, "top"), 0.53)
	sh = {"tx": link.x, "ty": link.y}
	A.classify(sh)
	check(sh.kind == "link" and sh.idx == 0 and sh.route == "top", "a shell on a communication trench is a route hit")
	# The field gun.
	var before: int = G.sides[0].shells
	check(A.cannon_at(Config.XS[3], 260.0, "he"), "the field gun fires when loaded")
	check(G.sides[0].shells == before - 1 and G.sides[0].gunReload == 20.0, "one shell is spent and the gun reloads for 20 s")
	check(not A.cannon_at(Config.XS[3], 260.0, "he"), "the gun cannot fire while reloading")
	run_for(4.5, func(): return not G.shells.is_empty())
	check(G.shells.size() == 1, "the shell leaves after the crew lays the gun")
	run_for(5.0, func(): return G.shells.is_empty())
	var fresh: Array = G.craters.filter(func(c): return not c.get("old", false))
	check(G.shells.is_empty() and fresh.size() == 1, "the shell lands and leaves a crater")
	check(fresh[0].payload == "he" and fresh[0].radius >= 16 and fresh[0].radius <= 23, "a high-explosive crater is 16 to 23 across")
	# A direct trench hit.
	G.trenches[3].cond = 100.0
	var stock: int = G.trenches[3].rifleStock
	A.impact({"tx": Config.XS[3], "ty": 260.0, "y": 260.0, "side": 0, "kind": "trench", "idx": 3})
	near(G.trenches[3].cond, 65.0, "our shell knocks 35 off the enemy trench")
	check(G.trenches[3].supp >= 5.0 and G.trenches[3].rifleStock == maxi(0, stock - 10), "the hit pins the defenders and destroys stores")
	# The floor applies to the shock of the hit; men killed by it still cost morale, so empty the trench.
	for x in Game.in_t(0, 0):
		x.t = 1
	G.sides[0].morale = 36.0
	A.impact({"tx": Config.XS[0], "ty": 260.0, "y": 260.0, "side": 1, "kind": "trench", "idx": 0})
	near(G.sides[0].morale, A.SHELL_MORALE_FLOOR, "shellfire alone never drops morale below 35")
	# Communication trenches.
	A.impact({"tx": link.x, "ty": link.y, "y": link.y, "side": 1, "kind": "link", "idx": 0, "route": "top"})
	check(G.links[0].routes.top.hp == 40.0 and Game.route_state(0, "top") == "damaged", "an enemy shell damages one route by 60")
	check(Game.link_state(0) == "ok", "the other route stays open")
	var detour: Dictionary = Game.make_move_route(Vector2(Config.XS[0], 260), Vector2(Config.XS[1], 260), 0, 1, true)
	check(detour.connection == "bottom" or detour.penalty == 1.8, "ordered moves weigh a damaged route at 1.8 times its length")
	A.damage_route(0, "top", 100.0)
	check(Game.make_move_route(Vector2(Config.XS[0], 100), Vector2(Config.XS[1], 100), 0, 1, true).connection == "bottom", "ordered moves avoid a cut route")
	# Smoke and gas.
	A.impact({"tx": 500.0, "ty": 260.0, "y": 260.0, "side": 0, "kind": "ground", "idx": 2, "smoke": true})
	check(G.smoke.size() == 1, "a smoke shell lays a screen")
	G.wind = 1
	A.impact({"tx": 500.0, "ty": 260.0, "y": 260.0, "side": 0, "kind": "ground", "idx": 2, "gas": true})
	check(G.gas.size() == 1, "a gas shell releases a cloud")
	# Its bank stays the same one as it drifts and as others come and go.
	var banks := SmokeBanks.new()
	add_child(banks)
	banks.draw(0.0)
	var number: int = G.gas[0].bank
	var others: int = banks._banks.size()
	var drawn: Dictionary = banks._banks[number]
	G.smoke.append({"x": 300.0, "y": 200.0, "age": 0.0, "wind": 1})
	G.gas[0].x += 0.37
	banks.draw(0.1)
	check(banks._banks.size() == others + 1 and G.gas[0].bank == number and is_same(banks._banks[number], drawn), "a drifting cloud keeps its bank")
	G.gas[0].x -= 0.37
	G.smoke.pop_back()
	banks.draw(0.2)
	check(banks._banks.size() == others and is_same(banks._banks[number], drawn), "a cloud that is gone takes only its own bank away")
	banks.queue_free()
	var x0: float = G.gas[0].x
	run_for(1.0)
	near(G.gas[0].x - x0, 40.0, "gas drifts 40 a second with the wind", 2.5)
	run_for(11.0, func(): return G.gas.is_empty())
	check(G.gas.is_empty(), "a gas cloud disperses within 11 s")
	# Craters merge past the retained limit.
	for i in 300:
		A.add_crater(100.0 + i, 200.0)
	check(G.craters.size() == A.CRATER_LIMIT, "old craters merge to keep at most 256")
	# The battery wagon.
	G.sides[0].shells = 0
	G.shellSupply = 179.9
	A.sim_step(0.2)
	check(G.sides[0].shells == 1, "the battery wagon delivers a shell every 180 s")
	# Weather.
	G.weather = "Heavy rain"
	G.weatherLeft = 0.1
	run_for(0.2)
	check(G.weather == "Clear", "heavy rain clears when its time is up")
	# Very lights.
	check(A.flare_blocker() != "", "no Very lights by day")
	G.dayMinute = 60.0
	G.sides[0].ammo = 5
	check(A.order_very_light() and G.flare != null, "the forward sentry fires a Very light at night")
	check(G.sides[0].ammo == 4 and not A.order_very_light(), "a flare costs a munition and the pistol reloads")
	run_for(1.5)
	check(G.flare != null and G.flare.lit and Game.flare_light_at(G.flare.x, G.flare.y), "the flare lights no man's land once it bursts")
	run_for(8.0, func(): return G.flare == null)
	check(G.flare == null, "the flare burns out after 8.8 s")


func _test_sound() -> void:
	check(Sound._samples.size() == Sound.SAMPLES.size(), "all six original recordings load")
	var clip: AudioStreamWAV = Sound._noise_clip(0.1, 2600.0)
	check(clip != null and clip.data.size() == int(0.13 * Sound.RATE) * 2, "a rifle crack is synthesised as in Web Audio")
	check(Sound._noise_clip(0.1, 2600.0) == clip, "synthesised sounds are cached")
	check(Sound._noise_clip(4.2, 95.0).data.size() == int(4.23 * Sound.RATE) * 2, "the longest thunder is made whole")
	var tone: AudioStreamWAV = Sound._tone_clip(930.0, 1390.0, 0.24, "sine")
	var peak := 0
	for i in range(0, tone.data.size(), 2):
		peak = maxi(peak, absi(tone.data.decode_s16(i)))
	check(peak > 30000, "a tone reaches full level after its attack")
	Game.new_game("classic", "line")
	for kind in ["rifle", "machinegun", "shell", "impact", "grenade", "flare", "whistle"]:
		Game.sound_event.emit(kind, 500.0, 0)
	for kind in ["thud", "overhead", "boot", "drop", "creak", "bugle"]:
		Sound.ambient(kind)
	Sound.mix(0.1, 0.5)
	check(Sound._voices.any(func(v): return v.playing), "battle sounds play")
	Sound._clips.clear()
	Sound.play("shell")
	Sound.gun_blast()
	Sound.gun_piece(1.0)
	check(Sound._clips.size() > 8 and Sound._clips.values().all(func(c): return c.data.size() > 0), "a gun blown apart is heard over the shell that hit it")


## A quiet line: no enemy plan, shells or weather events for the test.
func _quiet_game() -> Dictionary:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.dayMinute = 720.0
	G.weather = "Clear"
	G.fog = 0.0
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextEvent = 100000.0
	return G


func _test_supplies() -> void:
	var G := _quiet_game()
	var C := Game.command
	# The campaign opens on Thursday 1 June 1916.
	check(Command.weekday(1) == 4, "day 1 is a Thursday")
	check(Command.date_text(1) == "Thursday 1 Jun", "day 1 is Thursday 1 June")
	check(Command.date_text(31) == "Saturday 1 Jul", "day 31 rolls into July")
	check(G.calendarEvents.any(func(e): return e.type == "arrival" and e.day == 3 and e.count == 3), "three replacements are expected on the third day in the line")
	# Rations (rationRate): men / 3840 per second, scaled by difficulty.
	near(C.ration_rate(), 16.0 / 3840.0, "ration rate for 16 men")
	var before: float = G.sides[0].rations
	C.ration_step(10.0)
	near(G.sides[0].rations, before - 160.0 / 3840.0, "ten seconds of meals", 0.0001)
	G.sides[0].rations = 0.0
	C.ration_step(250.0)
	check(G.foodStage == 2 and C.food_recovery() == 0.5, "250 s without food is the second stage of hunger")
	G.sides[0].rations = 10.0
	C.ration_step(100.0)
	near(G.hunger, 200.0, "regular meals ease hunger at half speed")
	# A delivery due today sets off and reaches the rear line.
	var ammo: int = G.sides[0].ammo
	var stock: int = G.trenches[0].rifleStock
	G.calendarEvents.append({"day": G.dayCount, "type": "ammunition", "rations": 7.0, "ammo": 6, "rifleRounds": 120,
		"mgReserve": 120, "grenades": 12, "maskFilters": 25, "status": "expected"})
	C.process_calendar_events(G.dayCount)
	check(G.supplyRuns.size() == 1 and not C.porters().is_empty(), "the stores party walks up the rear route")
	C.advance_supply_runs(40.0)
	check(G.supplyRuns.is_empty() and G.sides[0].ammo == ammo + 6 and G.trenches[0].rifleStock == stock + 120, "the stores reach the rear line")
	# Replacements: open billets first, the rest wait with the officers.
	var men: int = G.men.filter(func(s): return s.side == 0).size()
	var got = C.receive_reinforcements(30)
	check(got.placed == 3 * Config.CAP - men and got.held == 30 - got.placed, "replacements fill open billets and the rest wait")
	check(C.surplus_men().size() == got.held, "surplus men are offered to the officers")
	var rations: float = G.sides[0].rations
	C.surplus_trade()
	check(G.surplusOffer == null and is_equal_approx(G.sides[0].rations, rations + got.held), "trading the surplus brings a ration a man")
	# The morning wears masks and kit.
	var masks: float = G.sides[0].gasMasks
	C.campaign_morning()
	near(G.sides[0].gasMasks, masks - 2.0, "gas masks wear by 2% each morning")


func _test_works() -> void:
	var G := _quiet_game()
	var D := Game.duties
	check(D.work_block("repair", 1) == "Already serviceable", "a sound parapet needs no repair")
	check(D.work_block("op", 1) == "Only in the forward trench", "observation posts go in the forward trench")
	check(D.work_block("dugout", 0) == "Dugout already dug", "the reserve line has a dugout")
	check(D.work_block("wire", 2) == "Wire already complete", "the front wire starts complete")
	G.trenches[2].wire = 30.0
	check(D.work_block("wire", 2) == "Front-line wire needs a wiring party out after dark", "front-line wire goes out with a night work party")
	G.trenches[1].cond = 40.0
	var ammo: int = G.sides[0].ammo
	check(D.start_trench_work("repair", 1), "a repair party starts")
	var p = G.trenches[1].project
	check(p != null and p.workerIds.size() == 2, "two men work on the parapet")
	check(G.sides[0].ammo == ammo - 3, "the repair costs three munitions")
	var worker = Game.by_id(p.workerIds[0])
	check(worker.role == "work" and Game.pos_of(worker).walk, "the party walks to the site")
	run_for(200.0, func(): return G.trenches[1].project == null)
	near(G.trenches[1].cond, 80.0, "the parapet is repaired by 40%", 2.0)
	run_for(30.0, func(): return worker.role == "line")
	check(worker.role == "line" and worker.get("workTravel") == null, "the party walks back to its billets")
	# Communication-trench repair.
	G.links[0].routes.top.hp = 20.0
	check(D.order_route_repair(0, "top") > 0, "a route repair party is sent")
	run_for(300.0, func(): return G.links[0].routes.top.hp >= 100)
	check(G.links[0].routes.top.hp >= 100, "the route is dug out again")
	# Building a machine-gun nest.
	G.sides[0].ammo = 40
	check(D.start_trench_work("mgBuild", 1), "a gun nest is started")
	run_for(260.0, func(): return G.trenches[1].project == null)
	check(Game.combat.guns(1).size() == 2, "the second line has a new emplacement")


## The cigarette stays on the man's lips and its lit end on the cigarette,
## whichever way he faces and whether or not he is selected.
func _test_cigarette() -> void:
	var G := _quiet_game()
	var s: Dictionary = Game.in_t(1, 0).filter(func(x): return x.role == "line")[0]
	Game.life.set_idle(s, "smoke", 600.0)
	var view := SoldierView.new(s.id)
	add_child(view)
	var at := {}
	for flip in [false, true]:
		for chosen in [true, false]:
			view.set_selected(chosen)
			for i in 10:
				G.seconds += 0.37
				view.refresh(s, {"x": 0.0, "y": 0.0, "walk": false, "flip": flip}, 0.37, Color.WHITE)
				var image := view.sprite.texture.get_image()
				var lit: Array = []
				for y in image.get_height():
					for x in image.get_width():
						if image.get_pixel(x, y).is_equal_approx(SoldierView.LIT[1]):
							lit.append(Vector2i(x, y))
				if i == 0:
					check(lit.size() == 1, "one lit end")
					check(range(1, SoldierView.PAPER + 1).all(func(k): return image.get_pixel(lit[0].x - 1 - k, lit[0].y).v > 0.9), "on the end of the paper")
				at[[flip, lit[0], view.sprite.offset]] = true
	check(at.size() == 2, "it never moves while he stands still, selected or not")
	# Sitting down to it, his hand goes to his mouth and back.
	var tips := {}
	for i in 60:
		G.seconds += 0.13
		view.refresh(s, {"x": 0.0, "y": 0.0, "walk": false, "flip": false, "frame": "smoke"}, 0.13, Color.WHITE)
		if view._smoking:
			tips[view._tip] = true
	check(tips.size() == 3 and view._smoking, "sitting, the smoke follows the cigarette in his hand")
	view.free()


## An attack calls the working parties to their posts; the job is kept for them.
func _test_work_alarm() -> void:
	var G := _quiet_game()
	var D := Game.duties
	G.sides[0].ammo = 40
	G.trenches[2].cond = 40.0
	G.links[1].routes.top.hp = 20.0
	check(D.start_trench_work("repair", 2), "a repair party starts in the front line")
	var p: Dictionary = G.trenches[2].project
	var diggers: Array = p.workerIds.map(Game.by_id)
	D.assign_work_party([Game.in_t(1, 0).filter(func(s): return s.role == "line")[0]], {"type": "link", "idx": 1, "route": "top"})
	var linker: Dictionary = G.men.filter(func(s): return s.get("job") != null and s.job.type == "link")[0]
	run_for(30.0, func(): return diggers.all(func(s): return D.work_ready(s)) and D.work_ready(linker))
	run_for(5.0)
	var left: float = p.endsAt - G.adminSeconds
	var stood := Game.pos_of(linker)
	# The enemy comes over: nobody is left holding a shovel.
	# (With nothing to shoot at them with, the attack lasts long enough to look.)
	for s in Game.in_t(2, 0):
		s.rounds = 0
	for t in 3:
		for g in Game.combat.guns(t):
			g.mgAmmo = 0
	var foes: Array = Game.in_t(3, 1).filter(func(s): return s.role == "line").map(func(s): return s.id)
	Game.combat.launch(1, foes)
	Game.tick(0.05)
	check(not G.men.any(func(s): return s.side == 0 and s.role == "work"), "every working man drops his tools when the enemy attacks")
	check(diggers.all(func(s): return s.role == "line"), "and is a rifleman again at once")
	var now := Game.pos_of(linker)
	check(Vector2(now.x - stood.x, now.y - stood.y).length() < 6.0 and now.walk and now.get("frame", "") == "run", "he runs back from where he was digging")
	check(D.work_block("drain", 2).contains("attacking") and D.order_route_repair(0, "top") == 0, "no new work starts during an attack")
	run_for(12.0, func(): return not diggers.any(func(s): return s.has("localWalk")) and not linker.has("localWalk"))
	check(G.assault[1] != null and not diggers.any(func(s): return s.has("localWalk")), "they reach their posts before the enemy does")
	near(p.get("held", -1.0), left, "the work done so far is kept", 1.0)
	# The attack is over: back to the job.
	G.assault[1] = null
	for id in foes:
		if Game.by_id(id) != null:
			Game.by_id(id).role = "line"
	run_for(4.0)
	check(diggers.all(func(s): return s.role == "line"), "they wait until it has been quiet a while")
	run_for(8.0, func(): return diggers.all(func(s): return s.role == "work"))
	check(diggers.all(func(s): return s.role == "work") and linker.role == "work" and linker.job.type == "link", "then the same men go back to the same jobs")
	run_for(left + 40.0, func(): return G.trenches[2].project == null)
	check(G.trenches[2].project == null and G.trenches[2].cond > 70.0, "and finish them")


func _test_rest() -> void:
	var G := _quiet_game()
	var D := Game.duties
	for s in Game.in_t(0, 0):
		s.fat = 60.0
		s.nextRestAt = 0.0
	G.restChoiceClock = 0.0
	D.rest_step(0.1)
	var sleeper = Game.in_t(0, 0).filter(func(s): return Duties.rest_role(s))
	check(sleeper.size() == 1, "one tired man at a time goes to rest")
	var s: Dictionary = sleeper[0]
	check(s.role == "restTravel" and s.rest.shelter, "in a line with a dugout he walks to it")
	run_for(20.0, func(): return s.role == "sleep")
	check(s.role == "sleep" and Game.pos_of(s).get("hidden", false), "he sleeps out of sight in the dugout")
	var fat: float = s.fat
	run_for(10.0)
	check(s.fat < fat, "sleep in a dugout restores him")
	G.trenches[0].supp = 5.0
	D.rest_step(0.1)
	check(s.role == "waking", "shellfire wakes the sleepers")
	run_for(15.0, func(): return s.role == "line")
	check(s.role == "line" and s.rest == null, "he walks out and is back on duty")
	# Exposed rest at the front.
	var front: Dictionary = Game.in_t(2, 0).filter(func(x): return x.role == "line")[0]
	D.begin_rest(front)
	check(front.role == "sleep" and Game.pos_of(front).get("frame", "") == "doze", "without a dugout he dozes sat in the trench, not lying prone")


func _test_hospital() -> void:
	var G := _quiet_game()
	var D := Game.duties
	var s: Dictionary = Game.in_t(1, 0).filter(func(x): return x.role == "line")[0]
	s.wounded = true
	s.severe = false
	D.queue_hospital_evac(s)
	check(s.role == "hospital" and s.t == -1, "a lightly wounded man walks to the hospital")
	var r: Dictionary = G.hospitalRuns[0]
	check(r.medic == -1 and r.walking, "he walks without a stretcher bearer")
	check(not Game.pos_of(s).get("hidden", false), "he is seen walking down the line")
	run_for(120.0, func(): return r.phase == "care")
	check(r.phase == "care", "he is admitted to the hospital")
	run_for(200.0, func(): return s.role == "line")
	check(s.role == "line" and not s.wounded and s.t >= 0, "he returns fit for light duty")
	# A severe case needs a bearer.
	var bad: Dictionary = Game.in_t(2, 0).filter(func(x): return x.role == "line")[0]
	bad.wounded = true
	bad.severe = true
	D.queue_hospital_evac(bad)
	var run: Dictionary = G.hospitalRuns[0]
	check(run.medic >= 0 and Game.by_id(run.medic).role == "medic", "a stretcher bearer carries the badly wounded")
	var bearer_at := Game.pos_of(Game.by_id(run.medic))
	check(run.phase == "fetch" and Game.pos_of(bad).frame == "lying", "he lies where he is until the bearer reaches him")
	run_for(0.2)
	var bearer_next := Game.pos_of(Game.by_id(run.medic))
	check(Vector2(bearer_at.x - bearer_next.x, bearer_at.y - bearer_next.y).length() < 12.0, "the bearer walks to him from his own place")
	run_for(60.0, func(): return run.phase == "in")
	check(Game.pos_of(bad).get("frame", "") == "stretcher", "he is carried on a stretcher")
	# A cut route strands the wounded.
	G.hospitalRuns.clear()
	for kind in ["top", "bottom"]:
		G.links[0].routes[kind].hp = 0.0
	var stuck: Dictionary = Game.in_t(1, 0).filter(func(x): return x.role == "line")[0]
	stuck.wounded = true
	D.soldier_step(0.2)
	check(stuck.role == "line" and G.trenches[1].stranded, "with the route cut the wounded wait in the trench")


func _test_rotation() -> void:
	var G := _quiet_game()
	var D := Game.duties
	for x in Game.in_t(2, 0):
		x.fat = 80.0
	var plan := D.rotation_plan(2, 1)
	check(plan.pairs.size() == 3 and plan.reason == "", "three tired men of the front line can be relieved")
	var out_ids: Array = plan.pairs.map(func(p): return p.out.id)
	var in_ids: Array = plan.pairs.map(func(p): return p.incoming.id)
	check(D.start_rotation(2, 1), "the rotation starts")
	check(D.rotation_plan(2, 1).wait, "one rotation at a time")
	run_for(90.0, func(): return G.rotation == null)
	check(G.rotation == null, "the relief completes")
	check(out_ids.all(func(id): return Game.by_id(id).t == 1) and in_ids.all(func(id): return Game.by_id(id).t == 2), "the parties exchange lines")


## A relief explains itself, takes men short of rounds, and waits its turn.
func _test_relief_orders() -> void:
	var G := _quiet_game()
	var D := Game.duties
	for x in Game.in_t(1, 0):
		x.rounds = 8
	var stock: int = G.trenches[1].rifleStock
	var plan := D.rotation_plan(2, 1)
	check(plan.reason == "" and plan.pairs.size() == 3, "men short of a few rounds can still relieve the front")
	var one: int = plan.pairs[0].out.id
	check(D.rotation_plan(2, 1, [one]).pairs.size() == 1, "a single chosen man can be relieved")
	# Men on the move hold it up: the order waits and starts by itself.
	G.moves.append({"side": 0, "ids": [], "stub": true})
	check(D.rotation_plan(2, 1).wait, "men on the move only delay a relief")
	check(D.order_relief(2, 1, [one]) and G.reliefOrder != null and G.rotation == null, "the ordered relief waits")
	D._relief_order_step()
	check(G.rotation == null, "it stays waiting while they move")
	G.moves.clear()
	D._relief_order_step()
	check(G.reliefOrder == null and G.rotation != null and G.rotation.trips.size() == 2, "then it sets off by itself")
	check(G.rotation != null and G.trenches[1].rifleStock == stock - 2, "the replacement fills his pouches from the stock")
	run_for(90.0, func(): return G.rotation == null)
	check(Game.by_id(one).t == 1, "the chosen man is back in support")
	for x in Game.in_t(1, 0):
		x.fat = 90.0
	var tired := D.rotation_plan(2, 1)
	check(not tired.wait and "too tired" in tired.reason, "a refusal says what is wrong with the replacements")
	check(not D.order_relief(2, 1) and G.reliefOrder == null, "a relief nobody can carry out is refused")
	G.running = false
	for x in Game.in_t(1, 0):
		x.fat = 10.0
	check(D.order_relief(2, 1) and G.reliefOrder != null, "a relief can be ordered while paused")
	D.cancel_relief()
	check(G.reliefOrder == null, "a waiting relief can be cancelled")


## What the Rotate section says when a relief is held up, waiting or refused.
func _test_relief_panel() -> void:
	var G := _quiet_game()
	var panel := OrdersPanel.new(CompanyRemarks.new())
	add_child(panel)
	var said := func() -> String:
		panel.tab = "rotate"
		panel._key = ""
		panel.refresh()
		var words: Array = []
		for n in panel._body.find_children("*", "", true, false):
			if not n.is_queued_for_deletion() and (n is Label or n is Button):
				words.append(n.text)
		return " | ".join(words)
	Game.select_trench(2)
	check("Swap 3 men with the second line" in said.call(), "the panel offers the exchange")
	G.moves.append({"side": 0, "ids": [], "stub": true})
	check("wait and start by itself: men are still moving" in said.call(), "the panel says why it would wait")
	Game.duties.order_relief(2, 1)
	Game.select_trench(2)
	check("Cancel waiting relief" in said.call(), "a waiting relief can be cancelled there")
	Game.duties.cancel_relief()
	for x in Game.in_t(1, 0):
		x.role = "work"
	check("change places yet" in said.call(), "nobody free yet: the panel says so")
	G.moves.clear()
	check("no riflemen free to take over" in said.call(), "the panel says why a relief is refused")
	panel.queue_free()


## Rain floods the trenches, drains keep them drier, and water costs the men.
func _test_flooding() -> void:
	var G := _quiet_game()
	var A := Game.artillery
	G.trenches[1].drain = true
	G.weather = "Heavy rain"
	for i in 400:
		A.ground_step(1.0)
	check(G.trenches[2].water >= Artillery.FLOODED and G.trenches[1].water < Artillery.FLOODED, "long rain floods a trench; drainage keeps it below that")
	check(G.mud > 40.0, "the field turns to mud")
	check(G.trenches[2].cond < 100.0, "standing water slumps the walls")
	check(G.feed.any(func(f): return "is flooding" in f.text), "the flood is reported")
	var wet: float = G.trenches[2].water
	G.weather = "Clear"
	for i in 200:
		A.ground_step(1.0)
	check(G.trenches[2].water < wet and wet - G.trenches[2].water < 65.0 and G.mud < 60.0, "dry weather empties it slowly")


## Conversations, equipment and the enemy's morale have real effects.
func _test_real_effects() -> void:
	var G := _quiet_game()
	var men: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	var s: Dictionary = men[0]
	var plain := Game.combat.weight(s)
	s.tourTrust = 1
	check(Game.combat.weight(s) > plain, "a man well spoken to fights better")
	s.tourTrust = -1
	check(Game.combat.weight(s) < plain, "a man spoken to harshly fights worse")
	s.tourTrust = 0
	s.mentorId = men[1].id
	check(Game.combat.weight(s) > plain, "a mentor beside him steadies him")
	G.sides[0].equipment = 60.0
	G.supplyRuns.append({"kind": "stores", "deliveryId": -5, "progress": 0.99, "duration": 1.0, "path": [],
		"stores": {"rations": 1.0, "ammo": 0, "rifleRounds": 0, "mgReserve": 0, "grenades": 0, "maskFilters": 0}})
	Game.command.advance_supply_runs(1.0)
	check(is_equal_approx(G.sides[0].equipment, 70.0), "a stores wagon makes good worn equipment")
	G.sides[1].morale = 20.0
	Game.combat._enemy_spirit(G.sides[1])
	check(G.spiritStage == 2 and Game.combat.enemy_spirit() == "wavering", "the sentries report the enemy wavering")
	check(G.tour == null, "this is a classic tour")
	G.sides[1].morale = 0.0
	run_for(3.0, func(): return G.result != "")
	check(G.won and "breaks" in G.result, "an enemy whose morale is gone breaks in Classic too")


## The colonel's face follows the standing.
func _test_colonel() -> void:
	var G := _quiet_game()
	var moods: Array = []
	for v in [100.0, 65.0, 50.0, 35.0, 25.0, 5.0]:
		G.standing = v
		moods.append(Game.standing.mood())
	check(moods == [0, 1, 2, 3, 4, 4], "his face goes from delighted to furious as standing falls")
	check(ColonelFace.SHEET.get_width() == int(ColonelFace.FACE.x) * Standing.MOODS.size(), "there is a face for every mood")


func _test_gun_crews() -> void:
	var G := _quiet_game()
	var GC := Game.gun_crews
	var crew := Game.gun_crew(2, 0)
	check(not crew.is_empty(), "the front-line gun starts crewed")
	GC.unman(2, 0)
	check(Game.gun_crew(2, 0).is_empty() and crew.all(func(s): return s.role == "line"), "an unmanned gun's crew returns to rifle duty")
	var riflemen: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line").slice(0, 3)
	check(GC.assign(2, 0, riflemen) == 2, "two selected riflemen man the gun")
	var old_ids: Array = Game.gun_crew(2, 0).map(func(s): return s.id)
	for s in Game.gun_crew(2, 0):
		s.fat = 80.0
	GC.rotate(2, 0)
	check(GC.changing_crew(2, 0), "a crew relief starts")
	run_for(60.0, func(): return not GC.changing_crew(2, 0))
	var new_ids: Array = Game.gun_crew(2, 0).map(func(s): return s.id)
	check(not GC.changing_crew(2, 0) and new_ids.size() == 2 and not new_ids.any(func(id): return id in old_ids), "fresh men take over the gun")
	check(old_ids.all(func(id): return Game.by_id(id).role == "line"), "the tired gunners go back to rifle duty")


func _test_hidden_offensive() -> void:
	Game.new_game("classic", "line")
	var C := Game.campaign
	var op = null
	for o in Game.G.companyEvents.operations:
		if o.kind == "enemy":
			op = o
	check(op != null and not C.operation_known(op), "an enemy offensive is unknown before any reconnaissance")
	check(Billets.in_line(op.day), "an offensive comes while the company is in the line")
	Game.G.dayCount = op.day - 7
	C.spot_enemy_operations("A test patrol")
	check(C.operation_known(op), "reconnaissance close to the date reveals the enemy offensive")


func _test_sleep_orders() -> void:
	var G := _quiet_game()
	var D := Game.duties
	var men: Array = Game.in_t(1, 0).filter(func(s): return s.role == "line").slice(0, 2)
	for s in men:
		s.nextRestAt = 0.0
		D.begin_rest(s)
	check(men.all(func(s): return Duties.rest_role(s)), "two riflemen are resting")
	Game.set_selection(men.map(func(s): return s.id))
	check(Game.order_move(2) == 0 and not G.restOrders.is_empty(), "a move to sleeping men is held while they wake")
	check(men.all(func(s): return s.get("sleepOrder") != null), "the order waits on both men")
	run_for(40.0, func(): return G.restOrders.is_empty())
	check(G.restOrders.is_empty() and men.all(func(s): return s.role == "move" or s.t == 2), "once awake, the men carry out the move")


func _test_support() -> void:
	var G := _quiet_game()
	var C := Game.command
	near(G.commandSupport.trust, 55.0, "battalion starts receptive")
	C.record_result("capture")
	near(G.commandSupport.trust, 61.0, "a captured trench raises trust by 6")
	var n = C.new_meeting("supply")
	check(C.support_block(Command.clean_terms(n.request), n) == "", "a standard stores request can be sent")
	G.sides[0].morale = 30.0
	check(C.support_block({"rations": 0, "soldiers": 2, "stores": false}, n).begins_with("Company morale"), "low morale blocks replacements")
	G.sides[0].morale = 75.0
	var odds := C.support_odds(Command.clean_terms(n.request), n)
	check(odds.withdrawal == 0.0 and odds.chance > 0.3, "the first request is never walked away from")
	Game.rng.seed = 7
	C.submit_request()
	check(n.phase in ["offer", "refused"] and n.round == 1, "battalion answers the request")
	check(G.sides[0].cool.supply == 600.0, "stores requests then cool down for 600 s")
	if n.phase == "offer":
		var events: int = G.calendarEvents.size()
		C.accept_offer()
		check(n.phase == "agreed" and G.calendarEvents.size() > events, "an accepted offer goes on the calendar")
		check(G.calendarEvents.any(func(e): return e.type == "ammunition" and e.day == G.dayCount + 2), "the wagon is due in two days")


func _test_deployment() -> void:
	var G := _quiet_game()
	var C := Game.command
	G.deploymentStrategy = "protect"
	var shares = C.deployment_shares()
	near(shares[2], 50.0, "protect the front puts half the men forward")
	var targets = C.deployment_targets()
	check(targets[0] + targets[1] + targets[2] == C.deployment_population(), "targets account for every man")
	C.set_posture("protect")
	run_for(240.0, func(): return not G.deploymentAuto)
	check(not G.deploymentAuto and G.deploymentMessage == "The selected formation is in place.", "the formation is reached")
	check(Game.in_t(2, 0).size() == targets[2], "the front line holds its share")
	# Men strolling along a trench do not make it full.
	G = _quiet_game()
	var men: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	for s in men:
		Game.clear_billet_movement(s)
		s.fixedSpot = null
	for s in men:
		Game.ensure_waiting_spot(s)
	for s in men:
		var target = Game._free_waiting_spot(2, 258.0, [], [])
		if target != null:
			Game.life.begin_walk(s, target)
	var spots: int = Config.BILLET_ROWS.size()
	while Game._free_waiting_spot(2, 258.0, [], []) != null:
		# The rest of the free places are taken, so only the strollers can make room.
		var extra: Dictionary = Game.mk(0, 2)
		extra.fixedSpot = Game._free_waiting_spot(2, 258.0, [], [])
	var before := Game.in_t(2, 0).size()
	check(before < spots and men.any(func(s): return s.has("localWalk")), "with men strolling, a trench short of men has every place spoken for")
	var place = Game.choose_waiting_spot(2, 258.0)
	check(place != null, "a stroller gives up the place he left to a newcomer")
	check(place == null or not Game.G.men.any(func(s): return s.alive and s.t == 2 and s.side == 0 and s.role == "line" \
		and (s.fixedSpot == place or s.get("walkTarget") == place)), "and nobody else has a claim on it")


## The hit go down facing the way they faced, and the dead lie that way.
func _test_fall_facing() -> void:
	var G := _quiet_game()
	var effects := CombatEffects.new()
	for id in [9, 10, 11]:
		check(not effects.falls_flipped({"side": 0, "id": id}) and effects.falls_flipped({"side": 1, "id": id}), "unseen, he falls toward the other side")
		effects.last_seen[id] = {"flip": true}
		var d := {"side": 0, "id": id}
		check(effects.falls_flipped(d), "seen, he falls the way he faced")
		effects.last_seen.erase(id)
		check(effects.falls_flipped(d), "and lies so for good")
	effects.free()
	var view := SoldierView.new(0)
	view._frame_key = "blue-stand"
	view._flip = false
	var man := {"side": 0, "wounded": true, "hitAt": G.seconds, "role": "retreat"}
	check(not view._as_hit(man, "fall/blue/fore/3", true, true), "hit going forward, he goes down facing forward")
	check(view._as_hit(man, "limp/blue/0", false, true), "then turns for home")
	man.hitAt = G.seconds - SoldierView.FALL_TIME - 0.1
	view._hit_at = man.hitAt
	check(not view._as_hit(man, "crawl/blue/0", false, true), "crawling, he starts to swing round from the way he fell")
	man.hitAt -= SoldierView.TURN_TIME
	view._hit_at = man.hitAt
	check(view._as_hit(man, "crawl/blue/0", false, true) and view.sprite.scale.x == 1.0, "and ends facing home")
	view.free()


func _test_stretcher() -> void:
	var G := _quiet_game()
	G.dayMinute = 60.0
	var w: Dictionary = Game.in_t(2, 0).filter(func(x): return x.role == "line")[0]
	w.wounded = true
	w.severe = true
	w.role = "down"
	w.injury = {"x": 430.0, "y": 260.0}
	var bearer: Dictionary = Game.in_t(2, 0).filter(func(x): return x.role == "line" and not x.wounded)[0]
	Game.set_selection([bearer.id])
	check(Game.duties.order_stretcher() == 1, "a stretcher bearer climbs out")
	check(bearer.role == "rescue" and Game.pos_of(bearer).walk, "he crawls out to the wounded man")
	run_for(30.0, func(): return w.get("rescuedBy") != null)
	check(w.get("rescuedBy") == bearer.id, "he reaches the wounded man")
	run_for(30.0, func(): return G.rescues.is_empty())
	# The bearer, back in the trench, may well be the one who carries him on to the hospital.
	check(bearer.role in ["line", "medic", "retreat"] and w.role == "hospital", "they are brought in and the wounded man goes to hospital")


func _night_game() -> Dictionary:
	var G := _quiet_game()
	G.dayMinute = 23.0 * 60.0
	G.nextFlare = 100000.0
	G.ai.raidCool = 100000.0
	return G


## Tops the front line up to four fit riflemen, so a chain of raid checks does
## not depend on earlier casualties.
func _reinforce_front() -> void:
	while _raiders(4).size() < 4:
		var s := Game.mk(0, Game.G.F)
		Game.place_in_friendly_trench(s, Game.G.F)


func _raiders(n := 3) -> Array:
	return Game.in_t(Game.G.F, 0).filter(func(s): return s.role == "line" and not s.wounded).slice(0, n)


func _test_raid() -> void:
	var G := _quiet_game()
	var R := Game.raids
	check(R.raid_blocker(_raiders()) == "Raids go out after dark", "raids wait for dark")
	G.dayMinute = 23.0 * 60.0
	G.nextFlare = 100000.0
	G.ai.raidCool = 100000.0
	check(R.raid_blocker(_raiders(1)) != "", "one man cannot raid")
	var men := _raiders()
	var morale_before: float = G.sides[0].morale
	check(R.start_raid("scout", men), "a scouting raid of three goes out")
	G.nextFlare = 100000.0
	check(men.all(func(s): return s.role == "raid") and G.raid.ids.size() == 3, "the raiders leave the line")
	run_for(4.0)
	var pos: float = G.raid.pos
	check(pos > 0.05 and Game.pos_of(men[0]).walk, "they crawl out into no man's land")
	R.set_grounded(true)
	var alert: float = G.raid.alert
	run_for(4.0)
	check(is_equal_approx(G.raid.pos, pos) and G.raid.frozen, "held flat, they stop moving")
	check(G.raid.alert - alert < 0.2, "lying still in the dark barely raises the alert")
	R.set_grounded(false)
	_unheard(60.0, func(): return G.raid.phase == "work")
	near(G.raid.pos, Raids.REACH, "they reach the enemy wire", 0.001)
	_unheard(30.0, func(): return G.raid.done)
	check(G.raid.done and G.raid.phase == "back", "the scouting is done and they turn for home")
	check(G.intel <= G.seconds, "observations only count once a survivor brings them back")
	run_for(60.0, func(): return G.raid == null)
	var record: Dictionary = G.raidRecords[-1]
	check(G.raid == null and record.finished and record.status == "Success", "the party returns: success")
	check(men.all(func(s): return s.role == "line" and s.t == G.F), "survivors return to the front line")
	check(G.intel > G.seconds and not G.captainKnowledge.notes.is_empty(), "the scouting report reaches the company")
	check(G.sides[0].morale > morale_before, "company morale rises")
	check(R.scatter_factor() < 1.0, "fresh scouting tightens our artillery")


func _test_night_work() -> void:
	var G := _quiet_game()
	var R := Game.raids
	G.trenches[G.F].wire = 30.0
	check(R.raid_blocker(_raiders(2), "wiring") == "Night work goes out after dark", "night work waits for dark")
	G.dayMinute = 23.0 * 60.0
	G.nextFlare = 100000.0
	G.ai.raidCool = 100000.0
	check(R.raid_blocker(_raiders(1), "wiring") != "" and R.raid_blocker(_raiders(1), "listen") == "", "one man can listen but not wire")
	check(Game.duties.work_block("wire", G.F) != "", "front-line wire is no longer a safe trench job")
	# A wiring party mends our wire, close to home, and comes back in.
	var orders_raids: int = G.week.raids
	var men := _raiders(3)
	check(R.start_raid("wiring", men), "a wiring party goes out")
	G.nextFlare = 100000.0
	_unheard(40.0, func(): return G.raid.phase == "work")
	near(G.raid.pos, Raids.WORK_REACH.wiring, "the wiring party stops at our own wire", 0.001)
	check(Game.pos_of(men[0]).get("frame", "") == "work/hammer", "the wiring party hammers in stakes")
	check(Raids.raid_x(G.raid) < (Config.XS[G.F] + Config.XS[G.F + 1]) / 2.0, "it works on our side of no man's land")
	_unheard(60.0, func(): return G.raid.done)
	check(G.trenches[G.F].wire >= 89.0, "the wiring party mends the entanglement")
	run_for(60.0, func(): return G.raid == null)
	check(G.raid == null and men.all(func(s): return s.role == "line" and s.t == G.F), "the wiring party comes back in")
	check(G.week.raids == orders_raids, "night work does not count as a raid")
	# Under a flare, seen men are shot at.
	G.trenches[G.F].wire = 30.0
	men = _raiders(2)
	R.start_raid("wiring", men)
	G.nextFlare = 100000.0
	G.raid.alert = 99.9
	run_for(1.0)
	check(G.raid == null or G.raid.spotted, "a wiring party can be spotted and run for it")
	run_for(60.0, func(): return G.raid == null)
	# A listening post hears an assault being prepared.
	G = _quiet_game()
	G.dayMinute = 23.0 * 60.0
	G.nextFlare = 100000.0
	G.ai.raidCool = 100000.0
	G.ai.timer = 6.0 + 300.0 * float(Config.DIFFICULTY_LEVELS[G.difficulty].enemyRate)
	run_for(0.5)
	check(Game.buildup.active() and not Game.buildup.known(), "the enemy is preparing, unseen")
	var man: Array = _raiders(1)
	check(R.start_raid("listen", man), "a listening post goes out")
	G.nextFlare = 100000.0
	run_for(150.0, func(): return Game.buildup.known())
	check(Game.buildup.known() and G.buildup.source == "listening", "the listening post hears the preparations")
	# Under a flare he stays flat without being held down, and keeps listening.
	G.raid.held = true
	G.raid.alert = 20.0
	var listened: float = G.raid.work
	Game.artillery.launch_very_light(false, Raids.raid_x(G.raid), 190.0)
	run_for(3.0, func(): return G.flare != null and G.flare.get("lit", false))
	check(Game.flare_light_at(Game.pos_of(man[0]).x, Game.pos_of(man[0]).y), "a flare burns over the listener")
	run_for(2.0)
	check(G.raid != null and not G.raid.frozen and G.raid.work > listened, "holding a listener down changes nothing: he keeps listening")
	check(G.raid.alert < 22.0, "a flare over a still listener hardly raises the alert")
	check(Game.pos_of(man[0]).get("frame", "") == "prone", "the listener lies flat")
	G.raid.held = false
	run_for(150.0, func(): return G.raid == null)
	check(G.raid == null and man[0].alive, "the listener comes back in")
	# A listening post raises the alarm on a raid coming over.
	G.dayMinute = 23.0 * 60.0
	R.start_raid("listen", _raiders(1))
	G.nextFlare = 100000.0
	_unheard(40.0, func(): return G.raid.phase == "work")
	var pool: Array = Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line")
	R.start_enemy_raid(pool.slice(0, 2), "wire")
	run_for(20.0, func(): return G.eraid == null or G.eraid.spotted)
	check(G.eraid == null or G.eraid.spotted, "the listening post gives warning of enemy raiders")


## An assault from the sapped line sends a file up the sap and over from
## its head, under cover until they climb out; the rest use the ladders.
func _test_sap_assault() -> void:
	var G := Game.G
	var saved_sap: float = G.sap
	var saved_hour: float = G.dayMinute
	G.sap = 0.4
	G.dayMinute = 11.0 * 60.0
	var ids: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not s.wounded).map(func(s): return s.id)
	var starts := {}
	for id in ids:
		starts[id] = Game.pos_of(Game.by_id(id))
	var plan: Dictionary = Game.combat.ladder_plan(G.F, ids, starts)
	var up: Array = plan.keys().filter(func(id): return plan[id].get("sap", false))
	check(up.size() == mini(Game.raids.sap_file(G.F), ids.size() - 1) and up.size() >= 2, "a file of men is told off for the sap")
	check(plan.size() == ids.size(), "everyone else still has a ladder")
	Game.combat.launch(0, ids, {"plan": plan, "starts": starts})
	var a: Dictionary = G.assault[0]
	var man: Dictionary = Game.by_id(up[0])
	var head: Vector2 = a.lanes[man.id].sapPts[-1]
	var in_sap := false
	var climbed := false
	var max_x := -INF
	var t := 0.0
	while t < a.crossTime * 0.9 and G.assault[0] != null and man.alive:
		var p := Game.combat.assault_soldier_position(a, man)
		if p.get("sap", false) and not p.get("ladder", false):
			in_sap = Game.combat.cover_factor(man) == Raids.SAP_COVER
			if not in_sap:
				break
		if p.get("climb", -1.0) >= 0.0 and absf(p.x - head.x) < 12.0:
			climbed = true
		max_x = maxf(max_x, p.x)
		Game.combat.assault_step(0.1)
		t += 0.1
	check(in_sap, "he files up the sap under its cover")
	check(climbed and max_x > head.x, "he climbs out at its head and goes on over the open")
	G.assault[0] = null
	for id in ids:
		var s = Game.by_id(id)
		if s != null:
			s.role = "line"
	G.sap = saved_sap
	G.dayMinute = saved_hour


func _test_sap_and_stretchers() -> void:
	var G := _quiet_game()
	var R := Game.raids
	G.dayMinute = 23.0 * 60.0
	G.nextFlare = 100000.0
	G.ai.raidCool = 100000.0
	# A sapping party digs the sap further out.
	var cross: float = Game.combat.cross_time(Raids.SAP_FROM, Raids.SAP_FROM + 1)
	var men := _raiders(4)
	check(R.start_raid("sap", men), "a sapping party goes out")
	G.nextFlare = 100000.0
	# Quiet ground: no flares and no alarm, so the work gets done.
	run_for(120.0, func():
		G.nextFlare = 100000.0
		if G.raid != null:
			G.raid.alert = 0.0
		return G.raid == null or G.raid.done)
	check(G.raid != null, "the sapping party is still out when the work is done")
	if G.raid != null:
		near(G.sap, Raids.SAP_PER_MAN * G.raid.ids.size(), "each sapper digs 3% of the way across", 0.001)
	run_for(60.0, func(): return G.raid == null)
	check(G.raid == null and men.all(func(s): return s.role == "line"), "the sapping party comes back in")
	near(Game.combat.cross_time(Raids.SAP_FROM, Raids.SAP_FROM + 1), cross, "the sap does not hurry the assault", 0.01)
	check(R.sap_file(Raids.SAP_FROM) >= 2 and R.sap_file(Raids.SAP_FROM + 1) == 0, "a file of men can go up the sap, from our front line only")
	_test_sap_assault()
	G.sap = 0.4
	var sapper := _raiders(2)
	R.start_raid("sap", sapper)
	G.nextFlare = 100000.0
	_unheard(30.0, func(): return G.raid.phase == "work")
	check(Game.pos_of(sapper[0]).get("frame", "") == "work/dig", "the sappers dig at the sap head")
	var head := Raids.sap_point(0.4)
	check(absf(Game.pos_of(sapper[0]).x - head.x) < 12.0, "they work at the head of the sap")
	R.abort_raid()
	run_for(60.0, func(): return G.raid == null)
	# A listening post goes out under cover inside the sap.
	var listener := _raiders(1)
	R.start_raid("listen", listener)
	G.raid.pos = 0.2
	var alert: float = G.raid.alert
	run_for(1.0)
	check(R.in_sap(G.raid) and G.raid.alert - alert < 0.2, "men in the sap are hard to see")
	R.abort_raid()
	run_for(60.0, func(): return G.raid == null)
	G.sap = Raids.SAP_MAX
	check(R.raid_blocker(_raiders(2), "sap") != "", "the sap stops short of their wire")
	# A stretcher party brings in a wounded man and a dead one.
	check(R.raid_blocker(_raiders(2), "recover") != "", "a stretcher party needs someone lying out")
	var front: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
	var hurt: Dictionary = front[0]
	hurt.wounded = true
	hurt.role = "down"
	hurt.injury = {"x": Config.XS[G.F] + 120.0, "y": 240.0}
	hurt.rescuedBy = null
	G.dead.append({"x": Config.XS[G.F] + 160.0, "y": 300.0, "side": 0, "witnessed": true, "id": -5, "at": G.seconds})
	var out: Dictionary = R.lying_out()
	check(out.wounded.has(hurt) and out.dead.size() == 1, "the wounded and dead lying out are found")
	var bearers := _raiders(2)
	var morale: float = G.sides[0].morale
	check(R.start_raid("recover", bearers), "a stretcher party goes out")
	G.nextFlare = 100000.0
	_unheard(90.0, func(): return G.raid.done)
	check(hurt.get("rescuedBy") == bearers[0].id and Game.pos_of(hurt).x == Game.pos_of(bearers[0]).x - 9.0, "the wounded man is carried by his bearer")
	run_for(90.0, func(): return G.raid == null)
	check(hurt.role != "down" and hurt.alive, "the wounded man is brought in")
	check(R.lying_out().dead.is_empty() and G.burials == 1 and G.sides[0].morale > morale, "the dead man is buried behind the lines")
	# A bearer who falls drops his man where he lies.
	var hurt2: Dictionary = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")[0]
	hurt2.wounded = true
	hurt2.role = "down"
	hurt2.injury = {"x": Config.XS[G.F] + 100.0, "y": 240.0}
	hurt2.rescuedBy = null
	for s in Game.in_t(G.F - 1, 0).filter(func(x): return x.role == "line" and not x.wounded).slice(0, 3):
		s.t = G.F
	var pair := _raiders(2)
	G.dayMinute = 23.0 * 60.0
	check(R.start_raid("recover", pair), "a second stretcher party goes out")
	G.nextFlare = 100000.0
	run_for(90.0, func(): return G.raid == null or G.raid.done)
	Game.combat.casualty(pair[0], 0, 0, "test")
	pair[0].alive = false
	run_for(0.2)
	check(hurt2.get("rescuedBy") == null and hurt2.get("injury") != null and hurt2.role == "down", "a fallen bearer's man is left lying out")
	run_for(90.0, func(): return G.raid == null)
	# Our dead left out wear on the men each morning.
	for i in 3:
		G.dead.append({"x": Config.XS[G.F] + 150.0, "y": 200.0 + i * 20, "side": 0, "witnessed": true, "id": -10 - i, "at": G.seconds})
	morale = G.sides[0].morale
	R.bodies_dawn()
	check(G.sides[0].morale < morale, "our dead lying out lower morale at dawn")


func _test_prisoners() -> void:
	var G := _quiet_game()
	var P := Game.prisoners
	var att: Array = Game.in_t(G.F, 0).slice(0, 3)
	# Trapped and broken defenders give themselves up.
	G.sides[1].morale = 10.0
	var losers: Array = Game.in_t(5, 1)
	var taken: Array = P.surrender(losers, 5, att)
	check(not taken.is_empty() and taken.all(func(s): return not s.alive), "trapped defenders surrender and leave the field")
	check(G.prisonerChoice != null and G.prisonerChoice.n == taken.size(), "the captain must decide what becomes of them")
	# Undecided, they are sent back; their questioning reports.
	var standing: float = Game.standing.value()
	run_for(Prisoners.DECIDE + 1.0, func(): return G.prisonerChoice == null)
	check(G.prisonerChoice == null and G.prisonersTaken == taken.size() and Game.standing.value() > standing, "undecided prisoners are sent back, and Battalion is glad of them")
	# They are marched back under guard, and questioned once they reach the rear.
	var march = G.prisonerMarch
	check(march != null and not march.guards.is_empty() and Game.by_id(march.guards[0]).role == "escort", "the prisoners are marched back under guard")
	var guard: Dictionary = Game.by_id(march.guards[0])
	run_for(6.0)
	var walking: Array = P.figures()
	check(walking.size() == taken.size() and walking.any(func(f): return f.walk), "the prisoners walk in file")
	check(Game.pos_of(guard).walk, "their guard walks with them")
	check(G.interrogation == null, "nobody questions them until they are back")
	run_for(120.0, func(): return G.interrogation != null)
	check(G.interrogation != null and P.figures().is_empty(), "the prisoners are handed over at the rear")
	run_for(120.0, func(): return G.prisonerMarch == null)
	check(G.prisonerMarch == null and guard.role == "line" and guard.t == G.F, "the guard walks back to his trench")
	var notes: int = G.captainKnowledge.notes.size()
	run_for(Prisoners.INTERROGATE + 1.0, func(): return G.interrogation == null)
	check(G.captainKnowledge.notes.size() > notes and "Interrogation" in String(G.captainKnowledge.notes[-1].source), "their interrogation is reported")
	# The interrogation gives away an attack in preparation, closely.
	G.ai.timer = 6.0 + 300.0 * float(Config.DIFFICULTY_LEVELS[G.difficulty].enemyRate)
	run_for(0.5)
	check(Game.buildup.active() and not Game.buildup.known(), "an attack is being prepared, unseen")
	P.interrogate(2)
	check(Game.buildup.known() and G.buildup.source == "prisoner" and G.buildup.to - G.buildup.from <= 61.0, "prisoners give away the attack within the hour")
	# Shooting them.
	losers = Game.in_t(5, 1)
	taken = []
	for i in 10:
		taken = P.surrender(Game.in_t(3, 1), 3, att)
		if not taken.is_empty():
			break
	var morale: float = G.sides[0].morale
	var shooter: Dictionary = att[0]
	var mine: float = Game.soldier_morale(shooter)
	var bodies: int = G.dead.size()
	P.execute()
	check(G.dead.size() == mini(40, bodies + taken.size()) or G.dead.size() > bodies, "the shot prisoners lie where they stood")
	check(G.prisonersShot == taken.size() and G.sides[0].morale <= morale - 14.0, "shooting prisoners costs the company dearly")
	check(Game.soldier_morale(shooter) <= mine - 11.0, "the men who shot them take it hardest")
	check(P.no_quarter() and P.surrender(Game.in_t(4, 1), 4, att).is_empty(), "afterwards their men no longer surrender")
	var victim: Dictionary = Game.in_t(G.F, 0)[0]
	P.taken(victim, G.F)
	check(not victim.alive and "shot after surrendering" in String(G.fallen[-1]) and G.menCaptured == 0, "and ours who surrender are shot")
	check(G.dead.any(func(d): return d.get("id") == victim.id), "and left lying where they stood")
	# Without that, our men cut off are taken prisoner.
	G.noQuarterUntil = -1
	var pow: Dictionary = Game.in_t(G.F, 0)[0]
	P.taken(pow, G.F)
	check(not pow.alive and G.menCaptured == 1 and "taken prisoner" in String(G.fallen[-1]), "our men cut off are taken prisoner")
	var pow2: Dictionary = Game.in_t(G.F, 0)[0]
	P.taken(pow2, G.F)
	check(G.enemyMarches.size() == 1 and G.enemyMarches[0].n == 2, "men taken together are marched away together")
	run_for(5.0)
	var ours: Array = P.figures().filter(func(f): return f.side == 0)
	check(ours.size() == 2 and ours.all(func(f): return f.surrender) and P.figures().any(func(f): return f.side == 1 and not f.surrender),
		"our men walk with their hands up, an enemy guard with them")
	check(ours.all(func(f): return f.walk and f.x > Game.trench_x_at(G.F, f.y) - 20.0), "they are marched east, toward the enemy")
	run_for(200.0, func(): return G.enemyMarches.is_empty())
	check(G.enemyMarches.is_empty() and P.figures().filter(func(f): return f.side == 0).is_empty(), "they disappear into the enemy rear")
	check(Game.campaign.memorial()[-1].fate == "missing", "a prisoner of war is not listed as dead")


func _test_raid_outcomes() -> void:
	var G := _night_game()
	var R := Game.raids
	var t: int = G.F + 1
	# Cutting their wire.
	var before: float = G.trenches[t].wire
	R.start_raid("wire", _raiders(2))
	R.complete_raid(G.raid)
	near(G.trenches[t].wire, maxf(0.0, before - 60), "the cutting patrol takes 60% off their wire")
	R.finish_raid(G.raid)
	# Bombing the machine gun: a grenade flies, then the gun is destroyed.
	R.start_raid("mg", _raiders(2))
	G.nextFlare = 100000.0
	G.raid.pos = Raids.REACH
	G.raid.phase = "work"
	G.raid.work = 11.9
	run_for(0.3)
	check(G.raid.bomb != null and not G.raid.done, "a raider throws a grenade into the emplacement")
	run_for(2.0)
	check(G.raid.done and Game.combat.guns(t)[0].mgDestroyed, "the grenade destroys the machine gun")
	check(G.raid.alert >= 100 and G.raid.spotted, "the explosion gives the party away")
	run_for(40.0, func(): return G.raid == null)
	check(G.raid == null, "the bombers run home")
	# Discovery before the task is done.
	R.start_raid("wire", _raiders(3))
	G.nextFlare = 100000.0
	G.raid.alert = 99.99
	run_for(0.2)
	check(G.raid == null or (G.raid.spotted and G.raid.phase == "back" and G.raid.fast), "sentries discover the patrol and it runs")
	run_for(30.0, func(): return G.raid == null)
	check(G.raidRecords[-1].status in ["Failed"], "a raid discovered before its task fails")
	# Abort.
	_reinforce_front()
	R.start_raid("scout", _raiders(2))
	G.nextFlare = 100000.0
	run_for(3.0)
	R.abort_raid()
	run_for(30.0, func(): return G.raid == null)
	check(G.raidRecords[-1].status == "Aborted", "an aborted raid comes home with nothing")
	# Caught by daylight.
	_reinforce_front()
	R.start_raid("scout", _raiders(2))
	G.dayMinute = 600.0
	run_for(0.2)
	check(G.raid == null or G.raid.spotted, "first light exposes a raid still out")
	run_for(30.0, func(): return G.raid == null)


func _test_enemy_raid() -> void:
	var G := _night_game()
	var R := Game.raids
	var t: int = G.F
	G.ai.raidCool = 0.0
	R.enemy_raid_check(1000.0)
	check(G.eraid == null, "a thin enemy front line (3 riflemen) cannot spare raiders")
	for i in 3:
		Game.mk(1, G.F + 1)
	G.ai.raidCool = 0.0
	R.enemy_raid_check(1000.0)
	check(G.eraid != null and G.eraid.ids.size() >= 1, "on a quiet night the enemy sends raiders")
	check(G.ai.raidCool >= 1800, "the enemy waits long before raiding again")
	var raider = Game.by_id(G.eraid.ids[0])
	check(not R.enemy_raider_visible(raider), "raiders in the dark are unseen")
	# An undetected wire raid is only found in the morning.
	G.eraid.obj = "wire"
	var before: float = G.trenches[t].wire
	R.complete_enemy_raid(G.eraid)
	near(G.trenches[t].wire, maxf(0.0, before - 50), "they cut 50% from our wire")
	R.end_enemy_raid(G.eraid, "home")
	var record: Dictionary = G.nightWatch.records[-1]
	check(G.eraid == null and record.status == "Undetected raid" and record.morningPending, "nobody saw them come or go")
	check(raider.role == "line" and raider.t == G.F + 1, "the raiders are back in their trench")
	R.night_watch_dawn()
	check(record.visible and not record.morningPending, "the damage is reported at dawn")
	# Spotted raiders are driven off under a flare.
	var pool: Array = Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line")
	R.start_enemy_raid(pool.slice(0, 2), "snatch")
	G.eraid.pos = 0.7
	var morale: float = G.sides[0].morale
	R.spot_enemy_raid(G.eraid)
	check(G.flare != null and G.eraid.phase == "back", "a flare goes up and the raiders run")
	check(R.enemy_raider_visible(Game.by_id(G.eraid.ids[0])), "the raiders show in the light")
	R.end_enemy_raid(G.eraid, "home")
	check(G.nightWatch.records[-1].status == "Driven off" and G.sides[0].morale > morale, "driving them off steadies the garrison")
	# A snatch party takes a prisoner.
	pool = Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line")
	R.start_enemy_raid(pool.slice(0, 2), "snatch")
	var ours := Game.in_t(t, 0).size()
	R.complete_enemy_raid(G.eraid)
	check(Game.in_t(t, 0).size() == ours - 1 and G.fallen[-1].contains("prisoner"), "a sentry is taken prisoner")
	R.end_enemy_raid(G.eraid, "home")
	# A bomb raid destroys a machine gun after the grenade lands.
	pool = Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line")
	R.start_enemy_raid(pool.slice(0, 2), "bomb")
	R.complete_enemy_raid(G.eraid)
	check(G.eraid.bomb != null and not G.eraid.done, "an enemy raider throws a bomb")
	G.seconds += 2.0
	R.complete_enemy_raid(G.eraid)
	check(G.eraid.done and Game.combat.guns(t)[0].mgDestroyed, "the bomb destroys our machine gun")
	R.end_enemy_raid(G.eraid, "home")


func _test_recon() -> void:
	var G := _quiet_game()
	var R := Game.raids
	var scout: Dictionary = _raiders(1)[0]
	var rations: float = G.sides[0].rations
	check(R.plan_recon(scout), "a soldier is detailed for a night patrol")
	check(scout.role == "line" and G.reconPlan != null, "he stays on duty until the night watch")
	check(not R.plan_recon(_raiders(2)[1]), "only one patrol at a time")
	G.dayMinute = 19.5 * 60.0
	var front: int = G.F
	run_for(1.0)
	check(G.rotation != null and G.rotation.get("reconPlanId") != null, "a support rifleman walks up to relieve the front-line scout")
	var cover_id = G.reconPlan.coverId
	run_for(120.0, func(): return G.reconMission != null)
	check(Game.by_id(cover_id).t == front, "the relief holds the scout's front-line billet")
	check(scout.role == "recon" and scout.t == -1 and G.reconMission != null, "after dark he goes out")
	near(G.sides[0].rations, rations - 2, "two rations go with him", 0.3)
	check(G.reconMission.returnDay == G.dayCount + 1, "he is due back at first light")
	R.resolve_recon(0.05)
	check(G.reconMission == null and scout.role == "line" and scout.t >= 0, "he returns to the line")
	check(G.captainKnowledge.notes[-1].text.contains("Enemy strength") and G.captainKnowledge.notes[-1].text.contains("supplies"), "a full report covers strength and supplies")
	check(G.intel > G.seconds, "his report helps the guns")
	# A patrol that does not return.
	G.dayMinute = 23.0 * 60.0
	R.plan_recon(scout)
	run_for(120.0, func(): return G.reconMission != null)
	check(scout.role == "recon", "a second patrol leaves the same night")
	var losses: int = G.campaignLosses
	R.resolve_recon(0.95)
	check(not scout.alive and G.campaignLosses == losses + 1, "a lost scout is presumed killed or captured")
	# The patrol returns on its own at 06:00.
	var other: Dictionary = _raiders(1)[0]
	R.plan_recon(other)
	G.dayMinute = 1439.0
	run_for(300.0, func(): return G.reconMission == null)
	check(G.reconMission == null and G.dayMinute >= 360.0, "the patrol reports at first light")


func _test_buildup() -> void:
	var G := _quiet_game()
	var rate: float = Config.DIFFICULTY_LEVELS[G.difficulty].enemyRate
	# Far from the attack: nothing is being prepared.
	run_for(0.5)
	check(G.buildup == null, "no build-up while the next attack is far off")
	# Within the lead: the enemy begins to prepare, unseen.
	G.ai.timer = 6.0 + 400.0 * rate
	run_for(0.5)
	check(G.buildup != null and not G.buildup.known, "the enemy prepares within the lead, unseen")
	check(Game.buildup.marks().is_empty() and Game.buildup.expected_text() == "", "unscouted preparations show nothing")
	# A night patrol's look: known, with a window around the true hour.
	check(Game.buildup.learn("patrol"), "a patrol learns of the preparations")
	var due: float = G.dayCount * 1440.0 + G.dayMinute + Game.buildup.time_left() * Buildup.MINUTES
	check(G.buildup.from <= due + 10.0 and G.buildup.to >= due - 10.0, "the reported window holds the true hour")
	check(G.buildup.to - G.buildup.from <= Buildup.ERROR.patrol * 2.0 + 10.0, "a patrol's window is narrow")
	check(not Game.buildup.learn("post"), "a vaguer report does not widen the estimate")
	check(Game.buildup.expected_text().begins_with("ATTACK EXPECTED"), "the status line shows the expected hour")
	check(Game.buildup.marks().any(func(m): return m.kind == "assembly") and not Game.buildup.marks().any(func(m): return m.kind == "ladders"),
		"the assembly is marked; ladders are not up yet")
	check(Game.raids.current_reports().any(func(q): return "preparing an assault" in q.text), "the report enters the captain's intelligence")
	# Ladders go up over the last half.
	G.ai.timer = 6.0 + 200.0 * rate
	run_for(0.5)
	check(G.buildup.ladders and Game.buildup.marks().any(func(m): return m.kind == "ladders"), "ladders go up late in the build-up")
	# Shelling the assembly breaks it up and puts it back.
	var before: float = G.ai.timer
	var t1: int = G.F + 1
	Game.buildup.shell_landed(Game.trench_x_at(t1, 250.0), 250.0)
	check(is_equal_approx(G.ai.timer, before), "one shell is not enough to break up the assembly")
	Game.buildup.shell_landed(Game.trench_x_at(t1, 250.0) + 10.0, 250.0)
	check(G.ai.timer > before + 250.0 * rate and G.buildup.postponed == 1 and not G.buildup.ladders, "two shells in the assembly put the attack back")
	Game.buildup.shell_landed(Game.trench_x_at(G.F, 250.0), 250.0)
	Game.buildup.shell_landed(Game.trench_x_at(G.F, 250.0), 250.0)
	check(G.buildup.postponed == 1, "shells on our own line do not disrupt them")
	# Near the hour, a known attack brings stand-to at midday.
	G.dayMinute = 720.0
	G.ai.timer = 6.0 + 40.0 * rate
	run_for(0.5)
	check(G.standTo, "a scouted attack brings stand-to before it comes")
	# The warning lasts longer, and gas comes over with masks ready.
	G.buildup.gas = true
	G.wind = -1
	G.weather = "Clear"
	G.ai.timer = 6.5
	run_for(3.0, func(): return G.ai.phase == "warned")
	check(G.ai.phase == "warned" and G.ai.timer > (55.0 if G.trenches[G.F].op else 35.0) + 20.0, "a scouted attack gives a longer warning")
	check(G.shells.filter(func(sh): return sh.get("gas", false)).size() == 2, "the planned gas comes over before the assault")
	check(G.buildup.masks and Game.artillery.gas_protect(0) > 0.8 * G.sides[0].gasMasks / 100.0, "masks are readied on the warning")
	run_for(120.0, func(): return G.assault[1] != null)
	check(G.assault[1] != null and G.buildup != null and G.buildup.launched, "the assault goes in")
	check(G.standTo, "stand-to holds through a scouted assault")
	run_for(300.0, func(): return G.assault[1] == null)
	check(G.buildup == null, "the build-up ends with the assault")
	# Unscouted: no stand-to before it, no longer warning.
	G = _quiet_game()
	G.dayMinute = 720.0
	G.ai.timer = 6.0 + 30.0 * rate
	run_for(0.5)
	check(G.buildup != null and not G.buildup.known and not G.standTo, "an unscouted attack brings no early stand-to")
	G.ai.timer = 6.5
	run_for(3.0, func(): return G.ai.phase == "warned")
	check(G.ai.timer <= 55.0, "an unscouted attack keeps the short warning")


func _test_intelligence() -> void:
	var G := _quiet_game()
	var R := Game.raids
	check(R.report_preparations("Observation post") == null, "with no preparations nothing is reported")
	G.ai.phase = "warned"
	var report = R.report_preparations("Observation post", "Confirmed", "op:test")
	check(report != null and report.reliability == "Confirmed", "an assembly seen from the post is confirmed")
	check(R.report_preparations("Observation post", "Confirmed", "op:test") == report, "the same report is not repeated")
	G.ai.phase = "wait"
	G.ai.timer = 1000.0
	var rumour = R.report_preparations("Sentries: heavier shelling", "Rumour", "shell:test", true)
	check(rumour != null and rumour.reliability == "Rumour", "uncertain signs are only a rumour")
	check(R.forecasts().size() == 2, "the outlook covers the next two days")
	G.dayCount += 6
	check(R.current_reports().is_empty(), "reports go stale")
	R.intelligence({"source": "Friendly aerial observer", "reliability": "Probable", "text": "Movement seen.", "timing": "soon"})
	check(is_equal_approx(R.scatter_factor(), Raids.AIRCRAFT_SCATTER * Raids.SCOUTED_SCATTER), "aerial observation tightens our fire")


## Runs the clock to the next dawn (00:00 starts a new campaign day).
func _next_day() -> void:
	Game.G.dayMinute = 1439.9
	run_for(0.2)


func _test_weekly_orders() -> void:
	var G := _quiet_game()
	var C := Game.campaign
	var w: Dictionary = G.week
	check(w != null and w.objectives.size() >= 3, "battalion issues weekly orders")
	check(w.objectives[2].type == "capture" and w.objectives[2].target == 3, "the first week asks for the enemy front line")
	var men: int = G.men.filter(func(s): return s.alive and s.side == 0).size()
	C.on_result("repulse")
	check(w.objectives[1].status == "complete", "repulsing an assault meets the order")
	check(G.men.filter(func(s): return s.alive and s.side == 0).size() == men + 10, "ten soldiers are sent up as the reward")
	var victim: Dictionary = _raiders(1)[0]
	Game.combat.casualty(victim, 400, 260, "by a sniper")
	if victim.alive:
		victim.wounded = false
		victim.alive = true
		Game.combat.casualty(victim, 400, 260, "by a sniper")
	check(w.confirmedDeaths >= 1 or victim.alive, "a confirmed death counts against the weekly ceiling")
	var rations: float = G.sides[0].rations
	C.close_week()
	check(w.objectives[0].status == "complete" and G.sides[0].rations > rations, "few deaths earn the ration reward on Sunday")
	check(w.objectives[2].status == "failed", "an untaken trench misses its order")
	check(G.ordersTotal == w.objectives.size() and G.ordersDone >= 2, "the week's orders are counted")
	# New orders come with each turn in the line, and on no other day.
	G.dayCount = 11
	_next_day()
	check(G.week == w, "a Monday in the line brings no new orders")
	G.dayCount = 10
	_next_day()
	check(G.week.startDay == 11 and G.week != w, "a new turn in the line does")
	check(G.week.objectives[2].type != "hold" or G.week.objectives[2].days == 4, "a line is to be held for the four days")
	# Where there are no turns they come on Mondays, as they did.
	Game.new_game("sandbox", "line")
	w = Game.G.week
	Game.G.dayCount = 4
	_next_day()
	check(Game.G.week.startDay == 5 and Game.G.week != w, "in the sandbox new orders arrive on Monday")


func _test_battalion_orders() -> void:
	var G := _quiet_game()
	var C := Game.campaign
	var S := Game.standing
	check(is_equal_approx(S.value(), Standing.START), "standing with Battalion starts at 50")
	G.nextHQOrder = 0.0
	run_for(100.0, func(): return G.hqOrder != null)
	check(G.hqOrder != null and S.order() != null and S.order().status == "dispatched", "a battalion dispatch arrives by runner with an order")
	check(S.order().due > S.now(), "the order carries a deadline")
	C.acknowledge_order()
	check(G.hqOrder == null and S.order().status == "active", "acknowledging the order binds it")
	run_for(5.0)
	check(G.hqPending == false and S.order() != null, "no second dispatch while an order is in hand")
	# A raid order met.
	G.battalionOrder = null
	S.dispatch("raid").status = "active"
	var ammo: int = G.sides[0].ammo
	var before := S.value()
	C.on_raid_task()
	check(S.order() == null and G.sides[0].ammo == ammo + 3 and S.value() > before, "a raid order met earns standing and munitions")
	# A recon order met by a patrol's report.
	S.dispatch("recon").status = "active"
	S.on_observations()
	check(S.order() == null and G.ordersHistory[-1].status == "met", "observations meet a recon order")
	# An unanswered dispatch binds anyway, at a cost.
	S.dispatch("hold")
	var morale: float = G.sides[0].morale
	before = S.value()
	G.battalionOrder.ackBy = G.seconds
	run_for(0.1)
	check(S.order().status == "active" and S.value() < before and G.sides[0].morale < morale, "an unanswered order binds anyway and costs standing")
	# A hold order kept to its deadline.
	G.battalionOrder.due = S.now() + 1.0
	before = S.value()
	run_for(2.0)
	check(S.order() == null and S.value() > before, "holding the line to the deadline meets the order")
	# A capture order failed comes back harsher.
	S.dispatch("capture").status = "active"
	G.battalionOrder.due = S.now() + 1.0
	before = S.value()
	run_for(2.0)
	check(S.value() <= before + Standing.ORDERS.capture.loss + 0.01, "a failed attack order costs standing")
	check(S.order() != null and S.order().type == "capture" and S.order().renewed and S.order().due <= (G.dayCount + 1) * 1440.0 + 360.0,
		"a failed attack order is renewed, due sooner")
	G.battalionOrder.due = S.now() + 1.0
	run_for(2.0)
	check(S.order() == null, "a renewed order is not renewed again")
	# Protest: withdrawn or refused, never twice.
	var outcomes := {}
	for i in 30:
		G.battalionOrder = null
		G.standing = 50.0
		S.dispatch("capture")
		var r := S.protest()
		outcomes[r] = true
		if i == 0:
			check(S.protest() == "", "an order can be protested only once")
	check(outcomes.has("withdrawn") and outcomes.has("refused"), "a protest may be granted or refused")
	G.battalionOrder = null
	# Capturing the target meets a capture order at once.
	S.dispatch("capture").status = "active"
	var front: int = G.F
	G.F = S.order().target
	S.step(0.0)
	G.F = front
	check(S.order() == null and G.ordersHistory[-1].status == "met", "taking the trench meets the attack order")
	# At 0 the captain is relieved of command.
	G = _quiet_game()
	Game.standing.change(-60.0, "Test.")
	check(G.result != "" and not G.won and G.endTitle == "RELIEVED OF COMMAND", "standing at zero relieves the captain: the game is lost")


func _test_grade() -> void:
	var G := _quiet_game()
	var S := Game.standing
	check(G.calendarEvents.any(func(e): return e.type == "relief" and e.day == Billets.tour_end() + 1), "every game has a relief on the calendar")
	check(S.grade().title == "Satisfactory", "an even tour is satisfactory")
	G.standing = 85.0
	check(S.grade().title == "Mentioned in dispatches", "a high standing is mentioned in dispatches")
	G.standing = 35.0
	check(S.grade().title == "Censured" and S.grade().passed, "a poor tour is censured")
	G.standing = 60.0
	for i in 5:
		G.fallen.append("Pte. Test %d — killed in a test" % i)
	check(S.grade().title == "Censured", "heavy losses drag the grade down")
	G.fallen = []
	G.ordersHistory = [{"status": "failed"}, {"status": "failed"}, {"status": "failed"}]
	G.standing = 30.0
	check(not S.grade().passed and S.grade().title == "Removed from command", "failed orders and low standing fail the tour")
	G.ordersHistory = [{"status": "met"}, {"status": "met"}]
	check(S.grade().score > 30.0 + 9.0, "orders met raise the score")
	# Relief after the tour, in a classic game: graded.
	G.ordersHistory = []
	G.standing = 75.0
	Game.campaign.finish_tour()
	check(G.result != "" and G.won and G.verdict.passed and ("Battalion's verdict: %s" % G.verdict.title) in G.result,
		"relief ends a classic tour with Battalion's grade")
	G = _quiet_game()
	G.standing = 20.0
	Game.campaign.finish_tour()
	check(G.result != "" and not G.won and G.verdict.title == "Removed from command", "a failed tour is a defeat at relief")
	G = _quiet_game()
	S.change(-100.0, "")
	check(G.verdict.title == "Relieved of command" and Game.campaign.closing_article().title == "Company commander removed", "the closing report records the removal")


func _test_post() -> void:
	var G := _quiet_game()
	G.dayCount = 2
	_next_day()
	check(G.dayCount == 3 and G.mail.any(func(m): return " has " in m.text), "the post comes up every third day")
	Game.new_game("scripted", "line")
	G = Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.dayCount = 2
	_next_day()
	check(G.news.any(func(n): return "Jutland" in n.text), "the scripted tour posts the news of the day")


func _test_comforts() -> void:
	var G := _quiet_game()
	var C := Game.comforts
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var full: float = Game.command.ration_rate()
	C.set_scale("half")
	check(Game.command.ration_rate() < full * 0.6, "half rations use about half the food")
	for s in men:
		s.morale = 60.0
	C.dawn()
	check(men.all(func(s): return s.morale < 60.0), "half rations leave every man lower each morning")
	C.set_scale("rum")
	for s in men:
		s.morale = 60.0
		s.lastLetter = G.dayCount
	var rations: float = G.sides[0].rations
	C.dawn()
	check(men.all(func(s): return s.morale > 60.0) and G.sides[0].rations <= rations - Comforts.RUM_COST + 0.01, "a rum issue lifts every man and costs rations")
	# The hot meal at dusk.
	C.set_scale("full")
	for s in men:
		s.morale = 60.0
	G.lastMealDay = 0
	G.dayMinute = Comforts.MEAL_MINUTE + 1.0
	C.step()
	check(men.filter(func(s): return s.t >= 0).all(func(s): return s.morale > 60.0), "the hot meal at dusk cheers the men it reaches")
	var before: Array = men.map(func(s): return s.morale)
	C.step()
	check(men.map(func(s): return s.morale) == before, "one hot meal a day")
	# Letters: good news lifts a man, bad news hits him.
	Game.rng.seed = 7
	for s in men:
		s.morale = 60.0
	C.post()
	var lifted: Array = men.filter(func(s): return s.get("lastLetter", -1) == G.dayCount and s.morale > 60.0)
	check(not lifted.is_empty(), "letters from home lift the men who get them")
	var bad := false
	for i in 30:
		for s in men:
			s.morale = 60.0
		C.post()
		if men.any(func(s): return s.morale < 60.0 and Comforts.BAD_LETTERS.has(s.get("letter", ""))):
			bad = true
			break
	check(bad, "now and then the post brings bad news")
	# No word from home for over a week.
	for s in men:
		s.morale = 60.0
		s.lastLetter = G.dayCount - Comforts.NO_WORD_DAYS
	C.no_word_dawn()
	check(men.all(func(s): return s.morale < 60.0), "no word from home in over a week lowers a man")


func _test_scripted_tour() -> void:
	Game.new_game("scripted", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	var C := Game.campaign
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextEvent = 100000.0
	G.nextHQOrder = 100000.0
	check(G.tour != null and G.tour.chapter == 0, "the tour opens with its first orders")
	check(G.calendarEvents.any(func(e): return e.type == "relief" and e.day == 25), "the last relief is on the calendar for 25 June")
	check(C.goal_met(0, 0) and C.goal_met(0, 1), "holding the front with steady morale meets the first goals")
	G.dayCount = 10
	_next_day()
	check(G.tour.chapter == 1 and G.tour.reviews[0].outcome == "Complete", "the first period is reviewed and the next begins")
	check(G.calendarEvents.any(func(e): return e.type in ["ammunition", "arrival"] and e.day == 12) and "stores wagon" in G.tour.reviews[0].followUp, "a complete review earns a stores wagon")
	check(G.companyEvents.operations.any(func(op): return op.kind == "enemy" and op.status == "active"), "the enemy push begins on day 11")
	check(is_equal_approx(C.regional_pressure(), 1.6), "the enemy push raises regional pressure")
	C.on_result("repulse")
	check(G.tour.enemyRepelled == 1, "repulses during the push are counted")
	G.dayCount = 12
	_next_day()
	check(G.companyEvents.operations.any(func(op): return op.kind == "friendly" and op.status == "active"), "the battalion offensive begins on day 13")
	check(G.calendarEvents.filter(func(e): return e.type == "assaultOrder").size() == 2, "both assault orders are dated")
	C.on_assault_launched()
	check(G.tour.offensiveDays == 1, "an assault on day 13 meets that day's order")
	_next_day()
	check(G.companyEvents.operations.any(func(op): return op.kind == "friendly" and op.status == "active"), "the offensive continues after a day with an assault")
	_next_day()
	check(Game.billets.resting() and G.companyEvents.operations.any(func(op): return op.kind == "friendly" and op.status == "failed"), "a missed day fails the offensive")


func _test_conversations() -> void:
	Game.new_game("scripted", "line")
	var G := Game.G
	var C := Game.campaign
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	var s: Dictionary = _raiders(1)[0]
	var scene = C.add_scene("letter", s)
	check(C.unread() == 1 and scene.name == Game.combat.label(s), "a soldier brings a matter to the captain")
	C.resolve_scene(scene, 0)
	check(scene.status == "answered" and s.role == "tourRest", "a writing detail takes him off duty")
	check(G.mail[0].text.contains("wrote to his sister"), "his letter goes into the post")
	s.fat = 30.0
	run_for(101.0, func(): return s.role != "tourRest")
	check(s.role == "line" and s.fat < 30.0, "he returns to his section rested")
	var cook = C.add_scene("cook")
	check(cook.name == "Pte. George Nash", "staff speak in their own names")
	C.resolve_scene(cook, 1)
	check(cook.status == "answered" and C.unread() == 0, "the answer is recorded")
	G.dayMinute = 600.0
	G.dayCount = 3
	G.tour.lastPulse = -100.0
	for i in 40:
		G.tour.lastPulse = -100.0
		C.tour_step()
		if G.tour.scenes.size() > 2:
			break
	check(G.tour.scenes.size() > 2, "conversations come up during the day")


func _test_company_events() -> void:
	var G := _quiet_game()
	var C := Game.campaign
	check(C.start_rats(), "rats get into the stores")
	var rations: float = G.sides[0].rations
	run_for(10.0)
	check(G.sides[0].rations < rations, "the rats spoil food")
	var ammo: int = G.sides[0].ammo
	C.order_rat_hunt()
	check(G.sides[0].ammo == ammo - 2, "a rat hunt costs two work munitions")
	run_for(125.0, func(): return not C.rats_active())
	check(not C.rats_active(), "the hunt clears the stores")
	# The scripted rain week and the flooded connection.
	Game.new_game("scripted", "line")
	G = Game.G
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextHQOrder = 100000.0
	G.dayCount = 20
	G.tour.chapter = 3
	_next_day()
	check(G.weather == "Heavy rain", "the rain week begins on day 21")
	_next_day()
	check(G.links[0].routes.bottom.hp <= 25.0 and G.tour.rainDamageApplied, "the rear connection floods on day 22")
	G.links[0].routes.bottom.hp = 80.0
	run_for(0.5)
	check(G.tour.rainRouteRepaired and C.goal_met(3, 1), "repairing it meets the rain-week goal")


func _test_relief_and_closing() -> void:
	Game.new_game("scripted", "line")
	var G := Game.G
	var C := Game.campaign
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	G.nextHQOrder = 100000.0
	var s: Dictionary = _raiders(1)[0]
	s.wounded = true
	Game.combat.casualty(s, 400, 260, "by shellfire")
	check(not s.alive and G.serviceRecord.losses.size() == 1, "a death is entered in the service record")
	G.fallen.append("Pte. A. Test — missing, believed taken prisoner in an enemy raid")
	G.tour.chapter = 4
	G.dayCount = 24
	_next_day()
	run_for(0.5)
	check(G.result != "" and G.endTitle == "RELIEVED", "the company is relieved after its last turn")
	check(G.tour.reviews.any(func(r): return r.index == 4), "the handover is reviewed")
	var facts = C.closing_facts()
	check(facts.dead.size() == 1 and facts.missing.size() == 1, "the roll separates the dead from the missing")
	check(C.closing_article().title == "The line holds. The company is relieved.", "the newspaper reports the relief")
	check(C.closing_stats().size() >= 5, "the service record covers the tour")


func _test_saves() -> void:
	var C := Game.campaign
	C.save_path = "user://test-save.tmp"
	var G := _quiet_game()
	G.dayCount = 4
	var first: Dictionary = _raiders(1)[0]
	first.fat = 42.0
	var men: int = G.men.size()
	check(C.save_game().contains("saved"), "the game saves")
	Game.new_game("classic", "line")
	check(Game.G.dayCount == 1, "a new battle replaces it")
	check(C.load_game().begins_with("Resumed"), "the save loads")
	check(Game.G.dayCount == 4 and Game.G.men.size() == men, "the day and the company come back")
	var back = Game.by_id(first.id)
	check(back != null and is_equal_approx(back.fat, 42.0), "each man comes back as he was")
	run_for(5.0)
	check(Game.G.result == "", "the loaded battle runs")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(C.save_path))
	C.save_path = "user://mud-and-wire.save"


func _test_settings() -> void:
	UserSettings.path = "user://test-settings.tmp"
	UserSettings.ensure_loaded()
	UserSettings.reset_keys()
	check(UserSettings.action_for(KEY_TAB) == "journal" and UserSettings.action_for(KEY_C) == "calendar" \
			and UserSettings.action_for(KEY_R) == "works" and UserSettings.action_for(KEY_T) == "watch" \
			and UserSettings.action_for(KEY_D) == "deployment" and UserSettings.action_for(KEY_SPACE) == "raidGround", "default keys match the original")
	UserSettings.set_binding("journal", KEY_C)
	check(UserSettings.action_for(KEY_C) == "journal" and UserSettings.action_for(KEY_TAB) == "calendar", "rebinding a used key swaps the two")
	check(UserSettings.set_binding("pause", KEY_ESCAPE) != "", "Escape cannot be rebound")
	UserSettings.reset_keys()
	UserSettings.colour_mode = "deuteranopia"
	check(UserSettings.ally_colour() != UserSettings.COLOUR_MODES.off.ally, "colour accessibility changes the flags")
	UserSettings.colour_mode = "off"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	UserSettings.path = "user://settings.cfg"


## The eight lessons: calm until one asks for a fight, fair, and fresh again after a defeat.
func _test_training() -> void:
	var root := Control.new()
	root.theme = UiTheme.build()
	root.size = Vector2(1280, 800)
	add_child(root)
	var hud := Hud.new()
	root.add_child(hud)
	var t := hud.tutorial
	t._place = {}
	t.start()
	check(t.LESSONS.size() == 8 and Game.G.tutorial and not Game.is_night(), "the training has eight lessons and begins in daylight")
	check(Game.campaign.save_game() == "The training is not saved.", "the training never takes the place of the saved game")
	# Left alone for half an hour, nothing happens to anyone.
	t.go(1)
	var men: int = Game.G.men.filter(func(s): return s.alive and s.side == 0 and not s.wounded).size()
	for i in 3600:
		Game.tick(0.5)
		t.observe(hud)
	check(Game.G.men.filter(func(s): return s.alive and s.side == 0 and not s.wounded).size() == men and Game.G.result == "" \
		and not Game.campaign.rats_active() and Game.G.assault[1] == null, "nobody is hurt in training left alone")
	check(not t._learnt, "a lesson is not learnt by waiting")
	Game.select_trench(1)
	t.observe(hud)
	check(t._learnt, "taking several men finishes the second lesson")
	t.go(3)
	Game.select_trench(2)
	t.observe(hud)
	check(t._goal.text.begins_with("Choose Rotate"), "the next thing to do is said")
	t.go(6)
	t.observe(hud)
	check(Game.is_night() and Game.G.trenches[2].wire < 100.0, "the night lesson is held at night, with wire to mend")
	# The attack: with the gun crewed the line is usually held; lost, it starts again.
	var held := 0
	for round in 6:
		t._fresh()
		t.go(5)
		Game.select_trench(2)
		Game.gun_crews.crew_nearest(Game.selected_men())
		for i in 1200:
			Game.tick(0.25)
			t.observe(hud)
			if t._learnt or not t._seen.has("enemy"):
				break
		held += int(t._learnt)
	check(held >= 4, "the practice attack can be held (%d of 6)" % held)
	t.go(5)
	Game.select_trench(2)
	Game.gun_crews.crew_nearest(Game.selected_men())
	t.observe(hud)
	t._seen.came = true
	Game.combat.capture(1, {"to": 2, "ids": []}, [])
	t.observe(hud)
	check(Game.G.F == 2 and t.step == 5 and not t._learnt and not t._seen.has("came"), "a lost trench begins the lesson again with a fresh company")
	var won := 0
	for round in 6:
		t._fresh()
		t.go(7)
		t.observe(hud)
		Game.select_trench(2)
		Game.combat.order_attack()
		for i in 1600:
			Game.tick(0.25)
			t.observe(hud)
			if t._learnt or (i > 200 and Game.G.assault[0] == null and not Game.G.attackPending):
				break
		won += int(t._learnt)
	check(won >= 4, "the practice assault can be won (%d of 6)" % won)
	t.go(8)
	t.observe(hud)
	check(t.over() and t._content.get_child_count() > 3, "the end says how the war is won and lost")
	t._leaving = true
	t.observe(hud)
	check(t._button("Main menu", t) != null and t._button("Begin a campaign", t) != null and t._button("Stay", t) != null, "leaving asks where to")
	t.stop()
	root.queue_free()
	await get_tree().process_frame


## Each first-time note comes when its thing happens, and once.
func _test_field_tips() -> void:
	UserSettings.path = "user://test-tips.tmp"
	UserSettings.tips = true
	UserSettings.tips_seen = {}
	var G := _quiet_game()
	G.hqOrder = null
	for tip in FieldTips.TIPS:
		if not tip.id in ["tired"]:
			check(not FieldTips.happens(tip.id), "no cause for the note on %s at the start" % tip.id)
	G.fog = 0.8
	G.men.filter(func(s): return s.side == 0)[0].wounded = true
	check(FieldTips.due() == "wounded", "the more urgent note comes first")
	var tips := FieldTips.new()
	add_child(tips)
	tips.refresh(FieldTips.GAP + 1.0, true)
	check(tips.shown == "wounded" and tips.visible and UserSettings.tips_seen.has("wounded"), "a note comes the first time its thing happens")
	tips.put_away()
	tips.refresh(1.0, true)
	check(tips.shown == "", "the next one waits a little")
	tips.refresh(FieldTips.GAP, true)
	check(tips.shown == "fog", "and no note comes twice")
	UserSettings.tips = false
	tips.refresh(0.1, true)
	check(tips.shown == "" and not tips.visible, "turned off, they stay away")
	tips.queue_free()
	UserSettings.tips = true
	UserSettings.tips_seen = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	UserSettings.path = "user://settings.cfg"


func _test_ration_ledger() -> void:
	var G := _quiet_game()
	var C := Game.command
	var opening: float = G.sides[0].rations
	C.ration_change(-2.0, "Trench work: Repair parapet")
	C.ration_change(5.0, "Supply delivery")
	var day := C.ledger_day()
	check(is_equal_approx(day.opening, opening), "the ledger opens the day with the stores on hand")
	check(is_equal_approx(day.sources["Supply delivery"], 5.0) and is_equal_approx(day.sources["Trench work: Repair parapet"], -2.0), "each change is entered under its source")
	check(is_equal_approx(day.closing, G.sides[0].rations), "the ledger closes on the stores on hand")
	G.sides[0].rations = 1.0
	check(is_equal_approx(C.ration_change(-3.0, "Rat spoilage"), -1.0) and is_equal_approx(day.sources["Rat spoilage"], -1.0), "the ledger records only what was actually lost")
	G.sides[0].rations = 10.0
	run_for(30.0)
	check(day.sources.has("Meals and daily consumption"), "meals are entered as the company eats")
	G.dayMinute = 1439.9
	run_for(0.2)
	check(G.rationLedger.size() == 2 and G.rationLedger[1].day == 2, "a new day opens a new ledger entry")


func _test_guides() -> void:
	_quiet_game()
	var journal := JournalPanel.new()
	add_child(journal)
	for page in ["morale", "rations"]:
		journal.guide = page
		journal.open("guides")
		var text := ""
		for child in journal._body.get_children():
			if child is Label:
				text += child.text + "\n"
		if page == "morale":
			check("live trench breakdown" in text.to_lower(), "the morale guide shows the live trench breakdown")
			check("front line" in text.to_lower() and "points per 60 s" in text, "each trench shows its morale rate")
		else:
			check("DAILY RATION LEDGER" in text.to_upper() and "Opening" in text, "the rations guide shows the daily ledger")
			check("quiet days" in text, "the rations guide forecasts the stores")
	journal.queue_free()
	Game.held = false


func _test_trench_life() -> void:
	var G := _quiet_game()
	var L := Game.life
	var smoked := false
	var walked := false
	for i in 600:
		Game.tick(0.25)
		for s in G.men:
			if s.side == 0 and L.visible_idle(s) != null:
				smoked = true
			if s.has("localWalk"):
				walked = true
		if smoked and walked:
			break
	check(smoked, "men off watch light a cigarette in a quiet trench")
	check(walked, "men walk to another place along the trench")
	var walker = null
	for s in G.men:
		if s.has("localWalk"):
			walker = s
	if walker != null:
		var target: Dictionary = walker.walkTarget.duplicate()
		var p := Game.pos_of(walker)
		check(p.walk, "a strolling man is drawn walking")
		run_for(walker.localWalk.dur + 1.0)
		check(not walker.has("localWalk") and is_equal_approx(walker.fixedSpot.y, target.y), "he settles in his new place")
	var smoker: Dictionary = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")[0]
	G.standTo = false
	L.set_idle(smoker, "smoke", 30.0)
	check(L.visible_idle(smoker) != null, "a man can be having a smoke")
	G.attackPending = true
	check(L.visible_idle(smoker) == null, "danger puts the cigarette out")
	G.attackPending = false
	Game.set_selection([smoker.id])
	check(L.danger(smoker), "a selected man stays at his post")
	Game.set_selection([])


func _test_remarks() -> void:
	var G := _quiet_game()
	var R := CompanyRemarks.new()
	var s: Dictionary = Game.in_t(G.F, 0).filter(func(x): return x.role == "line")[0]
	s.morale = 90.0
	Game.set_selection([s.id])
	R.choose(CompanyRemarks.target("soldier", s.id), 10000)
	check(R.note != null and R.note.mood == CompanyRemarks.MOODS[CompanyRemarks.band(Game.soldier_morale(s))], "the first man picked out always answers, in keeping with his morale")
	check(R.text().contains(Game.combat.label(s)), "the remark names the speaker")
	var line: String = R.note.line
	R.choose(CompanyRemarks.target("soldier", s.id), 11000)
	check(R.note.line == line, "a second click within the cooldown changes nothing")
	Game.select_trench(1)
	check(R.text() == "", "the remark goes when the selection changes")
	R.choose(CompanyRemarks.target("trench", 1), 30000)
	check(R.note == null or (R.note.speaker == "From the " + Game.tn(1) and R.text() != ""), "a trench answers through its men")
	check(CompanyRemarks.band(20) == "low" and CompanyRemarks.band(50) == "steady" and CompanyRemarks.band(80) == "high", "morale bands follow the original")
	Game.set_selection([])


func _test_radio() -> void:
	var G := _quiet_game()
	var clip := Sound.wireless_clip(Sound.MORSE[0])
	check(clip.get_length() > 1.0 and clip.get_length() < 4.0, "the wireless renders a Morse group")
	check(ResourceLoader.exists(Sound.RADIO_SONG) and load(Sound.RADIO_SONG).get_length() > 170.0, "the radio song is bundled")
	Sound.radio_due(0.0)
	var heard := ""
	var t := 0.0
	while heard == "" and t < 200.0:
		heard = Sound.radio_due(1.0)
		t += 1.0
	check(heard != "" and t >= 24.0 and t <= 70.0, "the set is heard within a minute or so of quiet")
	G.attackPending = true
	var during := ""
	for i in 300:
		during += Sound.radio_due(1.0)
	check(during == "", "the set stays quiet during an assault")
	G.attackPending = false


func _test_parity_additions() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	# 1. Hospital gas-mask servicing
	G.sides[0].gasMasks = 60.0
	var ammo_before: int = G.sides[0].ammo
	check(Game.command.order_mask_service(), "hospital mask service can be ordered when masks are degraded")
	check(G.sides[0].ammo == ammo_before - 2, "mask service spends two work munitions")
	check(Game.command.mask_service_blocker() != "", "mask service enters cooldown after ordering")
	G.ai.timer = 100000.0
	G.nextShell = 100000.0
	run_for(92.0)
	near(G.sides[0].gasMasks, 95.0, "mask service restores 35% after 90 seconds")

	# 2. Assault crossing forecast
	var front: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
	var fc: Dictionary = Game.combat.forecast(front)
	check(fc.rating in ["FAVOURABLE", "UNCERTAIN", "POOR"], "assault forecast returns a rating")
	check("have rifle rounds" in fc.why and "visible wire remains at" in fc.why, "assault forecast includes ammo and wire notes")
	G.smoke.append({"x": (Config.XS[G.F] + Config.XS[G.F + 1]) * 0.5, "y": 260.0, "r": 90.0, "age": 0.0, "max": 60.0})
	G.mud = 60.0
	var fc2: Dictionary = Game.combat.forecast(front)
	check("smoke screens the crossing" in fc2.why and "mud slows the crossing" in fc2.why, "assault forecast reflects smoke and mud")

	# 3. Calendar month paging date math
	var d1 := Command.ymd_from_day(1)
	var d0 := Command.ymd_from_day(0)
	var d31 := Command.ymd_from_day(31)
	check(d1.year == 1916 and d1.month == 5 and d1.day == 1, "day 1 is 1 June 1916")
	check(d0.year == 1916 and d0.month == 4 and d0.day == 31, "day 0 is 31 May 1916")
	check(d31.year == 1916 and d31.month == 6 and d31.day == 1, "day 31 is 1 July 1916")
	check(Command.day_from_ymd(1916, 4, 29) == -2, "29 May 1916 maps to day -2")
	check(Command.date_text(-2) == "Monday 29 May", "negative campaign days format cleanly for calendar paging")

	# 4. Trench HUD status data
	G.trenches[2].supp = 5.0
	G.trenches[2].op = true
	G.trenches[2].project = {"type": "repair"}
	var hud_own := Battlefield.trench_hud_data(2)
	check(hud_own.status == "PINNED" and hud_own.works and hud_own.op, "trench HUD reports PINNED, WORKS and OP on a friendly trench")
	G.trenches[2].supp = 0.0
	G.trenches[2].consol = 42.0
	check(Battlefield.trench_hud_data(2).status == "DIGGING IN 42%", "trench HUD reports consolidation progress")
	G.trenches[3].raidWireKnown = true
	G.trenches[3].raidGunKnown = true
	G.trenches[3].mgJam = G.seconds + 30.0
	var hud_enemy := Battlefield.trench_hud_data(3)
	check(hud_enemy.raids.any(func(s): return s.begins_with("WIRE ")) and hud_enemy.raids.any(func(s): return s.begins_with("MG SILENCED ")),
		"trench HUD reports raid wire and silenced MG findings")



## A browser has no system fonts to borrow from: every character the interface
## writes must be in the bundled fonts.
func _test_glyphs() -> void:
	var missing := ""
	for path in _scripts("res://scripts"):
		for ch in FileAccess.get_file_as_string(path):
			var code := ch.unicode_at(0)
			if code <= 126 or ch in missing:
				continue
			for font in UiTheme.all_fonts():
				var ok: bool = font.has_char(code)
				for fallback in font.fallbacks:
					ok = ok or fallback.has_char(code)
				if not ok:
					missing += ch
					break
	check(missing == "", "every character in the interface is in the bundled fonts" + ("" if missing == "" else " (missing: %s)" % missing))


## The camp's men go through all five of their tasks, and a shot from the
## battery sends the gunners to fetch and ram a new shell.
func _test_camp_crew() -> void:
	Game.new_game("classic", "line")
	var crew := CampCrew.new()
	add_child(crew)
	crew.set_process(false)
	check(crew.men.size() == 4 and crew.men.all(func(m): return m.tasks.size() == 5), "four camp men with five tasks each")
	for i in 1600:
		crew.step(0.5)
	check(crew.men.all(func(m): return m.done.size() == 5), "every camp man has done all five of his tasks")
	# Walking the camp, no one crosses a tent; only a man going in reaches the door.
	var over := 0
	for m in crew.men:
		for task in m.tasks:
			var at: Vector2 = m.home
			for s in m.tasks[task] + [{"to": m.home}]:
				if not s.has("to"):
					continue
				var path: Array = CampCrew._route(at, s.to) + [s.to]
				for q in path:
					for centre in [RearArea.OFFICERS, RearArea.HOSPITAL]:
						var box := Rect2(centre - CampCrew.TENT_HALF, CampCrew.TENT_HALF * 2.0).grow(-0.5)
						for i in range(1, 20):
							var p: Vector2 = at.lerp(q, i / 20.0)
							if box.has_point(p) and absf(p.x - centre.x - CampCrew.DOOR.x) > 1.0:
								over += 1
					at = q
	check(over == 0, "the camp men walk round the tents and go in by the door (%d steps over a tent)" % over)
	Game.G.sides[0].gunReload = 20.0
	crew.step(0.1)
	var gunners: Array = crew.men.filter(func(m): return m.role.begins_with("gunner"))
	check(gunners.all(func(m): return m.steps[-1].get("time", 0.0) == 4.0), "an order to fire has the gunners lay the guns")
	# The shell leaves by the end of a barrel, the way it points, the guns in turn.
	var ordnance := OrdnanceEffects.new()
	ordnance.ground = func(_p): return 0.0
	ordnance.top_view = false
	ordnance.fire_gun = crew.fire
	add_child(ordnance)
	ordnance.set_process(false)
	for gun: Vector2 in [CampCrew.GUN_A, CampCrew.GUN_B]:
		var shell := {"x": -42.0, "y": 274.0, "ox": -42.0, "oy": 274.0, "tx": 700.0, "ty": 150.0, "flight": 1.4, "elapsed": 0.0, "arc": 48.0, "side": 0}
		Game.G.shells = [shell]
		ordnance._track_new()
		ordnance._draw_shells()
		var drawn: MeshInstance3D = ordnance._pools["shell"][0]
		var start := drawn.position
		shell.elapsed = 0.02
		ordnance._draw_shells()
		var view := GroundStyle.facing()
		var way := drawn.position - start
		check(start.distance_to(crew.muzzle(gun)) < 0.001, "a shell leaves from the mouth of the gun")
		check(absf(way.dot(view.y) / way.dot(view.x) - CampCrew.BARREL.y / CampCrew.BARREL.x) < 0.05, "it flies the way the barrel points")
		shell.elapsed = 1.4
		ordnance._draw_shells()
		check(drawn.position.distance_to(TrenchTerrain.world(700.0, 150.0, 0.2)) < 0.001, "and comes down where it strikes")
	Game.G.shells = []
	ordnance.queue_free()
	check(gunners.all(func(m): return m.steps[0].get("pose", "") == "gunner" and m.order[0] == "fetch a shell"), "a shot sends the gunners to duck, then fetch a shell")
	crew.queue_free()


## The cannon's aim mark lasts only until its shell has landed.
func _test_cannon_mark() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	G.running = true
	Game.artillery.cannon_at(Config.XS[3] - 10.0, 250.0, "he")
	check(G.lastArtilleryTarget != null, "firing the cannon marks its aim point")
	var landed := false
	for i in 120:
		run_for(0.25)
		if G.blasts.any(func(b): return b.side == 0):
			landed = true
			break
	check(landed and G.lastArtilleryTarget == null, "the aim mark is gone once the shell has landed")


## The wheel zooms toward the pointer: the ground under it stays under it.
func _test_zoom_at_pointer() -> void:
	var rig := CameraRig.new()
	add_child(rig)
	var size := get_viewport().get_visible_rect().size
	var point := size * Vector2(0.8, 0.3)
	var before := rig.screen_to_map(point)
	rig.zoom_at(point, 0.5)
	var after := rig.screen_to_map(point)
	check(rig.zoom < 1.0 and before.distance_to(after) < 0.5, "zooming in keeps the ground under the pointer (moved %.2f)" % before.distance_to(after))
	# Sliding at one scale it moves by whole screen pixels, so nothing shimmers.
	var pixel: float = rig.camera.size / get_window().size.y
	rig.look(rig.focus, rig.zoom)
	var eye: Vector3 = rig.camera.global_position
	var whole := true
	for i in 7:
		rig.look(rig.focus + Vector3(0.37, 0.0, 0.23) * pixel, rig.zoom)
		var gone: Vector3 = (rig.camera.global_position - eye) / pixel
		for axis: Vector3 in [rig.camera.global_transform.basis.x, rig.camera.global_transform.basis.y]:
			whole = whole and absf(gone.dot(axis) - roundf(gone.dot(axis))) < 0.02
	check(whole and rig.camera.global_position != eye, "the view slides by whole screen pixels")
	# However far the ground is dragged, it fills the picture to the corners.
	# (Give or take one of the window's pixels, by which the view moves.)
	var room := TrenchTerrain.REGION.grow(rig.map_size().y / get_window().size.y * 1.5)
	var full := true
	var kept := true
	for zoom in [CameraRig.ZOOM_MIN, 0.6, CameraRig.ZOOM_MAX]:
		for way in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			rig.look(TrenchTerrain.world(425.0, 260.0), zoom)
			rig.pan(way * 9000.0)
			kept = kept and CameraRig.ROAM.grow(0.5).has_point(TrenchTerrain.map_point(rig.focus))
			for corner in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
				full = full and room.has_point(rig.screen_to_map(size * corner))
	check(full, "the end of the ground never comes into the picture")
	check(kept, "nor does the view leave the field")
	for i in 40:
		rig.zoom_at(point, 1.3)
	check(is_equal_approx(rig.zoom, CameraRig.ZOOM_MAX), "it draws back no further than the whole field")
	# Let go in the middle of a drag, the view runs on and comes to rest.
	rig.look(TrenchTerrain.world(425.0, 260.0), 0.5)
	rig.hold()
	for i in 5:
		rig.drag(Vector2(-12, 0))
		rig._process(0.016)
	var at_release := TrenchTerrain.map_point(rig.focus).x
	rig.let_go()
	for i in 120:
		rig._process(0.016)
	var at_rest := TrenchTerrain.map_point(rig.focus).x
	rig._process(0.016)
	check(at_release > 430.0 and at_rest > at_release + 1.0 and TrenchTerrain.map_point(rig.focus).x == at_rest, "dragged, the view follows the hand, runs on and rests (%.0f, %.0f)" % [at_release, at_rest])
	rig.recenter()
	for i in 40:
		rig._process(0.02)
	var c := CameraRig.FIELD.get_center()
	check(not rig.recentering() and is_equal_approx(rig.zoom, 1.0) and rig.focus.distance_to(TrenchTerrain.world(c.x, c.y)) < 0.01,
		"recentering returns to the whole field at normal scale")
	check(UserSettings.CONTROLS.has("recenter") and UserSettings.key_label("recenter") != "", "recenter has a key binding")
	rig.queue_free()


## An enemy rifleman firing from cover rises over his parapet, fires and
## sinks back down, rather than popping in and out.
func _test_enemy_peek() -> void:
	Game.new_game("classic", "line")
	var G := Game.G
	var s: Dictionary = G.men.filter(func(m): return m.side == 1 and m.role == "line")[0]
	G.seconds = 100.0
	s.visionFiredAt = 100.0
	G.rifleNext = [-1, -1]
	var levels := []
	for i in 41:
		G.seconds = 100.0 + i * 0.25
		levels.append(Battlefield.watch_level(s))
	check(levels[0] == 1.0 and levels[-1] == 0.0 and _gradual(levels, 0.12), "after his shot an enemy rifleman is lost to view little by little")
	G.rifleNext = [-1, s.id]
	s.aimAt = 200.0
	levels.clear()
	for i in 21:
		G.seconds = 197.5 + i * 0.125
		levels.append(Battlefield.watch_level(s))
	check(levels[0] == 0.0 and levels[-1] > 0.95 and _gradual(levels, 0.12), "he comes into view little by little before it")
	# However sudden the sighting, the picture eases to it.
	var shown := 0.0
	var frames := []
	for i in 90:
		shown = Battlefield.faded(shown, 1.0, 1.0 / 60.0)
		frames.append(shown)
	for i in 150:
		shown = Battlefield.faded(shown, 0.0, 1.0 / 60.0)
		frames.append(shown)
	check(frames[89] == 1.0 and frames[-1] == 0.0 and _gradual(frames, 0.02), "a man spotted or lost fades over many frames, never in one")
	# Far off he is a faint shape, and plainer the nearer he comes.
	levels.clear()
	for d in range(360, 0, -10):
		levels.append(SoldierVision.clear_at({"distance": float(d), "reach": 360.0}))
	check(is_equal_approx(levels[0], SoldierVision.FAINT) and levels[-1] == 1.0 and _gradual(levels, 0.12), "an attacker grows plainer as he comes nearer")


## No two neighbours in the run further apart than `step`.
func _gradual(levels: Array, step: float) -> bool:
	for i in range(1, levels.size()):
		if absf(float(levels[i]) - float(levels[i - 1])) > step:
			return false
	return true


func _scripts(dir: String) -> Array:
	var out := []
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(sub)))
	return out


## A man who is hit stays where he is, and from there walks, crawls or is
## carried: no wounded man or bearer ever jumps from one place to another.
## Shells that land in the works break them open: the walls fall to a bowl,
## earth lies on the floor, and a cut connection is choked until repaired.
func _test_broken_works() -> void:
	var G := _quiet_game()
	TrenchTerrain.build_relief(Game.central_sap_built())
	TrenchTerrain.find_breaches()
	check(TrenchTerrain.breaches.is_empty(), "the works start whole")
	var x := Game.trench_x_at(1, 230.0)
	var wall: Vector2 = TrenchTerrain.across(1, 230.0, 15.0).p
	var floor_before := TrenchTerrain.relief_at(Vector2(x, 230.0))
	var wall_before := TrenchTerrain.relief_at(wall)
	Game.artillery.add_crater(x, 230.0)
	# Always the same hole: its ragged edge is a matter of chance.
	G.craters.back().merge({"radius": 22.0, "seed": 0}, true)
	TrenchTerrain.find_breaches()
	check(TrenchTerrain.breaches.size() == 1, "a shell in a trench breaks it open")
	check(TrenchTerrain.relief_at(Vector2(x, 230.0)) > floor_before + 1.0, "its earth lies on the floor")
	check(TrenchTerrain.relief_at(wall) < wall_before - 1.0, "the wall is blown down (%.1f to %.1f)" % [wall_before, TrenchTerrain.relief_at(wall)])
	Game.artillery.add_crater(500.0, 260.0)
	TrenchTerrain.find_breaches()
	check(TrenchTerrain.breaches.size() == 1, "a shell in the open leaves an ordinary hole")
	var site: Dictionary = MapArt.damage_sites(1)[0]
	var middle := Vector2(site.x, site.y)
	var whole := TrenchTerrain.relief_at(middle)
	Game.artillery.damage_route(1, site.kind, 100.0)
	Game.artillery.add_crater(middle.x, middle.y)
	TrenchTerrain.find_breaches()
	check(TrenchTerrain.relief_at(middle) > whole + 5.0, "a cut connection is choked with earth")
	G.links[1].routes[site.kind].hp = 100.0
	TrenchTerrain.find_breaches()
	check(is_equal_approx(TrenchTerrain.relief_at(middle), whole), "repaired, it is clear again")
	G.craters.clear()
	TrenchTerrain.find_breaches()


## Men sent to repair a trench walk to its shell holes and fill them one after
## the other; a repaired connection loses its holes too.
func _test_fill_holes() -> void:
	var G := _quiet_game()
	var D := Game.duties
	G.craters.clear()
	for y in [150.0, 300.0]:
		Game.artillery.add_crater(Game.trench_x_at(1, y), y)
	Game.artillery.add_crater(500.0, 260.0)
	check(D.holes_in(1).size() == 2 and D.holes_in(2).is_empty(), "the holes belong to the trench they broke")
	check(D.work_block("repair", 1) != "Already serviceable", "a holed trench can be repaired though its parapet stands")
	var men: Array = Game.in_t(1, 0).filter(func(s): return s.role == "line").slice(0, 2)
	Game.set_selection(men.map(func(s): return s.id))
	check(D.order_selection_work("parapet") == 2, "two men are sent to fill them")
	run_for(60.0, func(): return men.all(func(s): return D.work_ready(s)))
	var at := Game.pos_of(men[0])
	var hole: Dictionary = D._nearest_holes(1, Vector2(at.x, at.y))[0]
	check(Vector2(at.x - hole.x, at.y - hole.y).length() < 40.0, "they stand at a hole")
	var worst := 0.0
	var last := Vector2(at.x, at.y)
	for i in 4000:
		Game.tick(0.1)
		var p := Game.pos_of(men[0])
		# (Out of sight asleep in the dugout, where he is kept is no matter.)
		if not p.get("hidden", false):
			worst = maxf(worst, last.distance_to(Vector2(p.x, p.y)))
		last = Vector2(p.x, p.y)
		if men.all(func(s): return s.role == "line"):
			break
	check(D.holes_in(1).is_empty() and G.craters.size() == 1, "both are filled; the hole in the open stays")
	check(men.all(func(s): return s.role == "line"), "and the men go back to their places")
	check(worst < 6.0, "on foot all the way (longest step %.1f)" % worst)
	# With stores, a working party does it faster.
	Game.artillery.add_crater(Game.trench_x_at(1, 200.0), 200.0)
	G.sides[0].ammo = 40
	check(D.start_trench_work("repair", 1), "a working party can fill it too")
	run_for(200.0, func(): return G.trenches[1].project == null)
	check(D.holes_in(1).is_empty(), "and does")
	# A connection dug out again.
	var mid := Combat.route_point(Game.connection_travel_points(0, 1, "top"), 0.4)
	Game.artillery.add_crater(mid.x, mid.y)
	G.links[0].routes.top.hp = 60.0
	D.order_route_repair(0, "top")
	run_for(300.0, func(): return G.links[0].routes.top.hp >= 100)
	check(G.craters.size() == 1, "a repaired connection loses its shell holes")


## The share of a party of eight lost before it reaches a trench held by
## `men` riflemen, with or without its machine gun, over `runs` crossings.
func _pace_losses(pace: String, men: int, gun: bool, runs: int, first := 0) -> float:
	var lost := 0
	for r in runs:
		var G := _quiet_game()
		Game.rng.seed = 1000 + first + r
		while Game.in_t(G.F, 0).filter(func(s): return s.role == "line").size() < 8:
			Game.place_in_friendly_trench(Game.mk(0, G.F), G.F)
		for s in G.men:
			if s.side == 1 and s.role != "mg" and s.t == 3:
				s.alive = false
		if not gun:
			G.trenches[3].mgDestroyed = true
			for s in G.men:
				if s.side == 1 and s.t == 3:
					s.alive = false
		Game.purge_dead()
		for k in men:
			Game.mk(1, 3)
		G.attackPace = pace
		var ids: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line").slice(0, 8).map(func(s): return s.id)
		Game.combat.launch(0, ids)
		run_for(150.0, func(): return G.assault[0] == null or G.assault[0].engaged)
		lost += 8 - ids.filter(func(id): return Game.by_id(id) != null and Game.by_id(id).alive and not Game.by_id(id).wounded).size()
	return lost / (8.0 * runs)


func _test_attack_pace() -> void:
	# Which pace pays depends on who is waiting at the other end.
	var thin_rush := _pace_losses("rush", 2, false, 3)
	var thin_slow := _pace_losses("cautious", 2, false, 3)
	check(thin_rush < thin_slow, "a rush costs less than caution against a thin garrison (%.2f, %.2f)" % [thin_rush, thin_slow])
	var strong_rush := _pace_losses("rush", 9, true, 3)
	var strong_slow := _pace_losses("cautious", 9, true, 3)
	check(strong_slow < strong_rush, "and more against a strong one (%.2f, %.2f)" % [strong_rush, strong_slow])
	var G := _quiet_game()
	check(Game.combat.pace_advice().pace == "", "without scouting nobody can say which to choose")
	Game.raids.note_garrison("Scouts", 4)
	var e = Game.combat.scouted_garrison()
	var n: int = Game.in_t(3, 1).size()
	check(e != null and e.lo <= n and e.hi >= n and Game.combat.pace_advice().pace != "", "scouting puts the garrison within its estimate")
	G.dayCount += 2
	check(Game.combat.scouted_garrison() == null, "and goes stale after a day")
	# The three crossings.
	var ids: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line").map(func(s): return s.id)
	var stops := {}
	var length := {}
	for pace in Combat.PACE_ORDER:
		G.attackPace = pace
		Game.combat.launch(0, ids)
		var a: Dictionary = G.assault[0]
		length[pace] = a.crossTime
		var covered := 0
		for k in 200:
			a.pos = k / 200.0
			covered += ids.filter(func(id): return Game.pos_of(Game.by_id(id)).get("cover", false)).size()
		stops[pace] = covered
		var spots: Array = []
		for id in ids:
			for stop in a.lanes[id].get("cover", []):
				spots.append([id, Vector2(stop[0], stop[1])])
		check(not spots.any(func(p): return spots.any(func(q): return p[0] != q[0] and p[1].distance_to(q[1]) < 10.0)),
			"at a %s pace no two men take cover on the same spot" % pace)
		G.assault[0] = null
	check(length.rush < length.steady and length.steady < length.cautious, "a rush is quickest and caution slowest")
	check(stops.rush == 0 and stops.steady < stops.cautious, "the slower they go, the more they hide")


## An attacker seen to drop stays in view on the ground, then fades.
func _test_kept_in_sight() -> void:
	var G := _quiet_game()
	var view := SoldierView.new(0)
	var ids: Array = Game.in_t(3, 1).filter(func(s): return s.role == "line").map(func(s): return s.id)
	Game.combat.launch(1, ids, null, "cautious")
	var a: Dictionary = G.assault[1]
	var man: Dictionary = Game.by_id(ids[0])
	var at_cover := -1.0
	for k in 1000:
		a.pos = k / 1000.0
		if Game.pos_of(man).get("cover", false):
			at_cover = a.pos
			break
	check(at_cover > 0.0, "an attacker going cautiously gets down")
	a.pos = 0.0
	near(view.kept_in_sight(man, 1.0, 0.1), 1.0, "seen plainly on his feet")
	a.pos = at_cover
	near(view.kept_in_sight(man, 0.0, 0.1), SoldierView.DROP_CLARITY, "he is still shown as he drops")
	near(view.kept_in_sight(man, 0.0, SoldierView.DROP_WATCHED), 0.0, "but not for ever")
	var unseen := SoldierView.new(0)
	a.pos = 0.0
	unseen.kept_in_sight(man, 0.0, 0.1)
	a.pos = at_cover
	near(unseen.kept_in_sight(man, 0.0, 0.1), 0.0, "one nobody saw drop stays unseen")
	# Creeping bent low, he goes down without straightening up first.
	check(view._get_down("red", {"walk": false}, "", 0.01) == "", "a man standing still simply stands")
	view._get_down("red", {"walk": true}, "stoop", 0.01)
	check(view._get_down("red", {"walk": false}, "kneel", 0.01).begins_with("down/red/kneel_low/"), "a creeping man kneels from his stoop")
	view._get_down("red", {"walk": true}, "", 1.0)
	check(view._get_down("red", {"walk": false}, "kneel", 0.01).begins_with("down/red/kneel/"), "an upright one from standing")
	view.free()
	unseen.free()


## The enemy picks the pace that suits our front line, as they judge it.
func _test_enemy_pace() -> void:
	var G := _quiet_game()
	var C := Game.combat
	var hold := func(n: int) -> void:
		for s in Game.in_t(G.F, 0):
			if s.role != "mg":
				s.alive = false
		Game.purge_dead()
		for k in n:
			Game.place_in_friendly_trench(Game.mk(0, G.F), G.F)
	G.ai.sawOurs = G.dayCount
	hold.call(8)
	check(C.enemy_pace() == "cautious", "they creep up on a strong front line")
	hold.call(2)
	check(C.enemy_pace() == "rush", "and rush a thin one")
	hold.call(5)
	check(C.enemy_pace() == "steady", "a usual garrison gets a steady attack")
	G.ai.sawOurs = G.dayCount - 2
	var seen := {}
	for k in 60:
		seen[C.enemy_pace()] = true
	check(seen.size() > 1, "without a fresh raid they can misjudge us")
	# The attack itself goes over at that pace.
	G.ai.sawOurs = G.dayCount
	hold.call(2)
	Game.vision.real_throttle = false
	G.ai.phase = "warned"
	G.ai.timer = 0.3
	run_for(3.0, func(): return G.assault[1] != null)
	check(G.assault[1] != null and G.assault[1].pace == "rush", "the assault goes over at the pace they chose")
	var runs := false
	for k in 100:
		Game.tick(0.1)
		if G.assault[1] == null:
			break
		runs = runs or G.assault[1].ids.any(func(id): return Game.pos_of(Game.by_id(id)).get("frame", "") == "run")
	check(runs, "and the men are seen running")


func _test_no_teleport() -> void:
	var G := _quiet_game()
	Game.vision.real_throttle = false
	G.dayMinute = 60.0
	G.nextFlare = 100000.0
	for i in 5:
		Game.place_in_friendly_trench(Game.mk(0, G.F), G.F)
	var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
	Game.combat.launch(0, men.slice(0, 4).map(func(s): return s.id))
	run_for(14.0)
	var out: Array = men.slice(0, 4).filter(func(s): return s.alive and s.role == "assault")
	var before := {}
	var last := {}
	for s in G.men:
		if s.alive and s.side == 0 and s.t >= 0:
			var p := Game.pos_of(s)
			last[s.id] = Vector2(p.x, p.y)
	# Hit until both kinds of wound have turned up, in the open and in the line.
	var crawler: Dictionary = {}
	var lying: Dictionary = {}
	for s in out:
		var p := Game.pos_of(s)
		before[s.id] = Vector2(p.x, p.y)
		Game.combat.wound(s, p.x, p.y, "by rifle fire")
		if s.severe and not crawler.is_empty() and not lying.is_empty():
			break
		if s.severe:
			lying = s
		else:
			crawler = s
	var hurt: Dictionary = Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not s.wounded)[0]
	var h := Game.pos_of(hurt)
	before[hurt.id] = Vector2(h.x, h.y)
	Game.combat.wound(hurt, h.x, h.y, "by a sniper")
	var stayed := true
	for id in before:
		var p := Game.pos_of(Game.by_id(id))
		stayed = stayed and Vector2(p.x, p.y).distance_to(before[id]) < 0.5
	check(stayed and before.size() >= 3, "a man hit stays where he was hit")
	if not crawler.is_empty():
		check(crawler.role == "retreat" and Game.pos_of(crawler).frame in ["crawl", "limp"], "lightly hurt in the open he makes his own way back")
	if not lying.is_empty():
		check(lying.role == "down" and Game.pos_of(lying).frame == "lying", "badly hurt he lies there")
	var worst := 0.0
	var who := ""
	var sent := false
	for i in 1800:
		Game.tick(0.1)
		if i == 300 and not lying.is_empty() and lying.role == "down":
			var fit: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not s.wounded)
			if not fit.is_empty():
				Game.set_selection([fit[0].id])
				sent = Game.duties.order_stretcher() == 1
		for s in G.men:
			if not s.alive or s.side != 0 or not last.has(s.id):
				continue
			var p := Game.pos_of(s)
			var at := Vector2(p.x, p.y)
			if (s.wounded or s.role in ["medic", "rescue", "retreat"]) and not p.get("hidden", false):
				var jump: float = at.distance_to(last[s.id])
				if jump > worst:
					worst = jump
					who = "%s %s" % [s.role, p.get("frame", "")]
			last[s.id] = at
	# Lifting a man on to the stretcher shifts him 12.1 (its place behind the
	# bearer) and the bearer's reach, up to 4.2; the view eases it.
	check(worst < 16.5, "no wounded man or bearer jumps (longest step %.1f, %s; stretcher sent %s)" % [worst, who, sent])
	if not crawler.is_empty():
		check(crawler.role != "retreat", "the crawler gets back")
	# The fall is a run of small changes, ending on the ground.
	var steps := {}
	for i in 100:
		G.seconds = float(hurt.hitAt) + i * SoldierView.FALL_TIME / 100.0
		steps[SoldierView.hit_frame("blue", {"wounded": true, "hitAt": hurt.hitAt}, "lying")] = true
	check(steps.size() == SoldierView.FALL_FRAMES, "a man goes down through every frame of the fall")


## A long run with the enemy active: every duty must leave the roll consistent.
func _test_soak() -> void:
	Game.new_game("classic", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	G.ai.timer = 120.0
	G.sides[0].rations = 3.0
	G.links[1].routes.top.hp = 10.0
	Game.duties.order_route_repair(1, "top")
	run_for(2400.0)
	var friendly: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	check(friendly.all(func(s): return s.role != "line" or (s.t >= 0 and s.t <= maxi(0, G.F))), "after 40 minutes every man on the line is in a friendly trench")
	check(G.hospitalRuns.all(func(r): return Game.by_id(r.patient) != null), "every hospital run has its patient")
	check(friendly.all(func(s): return s.role != "work" or s.get("workTravel") != null), "every working man has a journey")
	check(G.dayCount >= 2 or G.result != "", "the campaign clock has rolled into a new day")


## A long, busy soak run only on request (-- --long-soak): several games
## played for days with every order used at random, checking the state for
## anything left inconsistent.
func _test_long_soak() -> void:
	for game in 3:
		Game.new_game("classic", ["reserve", "line", "front"][game])
		Game.vision.real_throttle = false
		var G := Game.G
		Game.rng.seed = 1000 + game
		var problems := {}
		var t := 0.0
		while t < 9000.0 and G.result == "":
			for i in 200:
				Game.tick(0.1)
			t += 20.0
			if Game.billets.resting():
				_march_back(["train", "draft", "works"])
				Game.billets.take_over()
			_soak_act(G)
			for p in _soak_problems(G):
				problems[p] = int(problems.get(p, 0)) + 1
		print("soak game %d: day %d, front %d, result '%s', sap %.2f, taken %d, shot %d, captured %d, burials %d, raids %d" % [
			game, G.dayCount, G.F, G.result, G.get("sap", 0.0), G.get("prisonersTaken", 0), G.get("prisonersShot", 0),
			G.get("menCaptured", 0), G.get("burials", 0), G.raidRecords.size()])
		for p in problems:
			print("  PROBLEM x%d: %s" % [problems[p], p])
		check(problems.is_empty(), "soak game %d stays consistent" % game)


func _soak_act(G: Dictionary) -> void:
	var r := Game.rng.randf()
	if G.get("prisonerChoice") != null and r < 0.5:
		if Game.rng.randf() < 0.3:
			Game.prisoners.execute()
		else:
			Game.prisoners.send_back()
	if r < 0.05:
		Game.comforts.set_scale(Game.pick(Comforts.SCALE_ORDER))
	if Game.is_night() and G.raid == null and r < 0.5 and G.F >= 0 and G.F < 5:
		var obj: String = Game.pick(Raids.WORK_ORDER + Raids.RAID_ORDER)
		var fit: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not s.wounded)
		Game.raids.start_raid(obj, fit.slice(0, 1 if obj == "listen" else 3))
	if r > 0.97 and G.F >= 0 and G.F < 5:
		var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and not s.wounded)
		Game.set_selection(men.slice(0, maxi(0, men.size() - 2)).map(func(s): return s.id))
		Game.combat.order_attack()
		Game.set_selection([])


func _soak_problems(G: Dictionary) -> Array:
	var out: Array = []
	var march = G.get("prisonerMarch")
	for s in G.men:
		if not s.alive:
			continue
		if s.role == "escort" and (march == null or not s.id in march.guards):
			out.append("an escort with no march to guard")
		if s.side == 0 and s.role == "raid" and (G.raid == null or not s.id in G.raid.slot):
			out.append("a raider with no raid")
		if s.role == "down" and s.get("injury") == null and s.get("rescuedBy") == null:
			out.append("a man down with neither an injury spot nor a bearer")
		if s.get("rescuedBy") != null:
			var b = Game.by_id(s.rescuedBy)
			if b == null or not b.alive or not (b.role in ["raid", "rescue", "assault", "retreat"]):
				out.append("a man carried by nobody (bearer role %s)" % (b.role if b != null else "gone"))
		if is_nan(float(s.morale)) or s.morale < 0.0 or s.morale > 100.0:
			out.append("a morale out of range")
		if s.side == 0 and s.role == "line" and (s.t < 0 or s.t > maxi(0, G.F)):
			out.append("a line soldier outside our trenches (t=%d F=%d)" % [s.t, G.F])
	if G.get("sap", 0.0) < 0.0 or G.get("sap", 0.0) > Raids.SAP_MAX + 0.001:
		out.append("sap out of range")
	var c = G.get("prisonerChoice")
	if c != null and G.seconds - float(c.at) > Prisoners.DECIDE + 1.0:
		out.append("a prisoner decision left hanging")
	for side in 2:
		if G.sides[side].morale < 0 or G.sides[side].morale > 100:
			out.append("company morale out of range")
	return out


## Every sandbox button does something and leaves nothing broken; the
## toggles keep our men alive, hold the enemy and stop the game ending.
func _test_sandbox() -> void:
	Game.new_game("sandbox", "line")
	Game.vision.real_throttle = false
	var G := Game.G
	check(Sandbox.active() and G.sandbox.frozen and G.sandbox.no_end and not G.sandbox.immortal, "a sandbox game starts with the enemy held and no ending")
	run_for(5.0)
	check(G.ai.timer >= 600.0 and G.nextShell >= 600.0, "the held enemy's clocks do not run down")
	Game.finish("Morale collapses.", false)
	check(G.result == "", "a lost game does not end in the sandbox")
	# The assault buttons send the enemy over even while he is held.
	check(Game.sandbox.run("assault") != "", "assault now answers")
	run_for(10.0, func(): return G.assault[1] != null)
	check(G.assault[1] != null, "the enemy comes over on command")
	G.sandbox.immortal = true
	var s: Dictionary = Game.in_t(G.F, 0)[0]
	Game.combat.casualty(s, 300, 250, "test")
	Game.combat.wound(s, 300, 250, "test")
	check(s.alive and not s.wounded, "with the toggle on, our men are not hit")
	G.assault[1] = null
	for m in G.men:
		if m.side == 1 and m.role == "assault":
			m.role = "line"
	for pace in Combat.PACE_ORDER:
		Game.sandbox.run("assault_" + pace)
		run_for(3.0, func(): return G.assault[1] != null)
		check(G.assault[1] != null and G.assault[1].pace == pace, "the enemy comes over at the pace asked for (%s)" % pace)
		G.assault[1] = null
		for m in G.men:
			if m.side == 1 and m.role == "assault":
				m.role = "line"
	var said := {}
	var order := ["assault", "assault_rush", "assault_steady", "assault_cautious", "eraid_bomb", "eraid_snatch", "night", "rain", "storm", "fog", "clear", "wind", "flare", "enemy_flare", "buildup", "eraid_wire", "shell", "barrage", "gas",
		"reinforce", "morale_up", "morale_down", "half", "rum", "full", "post", "supplies", "shells", "wound_front", "replacements",
		"rats", "sap_more", "sap_full", "sap_none", "lying_out", "wire_down", "marksman_ours", "marksman_theirs", "marksman_fires", "house_hit", "scouted", "surrender", "taken", "no_quarter",
		"standing_up", "standing_down", "order", "trust_up", "trust_down", "op_friendly", "op_enemy", "dispatch", "spotter", "dogfight", "rat_chase", "cards", "tired", "rested", "worn", "heal", "wagon", "works_now", "works_all", "mud", "flood", "dry", "break_trench", "cut_links", "mend_all", "their_wire", "gun_ours", "gun_theirs", "guns_mend", "desert", "walks_out", "mutiny", "our_assault", "fight_ours", "fight_theirs", "fight_won", "fight_lost", "dig_in", "warned", "dawn", "noon", "dusk", "meal", "next_day", "take_trench", "lose_trench",
		"immortal", "frozen", "no_end", "week", "rest", "relief"]
	for id in Sandbox.ACTIONS:
		if not id in order:
			check(false, "the sandbox test covers %s" % id)
	for id in order:
		if id.begins_with("assault") or (id in ["eraid_bomb", "eraid_snatch"]):
			continue
		var text: String = Game.sandbox.run(id)
		said[id] = text
		check(text != "", "sandbox button '%s' answers" % id)
		if id == "eraid_wire":
			check(G.eraid != null, "an enemy raid goes out on command (%s)" % text)
		run_for(3.0)
		if id == "eraid_wire":
			G.eraid = null
			for m in G.men:
				if m.side == 1 and m.role == "raid":
					m.role = "line"
		if id == "surrender":
			check(G.prisonerChoice != null, "surrendered men wait for your decision")
	check(G.result != "", "the relief button ends the tour even in the sandbox (%s)" % said.get("relief", ""))
	Game.new_game("classic", "line")
	check(not Sandbox.active() and Game.sandbox.run("assault") == "", "the buttons do nothing outside the sandbox")


## What the newer sandbox buttons do, one by one, each in a fresh battle.
func _test_sandbox_results() -> void:
	var fresh := func() -> Dictionary:
		Game.new_game("sandbox", "line")
		Game.vision.real_throttle = false
		Game.G.ui.briefing = false
		Game.G.dayMinute = 720.0
		run_for(1.0)
		return Game.G
	var press := func(id: String) -> String: return Game.sandbox.run(id)
	var G: Dictionary = fresh.call()
	press.call("our_assault")
	check(G.assault[0] != null and not G.assault[0].engaged, "our men go over on command")
	for won in [true, false]:
		for ours in [true, false]:
			G = fresh.call()
			press.call("fight_ours" if ours else "fight_theirs")
			var a = Game.fight.going_on()
			check(a != null and a.side == (1 if ours else 0), "a trench fight starts on command")
			run_for(2.0)
			if Game.fight.going_on() == null:
				continue
			press.call("fight_won" if won else "fight_lost")
			check(Game.fight.going_on() == null and G.F == 2 + (int(won) if not ours else int(won) - 1), "and ends as asked (%s, %s)" % [won, ours])
	G = fresh.call()
	press.call("gun_ours")
	press.call("gun_theirs")
	check(Game.combat.guns(2)[0].mgDestroyed and Game.combat.guns(3)[0].mgDestroyed and Game.combat.guns(3)[0].mgObserved, "guns blow up on command")
	press.call("guns_mend")
	check(not Game.combat.guns(2)[0].mgDestroyed and not Game.combat.guns(3)[0].mgDestroyed, "and are mended")
	press.call("break_trench")
	run_for(6.0)
	check(G.trenches[2].cond < 70.0 and G.craters.any(func(c): return TrenchTerrain.breaks_works(c)), "shells break the front trench open (%d%%, %s)" % [G.trenches[2].cond, G.craters.slice(-2)])
	press.call("cut_links")
	run_for(6.0)
	check(Game.link_state(1) == "cut", "the connections are cut")
	press.call("mend_all")
	check(Game.link_state(1) == "ok" and Game.link_state(2) == "cut" and G.trenches[2].cond == 100.0 and not G.craters.any(func(c): return not c.get("old", false)), "and everything is mended, no man's land left alone")
	press.call("flood")
	run_for(1.0)
	check(G.trenches[1].water > 80.0, "the trenches flood")
	press.call("dry")
	check(G.trenches[1].water == 0.0, "and dry out")
	G = fresh.call()
	check(press.call("cards").contains("sit down") and G.men.any(func(s): return s.get("idle") != null and s.idle.kind == "cards"), "two men play cards")
	check(press.call("rat_chase").contains("goes after") and G.men.any(func(s): return s.get("idle") != null and s.idle.kind == "chase"), "a man chases a rat")
	var here: int = Game.in_t(2, 0).size()
	press.call("mutiny")
	check(Game.in_t(2, 0).size() < here or not G.retreats.is_empty(), "men mutiny")
	G = fresh.call()
	press.call("wound_front")
	check(G.men.any(func(s): return s.side == 0 and s.wounded), "a man is wounded")
	press.call("heal")
	run_for(1.0)
	check(not G.men.any(func(s): return s.side == 0 and s.alive and s.wounded and s.role == "line"), "and healed")
	press.call("wagon")
	check(not G.supplyRuns.is_empty(), "a supply party sets out")
	press.call("op_enemy")
	check(Game.campaign.regional_pressure() > 1.0, "the enemy presses nearby")
	press.call("take_trench")
	check(G.F == 3 and G.trenches[3].consol < 100.0, "a trench is taken")
	for i in 4:
		press.call("dig_in")
	check(G.trenches[3].consol >= 100.0 and Game.central_sap_built(), "and dug in, with its ways through")


## The fixes asked for together: a bombardment from our guns, a wait before
## the wounded are moved, dusk as dark for the men as for the ground.
func _test_review_fixes() -> void:
	var G := _quiet_game()
	G.sides[0].shells = 8
	G.sides[0].gunReload = 0.0
	check(Game.artillery.bombard_at(Config.XS[3], 250.0), "the guns can bombard a stretch of line")
	check(G.sides[0].shells == 2 and G.pending.filter(func(p): return p.kind == "gun").size() == Artillery.BARRAGE_MAX, "a bombardment fires its shells one after another")
	check(Game.artillery.barrage_blocker() != "", "the gun must be laid again before the next")
	var before: int = G.craters.size()
	run_for(4.0 + Artillery.BARRAGE_MAX * Artillery.BARRAGE_GAP + 4.0)
	check(G.craters.size() > before, "the bombardment's shells land")
	G.sides[0].gunReload = 0.0
	G.sides[0].shells = 2
	check(not Game.artillery.bombard_at(Config.XS[3], 250.0), "a bombardment needs %d shells in hand" % Artillery.BARRAGE_MIN)
	# The wounded wait to be dressed before they go back.
	var s: Dictionary = Game.in_t(1, 0).filter(func(x): return x.role == "line")[0]
	Game.combat.wound(s, Config.XS[1], 250.0, "by shellfire")
	check(s.wounded and s.role == "line" and not G.hospitalRuns.any(func(r): return r.patient == s.id), "a man hit by a shell is not moved at once")
	run_for(80.0, func(): return s.role == "hospital")
	check(s.role == "hospital", "he goes back to the aid post after his dressing")
	# Dusk: the men are drawn as dark as the ground under the night sky.
	G.dayMinute = 19.0 * 60.0
	check(Game.scene_light() < 0.15 and Game.daylight() > 0.5, "at dusk the scene is drawn in night light")
	G.dayMinute = 12.0 * 60.0
	check(Game.scene_light() > 0.9, "and at noon in daylight")


## A click must not make a panel jump: from the first frame it is drawn, all
## that shows in it stands where it stays.
func _test_panels_keep_still() -> void:
	Game.new_game("classic", "line")
	Game.G.running = false
	var root := Control.new()
	root.theme = UiTheme.build()
	root.size = Vector2(1280, 800)
	add_child(root)
	var hud := Hud.new()
	root.add_child(hud)
	hud.aim_requested.connect(hud.set_aiming)
	# Out of a battle, saved or not.
	var left := [0]
	hud.leave_requested.connect(func(): left[0] += 1)
	var kept: String = Game.campaign.save_path
	Game.campaign.save_path = "user://test-leave.tmp"
	hud.menu.open()
	hud._leave(false)
	check(left[0] == 1 and not Game.campaign.has_save(), "a battle can be left without saving")
	hud._leave(true)
	check(left[0] == 2 and Game.campaign.read_save() != null, "or saved first")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.campaign.save_path))
	Game.campaign.save_path = "user://no-such-folder/x.save"
	hud.menu.open()
	hud._leave(true)
	check(left[0] == 2, "a battle that could not be saved is not left")
	Game.campaign.save_path = kept
	check(hud.menu.visible, "and its menu stays open to say so")
	hud.menu.close()
	# The menu behind Escape holds the battle and lets it go on as it was.
	for was in [true, false]:
		Game.G.running = was
		hud.menu.open()
		var stood: bool = not Game.G.running and hud.menu.visible
		hud.menu.close()
		check(stood and Game.G.running == was and not hud.menu.visible, "the menu holds the battle, then leaves it %s" % ("running" if was else "held"))
	# The clock's controls.
	var bar := hud.time_bar
	bar._go(1)
	bar.toggle_fast()
	check(Game.G.running and Game.G.timeSpeed == bar.pace and bar.pace > 1, "the watch key runs the clock fast")
	bar._set_pace(7)
	check(Game.G.timeSpeed == 7, "the slider sets any pace")
	bar._set_pace(99)
	check(Game.G.timeSpeed == TimeBar.FASTEST, "up to the fastest")
	bar.toggle_fast()
	check(Game.G.timeSpeed == 1, "and back to the usual one")
	Game.G.attackPending = true
	bar._go(6)
	check(Game.G.timeSpeed == 1, "fighting goes at its own pace")
	Game.G.attackPending = false
	Game.G.running = false
	var men: Array = Game.in_t(2, 0).map(func(s): return s.id)
	var orders := hud.orders
	var command := hud.command_panel
	var journal := hud.journal_panel
	# Each step, and the panel it shows.
	var steps := {
		"the field guns": [orders, func(): orders.open_object("cannon")],
		"the shell": [orders, func(): hud.set_aiming("he")],
		"the aiming bar": [hud.aim_hint, func(): hud.set_aiming("gas")],
		"a long notice": [hud.toast_panel, func(): hud._toast("Click the target · right-click or Esc to cancel")],
		"a short notice": [hud.toast_panel, func(): hud._toast("Ready")],
		"the shell again": [orders, func(): hud.set_aiming("")],
		"the officers' tent": [orders, func(): orders.open_object("hq")],
		"the hospital": [orders, func(): orders.open_object("hospital")],
		"a machine gun": [orders, func(): orders.open_object("mg:2:0")],
		"a crate": [orders, func(): orders.open_object("stock:1")],
		"the men": [orders, func(): Game.set_selection(men)],
		"Move": [orders, func(): orders._toggle("move")],
		"Assault": [orders, func(): orders._toggle("assault")],
		"Rotate": [orders, func(): orders._toggle("rotate")],
		"More": [orders, func(): orders._toggle("more")],
		"the journal": [journal, func(): hud.show_journal(true)],
		"the journal's guides": [journal, func(): hud.show_journal(true, "guides")],
		"trench works": [command, func(): hud.show_command(true, "works")],
		"deployment": [command, func(): hud.show_command(true, "company")],
		"the calendar": [command, func(): hud.show_command(true, "stores")],
		"reconnaissance": [command, func(): hud.show_command(true, "intel")],
		"the weekly orders": [hud.orders_paper, func(): hud.orders_paper.open()],
		"the game menu": [hud.menu, func(): hud.menu.open()],
		"the evening dispatch": [hud.dispatch, func(): hud.dispatch.open()],
		"the days at rest": [hud.rest_paper, func():
			Game.billets.begin()
			hud.rest_paper.open()],
	}
	await get_tree().process_frame
	for step: String in steps:
		var panel: Control = steps[step][0]
		steps[step][1].call()
		# As when a panel changes by itself: rebuilt in the frame's own turn.
		for p in [orders, command, journal]:
			p._key = ""
		command._clock = 0.0
		journal._clock = 0.0
		var seen: Array = []
		for i in 6:
			await get_tree().process_frame
			seen.append(_places(panel))
		var still := seen.all(func(s): return s == seen[-1])
		check(still and panel.is_visible_in_tree(), "%s: drawn in its place from the first frame" % step)
		if not still:
			for i in seen[-1].size():
				if i >= seen[0].size() or seen[0][i] != seen[-1][i]:
					print("    ", seen.map(func(s): return s[i] if i < s.size() else "-"))
					break
	root.queue_free()


## Where a panel and everything showing in it stand, to the pixel.
func _places(c: Control) -> Array:
	var r := c.get_global_rect()
	var out: Array = ["%s %d,%d %dx%d" % [c.get_class(), roundi(r.position.x), roundi(r.position.y), roundi(r.size.x), roundi(r.size.y)]]
	for child in c.get_children():
		if child is Control and child.visible:
			out.append_array(_places(child))
	return out


# ---------- battlefields ----------

func _test_maps() -> void:
	for id in Config.MAPS:
		Game.new_game("sandbox", "line", id)
		var map := Config.map
		check(map.id == id and Game.G.map == id, "%s is in play and remembered" % id)
		check(map.lines.size() == 6 and map.trench_paths.size() == 6 and map.connection_paths.size() == 4, "%s has six trenches and their connections" % id)
		near(map.lines[0], 65.0, "%s: the camp's ways out meet the first trench" % id)
		near(map.height_at(Vector2(-82, 260)), 0.0, "%s: the camp lies at the foot of the land" % id)
		# The works, the men and the guns are drawn for level shelves.
		var uneven := 0.0
		for t in 6:
			for y in range(40, 500, 20):
				var middle := map.height_at(Vector2(Game.trench_x_at(t, y), y))
				for x in [-30.0, 30.0]:
					uneven = maxf(uneven, absf(map.height_at(Vector2(Game.trench_x_at(t, y) + x, y)) - middle))
		check(uneven < 3.0, "%s: every trench runs along level ground (%.1f)" % [id, uneven])
		# Nothing may stand hidden behind a bank from the camera.
		var hides := 0.0
		for x in range(-400, 1300, 10):
			for y in range(-300, 900, 10):
				hides = maxf(hides, (map.height_at(Vector2(x, y + 5)) - map.height_at(Vector2(x, y - 5))) / 10.0)
		# The land rises steadily: men walk up it.
		var steep := 0.0
		for x in range(-400, 1300, 5):
			for y in range(0, 520, 20):
				steep = maxf(steep, absf(map.height_at(Vector2(x + 5, y)) - map.height_at(Vector2(x, y))) / 5.0)
		check(steep < 0.4, "%s: nowhere is the land too steep to walk up (%.2f)" % [id, steep])
		# The wire keeps its distance from a line that bends, and every line meets its connections.
		for t in [2, 3]:
			for y in [80.0, 177.0, 372.0, 470.0]:
				check(absf(absf(Game.combat.wire_x(t, y) - Game.trench_x_at(t, y)) - 75.0) < 14.0, "%s: the wire follows line %d at row %d" % [id, t, y])
		for i in 4:
			var end: Vector2 = MapArt.pts(MapArt.connection_paths()[i])[-1]
			var line := 2 if i % 2 == 0 else 3
			check(absf(end.x - Game.trench_x_at(line, end.y)) < 14.0, "%s: connection %d ends in the front line" % [id, i])
		check(hides < 0.79, "%s: no bank hides the ground behind it (%.2f)" % [id, hides])
	Game.new_game("sandbox", "line", "nowhere")
	check(Config.map.id == Config.FIRST_MAP, "a map it does not know is the first")
	# A saved game comes back on its own ground; one from before there were maps on the first.
	Game.new_game("sandbox", "line", "ridge")
	var saved: Dictionary = Game.G.duplicate(true)
	Game.new_game()
	check(not Config.map.hilly(), "a new game is fought on level ground")
	Game.restore(saved, 500, [])
	check(Config.map.id == "ridge", "a saved game brings its battlefield back")
	saved.erase("map")
	Game.restore(saved, 500, [])
	check(Config.map.id == Config.FIRST_MAP, "an older one is fought where it always was")


func _test_high_ground() -> void:
	var low := Vector2(325, 258)
	var high := Vector2(755, 258)
	Game.new_game("classic", "line")
	check(HighGround.sight(low, high) == 1.0 and HighGround.aim(high, low) == 1.0 and HighGround.crossing(2, 3) == 1.0
		and HighGround.wet(0) == 1.0 and HighGround.dry(3) == 1.0 and HighGround.drift(low, 1.0) == 1.0 and HighGround.word(2, 3) == "",
		"on level ground nothing is worth more than anything else")
	var level: float = Game.combat.cross_time(2, 3)
	Game.new_game("sandbox", "line", "ridge")
	near(Game.combat.cross_time(2, 3) / level, HighGround.CLIMB, "the way up the ridge takes longer")
	check(Game.combat.cross_time(3, 2) < level, "and the way down less")
	check(HighGround.sight(high, low) > 1.0 and HighGround.sight(low, high) < 1.0, "from the top one sees further")
	check(HighGround.aim(high, low) > 1.0 and HighGround.aim(low, high) < 1.0, "and shoots straighter")
	check(HighGround.wet(5) < HighGround.wet(2) and HighGround.dry(5) > HighGround.dry(2), "the high trenches stay drier")
	check(HighGround.drift(Vector2(565, 258), 1.0) < 1.0 and HighGround.drift(Vector2(565, 258), -1.0) > 1.0, "gas creeps up a slope and rolls down it")
	check(HighGround.word(2, 3).begins_with("Uphill") and HighGround.word(3, 2).begins_with("Downhill"), "the captain is told so")
	var climb: float = Game.combat.cross_time(2, 3)
	Game.sandbox.run("take_trench")
	check(climb > 0.0 and Game.G.F == 3, "the ridge can be taken")
	await get_tree().process_frame
	# A day and night of it, with an assault each way.
	Game.sandbox.run("our_assault")
	run_for(200.0)
	Game.sandbox.run("assault")
	run_for(400.0)
	check(Game.G.result == "", "the battle goes on there")
	Game.new_game()


## What each of the battlefields has of its own.
func _test_own_ground() -> void:
	# The heights: ours, and plainly so.
	Game.new_game("sandbox", "line", "spur")
	check(HighGround.of_line(2) - HighGround.of_line(3) > 75.0, "on the heights our front line stands well above theirs")
	check(HighGround.word(2, 3).begins_with("Downhill") and HighGround.wet(2) < HighGround.wet(3) and HighGround.dry(2) > HighGround.dry(3), "and stays drier than the valley")
	Game.new_game("sandbox", "line", "ridge")
	check(HighGround.of_line(3) - HighGround.of_line(2) > 75.0, "the plateau is his")
	# The wood: trees over the whole field, and everybody is harder to see.
	Game.new_game("sandbox", "line", "wood")
	var G := Game.G
	var p := Vector2(465, 262)
	for band in [[100, 300], [350, 680], [750, 960]]:
		var n: int = G.trees.filter(func(t): return t.x > band[0] and t.x < band[1] and t.y > 0 and t.y < 520).size()
		check(n > 30, "the wood stands from x %d to %d (%d)" % [band[0], band[1], n])
	check(Landscape.veil(p) < 1.0 and Config.map.wheat.is_empty(), "it hides men, and there is no wheat in it")
	check(not G.trees.any(func(t): return Landscape._near_works(Vector2(t.x, t.y), 20.0) and t.x > 92 and t.kind == "tree"), "no whole tree grows at a trench")
	var wood := Landscape.veil(p)
	# The fields: wheat hides a man better still, until a shell clears it.
	Game.new_game("sandbox", "line", "fields")
	G = Game.G
	G.craters = []
	p = Vector2(490, 250)
	check(Landscape.in_wheat(p) and Landscape.veil(p) < wood and Landscape.veil(Vector2(400, 262)) == 1.0, "wheat hides a man better than a wood")
	var clumps := GroundPieces.wheat_spots().size()
	check(clumps > 4000 and clumps < 13000, "the fields are full of wheat, and not too much to draw (%d)" % clumps)
	check(GroundPieces.wheat_spots().all(func(w): return not Landscape._near_works(w[0], 20.0)), "none of it grows in a trench")
	Game.artillery.add_crater(p.x, p.y)
	check(not Landscape.in_wheat(p), "a shell leaves no wheat standing")
	# The town: streets wider than a trench, and no man's land wide here and narrow there.
	Game.new_game("sandbox", "line", "village")
	check(Config.map.cellars and not (load(Config.MAPS.wood) as FieldMap).cellars, "only the town has cellars")
	var tight := 0
	for a in Config.map.houses:
		for b in Config.map.houses:
			if a != b and absf(a.x - b.x) < Ruins.HALF.x * 2 + 60 and absf(a.y - b.y) < Ruins.HALF.y * 2 + 60:
				tight += 1
	check(tight == 0, "the streets are wider than a trench (%d houses too close)" % tight)
	var gap := func(y: float) -> float: return Game.trench_x_at(3, y) - Game.trench_x_at(2, y)
	check(gap.call(177.0) - gap.call(372.0) > 50.0, "no man's land is wider above than below")
	check(Game.landscape.trees().filter(func(t): return t.kind == "wall_ruin").size() == Config.map.remains.size(), "small ruins stand about the field")
	Game.new_game()
	check(Landscape.veil(p) == 1.0, "elsewhere nothing hides a man in the open")


# ---------- turns in the line ----------

func _march_back(spent: Array) -> void:
	for choice in spent:
		Game.billets.spend(choice)
	Game.billets.march_back()


func _test_turns() -> void:
	check(range(1, 31).filter(func(d): return Billets.in_line(d)) == [1, 2, 3, 4, 11, 12, 13, 14, 21, 22, 23, 24], "twelve days in the line, in three turns")
	check(Billets.played(3) == 3 and Billets.played(5) == 11 and Billets.played(20) == 21 and Billets.played(25) == 0, "a date at rest moves to the next day in the line")
	var G := _quiet_game()
	var B := Game.billets
	G.nextHQOrder = 100000.0
	check(B.day_text() == "day 1 of 4 in the line", "the day is counted within the turn")
	G.trenches[2].upgrade = 2
	G.trenches[2].cond = 90.0
	G.trenches[1].dugout = true
	G.links[1].routes.top.hp = 0.0
	G.links[1].routes.bottom.hp = 10.0
	G.sides[0].rations = 40.0
	Game.duties.start_trench_work("drain", 1)
	check(G.trenches[1].project != null, "a work is in hand")
	var hurt: Dictionary = _raiders(1)[0]
	hurt.wounded = true
	hurt.role = "down"
	hurt.injury = {"x": 420.0, "y": 260.0}
	var tired: Dictionary = Game.in_t(1, 0)[2]
	tired.fat = 80.0
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0).map(func(s): return s.id)
	var names: Array = men.map(func(id): return Game.by_id(id).name)
	# Already held up once, so nothing on the road delays it again.
	G.calendarEvents.append({"day": 6, "type": "ammunition", "rations": 5.0, "ammo": 4, "status": "expected", "inspected": true, "disrupted": true})
	# The relief waits for the fighting to stop.
	G.dayCount = 4
	G.dayMinute = 1439.99
	Game.combat.launch(1, Game.in_t(3, 1).filter(func(s): return s.role == "line").map(func(s): return s.id))
	Game.tick(0.2)
	check(G.reliefPending and not B.resting(), "no relief in the middle of an assault")
	G.assault = [null, null]
	Game.tick(0.2)
	check(B.resting() and not G.running and G.week.closed, "then the company is relieved, and its turn reckoned up")
	var day: int = G.dayCount
	Game.tick(5.0)
	check(G.dayCount == day and G.result == "", "nothing happens in the line while it is out")
	check(not B.march_back(), "the six days have to be spent first")
	var enemy: int = G.trenches[3].upgrade
	_march_back(["train", "leave", "stores"])
	check(G.dayCount == 11 and is_equal_approx(G.dayMinute, 360.0), "it is back at dawn ten days after it first went in")
	check(B.resting(), "and first is told how things stand")
	B.take_over()
	check(not B.resting() and G.running and G.ui.briefing and G.week.startDay == 11, "then the battle goes on, with new orders")
	check(G.trenches[2].upgrade == 2 and G.trenches[1].dugout and G.trenches[1].drain, "upgrades are kept, and the work in hand was finished")
	check(G.trenches[2].cond < 90.0 and G.trenches[2].cond > 60.0, "the parapet has worn a little (%d%%)" % roundi(G.trenches[2].cond))
	check(Game.link_state(1) != "cut", "the way to the front is open")
	check(G.trenches[3].upgrade == enemy + 1, "the enemy has built too")
	check(not hurt.wounded and hurt.role in ["line", "mg"] and tired.fat < 1.0, "the wounded are mended and the tired rested")
	check(men.all(func(id): return Game.by_id(id) != null) and names == men.map(func(id): return Game.by_id(id).name), "they are the same men")
	check(G.calendarEvents.any(func(e): return e.type == "ammunition" and e.day == 11 and e.status == "inTransit"), "the wagon that came meanwhile is on its way up")
	check(G.men.all(func(s): return s.side == 1 or (s.t >= 0 and s.t <= G.F)), "every man has a place")
	run_for(120.0)
	check(G.result == "" and G.dayCount == 11, "and the line runs on")
	# After the last turn the tour ends.
	G.dayCount = 24
	G.restDays = 12
	G.assault = [null, null]
	_next_day()
	run_for(0.5)
	check(G.endTitle == "RELIEVED" and "12 days" in G.result, "after the third turn the tour is graded")


func _test_rest_choices() -> void:
	var B := Game.billets
	var after := {}
	for id: String in ["none"] + Billets.ORDER:
		var G := _quiet_game()
		G.sides[0].morale = 60.0
		B.begin()
		check(B.spells_left() == 3, "%s: three spells to spend" % id)
		var other := "stores" if id == "none" else id
		B.spend(other)
		B.start_over()
		_march_back([other, other, other])
		after[id] = {"green": G.men.filter(func(s): return s.side == 0 and s.xp == 0).size(), "men": G.men.filter(func(s): return s.side == 0).size(),
			"morale": G.sides[0].morale, "ammo": G.sides[0].ammo, "cond": G.trenches[2].cond, "up": G.trenches[2].upgrade}
	var plain: Dictionary = after.stores
	check(after.train.green == maxi(0, plain.green - 15), "training makes seasoned men of green ones")
	check(after.draft.men == plain.men + 15, "a draft brings men")
	check(after.leave.morale > plain.morale + 20, "leave lifts morale")
	check(plain.ammo >= after.leave.ammo + 36, "carrying brings munitions")
	check(after.works.cond == 100.0 and after.works.up == 1 and plain.cond < 100.0, "working parties keep the trench up and strengthen it")
	# Saved at rest, it is loaded at rest.
	var C := Game.campaign
	C.save_path = "user://test-rest.tmp"
	var G := _quiet_game()
	B.begin()
	B.spend("leave")
	C.save_game()
	Game.new_game()
	check(not B.resting(), "a new battle is in the line")
	C.load_game()
	check(B.resting() and B.spells_left() == 2, "a game saved at rest comes back at rest")
	_march_back(["train", "train"])
	B.take_over()
	run_for(5.0)
	check(Game.G.dayCount == 11 and Game.G.result == "", "and goes on")
	# One saved before there were turns goes on under them.
	Game.new_game()
	G = Game.G
	G.erase("billets")
	G.erase("restDays")
	G.dayCount = 17
	C.save_game()
	C.load_game()
	check(Game.G.calendarEvents.filter(func(e): return e.type == "relief").size() == 3, "an older game gets the reliefs on its calendar")
	Game.G.ai.timer = 100000.0
	_next_day()
	run_for(0.5)
	check(B.resting() and Game.G.billets.back == 21, "and is relieved at the next midnight")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(C.save_path))
	C.save_path = "user://mud-and-wire.save"
	Game.new_game()


## The three turns one after the other, with the enemy about and the company
## busy when the relief comes: only the end of each is played.
func _play_tour(mode: String) -> void:
	Game.new_game(mode, "line")
	Game.vision.real_throttle = false
	var G := Game.G
	Game.rng.seed = 77
	var problems := {}
	for turn in 3:
		G.dayCount = Billets.last_day(turn)
		G.dayMinute = 1200.0
		G.ai.timer = 60.0
		var t := 0.0
		while t < 700.0 and G.result == "" and not Game.billets.resting():
			run_for(10.0, func(): return Game.billets.resting())
			t += 10.0
			if not Game.billets.resting():
				_soak_act(G)
			for p in _soak_problems(G):
				problems[p] = true
		if G.result != "" or not Game.billets.resting():
			break
		_march_back(Game.shuffled(Billets.ORDER).slice(0, 3))
		Game.billets.take_over()
		check(G.dayCount == Billets.first_day(turn + 1), "%s: turn %d begins on day %d" % [mode, turn + 2, G.dayCount])
		for i in 4:
			run_for(10.0)
			_soak_act(G)
			for p in _soak_problems(G):
				problems[p] = true
	check(problems.is_empty(), "%s: nothing is left inconsistent %s" % [mode, problems.keys()])
	check(G.result != "", "%s: the tour comes to its end (%s)" % [mode, G.endTitle])


func _test_whole_tour() -> void:
	_play_tour("classic")


func _test_whole_scripted_tour() -> void:
	_play_tour("scripted")


# ---------- a run of three postings ----------

## Into the first (or a named) sector of a run, with something named or not.
func _posted(sector := "", kit: Array = []) -> Dictionary:
	if not Game.postings.on() or not Game.billets.resting():
		Game.new_game("run", "line")
		Game.vision.real_throttle = false
	var run: Dictionary = Game.G.run
	if sector != "":
		run.offers[0] = sector
	run.picked = []
	run.draw = kit + run.draw.filter(func(k): return not k in kit)
	Game.postings.choose(run.offers[0])
	for k in run.draw.slice(0, run.picks):
		Game.postings.pick(k)
	Game.postings.march_up()
	Game.billets.take_over()
	return Game.G


func _test_postings() -> void:
	var P := Game.postings
	Game.new_game("run", "line")
	var G := Game.G
	check(P.on() and Game.billets.resting() and not G.running, "a run begins with a choice")
	check(G.run.offers.size() == 3 and G.run.offers.all(func(id): return Postings.SECTORS[id].hard == 0), "of three of the milder sectors")
	check(G.run.draw.size() == 3 and G.run.picks == 1, "and of one thing out of three")
	check(not P.march_up(), "nobody marches before it is made")
	P.choose("redoubt")
	check(G.run.choice == "", "only what is offered can be chosen")
	P.pick(G.run.draw[0])
	P.pick(G.run.draw[1])
	check(G.run.picked.size() == 1, "and no more than is allowed")
	G = _posted("marsh", ["gun"])
	check(G.running and not Game.billets.resting() and G.dayCount == 1 and G.dayMinute == 360.0, "the first posting starts on the first morning")
	check(Game.combat.guns(2).size() == 2 and not Game.combat.gun_crew(2, 1).is_empty(), "the second machine gun stands manned in the front line")
	check(G.trenches[2].water > 30.0 and Game.in_t(5, 1).size() + Game.in_t(4, 1).size() == 10, "the marsh is wet, and thinly held")
	check(G.week.objectives[0].type == "posting" and not G.week.objectives.any(func(o): return o.type in ["capture", "hold"]), "its task is the first of the orders")
	run_for(3.0)
	check(G.week.objectives[0].status == "active", "which is not done yet")
	# Works, the task and a death; then the relief.
	G.nextHQOrder = 1e6
	for t in [1, 2]:
		G.trenches[t].project = {"type": "drain", "level": 1}
		Game.duties.complete_work(t)
	run_for(0.5)
	check(G.week.objectives[0].status == "complete", "both lines drained: the task is done")
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var lost: Dictionary = men[0]
	Game.combat.casualty(lost, 300, 260, "by shellfire")
	lost.alive = false
	men = men.filter(func(s): return s.alive)
	men[0].xp = 2
	G.standing = 70.0
	G.dayCount = 4
	G.dayMinute = 1439.99
	G.ai.timer = 1e6
	run_for(0.3)
	check(Game.billets.resting() and G.run.index == 1 and G.run.picks == 2 and G.run.draw.size() == 4, "a task done allows two things out of four")
	check(G.run.offers.size() == 3 and not "marsh" in G.run.offers, "among sectors not seen before")
	check(not "gun" in G.run.draw, "and nothing the company already has")
	var ids: Array = men.map(func(s): return s.id)
	var names: Array = men.map(func(s): return s.name)
	# Saved out of the line, it comes back to the same choices.
	var C := Game.campaign
	C.save_path = "user://test-run.tmp"
	C.save_game()
	var offers: Array = G.run.offers.duplicate()
	Game.new_game()
	check(not Game.postings.on() and Game.level() == Config.DIFFICULTY_LEVELS.line, "another game has nothing of the run")
	C.load_game()
	G = Game.G
	check(G.run.offers == offers and Game.billets.resting(), "a saved run offers what it offered")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(C.save_path))
	C.save_path = "user://mud-and-wire.save"
	G = _posted("ridge", ["battery", "pioneers"])
	check(Config.map.id == "ridge" and G.map == "ridge" and G.dayCount == 11 and G.F == 2, "the second posting is on other ground, ten days on")
	check(ids.all(func(id): return Game.by_id(id) != null) and names == ids.map(func(id): return Game.by_id(id).name), "the men who lived come along")
	check(Game.by_id(ids[0]).xp == 2 and G.standing > 60.0, "with what they learned, and the captain's standing")
	check(not G.trenches[2].drain and G.trenches[2].upgrade == 1 and G.trenches[2].water == 0.0, "the works stay behind, but two of them raise the next front line")
	check(Game.combat.guns(2).size() == 2 and G.sides[0].shellCapacity == 18 and G.sides[0].shells == 18, "what lasts is there again")
	check(Game.duties.work("upgrade").dur == 40 and Duties.WORKS.upgrade.dur == 120, "pioneers work faster")
	check(G.trenches[3].upgrade == 1 and G.men.all(func(s): return s.side == 1 or (s.t >= 0 and s.t <= 2)), "a later enemy is stronger, and every man has a place")
	run_for(30.0)
	# The enemy breaks: the posting is over, not the run.
	Game.finish("The enemy company breaks.", true)
	check(G.result == "" and G.run.broken, "breaking the enemy does not end the run")
	G.assault = [null, null]
	run_for(0.5)
	check(Game.billets.resting() and G.run.log[-1].met and G.run.index == 2, "it ends the posting early, with its task done")
	G = _posted("redoubt", [])
	check(G.dayCount == 21 and Game.combat.guns(3).size() == 2 and G.trenches[3].upgrade == 3, "the redoubt is what it is said to be")
	G.F = 3
	G.trenches[3].captured = true
	G.nextHQOrder = 1e6
	G.ai.timer = 1e6
	G.dayCount = 24
	G.dayMinute = 1439.99
	run_for(0.5)
	check(G.endTitle == "RELIEVED" and G.run.log.size() == 3 and P.tasks_done() == 3, "after the third the run is graded")
	check(P.ground() == G.run.log.reduce(func(sum, l): return sum + l.ground, 0) and P.ground() >= 1, "on all the ground gained")
	check(C.closing_stats()[0][1].size() == 3 and G.verdict.lines.any(func(l): return "Tasks" in l[0]), "and on its tasks")
	# Losing one is the end.
	G = _posted_anew("wood")
	Game.finish("The sector is lost.", false)
	check(G.result != "" and not G.won and P.record().size() == 1, "a sector lost ends the run")
	Game.new_game()
	check(Config.map.id == Config.FIRST_MAP, "and the next game is on the usual ground")


func _posted_anew(sector: String, kit: Array = []) -> Dictionary:
	Game.new_game("run", "line")
	return _posted(sector, kit)


## A posting is short: an upgrade there is done in a minute, and is worth two levels.
func _test_posting_works() -> void:
	Game.new_game("campaign", "line")
	check(Game.duties.work("upgrade").dur == 120.0 and Game.postings.upgrade_levels() == 1, "in the tour an upgrade is what it was")
	var G := _posted_anew("wood", ["stores"])
	G.ai.timer = 1e6
	G.nextHQOrder = 1e6
	G.nextShell = 1e6
	var D := Game.duties
	check(D.work("upgrade").dur == 60 and D.work("dugout").dur == 75, "in a run works take half the time")
	check(D.work("repair").dur == 60.0, "but for the repairs, which fill shell holes meanwhile")
	for goal in [2, 3]:
		# The last party walks back first.
		run_for(60.0, func(): return D.work_block("upgrade", 1) == "")
		check(D.start_trench_work("upgrade", 1), "an upgrade is begun (%s)" % D.work_block("upgrade", 1))
		check(G.trenches[1].project.level == goal, "toward level %d" % goal)
		run_for(120.0, func(): return G.trenches[1].project == null)
		check(G.trenches[1].upgrade == goal, "the trench stands at level %d" % goal)
	check(D.work_block("upgrade", 1) == "Maximum level reached", "and that is as strong as it gets")
	check(G.run.works == 2 and Game.postings.levels_earned() == 1, "the two count for the next front line")


## Every sector is laid as described, and runs.
func _test_sectors() -> void:
	for id: String in Postings.SECTORS:
		var S: Dictionary = Postings.SECTORS[id]
		check(Config.MAPS.has(S.map) and Postings.TASKS.has(S.task), "%s has its ground and its task" % id)
		var G := _posted_anew(id, ["draft"])
		check(not Game.postings.task_met(), "%s: the task is still to do" % id)
		check(G.sides[0].shells == mini(12, 6 + int(S.get("shells", 0))) and G.men.filter(func(s): return s.side == 0).size() == 22 + int(S.get("men", 0)), "%s: what comes with it" % id)
		near(Game.level().enemyRate, float(S.get("rate", 1.0)), "%s: how bold the enemy is" % id)
		var problems := {}
		G.ai.timer = 30.0
		for i in 12:
			run_for(10.0)
			_soak_act(G)
			for p in _soak_problems(G):
				problems[p] = true
		check(problems.is_empty(), "%s: nothing is inconsistent %s" % [id, problems.keys()])
		# Sappers find none of it broken.
		G = _posted_anew(id, ["sappers"])
		check(range(3).all(func(t): return G.trenches[t].cond == 100.0 and G.trenches[t].water == 0.0) and Game.route_state(1, "top") == "ok", "%s: sappers put it right" % id)
	Game.new_game()


func _test_whole_run() -> void:
	Game.new_game("run", "line")
	Game.rng.seed = 41
	var problems := {}
	for turn in 3:
		var G := _posted()
		G.dayCount = Billets.last_day(turn)
		G.dayMinute = 1250.0
		G.ai.timer = 40.0
		var t := 0.0
		while t < 600.0 and G.result == "" and not Game.billets.resting():
			run_for(10.0, func(): return Game.billets.resting())
			t += 10.0
			if not Game.billets.resting():
				_soak_act(G)
			for p in _soak_problems(G):
				problems[p] = true
		if G.result != "":
			break
	check(problems.is_empty(), "a whole run leaves nothing inconsistent %s" % [problems.keys()])
	check(Game.G.result != "", "and comes to its end (%s)" % Game.G.endTitle)
	Game.new_game()


## Not a check: how a company that does nothing fares in each sector
## (--only=_measure_sectors --part=I/N).
func _measure_sectors() -> void:
	var part := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	var ids: Array = Postings.SECTORS.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sector="):
			ids = [arg.trim_prefix("--sector=")]
			part = 0
	for k in ids.size():
		if k % 5 != part:
			continue
		Game.new_game("run", "line")
		Game.G.run.index = Postings.SECTORS[ids[k]].hard
		var G := _posted(ids[k], ["stores"])
		G.nextHQOrder = 1e6
		G.ai.timer = 60.0
		run_for(600.0, func(): return G.result != "")
		print("MEASURE %s: front %d, ours %d, theirs %d, dead %d, thrown back %d, morale %d, food %d, %s" % [ids[k], G.F, Game.in_t(0, 0).size() + Game.in_t(1, 0).size() + Game.in_t(2, 0).size(),
			G.men.filter(func(s): return s.alive and s.side == 1).size(), G.week.confirmedDeaths, G.week.repelled, G.sides[0].morale, G.sides[0].rations, G.result])


## Not a check: how often ten men take the enemy front line at midday in the
## sectors that ask for it, in odd parts with its machine guns out first
## (--only=_measure_attacks --part=0..11).
func _measure_attacks() -> void:
	var part := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	var id: String = ["ridge", "craters", "redoubt", "street", "spur", "wood", "fields"][floori(part / 2.0)]
	var won := 0
	for trial in 7:
		Game.new_game("run", "line")
		Game.G.run.index = Postings.SECTORS[id].hard
		var G := _posted(id, ["draft"])
		G.dayMinute = 720.0
		G.ai.timer = 1e6
		G.nextShell = 1e6
		G.nextHQOrder = 1e6
		var party: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.role == "line").slice(0, 10)
		for s in party:
			s.t = 2
			s.fixedSpot = null
			s.grenades = 1
		if part % 2 == 1:
			for g in Game.combat.guns(3):
				g.mgDestroyed = true
		Game.combat.launch(0, party.map(func(s): return s.id))
		run_for(260.0, func(): return G.assault[0] == null)
		won += int(G.F >= 3)
	print("MEASURE %s, %s: %d of 7 won" % [id, "guns out" if part % 2 == 1 else "head-on", won])


# ---------- the ruined houses ----------

func _village() -> Dictionary:
	Game.new_game("sandbox", "line", "village")
	Game.vision.real_throttle = false
	Game.G.sandbox.frozen = true
	Game.G.nextShell = 1e6
	return Game.G


## The length of path `pts` that lies inside a standing house.
func _through_walls(pts: Array) -> int:
	var n := 0
	for k in 201:
		if Game.ruins.inside(Combat.route_point(pts, k / 200.0)) >= 0:
			n += 1
	return n


func _test_ruins() -> void:
	var G := _village()
	var U := Game.ruins
	check(G.houses.size() == Config.map.houses.size() and U.between(0) and not U.between(5), "the village has its houses, some between the lines")
	for t in Game.landscape.trees():
		if Ruins.on_ground(Vector2(t.x, t.y)):
			check(false, "no tree grows in a house")
			break
	for h in G.houses:
		if h.y > 0 and h.y < 520:
			var clear := true
			for row in Raids.LINK_ROWS.values():
				clear = clear and absf(h.y - row) > 45.0
			check(clear and h.x - Ruins.HALF.x >= Game.combat.wire_x(2) + 20 and h.x + Ruins.HALF.x <= Game.combat.wire_x(3) - 20, "the house at %d, %d stands clear of the wire and the ways to be dug" % [h.x, h.y])
	# Round a house and never through it.
	var bad := 0
	for y in range(20, 500, 7):
		for far in [y, 300, 60, 440]:
			var a := Vector2(346, y)
			if _through_walls([a] + U.way(a, Vector2(690, far))) > 0:
				bad += 1
	check(bad == 0, "no way over the open leads through a house (%d do)" % bad)
	var h: Dictionary = G.houses[0]
	var c := Vector2(h.x, h.y)
	var spot: Vector2 = U.places(0, 1.0)[0]
	var way := [Vector2(346, 100)] + U.way(Vector2(346, 100), spot)
	var walls := 0
	for k in 400:
		var p := Combat.route_point(way, k / 400.0)
		var q := Combat.route_point(way, (k + 1) / 400.0)
		if (U.inside(p) >= 0) != (U.inside(q) >= 0) and absf(p.y - c.y) > 3.0:
			walls += 1
	check(way[-1] == spot and walls == 0, "a man goes in by the door")
	var at := Vector2(346, 62)
	for k in 200:
		at = U.toward(at, Vector2(600, 62), 2.0)
	check(at.distance_to(Vector2(600, 62)) < 0.1, "step by step he gets round it")
	# It blocks sight, from either side, until it is down.
	var mine: Dictionary = Game.in_t(2, 0)[0]
	var a := {"x": c.x - 60, "y": c.y}
	var b := {"x": c.x + 60, "y": c.y}
	Game.vision.update(true)
	var wall = Game.vision.block(mine, a, b)
	check(wall != null and wall.reason == "Ruined house", "nobody sees through a house")
	check(Game.vision.block(mine, {"x": c.x + 10, "y": c.y}, b) == null, "a man inside sees out")
	var craters: int = G.craters.size()
	var hit := {"x": c.x, "y": c.y, "tx": c.x, "ty": c.y, "side": 0, "kind": "ground", "idx": 2}
	Game.artillery.impact(hit.duplicate())
	check(Ruins.state(h) == 1 and G.craters.size() == craters, "one shell breaks a house and digs no hole")
	Game.artillery.impact(hit.duplicate())
	check(not Ruins.standing(h), "a second brings it down")
	Game.artillery.impact(hit.duplicate())
	check(G.craters.size() == craters + 1, "the next digs into the heap")
	Game.vision.update(true)
	check(Game.vision.block(mine, a, b) == null, "and there is nothing left to hide behind")
	check(U.way(Vector2(c.x - 90, c.y), Vector2(c.x + 46, c.y)).size() == 1, "men go straight over the heap")
	# An attack uses the houses, and nobody walks through a wall.
	G = _village()
	for g in Game.combat.guns(3):
		g.mgDestroyed = true
	var party: Array = Game.in_t(2, 0).filter(func(s): return s.role == "line")
	for s in Game.in_t(1, 0):
		if s.role == "line" and party.size() < 9:
			s.t = 2
			party.append(s)
	Game.settle_friendly_billets()
	var count := {"housed": 0, "jumped": 0, "pierced": 0}
	var last := {}
	Game.combat.launch(0, party.map(func(s): return s.id))
	run_for(150.0, func():
		if G.assault[0] == null or G.assault[0].engaged:
			# In the far trench they fight, and move as they will.
			last.clear()
			return G.assault[0] == null
		for s in party:
			if not s.alive or s.role != "assault":
				last.erase(s.id)
				continue
			var p := Game.pos_of(s)
			var now := Vector2(p.x, p.y)
			if last.has(s.id):
				count.jumped += int(now.distance_to(last[s.id]) > 14.0)
				var was: int = U.inside(last[s.id])
				var i: int = U.inside(now)
				if i != was:
					var box: Dictionary = G.houses[maxi(i, was)]
					count.pierced += int(absf(now.y - box.y) > 12.0)
			last[s.id] = now
			if U.inside(now) >= 0 and p.get("cover", false):
				count.housed += 1
		return false)
	check(count.housed > 0, "attackers take cover in the houses")
	check(count.jumped == 0 and count.pierced == 0, "they get there on foot and by the doors (%d jumps, %d walls)" % [count.jumped, count.pierced])


func _test_marksmen() -> void:
	var G := _village()
	var U := Game.ruins
	G.dayMinute = 720.0
	check(U.blocker(0) != "", "no marksman goes out by day")
	G.dayMinute = 1320.0
	for s in Game.in_t(1, 0).filter(func(x): return x.role == "line").slice(0, 4):
		s.t = 2
	Game.settle_friendly_billets()
	check(U.blocker(0) == "", "at night one can (%s)" % U.blocker(0))
	check(U.send(0), "he sets out")
	var p: Dictionary = U.ours()
	var man: Dictionary = Game.by_id(p.ids[0])
	var strength: int = Game.in_t(2, 0).size()
	check(man.role == "marksman" and not U.send(1), "one house at a time")
	run_for(90.0, func(): return p.phase == "in")
	check(p.phase == "in" and U.inside(p.at[man.id]) == 0, "he is in the house")
	G.dayMinute = 600.0
	G.dayCount += 1
	# Counted by man: another may step into a place at once.
	var enemies: Array = Game.in_t(3, 1)
	var lost := func() -> bool: return enemies.any(func(x): return not x.alive or x.wounded or x.t != 3)
	var before: float = man.rounds
	man.rounds = 60
	for k in 40:
		p.clock = 0.0
		p.shots = 0
		# So many shots would bring the guns down on him.
		run_for(1.5, func():
			G.shells = []
			return false)
		if lost.call():
			break
	check(lost.call(), "his fire tells on their front line")
	check(man.rounds < 60 and before > 0, "and uses his rounds")
	G.houses[0].hp = 100.0
	G.dayMinute = 1330.0
	p.since = Ruins.WATCH + 1.0
	run_for(1.0)
	check(p.phase == "back", "the next night he comes in")
	run_for(120.0, func(): return man.role == "line")
	check(man.role == "line" and man.t == 2 and U.ours() == null and Game.in_t(2, 0).size() == strength + 1, "and is back in his trench (%s, %d)" % [man.role, man.t])
	# Theirs: found by his fire, and shelled out.
	U.put_in(1)
	var foe: Dictionary = G.posts.back()
	var enemy: Dictionary = Game.by_id(foe.ids[0])
	check(U.known_enemy(foe.house) != null and U.marks().size() == 1, "an enemy marksman we know of is marked")
	var h: Dictionary = G.houses[foe.house]
	for k in 2:
		Game.artillery.impact({"x": h.x, "y": h.y, "tx": h.x, "ty": h.y, "side": 0, "kind": "ground", "idx": 2})
	check(not Ruins.standing(h) and U.post_in(foe.house) == null, "two shells drive him out")
	run_for(120.0, func(): return not enemy.alive or enemy.role == "line")
	check(not enemy.alive or enemy.role == "line" and enemy.t == 3, "dead, or home in his trench")
	# Two men clear a house.
	G.dayMinute = 1330.0
	var cleared := 0
	for k in 12:
		G.posts = []
		for s in G.men:
			if s.role == "marksman":
				s.role = "line"
		while Game.in_t(2, 0).filter(func(s): return s.role == "line" and not s.wounded).size() < 7:
			Game.mk(0, 2)
		while Game.in_t(3, 1).size() < 5:
			Game.mk(1, 3)
		U.put_in(1)
		var held: Dictionary = G.posts.back()
		if not U.send(held.house, true):
			break
		var two: Dictionary = U.ours()
		for id in two.ids:
			two.at[id] = two.goals[id]
		run_for(0.3)
		cleared += int(held.phase == "back" or held.ids.is_empty())
	check(cleared >= 6, "two men mostly clear a house (%d of 12)" % cleared)
	# Nobody is left out when the company leaves the line, nor when the front moves.
	G = _village()
	U.put_in(0)
	U.put_in(1)
	U.clear()
	check(not G.men.any(func(s): return s.role == "marksman") and G.posts.is_empty(), "nobody is left behind at the relief")
	U.put_in(0)
	U.put_in(1)
	G.F = 3
	run_for(1.0)
	check(G.posts.is_empty() and not G.men.any(func(s): return s.alive and s.role == "marksman"), "nor when the front moves")
