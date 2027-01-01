extends Node
## Game state and rules, ported from the JavaScript game in src/.
##
## The state dictionary `G` keeps the original key names (camelCase), so the
## remaining systems and the existing save format can be ported directly.
## Function names follow GDScript style; each notes the original it ports.

signal message_logged(text: String)
signal toast_requested(text: String)
signal game_started
signal selection_changed
## The front line moved: a trench changed hands.
signal front_changed
signal assault_launched(side: int)
signal grenade_burst(x: float, y: float)
signal game_over(text: String, won: bool)
## A sound the battle makes: kind as in soundPlay(), at map x, fired by side.
signal sound_event(kind: String, x: float, side: int)
signal craters_changed
## Something wanted in the sky now: "spotter" or "dogfight" (Sandbox).
signal sky_requested(what: String)
## The evening dispatch is read at seven (Command.evening_dispatch).
const DISPATCH_MINUTE := 19.0 * 60.0

## Original speed multipliers: the simulation runs this many ticks per frame.
const SPEEDS: Array[int] = [1, 2, 4, 8]
## Roles whose position the company's duties decide (duties.gd).
const DUTY_ROLES: Array[String] = ["work", "sleep", "waking", "restTravel", "rotation", "medic", "hospital", "rescue"]
## Largest frame step the simulation accepts (seconds), as in loop().
const MAX_FRAME_STEP := 0.06

var G: Dictionary = {}
var rng := RandomNumberGenerator.new()
var trench_points: Array[PackedVector2Array] = []
## Soldier sight (soldier-vision.js) and combat rules (simulation.js, assaults.js and others).
var vision := SoldierVision.new()
var combat := Combat.new()
var artillery := Artillery.new()
var duties := Duties.new()
var gun_crews := GunCrews.new()
var command := Command.new()
var raids := Raids.new()
var buildup := Buildup.new()
var standing := Standing.new()
var comforts := Comforts.new()
var prisoners := Prisoners.new()
var sandbox := Sandbox.new()
var campaign := Campaign.new()
var billets := Billets.new()
var postings := Postings.new()
var life := TrenchLife.new()
var mutiny := Mutiny.new()
var landscape := Landscape.new()
var ruins := Ruins.new()
var fight := TrenchFight.new()
## While true (the journal is open) the battlefield clock is held, as in the original's dispatches.
var held := false

var _sid := 0
var _name_pool: Array = []
var _by_id: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	for arg in OS.get_cmdline_user_args():
		# --seed=N: the same battle every time (tools/check_textures.py).
		if arg.begins_with("--seed="):
			rng.seed = int(arg.get_slice("=", 1))
	use_map(Config.FIRST_MAP)


## Puts a battlefield in play (FieldMap).
func use_map(id: String) -> void:
	Config.use_map(id)
	trench_points.clear()
	for path in Config.TRENCH_PATHS:
		trench_points.append(Config.parse_path(path))


func _process(delta: float) -> void:
	if G.is_empty() or not G.running or held:
		return
	var dt := clampf(delta, 0.0, MAX_FRAME_STEP)
	var steps: int = G.timeSpeed if _calm() else 1
	for i in steps:
		tick(dt)


# ---------- helpers (configuration.js) ----------

func rnd(a: float, b: float) -> float:
	return a + rng.randf() * (b - a)


func pick(items: Array) -> Variant:
	return items[rng.randi_range(0, items.size() - 1)]


func shuffled(items: Array) -> Array:
	var out := items.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = out[i]
		out[i] = out[j]
		out[j] = swap
	return out


func msg(text: String) -> void:
	G.feed.push_front({"at": G.seconds, "minute": G.dayMinute, "text": text})
	if G.feed.size() > 60:
		G.feed.resize(60)
	message_logged.emit(text)


func toast(text: String) -> void:
	toast_requested.emit(text)


# ---------- state (initial-state.js) ----------

## Ports mk(): creates a soldier and adds him to the company.
func mk(side: int, t: int, role := "line", xp := 0) -> Dictionary:
	_sid += 1
	var s := fresh_man(_sid, side, t, role, xp)
	if side == 0:
		if _name_pool.is_empty():
			_name_pool = shuffled(Config.SURNAMES.split(","))
		s.name = Config.INITIALS[rng.randi_range(0, Config.INITIALS.length() - 1)] + ". " + _name_pool.pop_back()
		if G.seconds > 0:
			G.dayArrivals += 1
			G.campaignArrivals += 1
	G.men.append(s)
	_by_id[s.id] = s
	return s


## A man fit, rested and with nothing to do.
func fresh_man(id: int, side: int, t: int, role: String, xp: int) -> Dictionary:
	return {
		"id": id, "side": side, "t": t, "role": role, "xp": xp,
		"joinedDay": G.dayCount, "morale": 75.0, "rounds": 10, "reloadProgress": 0.0,
		"fat": 0.0, "wounded": false, "shaken": 0.0, "alive": true, "heal": 0.0,
		"job": null, "idle": null, "idleNext": G.get("seconds", 0.0) + rnd(4, 24),
		"fixedSpot": null, "moveTarget": null,
		"mgGun": 0, "injury": null, "rescuedBy": null, "bleed": 0.0, "severe": false,
		"grenades": 0, "grenadeReady": 0.0, "grenadeIssue": 0.0, "grenadeThrowUntil": -1.0,
		"visionFiredAt": -100.0, "visionExposureUntil": -1.0, "firedAt": -100.0,
		"rest": null, "workTravel": null, "nextRestAt": G.get("seconds", 0.0) + 45.0 + (id * 23) % 100,
		"hospitalHome": null, "recoverAt": 0.0, "recoveryEstimate": 0.0, "evacWaiting": "",
	}


