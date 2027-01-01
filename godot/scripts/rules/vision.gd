class_name SoldierVision
extends RefCounted
## Soldier sight, physical cover and contact, ported from src/soldier-vision.js.
##
## Both sides use the same rules. Trench banks block sight except across an
## observer's own fire step; men in a trench stay concealed until they fire,
## move in the open or come into close contact. Detection needs a short,
## unbroken look (ACQUIRE seconds) unless the contact is close.

const SIGHT := 360.0
const NIGHT := 0.34
const RAIN := 0.70
const FOG := 0.45
const POST := 1.25
const CLOSE := 24.0
const ENGAGEMENT := 90.0
const ACQUIRE := 0.35
const EXPOSURE := 1.6
const INTERVAL := 0.25
const MIN_REAL_MS := 100
const CELL := 64.0
## An enemy is a faint shape at the limit of sight and plain from
## PLAIN_WITHIN of it inward.
const FAINT := 0.25
const PLAIN_WITHIN := 0.6
const RIFLE_RANGE := 520.0

## Rear routes to the officers' camp and the hospital.
const REAR_PATHS: Array[String] = [
	"M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95",
	"M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95",
]

var at := -INF
var real_at := -1000000
var geometry_key := ""
var environment := ""
var walls: Array = []
var floors: Array = []
var solids: Array = []
var grid: Dictionary = {}
var points: Dictionary = {}
var shelter_cache: Dictionary = {}
var pairs: Dictionary = {}
var contacts: Dictionary = {}
var memories: Dictionary = {}
var detected: Array = [{}, {}]
var observers: Array = [[], []]
## How clearly our side makes out each enemy it has seen, by id: 1 plain,
## FAINT at the limit of sight. For the eye only; the rules use `detected`.
var clearness: Dictionary = {}
var force := true
var updating := false
## Headless tests run the simulation faster than real time and turn this off.
var real_throttle := true


func invalidate(cover := false) -> void:
	force = true
	if cover:
		geometry_key = ""


func reset() -> void:
	at = -INF
	geometry_key = ""
	environment = ""
	pairs.clear()
	contacts.clear()
	memories.clear()
	detected = [{}, {}]
	clearness.clear()
	observers = [[], []]
	force = true


# ---------- geometry ----------

func _geometry_key() -> String:
	var G := Game.G
	var parts := [str(G.F), str(Game.central_sap_built()), str(Game.raids.link_dug())]
	for t in G.trenches:
		parts.append("%s:%s:%s:%d" % [t.dugout, t.op, t.captured, floori(t.consol / 25.0)])
	for l in G.links:
		parts.append("%d:%d" % [floori(l.routes.top.hp / 30.0), floori(l.routes.bottom.hp / 30.0)])
	for h in Game.ruins.houses():
		parts.append("h" if Ruins.standing(h) else "-")
	return "/".join(parts)


## Ports mwVisionOffset(): a trench bank 12.8 units either side of a route.
static func _offset(pts: Array, sign: float) -> Array:
	var out := []
	var n := pts.size()
	for i in n:
		var p: Vector2 = pts[i]
		var a: Vector2 = pts[maxi(0, i - 1)]
		var b: Vector2 = pts[mini(n - 1, i + 1)]
		var n1 := _normal(a, p if i > 0 else b)
		var n2 := _normal(p if i < n - 1 else a, b)
		var normal := n1 + n2
		normal = normal / maxf(normal.length(), 0.000001) if normal.length() > 0.0 else Vector2(1, 0)
		var width := 12.8 / maxf(0.5, normal.dot(n2))
		out.append(p + normal * width * sign)
	return out


static func _normal(a: Vector2, b: Vector2) -> Vector2:
	var d := b - a
	var length := d.length()
	if length == 0.0:
		length = 1.0
	return Vector2(-d.y / length, d.x / length)


static func segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := b - a
	var l := d.length_squared()
	if l == 0.0:
		l = 1.0
	var u := clampf((p - a).dot(d) / l, 0.0, 1.0)
	return p.distance_to(a + d * u)


