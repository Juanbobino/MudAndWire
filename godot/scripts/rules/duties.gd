class_name Duties
extends RefCounted
## The company's daily duties: work parties and trench works, rest in the
## dugouts, rotations between lines, hospital runs, stretcher bearers, and each
## man's fatigue and morale.
## Ports the works of orders.js and emplacements-and-wire.js, the work parties of
## movement-and-work.js, rest-and-dugouts.js, the hospital, morale and rotation
## parts of casualties-and-rotation.js, routes-and-hospital.js, rescueStep() of
## friendly-raids.js and the friendly soldier loop of simStep() in simulation.js.

const WORKS := {
	"repair": {"name": "Repair parapet", "men": 2, "ammo": 3, "rations": 2, "dur": 60.0,
		"note": "Restores 40% of the parapet and fills two or three shell holes."},
	"upgrade": {"name": "Upgrade trench", "men": 3, "ammo": 8, "rations": 5, "dur": 120.0,
		"note": "Each level cuts shell damage by 12%, up to level 3."},
	"wire": {"name": "Lay barbed wire", "men": 2, "ammo": 4, "rations": 0, "dur": 90.0,
		"note": "Adds 50% to the entanglement. The forward trench's wire is mended by a wiring party after dark."},
	"dugout": {"name": "Dig a dugout", "men": 3, "ammo": 6, "rations": 3, "dur": 150.0,
		"note": "Shelter from shellfire and a dry place to sleep."},
	"op": {"name": "Observation post", "men": 2, "ammo": 4, "rations": 0, "dur": 120.0,
		"note": "Forward trench only: the sentries warn sooner of an assault."},
	"drain": {"name": "Dig drainage", "men": 3, "ammo": 3, "rations": 2, "dur": 180.0,
		"note": "A sump and channels carry the water off."},
	"mgBuild": {"name": "Build machine gun", "men": 2, "ammo": 12, "rations": 3, "dur": 180.0,
		"note": "A new nest with its own belts. At most three per trench; it needs a crew and ammunition."},
	"mgRebuild": {"name": "Rebuild machine gun", "men": 2, "ammo": 8, "rations": 2, "dur": 150.0,
		"note": "Restores a wrecked emplacement. It comes back empty and needs a crew."},
}
## Rounds a man must be able to carry forward to relieve another.
const RELIEF_ROUNDS := 5
const WORK_ORDER: Array[String] = ["repair", "upgrade", "wire", "dugout", "op", "drain", "mgBuild", "mgRebuild"]
const GUN_LIMIT := 3
## Share of a shell hole one man fills in a second: a selected party digging
## without stores, and a working party with timber and sandbags.
const FILL_BY_HAND := 1.0 / 90.0
const FILL_WITH_STORES := 1.0 / 40.0
## The enemy's own men fill theirs, slowly, while they are left alone.
const FILL_ENEMY := 1.0 / 500.0
## MW_REST: how long men sleep, and how long they take to wake.
const REST := {"frontMin": 20.0, "frontMax": 42.0, "rearMin": 100.0, "rearMax": 180.0, "wakeFront": 4.0, "wakeDugout": 6.0}
const REST_ROLES: Array[String] = ["sleep", "waking", "restTravel"]
## Inside the hospital tent (CampCrew.DOOR): the ways there go round the tents
## and the guns, never over them, and in by the door.
const HOSPITAL := Vector2(-78, 429)
const HOSPITAL_FRONT := 463.0
## The rear communication trenches from trench 0 to the hospital tent.
const REAR_TOP: Array[Vector2] = [Vector2(22, 80), Vector2(0, 90), Vector2(-34, 90),
	Vector2(-34, 461), Vector2(-78, HOSPITAL_FRONT), HOSPITAL]
const REAR_BOTTOM: Array[Vector2] = [Vector2(22, 470), Vector2(0, 480), Vector2(-36, 480), Vector2(-60, 470),
	Vector2(-78, 467), HOSPITAL]

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.restOrders = []
	G.restSerial = 0
	G.rotation = null
	G.reliefOrder = null
	G.restChoiceClock = 0.0
	G.rescues = []
	G.hospitalRuns = []
	for T in G.trenches:
		T.project = null
	for s in G.men:
		if s.side == 0:
			s.nextRestAt = G.seconds + 45.0 + (s.id * 23) % 100


static func rest_role(s: Variant) -> bool:
	return s != null and s.role in REST_ROLES


static func _spot(v: Vector2) -> Dictionary:
	return {"x": v.x, "y": v.y}