func fresh_trenches() -> Array:
	var trenches: Array = []
	for i in Config.XS.size():
		trenches.append({
			"cond": 100.0, "upgrade": 0, "captured": false,
			"rifleStock": [100, 80, 0, 0, 80, 100][i],
			"mgAmmo": 120, "mgCapacity": 120, "consol": 100.0, "supp": 0.0,
			"mgClock": 0.0, "cover": 0.0, "stranded": false,
			"wire": 100.0 if i == 2 or i == 3 else 0.0,
			"dugout": i in [0, 1, 4, 5] or (i == 3 and not Config.map.caves.is_empty()), "op": false, "mgJam": 0.0,
			"water": 0.0, "drain": false, "waterNote": 0.0,
		})
	return trenches


func fresh_links() -> Array:
	var links: Array = []
	for i in 5:
		var hp := 0.0 if i == 2 else 100.0
		links.append({
			"hp": hp, "dug": i != 2,
			"routes": {"top": {"hp": hp, "dug": i != 2}, "bottom": {"hp": hp, "dug": i != 2}},
		})
	return links


func fresh_enemy_side() -> Dictionary:
	return {"reserve": 18, "mgReserve": 120, "morale": 75.0, "gasMasks": 100.0, "equipment": 100.0}


## The enemy company in its three trenches.
func raise_enemy() -> void:
	for pair in [[3, 3], [4, 6], [5, 6]]:
		for i in pair[1]:
			mk(1, pair[0])
		mk(1, pair[0], "mg")


## The difficulty in force: a posting of a run changes some of it (Postings).
func level() -> Dictionary:
	var run = G.get("run")
	return run.level if run != null and run.has("level") else Config.DIFFICULTY_LEVELS[G.difficulty]


## Ports init(): a fresh company, trenches and supplies.
func new_game(mode := "classic", difficulty := "line", map := Config.FIRST_MAP) -> void:
	if not Config.GAME_MODES.has(mode):
		mode = "classic"
	if not Config.DIFFICULTY_LEVELS.has(difficulty):
		difficulty = "line"
	use_map(map)
	_sid = 0
	_by_id.clear()
	_name_pool = shuffled(Config.SURNAMES.split(","))
	var trenches := fresh_trenches()
	var links := fresh_links()
	G = {
		"mode": mode, "difficulty": difficulty, "map": Config.map.id,
		"started": false, "running": false, "result": "", "won": false,
		"seconds": 0.0, "adminSeconds": 0.0, "dayMinute": 360.0, "timeSpeed": 1,
		"dayCount": 1, "acc": 0.0, "simAcc": 0.0,
		"wind": -1 if rng.randf() < 0.5 else 1,
		"weather": "Clear", "weatherLeft": 0.0,
		"nextEvent": rnd(180, 300), "nextShell": rnd(300, 540),
		"F": 2,
		"ui": {},
		"trenches": trenches, "links": links,
		"men": [], "moves": [], "retreats": [], "assault": [null, null],
		"gas": [], "shells": [], "bullets": [], "blasts": [], "impacts": [],
		"dead": [], "craters": [], "feed": [], "fallen": [], "pending": [],
		"selection": [], "raid": null, "raidRecords": [], "rescues": [],
		"hospitalRuns": [], "supplyRuns": [], "flare": null, "fog": 0.0, "storm": false, "surplusOffer": null,
		"standTo": false, "eraid": null, "smoke": [],
		"dayLosses": 0, "dayArrivals": 0, "campaignLosses": 0, "campaignArrivals": 0,
		"attackPending": false, "attackStage": null,
		"sides": [
			{
				"reserve": 18, "rations": Config.DIFFICULTY_LEVELS[difficulty].startingRations,
				"ammo": 30, "shells": 6, "shellCapacity": 12, "gunReload": 0.0,
				"mgReserve": 120, "morale": 75.0, "gasMasks": 100.0, "equipment": 100.0,
			},
			fresh_enemy_side(),
		],
	}
	for pair in [[2, 4], [1, 6], [0, 6]]:
		for i in pair[1]:
			mk(0, pair[0])
	for t in [0, 1, 2]:
		for s in G.men:
			if s.alive and s.side == 0 and s.t == t and s.role == "line":
				s.role = "mg"
				break
	var mine := shuffled(G.men.filter(func(s): return s.side == 0))
	for i in 4:
		mine[i].xp = 1
	mine[4].xp = 2
	raise_enemy()
	settle_friendly_billets()
	combat.init_state()
	artillery.init_state()
	duties.init_state()
	gun_crews.init_state()
	command.init_state()
	raids.init_state()
	buildup.init_state()
	standing.init_state()
	comforts.init_state()
	prisoners.init_state()
	sandbox.init_state()
	billets.init_state()
	campaign.init_state()
	life.init_state()
	landscape.init_state()
	vision.reset()
	held = false
	G.started = true
	G.running = true
	postings.init_state()
	game_started.emit()


# ---------- lookups (supplies-and-calendar.js) ----------

func by_id(id: int) -> Variant:
	return _by_id.get(id)


## Side holding trench t (0 = ours).
func owner(t: int) -> int:
	return 0 if t <= G.F else 1


## Soldiers garrisoning trench t for a side.
func in_t(t: int, side: int) -> Array:
	return G.men.filter(func(s): return s.alive and s.t == t and s.side == side and not (s.role in Config.OFF_MAP))