func _box(x: float, y: float, w: float, h: float, kind: String) -> void:
	solids.append({"kind": kind, "poly": [Vector2(x - w, y - h), Vector2(x + w, y - h), Vector2(x + w, y + h), Vector2(x - w, y + h)]})


## Ports mwVisionBuildCover().
func _build_cover() -> void:
	var G := Game.G
	walls.clear()
	grid.clear()
	solids.clear()
	shelter_cache.clear()
	var routes := []
	for t in Game.trench_points.size():
		var pts: Array = Array(Game.trench_points[t])
		var full := [Vector2(pts[0].x, -500)] + pts + [Vector2(pts[pts.size() - 1].x, 1040)]
		routes.append({"t": t, "pts": full})
	for d in Config.CONNECTION_PATHS:
		routes.append({"t": -1, "pts": Array(Config.parse_path(d))})
	if Game.central_sap_built():
		for kind in ["top", "bottom"]:
			routes.append({"t": -1, "pts": Game.connection_travel_points(2, 3, kind)})
	for pts in Game.raids.link_diggings():
		routes.append({"t": -1, "pts": pts})
	for d in REAR_PATHS:
		routes.append({"t": -1, "pts": Array(Config.parse_path(d))})
	floors.clear()
	for route in routes:
		var pts: Array = route.pts
		for i in range(1, pts.size()):
			floors.append({"a": pts[i - 1], "b": pts[i], "t": route.t})
	for route in routes:
		for sign in [-1.0, 1.0]:
			var bank := _offset(route.pts, sign)
			for i in range(1, bank.size()):
				var a: Vector2 = bank[i - 1]
				var b: Vector2 = bank[i]
				var n := maxi(1, ceili(a.distance_to(b) / 7.0))
				for j in n:
					var p := a.lerp(b, float(j) / n)
					var q := a.lerp(b, float(j + 1) / n)
					var mid := (p + q) * 0.5
					var open := false
					for f in floors:
						if absf(mid.x - f.a.x) > 40.0 and absf(mid.x - f.b.x) > 40.0 and signf(mid.x - f.a.x) == signf(mid.x - f.b.x):
							continue
						if segment_distance(mid, f.a, f.b) < 12.1:
							open = true
							break
					if not open:
						walls.append({"a": p, "b": q, "t": route.t})
	_box(-82, 95, 34, 20, "Command tent")
	_box(-82, 425, 35, 21, "Hospital tent")
	for t in 6:
		if not G.trenches[t].dugout:
			continue
		var y := 333.0
		var x := Game.trench_x_at(t, y)
		var angle := -atan((Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0)
		var sign := 1.0 if t < 3 else -1.0
		var poly := []
		for c in [[-13, -13], [10, -13], [10, 14], [-13, 14]]:
			var dx: float = c[0]
			var dy: float = c[1]
			poly.append(Vector2(x + (dx - 23) * sign * cos(angle) - dy * sin(angle), y + (dx - 23) * sign * sin(angle) + dy * cos(angle)))
		solids.append({"kind": "Dugout earthwork", "poly": poly})
	for i in 5:
		for kind in ["top", "bottom"]:
			if G.links[i].routes[kind].hp < 30 and (i != 2 or Game.central_sap_built()):
				var pts := Game.connection_travel_points(i, i + 1, kind)
				var p: Vector2 = pts[pts.size() / 2]
				_box(p.x, p.y, 9, 10, "Collapsed communication trench")
	# The walls of a house: those inside look out through its windows.
	var ruins := Game.ruins.houses()
	for i in ruins.size():
		if not Ruins.standing(ruins[i]):
			continue
		var c := Vector2(ruins[i].x, ruins[i].y)
		var corners := [c - Ruins.HALF, c + Vector2(Ruins.HALF.x, -Ruins.HALF.y), c + Ruins.HALF, c + Vector2(-Ruins.HALF.x, Ruins.HALF.y)]
		for k in 4:
			walls.append({"a": corners[k], "b": corners[(k + 1) % 4], "t": -1, "house": i})
	for id in walls.size():
		var wall: Dictionary = walls[id]
		for cx in range(floori(minf(wall.a.x, wall.b.x) / CELL), floori(maxf(wall.a.x, wall.b.x) / CELL) + 1):
			for cy in range(floori(minf(wall.a.y, wall.b.y) / CELL), floori(maxf(wall.a.y, wall.b.y) / CELL) + 1):
				var key := Vector2i(cx, cy)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(id)
	pairs.clear()


# ---------- per-soldier state ----------

static func _inside(p: Vector2, poly: Array) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside


## Fraction along a-b where it crosses c-d, or -1.
static func _intersection(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	var r := b - a
	var s := d - c
	var den := r.x * s.y - r.y * s.x
	if absf(den) < 1e-8:
		return -1.0
	var dd := c - a
	var u := (dd.x * s.y - dd.y * s.x) / den
	var t := (dd.x * r.y - dd.y * r.x) / den
	if u > 1e-5 and u < 0.99999 and t >= -1e-6 and t <= 1.000001:
		return u
	return -1.0


## Ports mwVisionShelter(): which fire trench (if any) a point is in, and whether it is under cover.
func shelter(s: Dictionary, p: Dictionary) -> Dictionary:
	var key := "%d:%.1f:%.1f" % [s.id, p.x, p.y]
	if shelter_cache.has(key):
		return shelter_cache[key]
	var main := -1
	for t in 6:
		if absf(Game.trench_x_at(t, p.y) - p.x) < 13.2:
			main = t
			break
	var result := {"main": main, "protected": true}
	if main < 0:
		var covered := false
		var point := Vector2(p.x, p.y)
		for f in floors:
			if segment_distance(point, f.a, f.b) < 14.0:
				covered = true
				break
		result.protected = covered
	if shelter_cache.size() > 1024:
		shelter_cache.clear()
	shelter_cache[key] = result
	return result


static func participant(s: Variant) -> bool:
	return s != null and s.alive and not (s.role in ["recon", "reserve", "hospital"])


static func observer(s: Variant) -> bool:
	return participant(s) and not s.wounded and not (s.role in ["sleep", "waking", "restTravel", "down"])


static func recent_shot(s: Dictionary) -> bool:
	return Game.G.seconds - float(s.get("visionFiredAt", -100.0)) < EXPOSURE


func exposed(s: Dictionary, p: Dictionary, sh: Variant = null) -> bool:
	if recent_shot(s) or float(s.get("visionExposureUntil", -1.0)) > Game.G.seconds:
		return true
	if sh == null:
		sh = shelter(s, p)
	return not sh.protected


static func watch(s: Dictionary) -> bool:
	return s.role in ["line", "mg", "assault", "assaultAssembly", "raid"] and not s.wounded


static func prone(s: Dictionary, p: Dictionary) -> bool:
	return bool(p.get("cover", false)) or (s.role == "raid" and s.side == 0 and Game.G.raid != null and bool(Game.G.raid.get("frozen", false)))


func _parapet_pass(s: Variant, p: Dictionary, wall: Dictionary, hit: Vector2, outgoing: bool) -> bool:
	if s == null or wall.t < 0 or shelter(s, p).main != wall.t or hit.distance_to(Vector2(p.x, p.y)) > 30.0:
		return false
	if (hit.x - p.x) * (1.0 if s.side == 0 else -1.0) <= 1.0:
		return false
	return watch(s) and not p.get("cover", false) if outgoing else exposed(s, p)


## Ports mwVisionBlock(): nearest wall or solid between two points, or null.
func block(obs: Dictionary, pa: Dictionary, pb: Dictionary, target: Variant = null) -> Variant:
	var a := Vector2(pa.x, pa.y)
	var b := Vector2(pb.x, pb.y)
	var distance := a.distance_to(b)
	var closest = null
	for solid in solids:
		if _inside(a, solid.poly):
			return {"distance": 0.0, "reason": solid.kind}
		for i in solid.poly.size():
			var u := _intersection(a, b, solid.poly[i], solid.poly[(i + 1) % solid.poly.size()])
			if u >= 0.0 and (closest == null or u * distance < closest.distance):
				closest = {"distance": u * distance, "reason": solid.kind}
	var from_house := Game.ruins.inside(a)
	var to_house := Game.ruins.inside(b)
	var ids := {}
	for cx in range(floori(minf(a.x, b.x) / CELL), floori(maxf(a.x, b.x) / CELL) + 1):
		for cy in range(floori(minf(a.y, b.y) / CELL), floori(maxf(a.y, b.y) / CELL) + 1):
			for id in grid.get(Vector2i(cx, cy), []):
				ids[id] = true
	for id in ids:
		var wall: Dictionary = walls[id]
		var u := _intersection(a, b, wall.a, wall.b)
		if u < 0.0:
			continue
		var hit := a.lerp(b, u)
		if wall.has("house"):
			# Out of a window anyone sees; in at one, only the flash of a shot.
			if wall.house == from_house or (wall.house == to_house and target != null and recent_shot(target)):
				continue
			if closest == null or u * distance < closest.distance:
				closest = {"distance": u * distance, "reason": "Ruined house"}
			continue
		if _parapet_pass(obs, pa, wall, hit, true) or (target != null and _parapet_pass(target, pb, wall, hit, false)):
			continue
		if closest == null or u * distance < closest.distance:
			closest = {"distance": u * distance, "reason": "Trench wall"}
	return closest


## Ports mwVisionSmoke(): how much smoke and gas lie along a line.
static func smoke_depth(pa: Dictionary, pb: Dictionary) -> float:
	var G := Game.G
	var depth := 0.0
	var a := Vector2(pa.x, pa.y)
	var b := Vector2(pb.x, pb.y)
	var length := a.distance_to(b)
	var clouds := []
	for c in G.smoke:
		clouds.append([c.x, c.y, 70.0, 84.0, 1.5])
	for c in G.gas:
		clouds.append([c.x, c.y, 56.0, 88.0, 0.55])
	for c in clouds:
		var ax: float = (a.x - c[0]) / c[2]
		var ay: float = (a.y - c[1]) / c[3]
		var dx: float = (b.x - a.x) / c[2]
		var dy: float = (b.y - a.y) / c[3]
		var A := dx * dx + dy * dy
		var B := 2.0 * (ax * dx + ay * dy)
		var C := ax * ax + ay * ay - 1.0
		var disc := B * B - 4.0 * A * C
		if A < 1e-9 or disc <= 0.0:
			continue
		var r := sqrt(disc)
		var lo := maxf(0.0, (-B - r) / (2.0 * A))
		var hi := minf(1.0, (-B + r) / (2.0 * A))
		if hi > lo:
			depth += (hi - lo) * length * c[4] / 55.0
	return depth


## Ports mwVisionRange().
func sight_range(s: Dictionary, target_point: Variant = null) -> float:
	var G := Game.G
	var p: Dictionary = points.get(s.id, Game.pos_of(s))
	var main: int = shelter(s, p).main
	var lit := target_point != null and Game.flare_light_at(target_point.x, target_point.y)
	var night := NIGHT if Game.is_night() and not lit else 1.0
	var post := POST if main >= 0 and G.trenches[main].op else 1.0
	var height := 1.0 if target_point == null else HighGround.sight(Vector2(p.x, p.y), Vector2(target_point.x, target_point.y))
	return float(s.get("visionRange", SIGHT)) * night * (RAIN if Game.is_rain() else 1.0) * (1.0 - FOG * G.fog) * post * height \
		* (1.0 if target_point == null else Landscape.veil(Vector2(target_point.x, target_point.y)))


func _engaged(a: Dictionary, b: Dictionary, pa: Dictionary, pb: Dictionary) -> bool:
	var ta: int = shelter(a, pa).main
	var tb: int = shelter(b, pb).main
	if ta < 0 or ta != tb:
		return false
	for w in Game.G.assault:
		if w != null and w.engaged and w.to == ta:
			return true
	return false


## Ports mwVisionPair(): can this observer see this target right now?
func pair(obs: Dictionary, target: Dictionary, fresh := false) -> Dictionary:
	var G := Game.G
	var a: Dictionary = Game.pos_of(obs) if fresh else points.get(obs.id, Game.pos_of(obs))
	var b: Dictionary = Game.pos_of(target) if fresh else points.get(target.id, Game.pos_of(target))
	var key := "%d>%d" % [obs.id, target.id]
	var stamp := "%.1f:%.1f:%s:%s:%s:%.1f:%.1f:%s:%s:%s:%s:%s" % [a.x, a.y, prone(obs, a), obs.role, obs.wounded,
		b.x, b.y, prone(target, b), target.role, recent_shot(target),
		float(target.get("visionExposureUntil", -1.0)) > G.seconds, environment]
	if pairs.has(key) and pairs[key].stamp == stamp:
		return pairs[key].result
	var distance := Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))
	var contact := distance <= CLOSE or (distance <= ENGAGEMENT and _engaged(obs, target, a, b))
	var reach := sight_range(obs, b) * (0.48 if prone(target, b) and not contact else 1.0)
	var result := {}
	if not observer(obs) or not participant(target) or obs.side == target.side:
		result = {"seen": false, "reason": "Unavailable observer or target"}
	elif distance > reach:
		result = {"seen": false, "reason": "Beyond night sight" if Game.is_night() else "Beyond sight"}
	else:
		var wall = block(obs, a, b, target)
		var smoke := smoke_depth(a, b)
		var sh := shelter(target, b)
		if wall != null:
			result = {"seen": false, "reason": wall.reason}
		elif sh.protected and not exposed(target, b, sh) and not contact:
			result = {"seen": false, "reason": "Concealed in trench"}
		elif smoke > 1.5 or distance > reach * exp(-smoke):
			result = {"seen": false, "reason": "Obscured by smoke or gas"}
		else:
			result = {"seen": true, "contact": contact,
				"reason": "Close contact" if contact else ("Firing exposure" if recent_shot(target) else "Exposed movement")}
	result.distance = distance
	result.reach = reach * exp(-smoke_depth(a, b)) if result.seen else reach
	pairs[key] = {"stamp": stamp, "result": result}
	return result


