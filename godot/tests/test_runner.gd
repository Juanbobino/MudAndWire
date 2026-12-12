extends Node
## Headless checks for the ported rules. Run from the repository root:
##   godot --headless --path godot res://tests/test_runner.tscn
## Exits with code 0 when every check passes, 1 otherwise.
##
## Reference numbers come from the original JavaScript (src/movement-and-work.js).

var _failures := 0
var _checks := 0


func _ready() -> void:
	_test_geometry()
	_test_new_game()
	_test_routes()
	_test_moves()
	_test_terrain()
	print("%d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures else 0)


func check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS ", label)
	else:
		_failures += 1
		printerr("FAIL ", label)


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


func _test_terrain() -> void:
	var mesh := TrenchTerrain.build(Game.trench_points, [0, 1, 2, 3])
	check(mesh.get_surface_count() == 1, "terrain mesh builds")
	var floor := TrenchTerrain.height_at(Vector2(Game.trench_x_at(2, 258), 258), Game.trench_points, [0, 1, 2, 3])
	near(floor, -TrenchTerrain.DEPTH, "trench floor is recessed")
	var field := TrenchTerrain.height_at(Vector2(500, 258), Game.trench_points, [0, 1, 2, 3])
	near(field, 0.0, "no man's land is ground level")