func tn(t: int) -> String:
	if t > 2 and t <= G.F:
		return "captured " + Config.TN[t].replace("enemy ", "")
	if t <= 2 and t > G.F:
		return "lost " + Config.TN[t]
	return Config.TN[t]


func is_rain() -> bool:
	return G.weather == "Heavy rain"


## A thunderstorm: heavy rain with lightning and a hard wind.
func is_storm() -> bool:
	return is_rain() and G.get("storm", false)


## Ports stockLine(): a line that holds the rifle ammunition stock.
func stock_line(t: int, side := 0) -> bool:
	if side == 0:
		return t <= 1 and t < G.F and owner(t) == 0
	return t >= 4 and t > G.F + 1 and owner(t) == 1


## Ports mwRouteState()/mwLinkState(): "ok", "damaged" or "cut".
func route_state(i: int, kind: String) -> String:
	var hp: float = G.links[i].routes[kind].hp
	return "ok" if hp >= 70 else ("damaged" if hp >= 30 else "cut")


func best_route(i: int) -> String:
	return "top" if G.links[i].routes.top.hp >= G.links[i].routes.bottom.hp else "bottom"


func link_state(i: int) -> String:
	return route_state(i, best_route(i))


## Ports mwGunCrew() for the first gun of a trench.
func crew_all(t: int) -> Array:
	return G.men.filter(func(s): return s.alive and not s.wounded and s.t == t and s.role == "mg" and s.side == owner(t) and int(s.get("mgGun", 0)) == 0)


func soldier_morale(s: Dictionary) -> float:
	return clampf(s.morale, 0.0, 100.0)


func _calm() -> bool:
	return not (G.assault[0] or G.assault[1] or G.raid or G.attackPending or not G.rescues.is_empty())


## Ports nightStrength(): 0 in full day, up to .68 at night.
func night_strength() -> float:
	var h: float = G.dayMinute / 60.0
	var light := clampf((h - 5.0) / 2.0, 0.0, 1.0) * clampf((19.0 - h) / 2.0, 0.0, 1.0)
	return 0.68 * (1.0 - light)


## Ports dayPhase().
func day_phase() -> String:
	var h: float = G.dayMinute / 60.0
	if h >= 5 and h < 7:
		return "DAWN"
	if h >= 7 and h < 17:
		return "DAY"
	if h >= 17 and h < 19:
		return "DUSK"
	return "NIGHT"


func is_night() -> bool:
	return night_strength() > 0.4


func flare_light_at(x: float, y: float) -> bool:
	var flare = G.flare
	if flare == null or not flare.get("lit", false):
		return false
	return pow((x - flare.x) / 170.0, 2) + pow((y - flare.y) / 122.0, 2) <= 1.0


## Ports centralSapBuilt(): the sap across no man's land once the enemy front line is ours.
## It is through once the parties digging from either end have met (Raids.link_dug).
func central_sap_built() -> bool:
	return G.trenches[3].captured and G.F >= 3 and G.trenches[3].consol >= Raids.LINK_THROUGH


func gun_crew(t: int, index := 0) -> Array:
	return combat.gun_crew(t, index)


## Ports later(): runs an order after a delay (dispatchPending).
func later(delay: float, kind: String, data := {}) -> void:
	G.pending.append({"at": G.seconds + delay, "kind": kind, "data": data})


func _dispatch_pending(p: Dictionary) -> void:
	match p.kind:
		"sandboxShell":
			artillery._enemy_bombardment()
		"assault":
			combat.dispatch_assault(p.data)
		"gun":
			artillery.fire(p.data.shell)
			campaign.on_shell_fired(p.data.shell)
			msg(p.data.message)
		"headquarters":
			campaign.receive_order(p.data.type)
		"serviceMasks":
			G.sides[0].gasMasks = minf(100.0, G.sides[0].gasMasks + 35.0)
			msg("The serviced gas masks return to the hospital stores, ready for issue.")


## Ports finish(): the game ends.
func finish(text: String, won: bool) -> void:
	if G.result != "" or sandbox.blocks_finish(won) or postings.breaks_through(text, won):
		return
	G.running = false
	G.result = text
	G.won = won
	campaign.on_finish(text)
	msg(text)
	game_over.emit(text, won)


## Ports tourLoad(): replaces the battle with a saved one.
func restore(game: Dictionary, sid: int, name_pool: Array) -> void:
	G = game
	# Games saved before there were maps were fought on the first.
	use_map(G.get("map", Config.FIRST_MAP))
	if not G.has("billets"):
		# From before the company went in and out of the line by turns.
		billets.init_state()
		billets.lay_calendar()
	_sid = sid
	_name_pool = name_pool
	_by_id.clear()
	for s in G.men:
		_by_id[s.id] = s
	vision.reset()
	game_started.emit()
	front_changed.emit()
	craters_changed.emit()
	selection_changed.emit()


## Drops the dead from the company roll.
func purge_dead() -> void:
	if not G.men.any(func(s): return not s.alive):
		return
	for s in G.men:
		if not s.alive:
			_by_id.erase(s.id)
	G.men = G.men.filter(func(s): return s.alive)


# ---------- trench geometry (movement-and-work.js, terrain-art.js) ----------

## Ports trenchXAt(): x of trench t's centre-line at depth y.
func trench_x_at(t: int, y: float) -> float:
	if t < 0 or t >= trench_points.size():
		return Config.XS[clampi(t, 0, 5)]
	var pts := trench_points[t]
	var v := clampf(y, 80.0, 470.0)
	for i in range(1, pts.size()):
		if v <= pts[i].y:
			var a := pts[i - 1]
			var b := pts[i]
			var span := b.y - a.y
			var p := (v - a.y) / (span if span != 0.0 else 1.0)
			return a.x + (b.x - a.x) * p
	return pts[pts.size() - 1].x