static func path_length(pts: Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


## Every frame: rest, work parties, projects, hospital runs, rotations and stretchers.
func step(dt: float) -> void:
	rest_step(dt)
	work_alarm_step(dt)
	advance_work_travel()
	process_trench_projects()
	advance_hospital_runs(dt)
	advance_rotation(dt)
	_relief_order_step()
	rescue_step(dt)
	run_rest_orders()


## Every 0.2 s of simulation: fatigue, morale, evacuation and engineering.
func sim_step(step: float) -> void:
	soldier_step(step)
	engineering_step(step)
	snipe_step(step)


# ---------- work parties (movement-and-work.js) ----------

## Ports workRoute(): a polyline without repeated points.
static func work_route(points: Array) -> Dictionary:
	var pts: Array = []
	for p in points:
		if pts.is_empty() or p.distance_to(pts[pts.size() - 1]) > 0.01:
			pts.append(p)
	return {"pts": pts, "total": path_length(pts)}


## Ports workRoutePrefix(): the first `distance` of a polyline.
static func route_prefix(points: Array, distance: float) -> Array:
	if points.is_empty():
		return []
	var pts: Array = [points[0]]
	var left := maxf(0.0, distance)
	for i in range(1, points.size()):
		if left <= 0:
			break
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var length := a.distance_to(b)
		if length <= left:
			pts.append(b)
			left -= length
		else:
			pts.append(a.lerp(b, left / length))
			break
	return pts


func work_travel_duration(s: Dictionary, route: Dictionary) -> float:
	var water: float = G.trenches[s.t].water if s.t >= 0 and s.t < 6 else 0.0
	var slow: float = (1.5 if Game.is_rain() else 1.0) * (1.0 + 0.6 * water / 100.0) * (1.4 if s.fat >= 70 else 1.0)
	return 0.0 if route.total < 0.01 else maxf(0.5, route.total / 12.0 * slow)


func work_ready(s: Dictionary) -> bool:
	return s.alive and not s.wounded and s.role == "work" and s.get("workTravel") != null and s.workTravel.phase == "work"


## Ports assignWorkParty(): each man walks to his place at the work site.
## Returns when the last of them arrives (adminSeconds).
func assign_work_party(crew: Array, job: Dictionary) -> float:
	if job.type == "link" and not job.has("route"):
		job = job.duplicate()
		job.route = "top" if G.links[job.idx].routes.top.hp <= G.links[job.idx].routes.bottom.hp else "bottom"
	var ids: Array = crew.map(func(s): return s.id)
	var used: Array = []
	var latest := G.adminSeconds as float
	for j in crew.size():
		var s: Dictionary = crew[j]
		var p := Game.pos_of(s)
		var start := Vector2(p.x, p.y)
		var home = Game.ensure_waiting_spot(s)
		if home == null:
			home = Game.trench_billet(s.t, start.y)
		var route := {}
		if job.type == "link":
			var other: int = job.idx + 1 if s.t == job.idx else job.idx
			var choices: Array = []
			for kind in ([job.route] if job.has("route") else ["top", "bottom"]):
				var connection: Array = Game.connection_travel_points(s.t, other, kind)
				var entry: Vector2 = connection[0]
				var length := path_length(connection)
				# Work from this bank of a cut; never walk through the blocked crater.
				var centre := length * (0.53 if s.t == job.idx else 0.47)
				var approach := 24.0 if G.links[job.idx].routes[kind].hp < 30 else 8.0
				var to_site := work_route([start] + Game.trench_way(s.t, start, entry.y) + route_prefix(connection, maxf(0.0, centre - approach)))
				for slot in crew.size() + 3:
					var candidate := work_route(route_prefix(to_site.pts, maxf(0.0, to_site.total - slot * 35.0)))
					var target: Vector2 = candidate.pts[candidate.pts.size() - 1]
					if used.any(func(q): return Game.standing_overlap(_spot(q), _spot(target))):
						continue
					choices.append(candidate)
					break
			choices.sort_custom(func(a, b): return a.total < b.total)
			route = choices[0] if not choices.is_empty() else work_route([start])
		elif job.get("fills", false) and not holes_in(s.t).is_empty():
			# To the nearest hole, three men at most to each.
			var holes := _nearest_holes(s.t, start)
			_walk_to_hole(s, holes[mini(floori(j / 3.0), holes.size() - 1)], j % 3, home)
			s.role = "work"
			s.job = job.duplicate()
			Game.clear_billet_movement(s)
			latest = maxf(latest, G.adminSeconds + s.workTravel.duration)
			continue
		else:
			var occupied := Game.reserved_waiting_spots(s.t, ids)
			var preferred_y := 258.0 + (j - (crew.size() - 1) / 2.0) * 35.0
			var free: Array = Game.trench_waiting_spots(s.t).filter(func(q):
				return not occupied.any(func(o): return Game.standing_overlap(q, o)) \
					and not used.any(func(u): return Game.standing_overlap(q, _spot(u))))
			free.sort_custom(func(a, b): return absf(a.y - preferred_y) < absf(b.y - preferred_y))
			var target: Dictionary = free[0] if not free.is_empty() else home
			route = work_route([start] + Game.trench_way(s.t, start, target.y) + [Vector2(target.x + 5.0, target.y)])
		used.append(route.pts[route.pts.size() - 1])
		Game.clear_billet_movement(s)
		s.role = "work"
		s.job = job.duplicate()
		var duration := work_travel_duration(s, route)
		s.workTravel = {
			"phase": "work" if route.total < 0.01 else "out",
			"home": home.duplicate(), "pts": route.pts,
			"startedAt": G.adminSeconds, "duration": duration,
		}
		latest = maxf(latest, G.adminSeconds + duration)
	return latest


# ---------- filling shell holes in the trenches ----------

## The trench a shell hole has broken into, or -1.
static func trench_of_hole(c: Dictionary) -> int:
	if c.get("old", false):
		return -1
	for t in Config.XS.size():
		if absf(c.x - Game.trench_x_at(t, clampf(c.y, 0.0, 520.0))) < 26.0 + float(c.radius) * 0.75:
			return t
	return -1


## The shell holes still open in trench t.
func holes_in(t: int) -> Array:
	return G.craters.filter(func(c): return trench_of_hole(c) == t)


func _nearest_holes(t: int, from: Vector2) -> Array:
	var holes := holes_in(t)
	holes.sort_custom(func(a, b): return from.distance_squared_to(Vector2(a.x, a.y)) < from.distance_squared_to(Vector2(b.x, b.y)))
	return holes


## Sends a man along the trench floor to the edge of a hole.
func _walk_to_hole(s: Dictionary, hole: Dictionary, slot: int, home: Dictionary) -> void:
	var p := Game.pos_of(s)
	var start := Vector2(p.x, p.y)
	var side: float = [-0.75, 0.75, -1.6][slot % 3]
	var y := clampf(hole.y + side * maxf(float(hole.radius), 12.0), 8.0, 512.0)
	var route := work_route([start] + Game.trench_way(s.t, start, y))
	s.workTravel = {
		"phase": "out", "home": home.duplicate(), "pts": route.pts, "hole": [hole.x, hole.y], "slot": slot,
		"startedAt": G.adminSeconds, "duration": work_travel_duration(s, route),
	}


## One man's digging: he fills the hole he stands at, and goes on to the next
## when it is done.
func _fill_hole(s: Dictionary, amount: float) -> void:
	var trip: Dictionary = s.workTravel
	for c in G.craters:
		if trip.has("hole") and is_equal_approx(c.x, trip.hole[0]) and is_equal_approx(c.y, trip.hole[1]):
			fill(c, amount)
			return
	var next := _nearest_holes(s.t, Vector2(trip.pts[-1].x, trip.pts[-1].y))
	if not next.is_empty():
		_walk_to_hole(s, next[0], int(trip.get("slot", s.id % 2)), trip.home)


## Fills a share of a hole (big ones take longer); filled, it is gone.
func fill(c: Dictionary, amount: float) -> void:
	c.mend = float(c.get("mend", 0.0)) + amount * 18.0 / maxf(float(c.radius), 6.0)
	if c.mend >= 1.0:
		remove_holes(func(q): return is_same(q, c))


func remove_holes(gone: Callable) -> void:
	var before: int = G.craters.size()
	G.craters = G.craters.filter(func(c): return not gone.call(c))
	if G.craters.size() != before:
		Game.craters_changed.emit()


## With a connection dug out again, the holes along it are gone.
func _clear_route_holes(i: int, kind: String) -> void:
	var pts: Array = Game.connection_travel_points(i, i + 1, kind)
	remove_holes(func(c):
		if c.get("old", false) or trench_of_hole(c) >= 0:
			return false
		for k in pts.size() - 1:
			if MapArt.seg_dist(Vector2(c.x, c.y), pts[k], pts[k + 1]) < 26.0 + float(c.radius) * 0.75:
				return true
		return false)


## Why the men of trench t may not dig now, or "": the enemy is coming over
## (every line stands to), or his raiders have been seen at this trench.
func work_alarm(t: int) -> String:
	if G.assault[1] != null:
		return "The enemy is attacking: every man is needed at his post"
	if G.eraid != null and G.eraid.get("spotted", false) and G.eraid.get("to", -1) == t:
		return "Enemy raiders are at this trench: every man is needed at his post"
	return ""


## Seconds of quiet before the working parties pick up their tools again.
const WORK_QUIET := 8.0
## Map units a second a man covers running to his post (he walks to work at 12).
const TO_POST_SPEED := 28.0


## Every frame: with the enemy upon them working parties drop their tools and
## run to their posts; once it has been quiet a while they take up the job
## where they left it.
func work_alarm_step(dt: float) -> void:
	var called := false
	for s in G.men:
		if s.alive and s.side == 0 and s.role == "work" and not s.wounded and work_alarm(s.t) != "":
			_drop_tools(s)
			called = true
	for t in G.trenches.size():
		var p = G.trenches[t].project
		if p != null and not p.has("held") and work_alarm(t) != "":
			p.held = clampf(p.endsAt - G.adminSeconds, 0.0, float(work(p.type).dur))
	if called:
		Game.msg("The working parties drop their tools and run to their posts. They will go back to the job when it is quiet.")
		Game.selection_changed.emit()
	if G.assault[0] != null or G.assault[1] != null or G.attackPending or (G.eraid != null and G.eraid.get("spotted", false)):
		G.workQuiet = 0.0
		return
	G.workQuiet = float(G.get("workQuiet", WORK_QUIET)) + dt
	if G.workQuiet >= WORK_QUIET:
		_resume_work()


## One man leaves his work and runs to his post, a rifleman again at once.
func _drop_tools(s: Dictionary) -> void:
	var way := _way_home(s)
	var home: Dictionary = way.home
	if s.job != null and s.job.type in ["parapet", "link"]:
		s.heldJob = s.job.duplicate()
	s.job = null
	s.workTravel = null
	s.role = "line"
	Game.clear_billet_movement(s)
	s.fixedSpot = home.duplicate()
	if way.route.total > 1.0 and Game.valid_trench_billet(home, s.t):
		s.walkTarget = home.duplicate()
		s.localWalk = {"pts": way.route.pts, "age": 0.0, "dur": maxf(0.6, way.route.total / TO_POST_SPEED), "gait": "run"}


## The work broken off by an attack is taken up again, by the same men where
## they can still do it.
func _resume_work() -> void:
	var free := func(s) -> bool:
		return s != null and s.alive and s.side == 0 and s.role == "line" and not s.wounded and s.get("sleepOrder") == null
	var resumed := false
	for t in G.trenches.size():
		var p = G.trenches[t].project
		if p == null or not p.has("held"):
			continue
		var crew: Array = p.workerIds.map(Game.by_id).filter(func(s): return free.call(s) and s.t == t)
		for s in Game.in_t(t, 0):
			if crew.size() < WORKS[p.type].men and free.call(s) and s.get("heldJob") == null and not crew.has(s):
				crew.append(s)
		var left: float = p.held
		p.erase("held")
		if crew.size() < WORKS[p.type].men or Game.owner(t) != 0:
			# (process_trench_projects calls it off.)
			continue
		p.arrivesAt = assign_work_party(crew, {"type": "trenchWork", "idx": t, "fills": p.type == "repair"})
		p.endsAt = p.arrivesAt + left
		p.workerIds = crew.map(func(s): return s.id)
		for s in crew:
			G.selection.erase(s.id)
		resumed = true
	var parties := {}
	for s in G.men:
		if s.get("heldJob") == null:
			continue
		var job: Dictionary = s.heldJob
		s.erase("heldJob")
		var there: bool = s.t == job.idx if job.type == "parapet" else (job.idx < G.F and s.t in [job.idx, job.idx + 1])
		if not free.call(s) or not there or s.t > G.F:
			continue
		var key := "%s%d%s:%d" % [job.type, job.idx, job.get("route", ""), s.t]
		if not parties.has(key):
			parties[key] = {"job": job, "men": []}
		parties[key].men.append(s)
	for key in parties:
		assign_work_party(parties[key].men, parties[key].job)
		for s in parties[key].men:
			G.selection.erase(s.id)
		resumed = true
	if resumed:
		Game.msg("It is quiet again: the working parties go back to their tools.")
		Game.selection_changed.emit()


## Ports returnFromWork(): retrace the walked route back to the billet.
func return_from_work(s: Variant) -> void:
	if s == null or not s.alive or s.role != "work":
		return
	var trip = s.get("workTravel")
	if trip != null and trip.phase == "back":
		return
	var way := _way_home(s)
	s.job = null
	s.workTravel = {
		"phase": "back", "home": way.home.duplicate(), "pts": way.route.pts,
		"startedAt": G.adminSeconds, "duration": work_travel_duration(s, way.route),
	}


## A working man's billet, and the route back to it from where he is.
func _way_home(s: Dictionary) -> Dictionary:
	var trip = s.get("workTravel")
	var home = trip.home if trip != null else Game.ensure_waiting_spot(s)
	if home == null:
		home = Game.trench_billet(clampi(s.t, 0, 5), 258.0)
	var p := Game.pos_of(s)
	var now := Vector2(p.x, p.y)
	var path: Array = []
	# (From a shell hole he goes straight along the trench.)
	if trip != null and trip.phase == "back":
		return {"home": home, "route": work_route([now] + _rest_of(trip))}
	if trip != null and not trip.pts.is_empty() and not trip.has("hole"):
		var progress: float = clampf((G.adminSeconds - trip.startedAt) / trip.duration, 0.0, 1.0) if trip.duration > 0 else 1.0
		path = route_prefix(trip.pts, path_length(trip.pts) * progress)
		path.reverse()
	if path.is_empty():
		path = [now]
	var last: Vector2 = path[path.size() - 1]
	return {"home": home, "route": work_route([now] + path + Game.trench_route_points(s.t, last.y, home.y) + [Vector2(home.x, home.y)])}


## What is left of the route a man is walking.
func _rest_of(trip: Dictionary) -> Array:
	var progress: float = clampf((G.adminSeconds - trip.startedAt) / trip.duration, 0.0, 1.0) if trip.duration > 0 else 1.0
	var back: Array = trip.pts.duplicate()
	back.reverse()
	var left := route_prefix(back, path_length(back) * (1.0 - progress))
	left.reverse()
	return left


## Ports advanceWorkTravel().
func advance_work_travel() -> void:
	for s in G.men:
		var trip = s.get("workTravel")
		if not s.alive or s.role != "work" or trip == null:
			continue
		if s.wounded and trip.phase != "back":
			return_from_work(s)
			continue
		if G.adminSeconds < trip.startedAt + trip.duration:
			continue
		if trip.phase == "out":
			trip.phase = "work"
		elif trip.phase == "back":
			s.fixedSpot = trip.home.duplicate()
			s.role = "line"
			s.job = null
			s.workTravel = null
			s.idleNext = G.seconds + Game.rnd(12, 30)
			if s.wounded:
				queue_hospital_evac(s)


func work_position(s: Dictionary) -> Dictionary:
	var trip = s.get("workTravel")
	if trip == null:
		return {}
	var p: float = clampf((G.adminSeconds - trip.startedAt) / trip.duration, 0.0, 1.0) if trip.duration > 0 else 1.0
	var q := Combat.route_point(trip.pts, p)
	return {"x": q.x, "y": q.y, "walk": trip.phase != "work" and p < 1.0, "flip": trip.phase == "back",
		"frame": "work/" + work_task(s) if trip.phase == "work" else ""}


## Ports workPose(): wire and observation posts are hammered, the rest dug.
func work_task(s: Dictionary) -> String:
	var job = s.get("job")
	var kind = null
	if job is Dictionary:
		kind = job.get("type")
		if kind == "trenchWork" and job.get("idx", -1) >= 0 and job.idx < G.trenches.size():
			var project = G.trenches[job.idx].get("project")
			kind = project.type if project != null else null
	return "hammer" if kind in ["wire", "op"] else "dig"


# ---------- trench works (orders.js, emplacements-and-wire.js) ----------

func gun_count(t: int) -> int:
	return Game.combat.guns(t).size()


## A trench work as this company does it: quicker in a run, and quicker and
## more sparing still with pioneers (Postings).
func work(type: String) -> Dictionary:
	if not Game.postings.on():
		return WORKS[type]
	var W: Dictionary = WORKS[type].duplicate()
	Game.postings.quick_work(type, W)
	if not Game.postings.has("pioneers"):
		return W
	W.dur = roundi(W.dur * 2.0 / 3.0)
	W.ammo = ceili(W.ammo * 2.0 / 3.0)
	return W


## Ports workBlock(): why a work cannot start, or "".
func work_block(type: String, idx: int) -> String:
	if not WORKS.has(type) or idx < 0 or idx > G.F:
		return "Choose one of your trenches"
	var T: Dictionary = G.trenches[idx]
	var W: Dictionary = work(type)
	var s: Dictionary = G.sides[0]
	var crew := Game.in_t(idx, 0).filter(func(x): return (x.role == "line" or rest_role(x)) and not x.wounded)
	if not G.running:
		return "Game paused"
	if work_alarm(idx) != "":
		return work_alarm(idx)
	if T.project != null:
		return "Work already underway here"
	if T.consol < 100:
		return "Not consolidated yet"
	match type:
		"repair":
			if T.cond >= 100 and holes_in(idx).is_empty():
				return "Already serviceable"
		"upgrade":
			if T.upgrade >= 3:
				return "Maximum level reached"
		"wire":
			if T.wire >= 100:
				return "Wire already complete"
			if idx == G.F:
				return "Front-line wire needs a wiring party out after dark"
		"dugout":
			if T.dugout:
				return "Dugout already dug"
		"op":
			if T.op:
				return "Post already built"
			if idx != G.F:
				return "Only in the forward trench"
		"drain":
			if T.drain:
				return "Drainage already dug"
		"mgBuild":
			if gun_count(idx) >= GUN_LIMIT:
				return "Maximum three emplacements in this trench"
		"mgRebuild":
			if not Game.combat.guns(idx).any(func(g): return g.mgDestroyed):
				return "No destroyed emplacement here"
	if crew.size() < W.men:
		return "Requires %d fit soldiers here" % W.men
	if s.ammo < W.ammo or s.rations < W.rations:
		return "Not enough stores"
	return ""


## Ports startTrenchWork() as rest-and-dugouts.js extends it: sleepers are woken
## to make up the party if too few men are awake.
func start_trench_work(type: String, idx: int) -> bool:
	var why := work_block(type, idx)
	if why != "":
		Game.toast(why)
		return false
	var W: Dictionary = work(type)
	var T: Dictionary = G.trenches[idx]
	var crew: Array = Game.in_t(idx, 0).filter(func(x): return x.role == "line" and not x.wounded)
	if crew.size() < W.men:
		for x in Game.in_t(idx, 0).filter(func(x): return rest_role(x) and not x.wounded):
			if crew.size() >= W.men:
				break
			end_rest(x)
			crew.append(x)
	crew = crew.slice(0, W.men)
	var arrives := assign_work_party(crew, {"type": "trenchWork", "idx": idx, "fills": type == "repair"})
	G.sides[0].ammo -= W.ammo
	Game.command.ration_change(-W.rations, "Trench work: " + W.name)
	for x in crew:
		G.selection.erase(x.id)
	T.project = {
		"type": type, "arrivesAt": arrives, "endsAt": arrives + W.dur,
		"workerIds": crew.map(func(x): return x.id), "level": mini(3, T.upgrade + Game.postings.upgrade_levels()),
	}
	Game.msg("A working party of %d walks to the work site in the %s. %s takes %d seconds after arrival. The party will walk back when finished." % [
		W.men, Game.tn(idx), W.name, W.dur])
	Game.selection_changed.emit()
	return true


## How far along a trench's project is, 0–1 (or -1 while the party walks there).
func project_progress(t: int) -> float:
	var p = G.trenches[t].project
	if p == null:
		return 0.0
	var W: Dictionary = work(p.type)
	if p.has("held"):
		return clampf(1.0 - float(p.held) / W.dur, 0.0, 1.0)
	if G.adminSeconds < p.arrivesAt:
		return -1.0
	return clampf(1.0 - (p.endsAt - G.adminSeconds) / W.dur, 0.0, 1.0)


## Ports processTrenchProjects() with the machine-gun works.
func process_trench_projects() -> void:
	for idx in G.trenches.size():
		var T: Dictionary = G.trenches[idx]
		var p = T.project
		if p == null or (p.has("held") and Game.owner(idx) == 0):
			continue
		var crew: Array = p.workerIds.map(Game.by_id).filter(func(s):
			return s != null and s.alive and not s.wounded and s.role == "work" and s.job != null and s.job.type == "trenchWork" and s.job.idx == idx)
		if crew.size() < WORKS[p.type].men or Game.owner(idx) != 0:
			for s in crew:
				return_from_work(s)
			T.project = null
			Game.msg("Work stopped at the %s: the assigned party is no longer available." % Game.tn(idx))
			continue
		if G.adminSeconds < p.endsAt:
			continue
		for s in crew:
			return_from_work(s)
		complete_work(idx)


## The work in hand in a trench is done.
func complete_work(idx: int) -> void:
	var T: Dictionary = G.trenches[idx]
	var p: Dictionary = T.project
	var note := ""
	match p.type:
		"upgrade":
			T.upgrade = p.level
			T.cond = minf(100.0, T.cond + 10)
			note = "upgraded to level %d: shell damage reduced by %d%%" % [p.level, p.level * 12]
		"repair":
			T.cond = minf(100.0, T.cond + 40)
			note = "repaired to %d%%" % roundi(T.cond)
			var left := holes_in(idx).size()
			if left > 0:
				note += ", with %d shell hole%s still to fill" % [left, "" if left == 1 else "s"]
		"wire":
			T.wire = minf(100.0, T.wire + 50)
			Game.combat.sync_wire(idx)
			note = "wired: entanglement at %d%%" % roundi(T.wire)
		"dugout":
			T.dugout = true
			note = "given a dugout: shelter from shellfire and somewhere to rest"
		"drain":
			T.drain = true
			note = "drained: a sump and channels now carry the water off"
		"op":
			T.op = true
			note = "given an observation post: the sentries can warn sooner of an enemy assault"
		"mgBuild":
			if gun_count(idx) < GUN_LIMIT:
				T.extraGuns.append(Combat.fresh_gun())
			note = "given a new machine-gun emplacement. Assign a crew and allow ammunition to arrive"
		"mgRebuild":
			for g in Game.combat.guns(idx):
				if g.mgDestroyed:
					g.mgDestroyed = false
					g.mgCondition = 100.0
					g.mgObserved = true
					g.mgAmmo = 0
					g.mgJam = 0.0
					break
			note = "fitted with a rebuilt machine gun. It is empty and needs a crew"
	T.project = null
	Game.postings.on_work(p.type)
	Game.msg("Works complete. The %s is %s." % [Game.tn(idx), note])


## Ports the parapet and communication-trench orders of order(): the selected
## fit men of one line go to work. kind is "parapet", "linkRear" or "linkFwd".
func order_selection_work(kind: String) -> int:
	if hold_for_sleepers("work", {"work": kind}, Game.selected_men()):
		return 0
	var men: Array = Game.selected_men().filter(func(s): return s.role == "line" and not s.wounded)
	if men.is_empty() or men.any(func(s): return s.t != men[0].t):
		Game.toast("Select fit riflemen in one line.")
		return 0
	var t: int = men[0].t
	if work_alarm(t) != "":
		Game.toast(work_alarm(t) + ".")
		return 0
	var job := {"type": "parapet", "idx": t, "fills": true}
	if kind != "parapet":
		job = {"type": "link", "idx": t - 1 if kind == "linkRear" else t}
		if job.idx < 0 or job.idx >= G.F:
			Game.toast("There is no communication trench that way.")
			return 0
	assign_work_party(men, job)
	Game.msg("%d men set to work %s. They are out of the firing line while they dig." % [
		men.size(), "rebuilding the parapet" if kind == "parapet" else "repairing the communication trench"])
	Game.set_selection([])
	return men.size()


## Ports mwRouteRepairOrder(): up to three fit men from either bank repair one route.
func order_route_repair(index: int, kind: String) -> int:
	if not G.running:
		Game.toast("Resume the battle to order repairs.")
		return 0
	if index < 0 or index >= G.F:
		return 0
	for t in [index, index + 1]:
		if work_alarm(t) != "":
			Game.toast(work_alarm(t) + ".")
			return 0
	if G.links[index].routes[kind].hp >= 100:
		Game.toast("This route is already serviceable.")
		return 0
	if G.men.any(func(s): return s.alive and s.role == "work" and s.job != null and s.job.type == "link" and s.job.idx == index and s.job.get("route") == kind):
		Game.toast("A party is already repairing this route.")
		return 0
	var crew: Array = (Game.in_t(index, 0) + Game.in_t(index + 1, 0)).filter(func(s): return s.role == "line" and not s.wounded and s.fat < 85).slice(0, 3)
	if crew.is_empty():
		Game.toast("At least one fit soldier in either connected trench is needed.")
		return 0
	assign_work_party(crew, {"type": "link", "idx": index, "route": kind})
	for s in crew:
		G.selection.erase(s.id)
	Game.msg("%d men walk to repair the %s route between the %s and the %s. The other route is unaffected." % [
		crew.size(), kind, Game.tn(index), Game.tn(index + 1)])
	Game.selection_changed.emit()
	return crew.size()


## Ports the "line" order: men at work or at the gun return to the fire-step.
func order_back_to_line() -> void:
	for s in Game.selected_men():
		if s.role == "work":
			return_from_work(s)
		elif rest_role(s):
			wake(s, "an order")
	Game.set_selection([])


## Ports the engineering block of simStep(): parapet and route repair parties dig.
func engineering_step(step: float) -> void:
	for t in G.trenches.size():
		if t > G.F:
			if G.trenches[t].supp <= 0 and not Game.in_t(t, 1).is_empty():
				var open := holes_in(t)
				if not open.is_empty():
					fill(open[0], FILL_ENEMY * step)
			continue
		var p = G.trenches[t].project
		if p != null and p.type == "repair" and p.has("workerIds"):
			for id in p.workerIds:
				var s = Game.by_id(id)
				if s != null and work_ready(s):
					_fill_hole(s, FILL_WITH_STORES * step)
	var jobs := {}
	for s in G.men:
		if work_ready(s) and s.job != null and s.job.type in ["parapet", "link"]:
			var key: String = "%s%d%s" % [s.job.type, s.job.idx, s.job.get("route", "")]
			if not jobs.has(key):
				jobs[key] = {"job": s.job, "men": []}
			jobs[key].men.append(s)
	for key in jobs:
		var j: Dictionary = jobs[key]
		var job: Dictionary = j.job
		var eff := 0.0
		for s in j.men:
			var vigour := 1.0 if s.fat < 70 else 0.6
			eff += vigour
			if job.type == "parapet":
				_fill_hole(s, FILL_BY_HAND * vigour * step)
		var done := false
		if job.type == "parapet":
			var T: Dictionary = G.trenches[job.idx]
			T.cond = minf(100.0, T.cond + 0.15 * eff * step)
			done = T.cond >= 100 and holes_in(job.idx).is_empty()
		else:
			var kind: String = job.get("route", Game.best_route(job.idx))
			Game.combat.repair_route(job.idx, kind, 0.25 * eff * step)
			done = G.links[job.idx].routes[kind].hp >= 100
			if done:
				_clear_route_holes(job.idx, kind)
		if done:
			for s in G.men.filter(func(s): return s.alive and s.role == "work" and s.job != null and s.job.type == job.type \
					and s.job.idx == job.idx and s.job.get("route", "") == job.get("route", "")):
				return_from_work(s)
			Game.msg("The %s is made good: its shell holes are filled and the parapet rebuilt." % Game.tn(job.idx) if job.type == "parapet" else "The communication trench is open again. Supply and movement resume.")


# ---------- rest and dugouts (rest-and-dugouts.js) ----------

## Ports mwRestDanger(): what wakes a resting man, or "".
func rest_danger(s: Dictionary) -> String:
	if s.t < 0 or s.t > G.F:
		return "the position has fallen"
	var t: int = s.t
	var T: Dictionary = G.trenches[t]
	var p: Dictionary = s.fixedSpot if s.fixedSpot is Dictionary else {"x": Config.XS[t], "y": 260.0}
	for a in G.assault:
		if a != null and not a.returning and (a.to == t or a.from == t):
			return "an assault"
	if t == G.F and (G.standTo or G.attackPending):
		return "stand-to" if G.standTo else "the assault whistle"
	if G.eraid != null and G.eraid.get("spotted", false) and G.eraid.get("to", -1) == t:
		return "enemy raiders"
	if T.supp > 0:
		return "shellfire"
	if G.gas.any(func(c): return absf(c.x - Config.XS[t]) < 105):
		return "gas"
	if G.shells.any(func(sh): return absf(sh.get("tx", sh.x) - Config.XS[t]) < 70):
		return "incoming shellfire"
	for b in G.bullets:
		var tx: float = b.get("tx", b.x)
		var ty: float = b.get("ty", b.y)
		if Vector2(tx - p.x, ty - p.y).length() < 95:
			return "nearby gunfire"
		if b.side == 0 and Vector2(b.get("originX", b.x) - p.x, b.get("originY", b.y) - p.y).length() < 95:
			return "nearby gunfire"
	return ""


## Ports mwRestPath(): from the billet down the trench to the dugout entrance.
func rest_path(s: Dictionary) -> Array:
	var home: Dictionary = Game.ensure_waiting_spot(s)
	var end := Vector2(Game.trench_x_at(s.t, 333.0) - 17.0, 333.0)
	if TrenchLife.digging(s):
		var p := Game.pos_of(s)
		var at := Vector2(p.x, p.y)
		return work_route([at] + Game.trench_way(s.t, at, 333.0) + [end]).pts
	return work_route([Vector2(home.x, home.y)] + Game.trench_route_points(s.t, home.y, 333.0) + [end]).pts


## Ports mwBeginRest(): a tired man goes to the dugout, or dozes where he stands.
func begin_rest(s: Dictionary) -> bool:
	if Game.ensure_waiting_spot(s) == null:
		s.nextRestAt = G.seconds + 30.0
		return false
	var shelter: bool = G.trenches[s.t].dugout
	var deep: bool = shelter and s.t < G.F
	var path: Array = rest_path(s) if shelter else []
	s.idle = null
	s.rest = {
		"phase": "in" if shelter else "sleep", "shelter": shelter, "home": s.fixedSpot.duplicate(),
		"path": path, "age": 0.0, "duration": maxf(3.0, path_length(path) / 17.0) if shelter else 0.0,
		"remaining": Game.rnd(REST.rearMin, REST.rearMax) if deep else Game.rnd(REST.frontMin, REST.frontMax),
		"returnPath": [],
	}
	s.role = "restTravel" if shelter else "sleep"
	G.selection.erase(s.id)
	return true


## Ports mwWakeSoldier().
func wake(s: Variant, reason := "an order", natural := false) -> bool:
	if s == null or not s.alive or s.get("rest") == null or s.rest.phase in ["waking", "out"]:
		return false
	var r: Dictionary = s.rest
	r.interruption = reason
	r.wakeInside = r.shelter and r.phase == "sleep"
	if r.shelter:
		var travelled: float = path_length(r.path) * clampf(r.age / r.duration, 0.0, 1.0) if r.phase == "in" else path_length(r.path)
		r.returnPath = route_prefix(r.path, travelled)
		r.returnPath.reverse()
		if r.returnPath.is_empty():
			r.returnPath = [Vector2(r.home.x, r.home.y)]
	r.phase = "waking"
	r.age = 0.0
	r.duration = 2.0 if natural else (REST.wakeDugout if r.shelter else REST.wakeFront)
	s.role = "waking"
	if not natural:
		s.fat = clampf(s.fat + 1, 0, 100)
		s.morale = clampf(Game.soldier_morale(s) - 0.3, 0, 100)
	return true


# ---------- orders waiting for sleepers (mwQueueRestOrder) ----------

## True while a queued order is being carried out, so it is not queued again.
var _replaying := false


## Fit riflemen awake or resting: the men an order can be given to.
static func on_duty(s: Dictionary) -> bool:
	return not s.wounded and (s.role == "line" or rest_role(s))


## The waiting order of a man, or null.
func rest_order_of(s: Dictionary) -> Variant:
	var id = s.get("sleepOrder")
	if id == null:
		return null
	for q in G.get("restOrders", []):
		if q.id == id:
			return q
	return null


## Ports mwQueueRestOrder(): an order to men who are asleep wakes them and
## waits until every man is up; returns true when the order was held.
func hold_for_sleepers(kind: String, data: Dictionary, men: Array) -> bool:
	if _replaying:
		return false
	var party: Array = men.filter(func(s): return s.alive and s.side == 0 and on_duty(s))
	var sleepers := party.filter(func(s): return rest_role(s))
	if sleepers.is_empty():
		return false
	if not G.running:
		Game.toast("Resume the line to wake the men and issue orders.")
		return true
	if party.any(func(s): return s.get("sleepOrder") != null):
		Game.toast("These men already have an order waiting for them to wake.")
		return true
	G.restSerial = int(G.get("restSerial", 0)) + 1
	var id: int = G.restSerial
	if not G.has("restOrders"):
		G.restOrders = []
	G.restOrders.append({"id": id, "kind": kind, "data": data, "ids": party.map(func(s): return s.id), "trenches": party.map(func(s): return s.t)})
	for s in party:
		s.sleepOrder = id
		if rest_role(s):
			wake(s, "the captain’s order")
	var doing: String = {"move": "moving", "assault": "forming for the assault"}.get(kind, "reporting for duty")
	Game.msg("Order held: %d %s waking before %s. No work or movement begins while they sleep." % [
		sleepers.size(), "man is" if sleepers.size() == 1 else "men are", doing])
	Game.set_selection([])
	return true


func cancel_rest_order(id: int) -> void:
	G.restOrders = G.get("restOrders", []).filter(func(q): return q.id != id)
	for s in G.men:
		if s.get("sleepOrder") == id:
			s.erase("sleepOrder")
	Game.msg("The order awaiting sleepers has been cancelled. Men already woken return to their billets.")


## Ports mwRunRestOrders(): once every man is awake the order is passed on.
func run_rest_orders() -> void:
	if not G.running or G.result != "" or G.get("restOrders", []).is_empty():
		return
	for q in G.restOrders.duplicate():
		var men: Array = q.ids.map(func(id): return Game.by_id(id))
		var invalid := false
		for i in men.size():
			var s = men[i]
			if s == null or not s.alive or s.wounded or s.t != q.trenches[i] or not rest_role(s) and s.role != "line":
				invalid = true
		if not invalid and men.any(func(s): return rest_role(s)):
			continue
		G.restOrders = G.restOrders.filter(func(o): return o.id != q.id)
		for s in men:
			if s != null:
				s.erase("sleepOrder")
		if invalid:
			Game.msg("An order awaiting sleepers was cancelled: a man was wounded, moved or reassigned.")
			continue
		var selected: Array = G.selection.duplicate()
		G.selection = q.ids.duplicate()
		_replaying = true
		match q.kind:
			"move":
				Game.order_move(q.data.to, q.data.get("over", false))
			"work":
				order_selection_work(q.data.work)
			"stretcher":
				order_stretcher()
			"assault":
				Game.combat.order_attack()
			"gun":
				Game.gun_crews.crew_nearest(men)
		_replaying = false
		G.selection = selected.filter(func(id): return Game.by_id(id) != null and Game.by_id(id).alive)
		Game.msg("The woken party is ready. Its requested order has been passed on.")


## Ports mwEndRest(): back on duty at once.
func end_rest(s: Dictionary) -> void:
	s.rest = null
	s.role = "line"
	s.nextRestAt = G.seconds + Game.rnd(50, 130)
	s.idleNext = G.seconds + 20.0


func rest_description(s: Dictionary) -> String:
	var r = s.get("rest")
	if r == null:
		return "Awake and available"
	match r.phase:
		"in":
			return "Walking to the dugout"
		"out":
			return "Returning to duty · %ds walk" % ceili(maxf(0.0, r.duration - r.age))
		"waking":
			return "Waking · %ds%s" % [ceili(maxf(0.0, r.duration - r.age)), ", then walking out" if r.shelter else ""]
	return "Asleep inside the dugout" if r.shelter else "Dozing in the exposed trench"


func rest_position(s: Dictionary) -> Dictionary:
	var r = s.get("rest")
	if r == null:
		return {}
	var home := Vector2(r.home.x, r.home.y)
	match r.phase:
		"in":
			var q := Combat.route_point(r.path, r.age / r.duration)
			return {"x": q.x, "y": q.y, "walk": true, "flip": false}
		"out":
			var q := Combat.route_point(r.returnPath, r.age / r.duration)
			return {"x": q.x, "y": q.y, "walk": true, "flip": true}
		"waking":
			if r.shelter:
				var q: Vector2 = r.returnPath[0] if not r.returnPath.is_empty() else home
				return {"x": q.x, "y": q.y, "walk": false, "flip": false, "hidden": r.wakeInside}
			return {"x": home.x, "y": home.y, "walk": false, "flip": false, "frame": "doze"}
	if r.shelter:
		return {"x": home.x, "y": home.y, "walk": false, "flip": false, "hidden": true}
	# Asleep in the open trench: sat against the wall, not flat on the floor
	# as a man takes cover in the open.
	return {"x": home.x, "y": home.y, "walk": false, "flip": false, "frame": "doze"}


## Ports mwRestStep(): danger wakes sleepers, and tired men take turns to rest.
func rest_step(dt: float) -> void:
	var alerts := {}
	for s in G.men:
		if not s.alive or s.side != 0 or s.get("rest") == null:
			continue
		if not rest_role(s):
			s.rest = null
			s.nextRestAt = G.seconds + 60.0
			continue
		if s.wounded:
			s.rest = null
			s.role = "line"
			queue_hospital_evac(s)
			continue
		var r: Dictionary = s.rest
		var danger := rest_danger(s) if r.phase in ["sleep", "in"] else ""
		if danger != "" and wake(s, danger):
			var key := "%d:%s" % [s.t, danger]
			alerts[key] = alerts.get(key, 0) + 1
		if r.phase == "sleep":
			r.remaining -= dt
			if r.remaining <= 0:
				wake(s, "end of rest", true)
		else:
			r.age = minf(r.duration, r.age + dt)
			if r.age >= r.duration:
				if r.phase == "in":
					r.phase = "sleep"
					s.role = "sleep"
					r.age = 0.0
				elif r.phase == "waking" and r.shelter:
					r.phase = "out"
					s.role = "restTravel"
					r.age = 0.0
					r.duration = maxf(2.0, path_length(r.returnPath) / 17.0)
				else:
					end_rest(s)
	for key in alerts:
		var n: int = alerts[key]
		var t := int(key.get_slice(":", 0))
		Game.msg("%d resting %s in the %s: %s. They need a moment to get ready." % [
			n, "soldier wakes" if n == 1 else "soldiers wake", Game.tn(t), key.get_slice(":", 1)])
	G.restChoiceClock -= dt
	if G.running and G.result == "" and not G.get("deploymentAuto", false) and G.restChoiceClock <= 0:
		G.restChoiceClock = 8.0
		for t in range(G.F + 1):
			var all: Array = Game.in_t(t, 0).filter(func(s): return not s.wounded)
			var resting := all.filter(func(s): return rest_role(s)).size()
			var front: bool = t == G.F
			var limit := mini(maxi(0, all.size() - (2 if front else 1)), maxi(1, all.size() / 3) if front else ceili(all.size() * 0.6))
			if resting >= limit:
				continue
			var candidates: Array = all.filter(func(s):
				return s.role == "line" and not TrenchLife.digging(s) and not (s.id in G.selection) and G.seconds >= s.get("nextRestAt", 0.0) \
					and rest_danger(s) == "" and (s.fat >= (20 if front else 12) or Game.is_night()))
			candidates.sort_custom(func(a, b): return a.fat > b.fat or (a.fat == b.fat and a.id < b.id))
			for s in candidates.slice(0, mini(1, limit - resting)):
				begin_rest(s)


## Sends the selected men to rest at once (where it is safe), or wakes them.
func order_rest() -> int:
	var n := 0
	for s in Game.selected_men():
		if TrenchLife.digging(s) and not G.trenches[s.t].dugout:
			# He walks back first, and lies down in his own place after.
			Game.life.clear_idle(s)
			s.nextRestAt = 0.0
			n += 1
		elif s.role == "line" and not s.wounded and rest_danger(s) == "" and begin_rest(s):
			n += 1
	if n:
		Game.msg("%d %s stood down to rest." % [n, "man is" if n == 1 else "men are"])
	Game.set_selection([])
	return n


## Who would change places if the forward trench `from` were relieved by the
## trench `to` behind it, and if nobody can, why. With `ids`, only those men of
## either trench take part. `wait` marks a reason that passes by itself.
func rotation_plan(from: int, to: int, ids: Array = []) -> Dictionary:
	var plan := {"pairs": [], "from": from, "to": to, "remaining": 0, "reason": "", "wait": false, "unfit": ""}
	if from < 0 or from > G.F or to < 0 or to > G.F or absi(to - from) != 1:
		plan.reason = "There is no trench of ours next to this one to change with."
		return plan
	var outgoing := _relief_party(from, ids)
	outgoing.sort_custom(func(a, b):
		if a.fat != b.fat:
			return a.fat > b.fat
		if Game.soldier_morale(a) != Game.soldier_morale(b):
			return Game.soldier_morale(a) < Game.soldier_morale(b)
		return a.rounds < b.rounds)
	var resting := _relief_party(to, ids)
	var stock: int = G.trenches[to].rifleStock
	var fresh: Array = resting.filter(func(s): return relief_fault(s, stock) == "")
	fresh.sort_custom(func(a, b):
		return Game.soldier_morale(a) > Game.soldier_morale(b) or (Game.soldier_morale(a) == Game.soldier_morale(b) and a.fat < b.fat))
	for i in mini(outgoing.size(), fresh.size()):
		plan.pairs.append({"out": outgoing[i], "incoming": fresh[i]})
	plan.remaining = maxi(0, outgoing.size() - plan.pairs.size())
	var faults := {}
	for s in resting:
		var fault := relief_fault(s, stock)
		if fault != "":
			faults[fault] = int(faults.get(fault, 0)) + 1
	plan.unfit = ", ".join(faults.keys().map(func(f): return "%d %s" % [faults[f], f]))
	if Game.link_state(mini(from, to)) == "cut":
		plan.reason = "The communication trench between them is cut. Repair it first."
	elif plan.pairs.is_empty() and (G.rotation != null or G.moves.any(func(m): return m.side == 0)):
		# The men now walking may be the ones to take part.
		plan.reason = _relief_wait()
		plan.wait = true
	elif outgoing.is_empty():
		plan.reason = "The %s has no riflemen free to be relieved." % Game.tn(from)
	elif resting.is_empty():
		plan.reason = "The %s has no riflemen free to take over." % Game.tn(to)
	elif fresh.is_empty():
		plan.reason = "Nobody in the %s is fit to take over: %s." % [Game.tn(to), plan.unfit]
	else:
		plan.reason = _relief_wait()
		plan.wait = plan.reason != ""
	return plan


func _relief_party(t: int, ids: Array) -> Array:
	var free: Array = Game.in_t(t, 0).filter(func(s): return on_duty(s))
	var chosen := free.filter(func(s): return s.id in ids)
	return free if chosen.is_empty() else chosen


## Why a man cannot take over a forward trench, or "". Missing rounds are drawn
## from his trench's stock as he sets off.
func relief_fault(s: Dictionary, stock: int) -> String:
	if s.fat >= 70:
		return "too tired"
	if Game.soldier_morale(s) < 40:
		return "too shaken"
	if s.rounds + stock < RELIEF_ROUNDS:
		return "without ammunition"
	return ""


## What holds up every relief for the moment, or "".
func _relief_wait() -> String:
	if G.rotation != null:
		return "another relief is still on its way"
	if G.raid != null:
		return "the raid is still out"
	if G.attackPending or G.assault.any(func(a): return a != null):
		return "there is fighting"
	if G.moves.any(func(m): return m.side == 0):
		return "men are still moving between trenches"
	return ""


## Orders a relief. It starts at once, or waits for whatever holds it up.
func order_relief(from: int, to: int, ids: Array = []) -> bool:
	var plan := rotation_plan(from, to, ids)
	if plan.reason != "" and not plan.wait:
		Game.toast(plan.reason)
		return false
	if G.running and not plan.wait:
		G.reliefOrder = null
		return start_rotation(from, to, ids)
	G.reliefOrder = {"from": from, "to": to, "ids": ids.duplicate()}
	# A formation still sending men about would hold the relief up for ever.
	G.deploymentAuto = false
	Game.set_selection([])
	Game.msg("Relief of the %s ordered. It sets off by itself %s." % [Game.tn(from), relief_when()])
	Game.toast("Relief ordered · it starts by itself")
	return true


## When the waiting relief will start, in words.
func relief_when() -> String:
	var why := _relief_wait()
	return "when the battle resumes" if why == "" else "as soon as it can: " + why


func cancel_relief() -> void:
	if G.get("reliefOrder") != null:
		G.reliefOrder = null
		Game.msg("The waiting relief is cancelled.")


func _relief_order_step() -> void:
	var o = G.get("reliefOrder")
	if o == null or not G.running or _relief_wait() != "":
		return
	G.reliefOrder = null
	var ids: Array = o.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and on_duty(s) and (s.t == o.from or s.t == o.to))
	var plan := rotation_plan(o.from, o.to, ids)
	if plan.reason != "" or (ids.is_empty() and not o.ids.is_empty()):
		Game.msg("The waiting relief of the %s is called off. %s" % [Game.tn(o.from), plan.reason if plan.reason != "" else "The men chosen are no longer free."])
		return
	start_rotation(o.from, o.to, ids)


