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
	_test_combat_rules()
	_test_sight()
	_test_trench_capture()
	_test_enemy_assault()
	_test_friendly_assault()
	_test_artillery()
	_test_sound()
	_test_supplies()
	_test_works()
	_test_rest()
	_test_hospital()
	_test_rotation()
	_test_support()
	_test_deployment()
	_test_stretcher()
	_test_soak()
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


## Runs the simulation for up to `seconds`, stopping early when `until` returns true.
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
	check(G.assault[0] == null and G.sides[0].cool.attack > 0, "the assault ends and the company rests")
	check(G.men.filter(func(x): return x.side == 0 and x.t == 3 and x.role == "line").size() == ids.size(), "the attackers hold the captured line")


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
	check(G.shells.is_empty() and G.craters.size() == 1, "the shell lands and leaves a crater")
	check(G.craters[0].payload == "he" and G.craters[0].radius >= 16 and G.craters[0].radius <= 23, "a high-explosive crater is 16 to 23 across")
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
	# The campaign opens on Thursday 1 June 1916; replacements come on Tuesdays.
	check(Command.weekday(1) == 4, "day 1 is a Thursday")
	check(Command.date_text(1) == "Thursday 1 Jun", "day 1 is Thursday 1 June")
	check(Command.date_text(31) == "Saturday 1 Jul", "day 31 rolls into July")
	check(G.calendarEvents.any(func(e): return e.type == "arrival" and e.day == 6 and e.count == 3), "three replacements are expected on Tuesday, day 6")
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
	var got := C.receive_reinforcements(30)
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
	check(D.work_block("wire", 2) == "Front-line wiring only after dark", "front-line wiring waits for dark")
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
	check(front.role == "sleep" and Game.pos_of(front).get("frame", "") == "prone", "without a dugout he dozes on the fire-step")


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
	check(D.rotation_plan(2, 1).reason == "A rotation is already underway.", "one rotation at a time")
	run_for(90.0, func(): return G.rotation == null)
	check(G.rotation == null, "the relief completes")
	check(out_ids.all(func(id): return Game.by_id(id).t == 1) and in_ids.all(func(id): return Game.by_id(id).t == 2), "the parties exchange lines")


func _test_support() -> void:
	var G := _quiet_game()
	var C := Game.command
	near(G.commandSupport.trust, 55.0, "battalion starts receptive")
	C.record_result("capture")
	near(G.commandSupport.trust, 61.0, "a captured trench raises trust by 6")
	var n := C.new_meeting("supply")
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
	var shares := C.deployment_shares()
	near(shares[2], 50.0, "protect the front puts half the men forward")
	var targets := C.deployment_targets()
	check(targets[0] + targets[1] + targets[2] == C.deployment_population(), "targets account for every man")
	C.set_posture("protect")
	run_for(240.0, func(): return not G.deploymentAuto)
	check(not G.deploymentAuto and G.deploymentMessage == "The selected formation is in place.", "the formation is reached")
	check(Game.in_t(2, 0).size() == targets[2], "the front line holds its share")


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
	check(bearer.role in ["line", "medic"] and w.role == "hospital", "they are brought in and the wounded man goes to hospital")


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