func rifle_crate_positions(t: int) -> Array:
	return [140.0, 420.0].map(func(y): return {"x": trench_x_at(t, y) - 21.0, "y": y})


func trench_billet(t: int, y: float) -> Dictionary:
	return {"t": t, "x": trench_x_at(t, y), "y": y}


func standing_overlap(a: Dictionary, b: Dictionary) -> bool:
	return absf(a.x - b.x) < 24.0 and absf(a.y - b.y) < 35.0


func billet_clear_of_crates(spot: Dictionary, t: int) -> bool:
	if not stock_line(t):
		return true
	for crate in rifle_crate_positions(t):
		if absf(spot.x - crate.x) < 20.0 and absf(spot.y - crate.y) < 28.0:
			return false
	return true


func trench_waiting_spots(t: int) -> Array:
	var spots := []
	for y in Config.BILLET_ROWS:
		var spot := trench_billet(t, y)
		if billet_clear_of_crates(spot, t):
			spots.append(spot)
	return spots


func valid_trench_billet(spot: Variant, t: int) -> bool:
	if not (spot is Dictionary) or int(spot.get("t", -99)) != t:
		return false
	var on_row := false
	for y in Config.BILLET_ROWS:
		if is_equal_approx(spot.y, y):
			on_row = true
			break
	return on_row and absf(spot.x - trench_x_at(t, spot.y)) < 0.01 and billet_clear_of_crates(spot, t)


## Ports machineGunCrewSpot() as emplacements-and-wire.js overrides it: the
## operator stands at the billet nearest the gun and the loader beside him.
func machine_gun_crew_spot(s: Dictionary) -> Dictionary:
	var index: int = s.get("mgGun", 0)
	var gun_y: float = Combat.GUN_POSITIONS[index] if index < Combat.GUN_POSITIONS.size() else Combat.GUN_POSITIONS[0]
	var operator_y: float = Config.BILLET_ROWS[0]
	for y in Config.BILLET_ROWS:
		if absf(y - (gun_y - 6.0)) < absf(operator_y - (gun_y - 6.0)):
			operator_y = y
	var slot := maxi(0, gun_crew(s.t, index).find(s))
	return trench_billet(s.t, operator_y + 35.0 * mini(slot, 1))


## Ports reservedWaitingSpots(): places already claimed in trench t.
func reserved_waiting_spots(t: int, except_ids: Array = []) -> Array:
	var reserved := []
	for soldier in G.men:
		if not soldier.alive or soldier.id in except_ids or soldier.side != owner(t):
			continue
		if soldier.role == "mg":
			if soldier.t == t:
				reserved.append(machine_gun_crew_spot(soldier))
			continue
		for spot in [soldier.fixedSpot, soldier.get("walkTarget"), soldier.moveTarget]:
			if valid_trench_billet(spot, t):
				reserved.append(spot)
	return reserved


## Ports chooseWaitingSpot(): the free place nearest the preferred depth.
## A man strolling along the trench holds the place he left as well as the one
## he makes for; when nothing else is free, he gives up the one he left.
func choose_waiting_spot(t: int, preferred_y: float, except_ids: Array = [], extra: Array = []) -> Variant:
	var spot = _free_waiting_spot(t, preferred_y, except_ids, extra)
	if spot != null:
		return spot
	for s in G.men:
		if s.alive and s.t == t and s.side == owner(t) and s.role == "line" and s.has("localWalk") and not s.id in except_ids \
				and valid_trench_billet(s.get("walkTarget"), t) and s.fixedSpot != s.walkTarget:
			s.fixedSpot = s.walkTarget.duplicate()
			spot = _free_waiting_spot(t, preferred_y, except_ids, extra)
			if spot != null:
				return spot
	return null


func _free_waiting_spot(t: int, preferred_y: float, except_ids: Array, extra: Array) -> Variant:
	var used := reserved_waiting_spots(t, except_ids) + extra
	var spots := trench_waiting_spots(t)
	spots.sort_custom(func(a, b): return absf(a.y - preferred_y) < absf(b.y - preferred_y))
	for spot in spots:
		var free := true
		for other in used:
			if standing_overlap(spot, other):
				free = false
				break
		if free:
			return spot
	return null


## Ports ensureWaitingSpot().
func ensure_waiting_spot(s: Dictionary) -> Variant:
	if valid_trench_billet(s.fixedSpot, s.t):
		return s.fixedSpot
	if s.t < 0 or s.t >= Config.XS.size():
		return null
	var preferred: float = s.fixedSpot.y if s.fixedSpot is Dictionary else 258.0
	var spot = choose_waiting_spot(s.t, preferred, [s.id])
	if spot != null:
		s.fixedSpot = spot
	return spot


func clear_billet_movement(s: Dictionary) -> void:
	s.idle = null
	s.erase("walkTarget")
	s.erase("localWalk")
	s.moveTarget = null


## Ports placeInFriendlyTrench().
func place_in_friendly_trench(s: Dictionary, from: int = -99, preferred_y := 258.0) -> bool:
	if G.F < 0:
		return false
	var origin := clampi(s.t if from == -99 else from, 0, G.F)
	var order := range(G.F + 1)
	order.sort_custom(func(a, b): return absi(a - origin) < absi(b - origin))
	for t in order:
		var reachable := true
		for link in range(mini(origin, t), maxi(origin, t)):
			if link_state(link) == "cut":
				reachable = false
				break
		if not reachable:
			continue
		var spot = choose_waiting_spot(t, preferred_y, [s.id])
		if spot == null:
			continue
		if s.t != t or s.role == "reserve":
			s.role = "line"
			s.job = null
		s.t = t
		s.fixedSpot = spot
		return true
	return false