## Ports startRotation().
func start_rotation(from: int, to: int, ids: Array = []) -> bool:
	var plan := rotation_plan(from, to, ids)
	if not G.running or plan.reason != "" or plan.pairs.is_empty():
		Game.toast("The relief must wait: %s." % plan.reason if plan.wait else (plan.reason if plan.reason != "" else "Resume the battle to order a rotation."))
		return false
	var trips: Array = []
	for pair in plan.pairs:
		for s in [pair.out, pair.incoming]:
			if rest_role(s):
				end_rest(s)
		var front = Game.ensure_waiting_spot(pair.out)
		var rear = Game.ensure_waiting_spot(pair.incoming)
		if front == null or rear == null:
			continue
		var drawn := clampi(10 - int(pair.incoming.rounds), 0, int(G.trenches[to].rifleStock))
		pair.incoming.rounds += drawn
		G.trenches[to].rifleStock -= drawn
		front = front.duplicate()
		rear = rear.duplicate()
		for leg in [[pair.out, rear], [pair.incoming, front]]:
			var soldier: Dictionary = leg[0]
			var target: Dictionary = leg[1]
			var p := Game.pos_of(soldier)
			var origin: int = soldier.t
			var route := Game.make_move_route(Vector2(p.x, p.y), Vector2(target.x, target.y), origin, target.t, true)
			var water: float = maxf(G.trenches[origin].water, G.trenches[target.t].water)
			var weather: float = (1.5 if Game.is_rain() else 1.0) * (1.0 + 0.6 * water / 100.0) * (1.7 if soldier.fat >= 70 else 1.0)
			trips.append({
				"id": soldier.id, "from": origin, "to": target.t, "home": soldier.fixedSpot.duplicate(),
				"target": target, "route": route, "age": 0.0, "returning": false,
				"duration": maxf(16.0, route.total / 24.0 * route.get("penalty", 1.0) * weather),
			})
			Game.clear_billet_movement(soldier)
			soldier.moveTarget = target.duplicate()
			soldier.role = "rotation"
	if trips.is_empty():
		Game.toast("No billets are available for this exchange. The men remain in place.")
		return false
	G.rotation = {"trips": trips, "from": from, "to": to, "relieved": trips.size() / 2, "remaining": plan.remaining, "interrupted": false}
	G.deploymentAuto = false
	Game.set_selection([])
	Game.msg("%d men assigned relief between the %s and the %s; %d remain in the %s. The parties exchange billets through the communication trench." % [
		trips.size() / 2, Game.tn(from), Game.tn(to), plan.remaining, Game.tn(from)])
	return true