## Ports mwVisionUpdate(): refresh who has seen whom.
func update(force_now := false) -> void:
	var G := Game.G
	if G.is_empty() or updating:
		return
	var now := Time.get_ticks_msec()
	var elapsed: float = G.seconds - at
	if not force_now and not force and elapsed < INTERVAL:
		return
	if real_throttle and not force_now and not force and now - real_at < MIN_REAL_MS:
		return
	updating = true
	var key := _geometry_key()
	if key != geometry_key:
		_build_cover()
		geometry_key = key
	var env_parts := [geometry_key, str(G.F), str(Game.is_night()), str(Game.is_rain()), str(roundi(G.fog * 10))]
	env_parts.append("%d,%d" % [roundi(G.flare.x), roundi(G.flare.y)] if G.flare != null and G.flare.get("lit", false) else "dark")
	for t in G.trenches:
		env_parts.append(str(t.op))
	for a in G.assault:
		env_parts.append(str(a.to) if a != null and a.engaged else "-")
	for c in G.smoke:
		env_parts.append("s%d,%d" % [roundi(c.x / 2), roundi(c.y / 2)])
	for c in G.gas:
		env_parts.append("g%d,%d" % [roundi(c.x / 2), roundi(c.y / 2)])
	var env := "|".join(env_parts)
	if env != environment:
		pairs.clear()
		environment = env
	var dt := clampf(elapsed, 0.0, 0.5) if is_finite(at) else 0.0
	points.clear()
	shelter_cache.clear()
	for s in G.men:
		if s.alive:
			points[s.id] = Game.pos_of(s)
	observers = [
		G.men.filter(func(s): return s.side == 0 and observer(s)),
		G.men.filter(func(s): return s.side == 1 and observer(s)),
	]
	detected = [{}, {}]
	clearness.clear()
	var valid := {}
	for side in 2:
		for obs in observers[side]:
			for target in G.men:
				if target.side == side or not participant(target):
					continue
				var k := "%d>%d" % [obs.id, target.id]
				var test := pair(obs, target)
				var record: Dictionary = contacts.get(k, {"progress": 0.0, "confirmed": false})
				valid[k] = true
				if test.seen:
					record.progress += dt
					record.confirmed = test.get("contact", false) or record.progress >= ACQUIRE
				else:
					record.progress = 0.0
					record.confirmed = false
				contacts[k] = record
				if record.confirmed:
					detected[side][target.id] = true
					if side == 0:
						clearness[target.id] = maxf(float(clearness.get(target.id, 0.0)), clear_at(test))
						var p: Dictionary = points[target.id]
						memories[target.id] = {"x": roundf(p.x / 48.0) * 48.0, "y": roundf(p.y / 48.0) * 48.0, "at": G.seconds}
	for k in contacts.keys():
		if not valid.has(k):
			contacts.erase(k)
	for id in memories.keys():
		if G.seconds - memories[id].at > 7.0:
			memories.erase(id)
	if pairs.size() > maxi(256, G.men.size() * G.men.size() * 2):
		pairs.clear()
	at = G.seconds
	real_at = now
	force = false
	updating = false