## Ports settleFriendlyBillets(): every friendly soldier gets a valid place.
func settle_friendly_billets() -> void:
	if G.F < 0:
		return
	var occupied := {}
	for t in range(G.F + 1):
		for gunner in G.men:
			if gunner.alive and gunner.side == 0 and gunner.t == t and gunner.role == "mg":
				occupied["%d:%s" % [t, machine_gun_crew_spot(gunner).y]] = true
	var unseated := []
	for soldier in G.men:
		if not soldier.alive or soldier.side != 0 or soldier.role in Config.OFF_MAP or soldier.role == "mg":
			continue
		var spot = soldier.fixedSpot
		var key := "%d:%s" % [soldier.t, spot.y if spot is Dictionary else "none"]
		if soldier.t >= 0 and soldier.t <= G.F and valid_trench_billet(spot, soldier.t) and not occupied.has(key):
			occupied[key] = true
			continue
		unseated.append([soldier, spot.y if spot is Dictionary else 258.0])
		soldier.fixedSpot = null
		clear_billet_movement(soldier)
	for entry in unseated:
		var soldier: Dictionary = entry[0]
		if place_in_friendly_trench(soldier, soldier.t, entry[1]):
			continue
		# Overflow waits with the officers for a billet (queueSurplus).
		soldier.role = "reserve"
		soldier.t = -1
		G.selection.erase(soldier.id)
		command.queue_surplus([soldier.id])


# ---------- movement (movement-and-work.js) ----------

## Ports trenchRoutePoints().
func trench_route_points(t: int, y1: float, y2: float, lane := 0.0) -> Array:
	var steps := maxi(1, ceili(absf(y2 - y1) / 14.0))
	var points := []
	for i in range(1, steps + 1):
		var y := y1 + (y2 - y1) * float(i) / steps
		points.append(Vector2(trench_x_at(t, y) + lane, y))
	return points


## The way from `start` to row y of trench t. A man out at the head of a sap
## comes back down it first, instead of cutting across the ground.
func trench_way(t: int, start: Vector2, y: float) -> Array:
	var out: Array = raids.way_out(t, start)
	return out + trench_route_points(t, out[-1].y if not out.is_empty() else start.y, y)


## Ports connectionTravelPoints(): the communication trench between two lines.
func connection_travel_points(from: int, to: int, kind: String) -> Array:
	var top := kind == "top"
	var friendly := from <= 2 and to <= 2
	var enemy := from >= 3 and to >= 3
	if not friendly and not enemy:
		var points := Raids.sap_route(Raids.LINK_ROWS[kind])
		if from > to:
			points.reverse()
		return points
	var order := [0, 1, 2] if friendly else [5, 4, 3]
	var sign := 1.0 if friendly else -1.0
	var edge: float = Config.XS[0] if friendly else Config.XS[5]
	var normal_y := 80.0 if top else 470.0
	var kink_y := 64.0 if top else 454.0
	var pts := [
		Vector2(trench_x_at(order[0], normal_y), normal_y),
		Vector2(edge + sign * 40, kink_y),
		Vector2(edge + sign * 80, normal_y),
		Vector2(trench_x_at(order[1], normal_y), normal_y),
		Vector2(edge + sign * 180, kink_y),
		Vector2(edge + sign * 220, normal_y),
		Vector2(trench_x_at(order[2], normal_y), normal_y),
		Vector2(trench_x_at(order[2], normal_y), normal_y),
	]
	var index := func(t): return [0, 3, 7][order.find(t)]
	var start: int = index.call(from)
	var end: int = index.call(to)
	if start < end:
		return pts.slice(start, end + 1)
	var back := pts.slice(end, start + 1)
	back.reverse()
	return back


