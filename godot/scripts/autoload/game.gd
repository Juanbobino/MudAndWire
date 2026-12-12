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

## Original speed multipliers: the simulation runs this many ticks per frame.
const SPEEDS: Array[int] = [1, 2, 4, 8]
## Largest frame step the simulation accepts (seconds), as in loop().
const MAX_FRAME_STEP := 0.06

var G: Dictionary = {}
var rng := RandomNumberGenerator.new()
var trench_points: Array[PackedVector2Array] = []

var _sid := 0
var _name_pool: Array = []
var _by_id: Dictionary = {}


func _ready() -> void:
	rng.randomize()
	for path in Config.TRENCH_PATHS:
		trench_points.append(Config.parse_path(path))


func _process(delta: float) -> void:
	if G.is_empty() or not G.running:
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
	var s := {
		"id": _sid, "side": side, "t": t, "role": role, "xp": xp,
		"joinedDay": G.dayCount, "morale": 75.0, "rounds": 10, "reloadProgress": 0.0,
		"fat": 0.0, "wounded": false, "shaken": 0.0, "alive": true, "heal": 0.0,
		"job": null, "idle": null, "idleNext": G.get("seconds", 0.0) + rnd(4, 24),
		"fixedSpot": null, "moveTarget": null,
	}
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