## Ports advanceRotation().
func advance_rotation(dt: float) -> void:
	var rotation = G.rotation
	if rotation == null:
		return
	var lost: bool = rotation.trips.any(func(trip):
		var s = Game.by_id(trip.id)
		return s != null and s.alive and s.role == "rotation" and (trip.from > G.F or trip.to > G.F))
	if lost:
		# Retrace the walked part of each route and return to the reserved billet.
		for trip in rotation.trips:
			if trip.returning:
				continue
			var progress := clampf(trip.age / trip.duration, 0.0, 1.0)
			var walked := route_prefix(trip.route.pts, trip.route.total * progress)
			walked.reverse()
			trip.route = {"pts": walked, "total": path_length(walked)}
			trip.duration = maxf(1.0, trip.route.total / 24.0)
			trip.age = 0.0
			trip.returning = true
			trip.to = trip.from
			trip.target = trip.home
			var s = Game.by_id(trip.id)
			if s != null and s.role == "rotation":
				s.moveTarget = trip.home.duplicate()
		if not rotation.interrupted:
			rotation.interrupted = true
			Game.msg("A trench fell during the relief. The rotation party is returning to its departure billets.")
	for trip in rotation.trips:
		trip.age = minf(trip.duration, trip.age + dt)
	if rotation.trips.any(func(trip):
			var s = Game.by_id(trip.id)
			return s != null and s.alive and s.role == "rotation" and trip.age < trip.duration):
		return
	for trip in rotation.trips:
		var s = Game.by_id(trip.id)
		if s == null or not s.alive or s.role != "rotation":
			continue
		s.role = "line"
		s.t = trip.to
		s.fixedSpot = trip.target.duplicate()
		s.fixedSpot.t = trip.to
		s.moveTarget = null
		s.idleNext = G.seconds + Game.rnd(12, 30)
	G.rotation = null
	Game.settle_friendly_billets()
	if rotation.get("reconPlanId") != null:
		return
	Game.msg("The relief party is back. Review the routes before ordering another rotation." if rotation.interrupted \
		else "%d men relieved, %d remain in the %s. The exchanged parties have reached their billets." % [rotation.relieved, rotation.remaining, Game.tn(rotation.from)])