# ---------- queries ----------

func target_detected(side: int, target: Dictionary) -> bool:
	if not participant(target):
		return false
	update()
	return detected[side].has(target.id)


## How plainly a man seen this way shows (see FAINT).
static func clear_at(test: Dictionary) -> float:
	if test.get("contact", false):
		return 1.0
	var share: float = float(test.distance) / maxf(1.0, float(test.reach))
	return lerpf(1.0, FAINT, smoothstep(PLAIN_WITHIN, 1.0, share))


## How clearly our men make out an enemy now: 0 not at all, 1 plainly.
func clarity(target: Dictionary) -> float:
	return float(clearness.get(target.id, 0.0)) if target_detected(0, target) else 0.0


func can_see(obs: Dictionary, target: Dictionary) -> bool:
	if not observer(obs) or not participant(target) or obs.side == target.side:
		return false
	update()
	var record = contacts.get("%d>%d" % [obs.id, target.id])
	return record != null and record.confirmed and pair(obs, target, true).seen


func can_target(obs: Dictionary, target: Dictionary) -> bool:
	if not can_see(obs, target) and not OverTheTop.seen_by(obs, target):
		return false
	var a := Game.pos_of(obs)
	var b := Game.pos_of(target)
	return Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) < RIFLE_RANGE


func gun_can_see(t: int, index: int, target: Dictionary) -> bool:
	for s in Game.gun_crew(t, index):
		if can_see(s, target):
			return true
	return false


func gun_fired(t: int, index: int) -> void:
	for s in Game.gun_crew(t, index):
		s.visionFiredAt = Game.G.seconds
	invalidate()


func witnessed(target: Dictionary) -> bool:
	if target.side == 0:
		return true
	if not target_detected(0, target):
		return false
	for obs in observers[0]:
		if can_see(obs, target):
			return true
	return false


## Ports mwVisionPointSeen(): can our side see this spot?
func point_seen(side: int, x: float, y: float) -> bool:
	update()
	var p := {"x": x, "y": y}
	var fake := {"id": -1, "side": 1 - side, "role": "line", "alive": true, "wounded": false, "visionExposureUntil": Game.G.seconds + 1.0}
	for obs in observers[side]:
		var a := Game.pos_of(obs)
		if Vector2(a.x, a.y).distance_to(Vector2(x, y)) <= sight_range(obs, p) and block(obs, a, p, fake) == null and smoke_depth(a, p) < 1.5:
			return true
	return false