## Ports init(): a fresh company, trenches and supplies.
func new_game(mode := "classic", difficulty := "line") -> void:
	if not Config.GAME_MODES.has(mode):
		mode = "classic"
	if not Config.DIFFICULTY_LEVELS.has(difficulty):
		difficulty = "line"
	_sid = 0
	_by_id.clear()
	_name_pool = shuffled(Config.SURNAMES.split(","))
	var trenches: Array = []
	for i in Config.XS.size():
		trenches.append({
			"cond": 100.0, "upgrade": 0, "captured": false,
			"rifleStock": [100, 80, 0, 0, 80, 100][i],
			"mgAmmo": 120, "mgCapacity": 120, "consol": 100.0, "supp": 0.0,
			"mgClock": 0.0, "cover": 0.0, "stranded": false,
			"wire": 100.0 if i == 2 or i == 3 else 0.0,
			"dugout": i in [0, 1, 4, 5], "op": false, "mgJam": 0.0,
			"water": 0.0, "drain": false, "waterNote": 0.0,
		})
	var links: Array = []
	for i in 5:
		var hp := 0.0 if i == 2 else 100.0
		links.append({
			"hp": hp, "dug": i != 2,
			"routes": {"top": {"hp": hp, "dug": i != 2}, "bottom": {"hp": hp, "dug": i != 2}},
		})
	G = {
		"mode": mode, "difficulty": difficulty,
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
		"hospitalRuns": [], "supplyRuns": [], "flare": null, "fog": 0.0,
		"standTo": false, "eraid": null, "smoke": [],
		"dayLosses": 0, "dayArrivals": 0, "campaignLosses": 0, "campaignArrivals": 0,
		"attackPending": false, "attackStage": null,
		"sides": [
			{
				"reserve": 18, "rations": Config.DIFFICULTY_LEVELS[difficulty].startingRations,
				"ammo": 30, "shells": 6, "shellCapacity": 12, "gunReload": 0.0,
				"mgReserve": 120, "morale": 75.0, "gasMasks": 100.0, "equipment": 100.0,
			},
			{"reserve": 18, "mgReserve": 120, "morale": 75.0, "gasMasks": 100.0, "equipment": 100.0},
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
	for pair in [[3, 3], [4, 6], [5, 6]]:
		for i in pair[1]:
			mk(1, pair[0])
		mk(1, pair[0], "mg")
	settle_friendly_billets()
	G.started = true
	G.running = true
	game_started.emit()
	msg("Stand-to at dawn: every man is on the fire-step with his rifle until the light comes up.")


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


func machine_gun_crew_spot(s: Dictionary) -> Dictionary:
	return trench_billet(s.t, 258.0 + 35.0 * maxi(0, crew_all(s.t).find(s)))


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
func choose_waiting_spot(t: int, preferred_y: float, except_ids: Array = [], extra: Array = []) -> Variant:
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
		# Overflow waits with the officers until the reserve system is ported.
		soldier.role = "reserve"
		soldier.t = -1
		G.selection.erase(soldier.id)


# ---------- movement (movement-and-work.js) ----------

## Ports trenchRoutePoints().
func trench_route_points(t: int, y1: float, y2: float, lane := 0.0) -> Array:
	var steps := maxi(1, ceili(absf(y2 - y1) / 14.0))
	var points := []
	for i in range(1, steps + 1):
		var y := y1 + (y2 - y1) * float(i) / steps
		points.append(Vector2(trench_x_at(t, y) + lane, y))
	return points


## Ports connectionTravelPoints(): the communication trench between two lines.
func connection_travel_points(from: int, to: int, kind: String) -> Array:
	var top := kind == "top"
	var friendly := from <= 2 and to <= 2
	var enemy := from >= 3 and to >= 3
	if not friendly and not enemy:
		var y := 80.0 if top else 470.0
		var points := [
			Vector2(trench_x_at(2, y), y), Vector2(365, y - 16), Vector2(405, y),
			Vector2(465, y), Vector2(505, y - 16), Vector2(545, y), Vector2(605, y),
			Vector2(645, y - 16), Vector2(trench_x_at(3, y), y),
		]
		if from > to:
			points.reverse()
		return points
	var order := [0, 1, 2] if friendly else [5, 4, 3]
	var sign := 1.0 if friendly else -1.0
	var edge := 65.0 if friendly else 935.0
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
func make_move_route(start: Vector2, end: Vector2, from: int, to: int) -> Dictionary:
	var best := {}
	for kind in ["top", "bottom"]:
		var connection := connection_travel_points(from, to, kind)
		var pts := [start]
		var push := func(p: Vector2):
			if pts[pts.size() - 1].distance_to(p) > 0.01:
				pts.append(p)
		for p in trench_route_points(from, start.y, connection[0].y):
			push.call(p)
		for p in connection:
			push.call(p)
		for p in trench_route_points(to, connection[connection.size() - 1].y, end.y):
			push.call(p)
		push.call(end)
		var route := {"pts": pts, "total": _route_length(pts), "connection": kind}
		if best.is_empty() or route.total < best.total:
			best = route
	return best


## Ports startMove(): sends riflemen to an adjacent line held by their side.
func start_move(ids: Array, from: int, to: int, side: int) -> int:
	var candidates := []
	for id in ids:
		var s = by_id(id)
		if s and s.alive and s.side == side and s.t == from and s.role == "line":
			candidates.append(s)
	if candidates.is_empty() or to == from or to < 0 or to > 5 or absi(to - from) != 1 or owner(to) != side:
		if side == 0:
			toast("Choose available riflemen and an adjacent friendly line.")
		return 0
	if link_state(mini(from, to)) == "cut":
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
		routes.append(make_move_route(Vector2(start.x, start.y), Vector2(stop.x, stop.y), from, to))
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
		dur = maxf(dur, route.total / 24.0 * weather)
	for j in men.size():
		var s: Dictionary = men[j]
		s.role = "move"
		s.job = null
		s.idle = null
		s.moveTarget = stops[j].duplicate()
	G.moves.append({
		"ids": men.map(func(s): return s.id), "from": from, "to": to, "side": side,
		"age": 0.0, "dur": dur, "routes": routes, "homeSpots": homes, "targetSpots": stops,
		"done": false,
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


## Ports posOf() for the roles ported so far. Returns x, y, walk and flip.
func pos_of(s: Dictionary) -> Dictionary:
	if s.role == "move":
		for m in G.moves:
			var j: int = m.ids.find(s.id)
			if j >= 0:
				var p := move_pos(m, j)
				return {"x": p.x, "y": p.y, "walk": true, "flip": (m.to < m.from) == (s.side == 0)}
	if s.role == "mg":
		var spot := machine_gun_crew_spot(s)
		return {"x": spot.x, "y": spot.y, "walk": false, "flip": false}
	var base = ensure_waiting_spot(s)
	if base == null:
		base = trench_billet(s.t, 258.0)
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


## Orders the selection to an adjacent line; returns how many set off.
func order_move(to: int) -> int:
	var men := selected_men().filter(func(s): return s.role == "line")
	if men.is_empty():
		toast("Select riflemen first.")
		return 0
	var moved := start_move(men.map(func(s): return s.id), men[0].t, to, 0)
	if moved > 0:
		msg("%d men set off for the %s." % [moved, tn(to)])
		set_selection([])
	return moved


# ---------- simulation (simulation.js) ----------

## Ports the parts of tick() that the ported systems use.
func tick(dt: float) -> void:
	G.seconds += dt
	G.adminSeconds += dt
	G.acc += dt
	G.simAcc += dt
	var busy: bool = G.assault[0] != null or G.assault[1] != null
	var previous_day: float = G.dayMinute
	G.dayMinute = fmod(G.dayMinute + dt * 1.5 * (0.28 if busy else 1.0), 1440.0)
	if G.dayMinute < previous_day:
		G.dayCount += 1
		G.dayLosses = 0
		G.dayArrivals = 0
		msg("Dawn of day %d." % G.dayCount)
	_advance_moves(dt)
	if G.simAcc >= 0.2:
		G.simAcc = 0.0
		settle_friendly_billets()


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


func set_speed(index: int) -> void:
	G.timeSpeed = SPEEDS[clampi(index, 0, SPEEDS.size() - 1)]


func toggle_pause() -> void:
	G.running = not G.running