func rotation_position(s: Dictionary) -> Dictionary:
	if G.rotation == null:
		return {}
	for trip in G.rotation.trips:
		if trip.id == s.id:
			var q := Combat.route_point(trip.route.pts, trip.age / trip.duration)
			return {"x": q.x, "y": q.y, "walk": trip.age < trip.duration, "flip": trip.to < trip.from}
	return {}


# ---------- hospital (casualties-and-rotation.js, routes-and-hospital.js) ----------

## Ports hospitalRouteClear(): no cut link between trench `from` and the rear.
func hospital_route_clear(from: int) -> bool:
	for link in range(from):
		if Game.link_state(link) == "cut":
			return false
	return true


## Ports rearHospitalRoute(): back through the lines on the cheapest usable
## routes, then through a rear communication trench to the hospital tent.
func rear_hospital_route(from: int, start: Vector2) -> Dictionary:
	var paths: Array = [{"pts": [start], "point": start, "cost": 0.0, "links": []}]
	for t in range(from, 0, -1):
		var next: Array = []
		for kind in ["top", "bottom"]:
			var state := Game.route_state(t - 1, kind)
			if state == "cut":
				continue
			var c: Array = Game.connection_travel_points(t, t - 1, kind)
			for path in paths:
				var part: Array = Game.trench_route_points(t, path.point.y, c[0].y) + c
				next.append({
					"pts": path.pts + part, "point": c[c.size() - 1],
					"cost": path.cost + path_length([path.point] + part) * (1.8 if state == "damaged" else 1.0),
					"links": path.links + [{"index": t - 1, "kind": kind}],
				})
		next.sort_custom(func(a, b): return a.cost < b.cost)
		paths = next.slice(0, 4)
		if paths.is_empty():
			return {}
	var best := {}
	for path in paths:
		for side in ["top", "bottom"]:
			var tail: Array = Game.trench_route_points(0, path.point.y, 80.0 if side == "top" else 470.0) + (REAR_TOP if side == "top" else REAR_BOTTOM)
			var pts: Array = work_route(path.pts + tail).pts
			var cost: float = path.cost + path_length([path.point] + tail)
			if best.is_empty() or cost < best.cost:
				best = {"pts": pts, "total": path_length(pts), "cost": cost, "side": side, "links": path.links}
	return best