static func _route_length(pts: Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


## Ports makeMoveRoute(): the shorter of the top and bottom connections.
## Ports makeMoveRoute(): the shorter of the two connection paths. With
## usable_only it ports mwAvailableRoute() for ordered moves: a cut route is
## avoided and a damaged one counts as 1.8 times as long.
func make_move_route(start: Vector2, end: Vector2, from: int, to: int, usable_only := false) -> Dictionary:
	var best := {}
	var link := mini(from, to)
	for kind in ["top", "bottom"]:
		var state := route_state(link, kind) if usable_only and link >= 0 and link < 5 else "ok"
		if state == "cut":
			continue
		var connection := connection_travel_points(from, to, kind)
		var pts := [start]
		var push := func(p: Vector2):
			if pts[pts.size() - 1].distance_to(p) > 0.01:
				pts.append(p)
		for p in trench_way(from, start, connection[0].y):
			push.call(p)
		for p in connection:
			push.call(p)
		for p in trench_route_points(to, connection[connection.size() - 1].y, end.y):
			push.call(p)
		push.call(end)
		var route := {"pts": pts, "total": _route_length(pts), "connection": kind, "penalty": 1.8 if state == "damaged" else 1.0}
		if best.is_empty() or route.total * route.penalty < best.total * best.penalty:
			best = route
	return best


## Ports startMove(): sends riflemen to an adjacent line held by their side.
## `over`: out of the trench and across the open ground (OverTheTop).
func start_move(ids: Array, from: int, to: int, side: int, over := false) -> int:
	var candidates := []
	for id in ids:
		var s = by_id(id)
		if s and s.alive and s.side == side and s.t == from and s.role == "line" and not (over and s.wounded):
			candidates.append(s)
	if candidates.is_empty() or to == from or to < 0 or to > 5 or absi(to - from) != 1 or owner(to) != side:
		if side == 0:
			toast("Choose available riflemen and an adjacent friendly line.")
		return 0
	if not over and link_state(mini(from, to)) == "cut":
		if side == 0:
			toast("That connection is cut. Repair it before moving.")
		return 0
	for x in G.men:
		if x.alive and x.t == to and not (x.role in Config.OFF_MAP) and x.role != "mg":
			ensure_waiting_spot(x)
	var incoming := 0
	for m in G.moves:
		if not m.get("done", false) and m.to == to:
			incoming += m.ids.size()
	var room := maxi(0, Config.CAP - in_t(to, side).size() - incoming)
	var men := []
	var routes := []
	var homes := []
	var stops := []
	for s in candidates:
		var home = ensure_waiting_spot(s)
		if home == null:
			continue
		var start := pos_of(s)
		var preferred_y: float = start.y
		if stock_line(to, side):
			var crates := rifle_crate_positions(to)
			preferred_y = crates[0].y if absf(start.y - crates[0].y) <= absf(start.y - crates[1].y) else crates[1].y
		var stop = choose_waiting_spot(to, preferred_y, [s.id], stops) if men.size() < room else null
		if stop == null:
			continue
		men.append(s)
		homes.append(home.duplicate())
		stops.append(stop.duplicate())
		routes.append(OverTheTop.route(Vector2(start.x, start.y), Vector2(stop.x, stop.y), from, to) if over
			else make_move_route(Vector2(start.x, start.y), Vector2(stop.x, stop.y), from, to, true))
	if men.is_empty():
		if side == 0:
			msg("Destination trench is full or has no free billets. The soldiers remain at their original waiting spots.")
			toast("Trench full — soldiers stay in place")
		return 0
	if side == 0 and men.size() < candidates.size():
		var note := "Only %d of %d selected soldiers can move; the destination has room for %d. The rest remain in %s." % [men.size(), candidates.size(), men.size(), tn(from)]
		msg(note)
		toast(note)
	var weather := (1.5 if is_rain() else 1.0) \
		* (1.0 + 0.6 * maxf(G.trenches[from].water, G.trenches[to].water) / 100.0) \
		* (1.7 if men.any(func(s): return s.wounded or s.fat >= 70) else 1.0)
	var dur := 16.0
	for route in routes:
		dur = maxf(dur, route.total / 24.0 * route.get("penalty", 1.0) * weather)
	if over:
		dur = OverTheTop.time(routes, weather)
	for j in men.size():
		var s: Dictionary = men[j]
		s.role = "move"
		s.job = null
		s.idle = null
		s.moveTarget = stops[j].duplicate()
	G.moves.append({
		"ids": men.map(func(s): return s.id), "from": from, "to": to, "side": side,
		"age": 0.0, "dur": dur, "routes": routes, "homeSpots": homes, "targetSpots": stops,
		"done": false, "over": over,
	})
	return men.size()


## Ports movePos(): position of the j-th man of a move.
func move_pos(m: Dictionary, j: int) -> Vector2:
	var route: Dictionary = m.routes[j]
	var pts: Array = route.pts
	var left: float = route.total * minf(1.0, m.age / m.dur)
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var length := a.distance_to(b)
		if left <= length or i == pts.size() - 1:
			return a.lerp(b, minf(1.0, left / length) if length > 0.0 else 1.0)
		left -= length
	return pts[pts.size() - 1]


## Ports posOf() for the roles ported so far. Returns x, y, walk and flip
## (and cover, for an attacker dropping flat in the open).
func pos_of(s: Dictionary) -> Dictionary:
	var dir := 1.0 if s.side == 0 else -1.0
	var stage = G.attackStage if G.attackPending else null
	if stage != null and s.id in stage.ids and s.alive and not s.wounded and s.role in ["line", "assaultAssembly"]:
		var from: Dictionary = stage.starts.get(s.id, {"x": trench_x_at(stage.from, 258.0), "y": 258.0})
		if stage.has("targets") and stage.targets.has(s.id):
			# Along the trench to his place in the ladder queue.
			var to: Dictionary = stage.targets[s.id]
			var q := clampf(stage.age / float(stage.durations[s.id]), 0.0, 1.0)
			if stage.has("ways") and stage.ways.has(s.id) and q < 1.0:
				# He was digging at the head of a sap.
				var w := Combat.route_point(stage.ways[s.id], q)
				return {"x": w.x, "y": w.y, "walk": true, "flip": to.x < from.x}
			var moving := q < 1.0 and Vector2(from.x, from.y).distance_to(Vector2(to.x, to.y)) > 0.5
			return {"x": from.x + (to.x - from.x) * q, "y": from.y + (to.y - from.y) * q, "walk": moving,
				"flip": moving and (to.x < from.x) == (s.side == 0) and absf(to.x - from.x) > absf(to.y - from.y)}
		var x := combat.assault_edge_x(stage.from, from, dir)
		var p := clampf(stage.age / stage.dur, 0.0, 1.0)
		return {"x": from.x + (x - from.x) * p, "y": from.y, "walk": p < 1.0 and absf(x - from.x) > 0.1, "flip": false}
	if s.get("melee") != null:
		var close: Dictionary = fight.position(s)
		if not close.is_empty():
			return close
	if s.role in DUTY_ROLES:
		var duty := duties.pos_override(s)
		if not duty.is_empty():
			return duty
	if s.role == "gunRelief":
		var relief := gun_crews.position(s)
		if not relief.is_empty():
			return relief
	if s.role == "escort":
		var escort: Dictionary = prisoners.escort_position(s)
		if not escort.is_empty():
			return escort
	if s.role == "marksman":
		var post: Dictionary = ruins.position(s)
		if not post.is_empty():
			return post
	if s.role == "raid":
		var raid: Dictionary = raids.raid_position(s)
		if not raid.is_empty():
			return raid
	if s.wounded and s.injury != null and s.rescuedBy == null:
		return {"x": s.injury.x, "y": s.injury.y, "walk": false, "flip": false, "frame": "lying" if s.severe else "injured"}
	if s.rescuedBy != null:
		var carrier = by_id(s.rescuedBy)
		if carrier != null:
			var c := pos_of(carrier)
			return {"x": c.x - 9.0, "y": c.y + 8.0, "walk": true, "flip": c.flip, "frame": "stretcher"}
	if s.role == "retreat":
		for r in G.retreats:
			if r.id == s.id:
				var f := Combat.walked(r)
				var q := Combat.route_point(r.path, f)
				# Facing the way he goes.
				var ahead := Combat.route_point(r.path, f + 0.02)
				var flip: bool = (ahead.x - q.x) * dir < 0.0 if absf(ahead.x - q.x) > 0.05 else true
				return {"x": q.x, "y": q.y, "walk": r.age >= 0.0, "flip": flip, "frame": "stoop" if r.has("scramble") and r.age < r.scramble else r.get("gait", "")}
	if s.role == "assault":
		var a = G.assault[s.side]
		if a != null:
			var position := combat.assault_soldier_position(a, s)
			var cover: bool = position.get("cover", false)
			if position.has("ladder"):
				var shown := {"x": position.x, "y": position.y, "walk": position.walk, "cover": false, "flip": a.returning, "ladder": true}
				if position.has("climb"):
					shown.climb = position.climb
					shown.climbTop = position.climbTop
				return shown
			if position.get("sap", false):
				# Filing up the sap: walking, sunk to the shoulders in it.
				return {"x": position.x, "y": position.y, "walk": true, "cover": true, "flip": a.returning}
			return {"x": position.x, "y": position.y, "walk": position.get("walk", false) if a.engaged else not cover,
				"cover": cover, "hole": position.get("hole", false), "flip": a.returning, "frame": position.get("frame", "")}
	if s.role == "move":
		for m in G.moves:
			var j: int = m.ids.find(s.id)
			if j >= 0:
				if m.routes[j].has("climbAt"):
					return OverTheTop.pose(m, j)
				var p := move_pos(m, j)
				return {"x": p.x, "y": p.y, "walk": true, "flip": (m.to < m.from) == (s.side == 0)}
	if s.role == "mg":
		var spot := machine_gun_crew_spot(s)
		return {"x": spot.x, "y": spot.y, "walk": false, "flip": false}
	if s.role == "line" and s.has("localWalk"):
		return life.walk_position(s)
	var base = ensure_waiting_spot(s)
	if base == null:
		base = trench_billet(clampi(s.t, 0, 5), 258.0)
	if s.role == "line":
		var seated := life.idle_position(s, base)
		if not seated.is_empty():
			return seated
	return {"x": base.x, "y": base.y, "walk": false, "flip": false}


# ---------- selection (selection-orders.js) ----------

func selected_men() -> Array:
	return G.selection.map(by_id).filter(func(s): return s != null and s.alive)


func set_selection(ids: Array) -> void:
	G.selection = ids.filter(func(id):
		var s = by_id(id)
		return s != null and s.alive and s.side == 0)
	selection_changed.emit()


## A flag selects the available riflemen of a line, not its gunners.
func select_trench(t: int) -> void:
	set_selection(in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded).map(func(s): return s.id))


## Lines the current selection can move to.
func move_destinations() -> Array:
	var men := selected_men().filter(func(s): return s.role == "line")
	if men.is_empty():
		return []
	var t: int = men[0].t
	if men.any(func(s): return s.t != t):
		return []
	return [t - 1, t + 1].filter(func(d): return d >= 0 and d <= G.F and link_state(mini(t, d)) != "cut")


## The lines they can reach over the open ground, connection or none.
func over_destinations() -> Array:
	var men := selected_men().filter(func(s): return s.role == "line" and not s.wounded)
	if men.is_empty() or men.any(func(s): return s.t != men[0].t):
		return []
	return [men[0].t - 1, men[0].t + 1].filter(func(d): return d >= 0 and d <= G.F)


## Orders the selection to an adjacent line; returns how many set off.
func order_move(to: int, over := false) -> int:
	if duties.hold_for_sleepers("move", {"to": to, "over": over}, selected_men()):
		return 0
	var men := selected_men().filter(func(s): return s.role == "line")
	if men.is_empty():
		toast("Select riflemen first.")
		return 0
	var moved := start_move(men.map(func(s): return s.id), men[0].t, to, 0, over)
	if moved > 0:
		msg(("%d men go over the top for the %s. They are in the open until they reach it." if over else "%d men set off for the %s.") % [moved, tn(to)])
		set_selection([])
	return moved


# ---------- simulation (simulation.js) ----------