## Ports queueHospitalEvac() as routes-and-hospital.js overrides it: light cases
## walk; severe cases need a stretcher bearer from their trench or the rear line.
func queue_hospital_evac(patient: Variant) -> void:
	if patient == null or not patient.alive or patient.side != 0 or not patient.wounded \
			or patient.role in ["down", "retreat", "hospital", "work", "assault"] or rest_role(patient) \
			or G.hospitalRuns.any(func(r): return r.patient == patient.id):
		return
	if G.seconds < float(patient.get("evacAt", 0.0)):
		# Field dressing first, where he was hit, while bearers are found.
		patient.evacWaiting = "Being dressed where he fell"
		return
	var from := clampi(patient.t, 0, G.F)
	if not hospital_route_clear(from):
		return
	var p := Game.pos_of(patient)
	var start := Vector2(p.x, p.y)
	var route := rear_hospital_route(from, start)
	if route.is_empty():
		return
	var medic = null
	if patient.severe:
		for t in [from, 0]:
			for s in Game.in_t(t, 0):
				if s.id != patient.id and not s.wounded and s.role == "line":
					medic = s
					break
			if medic != null:
				break
		if medic == null:
			patient.evacWaiting = "No fit stretcher bearer is available"
			return
	patient.hospitalHome = {"x": start.x, "y": start.y, "t": from}
	if patient.fixedSpot is Dictionary:
		patient.hospitalHome = patient.fixedSpot.duplicate()
		patient.hospitalHome.t = from
	patient.recoveryEstimate = (180.0 if patient.severe else 90.0) * (0.5 if Game.postings.has("doctor") else 1.0)
	patient.recoverAt = 0.0
	patient.evacWaiting = ""
	leave_moves(patient)
	patient.role = "hospital"
	patient.t = -1
	patient.injury = null
	G.selection.erase(patient.id)
	var fetch := []
	if medic != null:
		# He walks to the wounded man first.
		var m := Game.pos_of(medic)
		fetch = way_along(medic.t, Vector2(m.x, m.y), from, start)
		medic.hospitalHome = medic.fixedSpot.duplicate() if medic.fixedSpot is Dictionary else Game.trench_billet(medic.t, 258.0)
		medic.hospitalHome.t = medic.t
		medic.role = "medic"
		G.selection.erase(medic.id)
	G.hospitalRuns.append({
		"patient": patient.id, "medic": medic.id if medic != null else -1, "walking": not patient.severe,
		"from": from, "phase": "fetch" if medic != null else "in", "progress": 0.0,
		"fetch": fetch, "fetchTime": maxf(0.5, Combat.path_length_of(fetch) / Combat.WALK_SPEED),
		"duration": maxf(24.0, route.cost / (12.0 if patient.severe else 9.0)) * (1.5 if Game.is_rain() else 1.0),
		"path": route.pts, "links": route.links, "route": route.side, "directOut": false,
		"destination": null, "waiting": "", "waitingAtTrench": false,
	})
	Game.msg("%s %s to the hospital. Treatment takes %ds after arrival; hunger can slow recovery." % [
		Game.combat.label(patient), "will be carried by " + Game.combat.label(medic) if medic != null else "walks slowly", patient.recoveryEstimate])


## A man leaving for hospital drops out of any move he was part of.
func leave_moves(s: Dictionary) -> void:
	for m in G.moves:
		var j: int = m.ids.find(s.id)
		if j < 0:
			continue
		m.ids.remove_at(j)
		for key in ["routes", "homeSpots", "targetSpots"]:
			m[key].remove_at(j)
		if m.ids.is_empty():
			m.done = true


## Ports mwHospitalDestination(): a trench with room, nearest his own.
func hospital_destination(patient: Dictionary, preferred: int) -> Dictionary:
	var candidates: Array = [clampi(preferred, 0, G.F)]
	for t in range(G.F + 1):
		if not t in candidates:
			candidates.append(t)
	for t in candidates:
		if not hospital_route_clear(t):
			continue
		var returning: int = G.hospitalRuns.filter(func(r): return r.patient != patient.id and r.phase == "out" and r.from == t).size()
		if Game.in_t(t, 0).size() + returning >= Config.CAP:
			continue
		var home = patient.get("hospitalHome")
		var spot = Game.choose_waiting_spot(t, home.y if home != null else 258.0, [patient.id])
		if spot != null:
			return {"t": t, "spot": spot}
	return {}


## Ports mwHospitalReturn(): a recovered man sets off for a trench with room.
func hospital_return(r: Dictionary, patient: Dictionary) -> bool:
	var dest := hospital_destination(patient, r.from)
	if dest.is_empty():
		r.waiting = "Recovered · waiting for an open billet"
		return false
	var spot: Dictionary = dest.spot
	if r.waitingAtTrench:
		var start: Vector2 = r.path[0]
		var end := Vector2(spot.x, spot.y)
		var route := {}
		if dest.t == r.from:
			route = work_route([start] + Game.trench_route_points(r.from, start.y, spot.y) + [end])
		elif absi(dest.t - r.from) == 1 and r.from <= G.F:
			route = Game.make_move_route(start, end, r.from, dest.t, true)
		else:
			route = work_route([start] + Game.trench_route_points(dest.t, start.y, spot.y) + [end])
		if route.is_empty():
			return false
		r.path = route.pts
		r.links = []
		r.directOut = true
		r.duration = maxf(16.0, route.total / 24.0) * (1.5 if Game.is_rain() else 1.0)
	else:
		var route := rear_hospital_route(dest.t, Vector2(spot.x, spot.y))
		if route.is_empty():
			return false
		r.path = route.pts
		r.links = route.links
		r.directOut = false
		r.duration = maxf(16.0, route.cost / 24.0) * (1.5 if Game.is_rain() else 1.0)
	r.from = dest.t
	r.destination = spot
	r.phase = "out"
	r.progress = 0.0
	r.waiting = ""
	r.waitingAtTrench = false
	Game.msg("%s has recovered and walks back to the %s. Travel: %ds." % [Game.combat.label(patient), Game.tn(dest.t), ceili(r.duration)])
	return true


func _free_medic(medic: Variant) -> void:
	if medic == null or not medic.alive or medic.role != "medic":
		return
	var home = medic.get("hospitalHome")
	var p := Game.pos_of(medic)
	medic.role = "line"
	medic.t = clampi(home.t if home != null else 0, 0, maxi(0, G.F))
	medic.fixedSpot = home.duplicate() if home != null and home.t == medic.t else null
	medic.fat = clampf(medic.fat + 8, 0, 100)
	var spot = Game.ensure_waiting_spot(medic)
	if spot == null:
		spot = Game.trench_billet(medic.t, 258.0)
	# And back to his place on foot.
	var back := way_along(0, Vector2(p.x, p.y), medic.t, Vector2(spot.x, spot.y))
	Game.combat.walk_path(medic, medic.t, back, spot.duplicate())


## The way on foot from `at` (by trench `t`) forward to `spot` in trench
## `to`: along the one trench, or up the rear routes to it.
func way_along(t: int, at: Vector2, to: int, spot: Vector2) -> Array:
	if t == to and absf(at.x - Game.trench_x_at(to, at.y)) < 30.0:
		return [at] + Game.trench_route_points(to, at.y, spot.y) + [spot]
	var route := rear_hospital_route(to, spot)
	if route.is_empty():
		return [at, spot]
	var pts: Array = route.pts.duplicate()
	pts.reverse()
	var near := 0
	for i in pts.size():
		if at.distance_to(pts[i]) < at.distance_to(pts[near]):
			near = i
	return [at] + pts.slice(near)


## Ports advanceHospitalRuns() as routes-and-hospital.js overrides it. A party
## whose route is cut waits at its last point until a route is repaired.
func advance_hospital_runs(dt: float) -> void:
	var recovery: float = Game.command.food_recovery()
	for r in G.hospitalRuns.duplicate():
		var patient = Game.by_id(r.patient)
		var medic = Game.by_id(r.medic) if r.medic >= 0 else null
		if patient == null or not patient.alive:
			_free_medic(medic)
			G.hospitalRuns.erase(r)
			continue
		if r.phase == "care":
			if patient.recoverAt <= 0:
				patient.recoverAt = G.adminSeconds + patient.recoveryEstimate
			# Hunger slows recovery: the deadline slips by the lost share of each second.
			patient.recoverAt += dt * (1.0 - recovery)
			if r.medic >= 0 and medic != null and medic.role == "medic":
				_free_medic(medic)
				r.medic = -1
			if G.adminSeconds >= patient.recoverAt:
				hospital_return(r, patient)
			continue
		if r.phase == "out" and r.waitingAtTrench and r.destination == null:
			hospital_return(r, patient)
			if r.destination == null:
				continue
		if r.links.any(func(l): return Game.route_state(l.index, l.kind) == "cut"):
			r.waiting = "Route collapsed · waiting for repair"
			continue
		r.waiting = ""
		if r.phase == "fetch":
			if medic == null or not medic.alive or medic.role != "medic":
				# His bearer was hit on the way: he waits for another.
				var at := Game.pos_of(patient)
				Game.combat.lay_down(patient, mini(r.from, maxi(0, G.F)), Vector2(at.x, at.y))
				G.hospitalRuns.erase(r)
				continue
			r.progress += dt / r.fetchTime
			if r.progress >= 1.0:
				r.phase = "in"
				r.progress = 0.0
			continue
		r.progress += dt / r.duration
		if r.progress < 1:
			continue
		if r.phase == "in":
			r.phase = "care"
			r.progress = 0.0
			patient.recoverAt = G.adminSeconds + patient.recoveryEstimate
			Game.msg("%s is admitted inside the hospital. Treatment: %ds at normal food readiness." % [Game.combat.label(patient), patient.recoveryEstimate])
			continue
		var dest = r.destination
		var reserved := Game.reserved_waiting_spots(r.from, [patient.id])
		if dest == null or r.from > G.F or not Game.valid_trench_billet(dest, r.from) \
				or reserved.any(func(q): return Game.standing_overlap(q, dest)) or Game.in_t(r.from, 0).size() >= Config.CAP:
			r.destination = null
			r.progress = 1.0
			r.waitingAtTrench = true
			r.path = [hospital_point(r, 1.0)]
			r.waiting = "Recovered · waiting at the trench for an open billet"
			continue
		patient.role = "line"
		patient.t = r.from
		patient.fixedSpot = dest.duplicate()
		patient.wounded = false
		patient.severe = false
		patient.injury = null
		patient.heal = 0.0
		patient.recoverAt = 0.0
		patient.fat = maxf(25.0, patient.fat)
		patient.idleNext = G.seconds + 15.0
		_free_medic(medic)
		G.hospitalRuns.erase(r)
		Game.msg("%s returns to the %s fit for light duty." % [Game.combat.label(patient), Game.tn(patient.t)])


## Ports hospitalPath(): where along its route a run is.
func hospital_point(r: Dictionary, p: float) -> Vector2:
	if r.directOut or r.path.size() < 2:
		return Combat.route_point(r.path, p)
	return Combat.route_point(r.path, 1.0 - p if r.phase == "out" else p)


func hospital_position(s: Dictionary) -> Dictionary:
	for r in G.hospitalRuns:
		var is_patient: bool = r.patient == s.id
		if not is_patient and r.medic != s.id:
			continue
		if r.phase == "care":
			return {"x": HOSPITAL.x, "y": HOSPITAL.y, "walk": false, "flip": false, "hidden": true}
		if r.phase == "fetch":
			if is_patient:
				return {"x": r.path[0].x, "y": r.path[0].y, "walk": false, "flip": false, "frame": "lying"}
			var at := Combat.route_point(r.fetch, r.progress)
			return {"x": at.x, "y": at.y, "walk": true, "flip": Combat.route_point(r.fetch, r.progress + 0.02).x < at.x}
		if r.waitingAtTrench:
			var q: Vector2 = r.path[0]
			return {"x": q.x, "y": q.y, "walk": false, "flip": false}
		var q := hospital_point(r, r.progress)
		var walk: bool = r.waiting == ""
		var flip: bool = r.phase == "in"
		# At the door they go in one after the other.
		var file := clampf((HOSPITAL_FRONT - q.y) / 6.0, 0.0, 1.0) if absf(q.x - HOSPITAL.x) < 1.0 else 0.0
		if is_patient and not r.walking and r.phase == "in":
			return {"x": q.x - 9.0 * (1.0 - file), "y": q.y + 8.0, "walk": walk, "flip": flip, "frame": "stretcher"}
		if not is_patient:
			# The bearer walks just ahead with the stretcher's front poles.
			return {"x": q.x + 4.0 * (1.0 - file), "y": q.y - 2.0, "walk": walk, "flip": flip}
		return {"x": q.x, "y": q.y, "walk": walk, "flip": flip, "frame": "injured" if r.phase == "in" else ""}
	return {}


# ---------- stretcher bearers (orders.js, friendly-raids.js) ----------