## Ports the parts of tick() that the ported systems use.
func tick(dt: float) -> void:
	if billets.resting():
		return
	G.seconds += dt
	G.adminSeconds += dt
	G.acc += dt
	G.simAcc += dt
	var busy: bool = G.assault[0] != null or G.assault[1] != null
	var previous_day: float = G.dayMinute
	G.dayMinute = fmod(G.dayMinute + dt * 1.5 * (0.28 if busy else 1.0), 1440.0)
	if G.dayMinute < previous_day:
		G.dayCount += 1
		command.campaign_morning()
	if previous_day < DISPATCH_MINUTE and G.dayMinute >= DISPATCH_MINUTE:
		G.ui.dispatch = true
	if G.attackStage != null:
		var longest: float = G.attackStage.dur
		for d in G.attackStage.get("durations", {}).values():
			longest = maxf(longest, d)
		G.attackStage.age = minf(longest, G.attackStage.age + dt)
	var due: Array = G.pending.filter(func(p): return p.at <= G.seconds)
	G.pending = G.pending.filter(func(p): return p.at > G.seconds)
	for p in due:
		_dispatch_pending(p)
	combat.advance_retreat_walks(dt)
	OverTheTop.step(dt)
	combat.assault_step(dt)
	artillery.step(dt)
	if G.result != "":
		return
	combat.bullet_step(dt)
	for c in G.smoke:
		c.age += dt
		c.x += c.wind * 12.0 * dt
	G.smoke = G.smoke.filter(func(c): return c.age < 45)
	_advance_moves(dt)
	life.step(dt)
	mutiny.step(dt)
	duties.step(dt)
	gun_crews.step(dt)
	command.step(dt)
	raids.step(dt)
	ruins.step(dt)
	buildup.step(dt)
	standing.step(dt)
	campaign.step(dt)
	postings.step()
	if G.simAcc >= 0.2:
		var step: float = G.simAcc
		G.simAcc = 0.0
		settle_friendly_billets()
		artillery.sim_step(step)
		combat.sim_step(step)
		if G.result == "":
			duties.sim_step(step)
			life.sim_step(step)
			command.sim_step(step)
			combat.gun_step(step)
	if G.result == "":
		combat.grenade_step(dt)
	vision.update()


func _advance_moves(dt: float) -> void:
	for m in G.moves:
		if m.done:
			continue
		m.age += dt
		if m.age < m.dur:
			continue
		var party: Array = m.ids.map(by_id).filter(func(x): return x != null and x.alive)
		var dest: int = mini(m.to, G.F) if m.side == 0 else maxi(m.to, G.F + 1)
		var blocked := false
		if not m.get("returning", false):
			blocked = dest != m.to or in_t(dest, m.side).size() + party.size() > Config.CAP
			for x in party:
				var spot = m.targetSpots[m.ids.find(x.id)]
				if not valid_trench_billet(spot, dest):
					blocked = true
				for p in reserved_waiting_spots(dest, [x.id]):
					if standing_overlap(p, spot):
						blocked = true
		if blocked:
			_turn_move_back(m, party)
			continue
		m.done = true
		for x in party:
			var j: int = m.ids.find(x.id)
			x.t = m.to
			x.role = "line"
			x.fixedSpot = m.targetSpots[j].duplicate()
			x.fixedSpot.t = m.to
			x.moveTarget = null
			x.idleNext = G.seconds + rnd(12, 30)
		if m.side == 0 and not party.is_empty():
			msg("The party is back at its original waiting spots." if m.get("returning", false) else "%d men reach the %s." % [party.size(), tn(m.to)])
	G.moves = G.moves.filter(func(m): return not m.done)


## The destination filled up: walk back to the original places.
func _turn_move_back(m: Dictionary, party: Array) -> void:
	m.returning = true
	m.age = 0.0
	var old_from: int = m.from
	var old_homes: Array = m.homeSpots
	m.from = m.to
	m.to = old_from
	m.homeSpots = m.targetSpots
	m.targetSpots = old_homes
	var dur := 16.0
	for j in m.routes.size():
		var pts: Array = m.routes[j].pts.duplicate()
		pts.reverse()
		var home: Dictionary = old_homes[j]
		pts.append_array(trench_route_points(m.to, pts[pts.size() - 1].y, home.y))
		pts.append(Vector2(home.x, home.y))
		m.routes[j] = {"pts": pts, "total": _route_length(pts), "connection": m.routes[j].connection}
		dur = maxf(dur, m.routes[j].total / 24.0)
	m.dur = dur
	for x in party:
		x.moveTarget = x.fixedSpot.duplicate() if x.fixedSpot is Dictionary else null
	if m.side == 0:
		msg("The destination no longer has room. The party is walking back to its original waiting spots.")


# ---------- presentation helpers ----------

## Clock text for the status bar, e.g. "06:00".
func clock_text() -> String:
	var minute := int(G.dayMinute)
	return "%02d:%02d" % [minute / 60, minute % 60]


## 0 at midnight, 1 at noon: drives the battlefield lighting.
func daylight() -> float:
	var hour: float = G.dayMinute / 60.0
	return clampf(0.5 - 0.5 * cos((hour - 2.0) / 24.0 * TAU), 0.0, 1.0)


## The light the battlefield is drawn in: the sun's daylight, but never
## brighter than the night overlay allows, so men and ground darken together
## at dusk instead of the men staying lit under a night sky.
func scene_light() -> float:
	return minf(daylight(), lerpf(1.0, 0.08, night_strength() / 0.68))


func set_speed(index: int) -> void:
	G.timeSpeed = SPEEDS[clampi(index, 0, SPEEDS.size() - 1)]


## Any whole pace from 1 to the fastest of SPEEDS.
func set_pace(times: int) -> void:
	G.timeSpeed = clampi(times, 1, SPEEDS[-1])


func toggle_pause() -> void:
	G.running = not G.running