## Ports the stretcher order: fit men of the forward trench climb out for the
## wounded lying in no man's land.
func order_stretcher() -> int:
	if hold_for_sleepers("stretcher", {}, Game.selected_men()):
		return 0
	var fit: Array = Game.selected_men().filter(func(s): return s.role == "line" and not s.wounded)
	var down: Array = G.men.filter(func(x): return x.alive and x.side == 0 and x.role == "down" and x.get("rescuedBy") == null \
		and x.get("injury") != null and not G.rescues.any(func(r): return r.target == x.id))
	if fit.is_empty() or fit.any(func(s): return s.t != G.F) or down.is_empty() or G.F >= 5:
		Game.toast("Select fit men in the forward trench while wounded lie out in no man's land.")
		return 0
	var n := 0
	for b in fit:
		if down.is_empty():
			break
		var w: Dictionary = down.pop_front()
		var p := Game.pos_of(b)
		b.role = "rescue"
		b.job = null
		G.rescues.append({"bearer": b.id, "target": w.id, "phase": "out", "x": p.x, "y": p.y, "home": G.F})
		n += 1
	Game.set_selection([])
	G.nextFlare = Game.rnd(6, 12)
	Game.msg("%d stretcher-bearer%s climb%s out to bring in the wounded.%s" % [n, "" if n == 1 else "s", "s" if n == 1 else "",
		" The dark gives them some cover." if Game.is_night() else " In daylight they will be shot at unless the enemy trench is pinned."])
	return n


## Ports dropRescue(): the casualty is left where the bearer fell.
func drop_rescue(r: Dictionary) -> void:
	var w = Game.by_id(r.target)
	if w != null and w.alive and w.get("rescuedBy") == r.bearer:
		var at := Game.pos_of(w)
		w.rescuedBy = null
		w.injury = {"x": at.x, "y": at.y}
	G.rescues.erase(r)


## Called when the front line changes: bearers return to the new front.
func clear_rescues() -> void:
	for r in G.rescues:
		var b = Game.by_id(r.bearer)
		var w = Game.by_id(r.target)
		if w != null and w.alive and w.get("rescuedBy") == r.bearer:
			var at := Game.pos_of(w)
			w.rescuedBy = null
			w.injury = {"x": at.x, "y": at.y}
		if b != null and b.alive and b.role == "rescue":
			Game.combat.walk_to_billet(b, maxi(0, G.F), Vector2(r.x, r.y))
	G.rescues = []


## Ports rescueStep().
func rescue_step(dt: float) -> void:
	for r in G.rescues.duplicate():
		var b = Game.by_id(r.bearer)
		var w = Game.by_id(r.target)
		if b == null or not b.alive or b.role != "rescue":
			drop_rescue(r)
			continue
		if r.phase == "out":
			if w == null or not w.alive or w.role != "down" or w.get("injury") == null or w.get("rescuedBy") != null:
				r.phase = "back"
				continue
			var d := Vector2(w.injury.x - r.x, w.injury.y - r.y)
			var v := 22.0 * (0.7 if Game.is_rain() else 1.0) * dt
			var on := Game.ruins.toward(Vector2(r.x, r.y), Vector2(w.injury.x, w.injury.y), v)
			if d.length() <= v + 2:
				r.phase = "back"
				w.rescuedBy = b.id
				w.injury = null
				Game.msg("%s reaches %s and starts back with him." % [Game.combat.label(b), Game.combat.label(w)])
			else:
				r.x = on.x
				r.y = on.y
		else:
			var carrying: bool = w != null and w.alive and w.get("rescuedBy") == b.id
			# Home may lie either way: men are hit behind the front line too.
			var home_x := Game.trench_x_at(r.home, r.y)
			var on := Game.ruins.toward(Vector2(r.x, r.y), Vector2(home_x, r.y), (13.0 if carrying else 22.0) * dt)
			r.x = on.x
			r.y = on.y
			if absf(r.x - home_x) <= 2.0:
				b.fat = clampf(b.fat + 12, 0, 100)
				if carrying:
					var at := Game.pos_of(w)
					Game.combat.lay_down(w, r.home, Vector2(at.x, at.y))
					Game.msg("%s is brought in to the %s." % [Game.combat.label(w), Game.tn(r.home)])
					queue_hospital_evac(w)
				Game.combat.walk_to_billet(b, r.home, Vector2(r.x, r.y))
				G.rescues.erase(r)


func rescue_position(s: Dictionary) -> Dictionary:
	for r in G.rescues:
		if r.bearer == s.id:
			return {"x": r.x, "y": r.y, "walk": true, "flip": r.phase == "back"}
	return {}


## Ports the sniper block of simStep(): bearers out in daylight draw fire.
func snipe_step(step: float) -> void:
	G.snipe -= step
	if G.snipe > 0:
		return
	G.snipe = Game.rnd(5, 9)
	var F: int = G.F
	if F >= 5 or F < 0 or G.rescues.is_empty() or (Game.is_night() and not (G.flare != null and G.flare.get("lit", false))) or G.trenches[F + 1].supp > 0:
		return
	var shooters: Array = Game.in_t(F + 1, 1).filter(func(x): return x.role == "line" and not x.wounded)
	var exposed: Array = G.rescues.map(func(r): return Game.by_id(r.bearer)).filter(func(x): return x != null and x.alive)
	if not shooters.is_empty() and not exposed.is_empty():
		Game.combat.fire_rifle_round(Game.pick(shooters), Game.pick(exposed))


# ---------- fatigue and morale (simulation.js, casualties-and-rotation.js) ----------

## Ports sectionNco() and ncoEffect(): a good NCO slows the wear of the line.
func nco_effect(s: Dictionary) -> Dictionary:
	var leader = null
	if s.t >= 0 and s.t <= G.F:
		for x in Game.in_t(s.t, 0):
			if x.id != s.id and not x.wounded and x.xp >= 1 and (leader == null or x.xp > leader.xp):
				leader = x
	if leader == null:
		return {"drain": 1.0, "rest": 1.0}
	return {"drain": 0.7, "rest": 1.2} if leader.xp >= 2 else {"drain": 0.85, "rest": 1.1}


## Ports individualMoraleStep().
func individual_morale_step(step: float) -> void:
	var worn: Array = []
	var recovery: float = Game.command.food_recovery()
	for s in G.men:
		if not s.alive or s.side != 0:
			continue
		var previous := Game.soldier_morale(s)
		var at_front: bool = s.role == "assault" or (s.t == G.F and not (s.role in Config.OFF_MAP))
		if s.role == "sleep":
			var water: float = G.trenches[s.t].water if s.t >= 0 else 0.0
			var shelter: bool = s.get("rest") != null and s.rest.shelter
			s.morale = clampf(previous + step * (0.08 if shelter else 0.045) * recovery * (1.0 - 0.6 * water / 100.0), 0, 100)
		elif at_front:
			var experience: float = [1.0, 0.65, 0.4][s.xp]
			var pressure := 1.6 if G.assault.any(func(a): return a != null) else 1.0
			s.morale = clampf(previous - Game.combat.moral_loss(step * 0.03 * experience * pressure * nco_effect(s).drain), 0, 100)
		elif (s.t >= 0 and s.t < G.F and not (s.role in Config.OFF_MAP)) or s.role == "hospital":
			s.morale = clampf(previous + step * 0.055 * recovery * (1.0 if s.role == "hospital" else nco_effect(s).rest), 0, 100)
		if previous >= 20 and s.morale < 20:
			worn.append(Game.combat.label(s))
	if worn.size() == 1:
		Game.msg("%s is worn down by front-line duty. Relieve him before another assault." % worn[0])
	elif worn.size() > 1:
		Game.msg("%d men are worn down by front-line duty: %s. Relieve them before another assault." % [worn.size(), ", ".join(worn)])


## Ports the friendly soldier loop of simStep(): fatigue by duty, hunger, and
## evacuation of the wounded (with a warning when the route to the rear is cut).
func soldier_step(step: float) -> void:
	var F: int = G.F
	var recovery: float = Game.command.food_recovery()
	var slow_rest: float = recovery * (0.7 if Game.is_rain() else 1.0)
	var evac := {}
	individual_morale_step(step)
	for s in G.men:
		if not s.alive or s.side != 0:
			continue
		var T = G.trenches[s.t] if s.t >= 0 and s.t < 6 else null
		var water: float = T.water if T != null else 0.0
		var dugout: bool = T != null and T.dugout
		var shelter: bool = s.get("rest") != null and s.rest.shelter
		match s.role:
			"sleep":
				s.fat -= (0.3 if shelter else 0.18) * recovery * ((0.85 if shelter else 0.7) if Game.is_rain() else 1.0) * (1.0 - 0.6 * water / 100.0) * step
			"restTravel":
				s.fat += 0.035 * step
			"waking":
				s.fat += 0.02 * step
			"assault":
				s.fat += 0.7 * step
			"rotation", "move":
				s.fat += 0.1 * step
			"work":
				s.fat += 0.15 * step
			_:
				if s.role in ["hospital", "medic", "rescue", "reserve", "down", "retreat"]:
					pass
				elif s.t >= F:
					s.fat += (0.06 + (0.035 if Game.combat.isolated(F) else 0.0) + (0.03 if G.standTo else 0.0)) \
						* (0.7 if dugout else 1.0) * (1.0 + water / 100.0) * step
				elif s.t >= 0:
					s.fat -= (0.025 if s.t == F - 1 else 0.04) * slow_rest * (1.3 if dugout else 1.0) * (1.0 - 0.6 * water / 100.0) * step
		if G.hunger >= 240:
			s.fat += step * 0.025
		s.fat = clampf(s.fat, 0, 100)
		if s.wounded and s.role == "line":
			if hospital_route_clear(clampi(s.t, 0, maxi(0, F))):
				queue_hospital_evac(s)
			else:
				if not evac.has(s.t):
					evac[s.t] = 0
				evac[s.t] += 1
	for t in evac:
		var T: Dictionary = G.trenches[t]
		if not T.stranded:
			T.stranded = true
			Game.msg("%d wounded await evacuation in the %s: the route to the hospital is cut." % [evac[t], Game.tn(t)])
	for t in range(F + 1):
		if not evac.has(t) and G.trenches[t].stranded and hospital_route_clear(t):
			G.trenches[t].stranded = false


## Where a man on one of these duties stands, or {} when none applies.
## "hidden" means he is out of sight (in a dugout or the hospital tent);
## "frame" picks a sprite pose (prone, stretcher, injured, ready).
func pos_override(s: Dictionary) -> Dictionary:
	match s.role:
		"work":
			return work_position(s)
		"sleep", "waking", "restTravel":
			return rest_position(s)
		"rotation":
			return rotation_position(s)
		"medic", "hospital":
			return hospital_position(s)
		"rescue":
			return rescue_position(s)
	return {}
