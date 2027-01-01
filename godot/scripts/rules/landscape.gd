class_name Landscape
extends RefCounted
## The ground the battle is fought over, as the air photographs of the front
## show it: no man's land pocked with old shell holes, a few shattered trees
## and stumps left standing in it and between the lines, whole trees and
## hedges in the rear. Shell holes (old ones, and every crater our guns and
## theirs make) and the trees in the open are cover: men crossing in an
## assault make for one or two on their way, drop into it for a few seconds,
## then push on (Combat._crossing).

## Seconds a man stays down in cover before he pushes on.
const HOLD := Vector2(2.4, 4.4)
## How far from his line a man will go for cover (map units, across).
const REACH := 42.0
## Most cover stops on one crossing.
const STOPS := 2
## When no cover lies within REACH of his next bound, how much further he looks.
const FAR_REACH := 1.6
## How much a trunk is worth over a hole (map units nearer his line): there
## are few of them, and a man behind one is plainly behind something.
const TRUNK_DRAW := 22.0
## How much harder a man in cover is to hit.
const COVER_HIT := 0.3
## How far back from a trunk a man kneels, so that it stands before him.
const BEHIND_TRUNK := 8.5
## How far toward the near lip of a hole he crouches (share of its depth):
## the lip hides him from the shoulders down.
const NEAR_LIP := 0.3
## Room a man lying down needs, along and across his way.
const ELBOW_ROOM := Vector2(26.0, 13.0)
## Standing wheat and woods: how far off a man in them is seen (share of the
## usual), and how much harder one walking through the wheat is to hit.
const WHEAT_SIGHT := 0.6
const WOOD_SIGHT := 0.75
const WHEAT_HIT := 0.75
## How far apart the trees of a wood stand, across and down the map.
const WOOD_STEP := Vector2(29.0, 25.0)
## How clear of the works a whole tree's crown stays, so that it hides no trench.
const CROWN := 40.0

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = Game.rng.randi()
	G.trees = plant(random)
	_old_holes(random)
	Game.ruins.init_state()


## The shell holes of earlier fighting: thick in no man's land, a few between
## the lines on either side.
func _old_holes(random: RandomNumberGenerator) -> void:
	var XS := Config.XS
	var areas := {"field": Rect2(XS[2] + 40, 8, XS[3] - XS[2] - 80, 505),
		"ours": Rect2(XS[0] + 25, 10, XS[2] - XS[0] - 50, 500),
		"theirs": Rect2(XS[3] + 25, 10, XS[5] - XS[3] - 50, 500)}
	var number := {"field": Config.map.holes_field, "ours": Config.map.holes_ours, "theirs": Config.map.holes_theirs}
	for key in number:
		var area: Rect2 = areas[key]
		var placed := 0
		var tries := 0
		while placed < number[key] and tries < 400:
			tries += 1
			var p := Vector2(area.position.x + random.randf() * area.size.x, area.position.y + random.randf() * area.size.y)
			if key != "field" and _near_works(p, 26.0) or Ruins.on_ground(p, Vector2(28, 26)) or on_street(p, 20.0):
				continue
			var big := random.randf()
			var radius := (11.0 + big * 13.0) if key == "field" else (8.0 + big * 8.0)
			var wet := random.randf()
			G.craters.append({
				"x": p.x, "y": p.y, "radius": radius, "depth": radius * (0.66 + random.randf() * 0.13),
				"seed": random.randi() & 0x7fffffff, "kind": "water" if wet < 0.22 else ("mud" if wet < 0.8 else "dry"),
				"payload": "he", "day": 0, "old": true,
			})
			placed += 1


## Whether p lies within `r` of the middle of a patch of cobbles: the old holes
## in the streets were filled in, so that the guns could pass. Or near a small ruin.
static func on_street(p: Vector2, r: float) -> bool:
	return Config.map.cobbles.any(func(c): return c.distance_squared_to(p) < r * r) \
		or Config.map.remains.any(func(c): return c.distance_squared_to(p) < r * r * 1.6)


## Whether wheat still stands at p: not where a shell has fallen.
static func in_wheat(p: Vector2) -> bool:
	if not Config.map.wheat.any(func(r: Rect2): return r.has_point(p)):
		return false
	return not Game.G.craters.any(func(c): return absf(c.x - p.x) < c.radius and absf(c.y - p.y) < c.depth)


## How much of the usual distance a man at p is seen from.
static func veil(p: Vector2) -> float:
	if Config.map.wheat.is_empty() and Config.map.woods.is_empty():
		return 1.0
	if in_wheat(p):
		return WHEAT_SIGHT
	return WOOD_SIGHT if Config.map.woods.any(func(r: Rect2): return r.has_point(p)) else 1.0


## Whether p lies where the ways to a captured line will be dug, or so close in
## front of them that a tree's crown would stand over the digging.
static func _on_link(p: Vector2) -> bool:
	return p.x > Config.XS[2] and p.x < Config.XS[3] and Raids.LINK_ROWS.values().any(func(row): return p.y > row - 30.0 and p.y < row + 62.0)


## Whether a point is close to a trench or a communication trench.
static func _near_works(p: Vector2, r: float) -> bool:
	for t in Config.XS.size():
		if absf(p.x - Game.trench_x_at(t, clampf(p.y, 0.0, 520.0))) < r:
			return true
	for d in MapArt.connection_paths():
		var pts: Array = MapArt.pts(d)
		for i in pts.size() - 1:
			if MapArt.seg_dist(p, pts[i], pts[i + 1]) < r:
				return true
	return false


## The trees: [x, y, kind, height, lean, seed]. Kinds: "stump" (a shattered
## stump), "snag" (a trunk blown off high, a few stubs of branch), "log"
## (a fallen trunk), "tree" (whole, in leaf), "bush", "rock", and "wall_ruin" (what is
## left of a small house).
static func plant(random: RandomNumberGenerator) -> Array:
	var trees: Array = []
	var XS := Config.XS
	var add := func(p: Vector2, kind: String, height: float) -> void:
		# None inside a house, against it or close behind it.
		if Ruins.on_ground(p + Vector2(0, 14), Vector2(16, 26)):
			return
		trees.append({"x": p.x, "y": p.y, "kind": kind, "h": height,
			"lean": random.randf_range(-0.25, 0.25), "seed": random.randi() & 0xffffff})
	# No man's land: what is left of a wood that stood across it.
	for i in Config.map.trees:
		var p := Vector2(random.randf_range(XS[2] + 75, XS[3] - 75), random.randf_range(25, 495))
		var r := random.randf()
		if _on_link(p):
			continue
		add.call(p, "snag" if r < 0.45 else ("stump" if r < 0.8 else "log"), random.randf_range(26, 46) if r < 0.45 else random.randf_range(6, 12))
	_plant_woods(random, add)
	# Each of the small ruins by turns, and turned round.
	for i in Config.map.remains.size():
		add.call(Config.map.remains[i], "wall_ruin", 15.0)
		trees[-1].seed = i
	# Between the lines on either side: a few broken trees.
	for side in [[XS[0] + 30, XS[2] - 30], [XS[3] + 30, XS[5] - 30]]:
		var n := 0
		var tries := 0
		while n < 5 and tries < 80:
			tries += 1
			var p := Vector2(random.randf_range(side[0], side[1]), random.randf_range(15, 505))
			if _near_works(p, 24.0):
				continue
			var r := random.randf()
			add.call(p, "snag" if r < 0.5 else "stump", random.randf_range(30, 55) if r < 0.5 else random.randf_range(7, 13))
			n += 1
	# Our rear: whole trees, hedges and bushes, clear of the camp and its paths.
	var camp := [Vector2(-82, 95), Vector2(-88, 260), Vector2(-82, 425), Vector2(-42, 274)]
	var tries := 0
	var rear := 0
	while rear < 38 and tries < 600:
		tries += 1
		var p := Vector2(random.randf_range(-420, 30), random.randf_range(-260, 780))
		if camp.any(func(c): return p.distance_to(c) < 62.0) or _near_works(p, 30.0):
			continue
		if absf(p.y - 80) < 22 or absf(p.y - 470) < 22:
			if p.x > -60:
				continue
		var near_front := p.x > -40
		var r := random.randf()
		if near_front and r < 0.5:
			add.call(p, "snag", random.randf_range(34, 60))
		elif r < 0.62:
			add.call(p, "tree", random.randf_range(60, 95))
		else:
			add.call(p, "bush", random.randf_range(10, 18))
		rear += 1
	# Above and below the sector, and the enemy rear: more broken wood.
	for i in 26:
		var x := random.randf_range(-200, XS[5] + 215)
		var y := random.randf_range(-230, -30) if i % 2 == 0 else random.randf_range(550, 760)
		var p := Vector2(x, y)
		if _near_works(p, 26.0):
			continue
		var r := random.randf()
		var torn := x > -40 and x < XS[5] + 65
		add.call(p, "snag" if torn and r < 0.6 else ("stump" if torn else ("tree" if r < 0.6 else "bush")),
			random.randf_range(30, 55) if torn and r < 0.6 else (random.randf_range(6, 12) if torn else random.randf_range(55, 90)))
	for i in 14:
		var p := Vector2(random.randf_range(XS[5] + 60, XS[5] + 325), random.randf_range(-120, 640))
		var r := random.randf()
		add.call(p, "snag" if r < 0.55 else ("stump" if r < 0.8 else "tree"), random.randf_range(30, 60) if r < 0.55 else (random.randf_range(6, 12) if r < 0.8 else random.randf_range(55, 85)))
	return trees


## The map's woods: most of it shot to pieces, some trees still in leaf, and
## boulders between them.
static func _plant_woods(random: RandomNumberGenerator, add: Callable) -> void:
	for wood: Rect2 in Config.map.woods:
		for j in int(wood.size.y / WOOD_STEP.y):
			for i in int(wood.size.x / WOOD_STEP.x):
				var p := wood.position + (Vector2(i, j) + Vector2(random.randf_range(0.1, 0.9), random.randf_range(0.1, 0.9))) * WOOD_STEP
				var r := random.randf()
				if r > 0.86 or _near_works(p, 27.0):
					continue
				if _on_link(p):
					# Low things only, and few.
					if r < 0.3:
						add.call(p, "stump" if r < 0.2 else "rock", random.randf_range(6, 12))
				elif r < 0.34:
					add.call(p, "snag", random.randf_range(28, 58))
				elif r < 0.52:
					var high := random.randf_range(52, 84)
					if not _near_works(p - Vector2(0, high * 0.75), CROWN) and not _near_works(p, CROWN):
						add.call(p, "tree", high)
				elif r < 0.66:
					add.call(p, "stump", random.randf_range(6, 13))
				elif r < 0.74:
					add.call(p, "log", random.randf_range(6, 12))
				else:
					add.call(p, "rock", random.randf_range(8, 17))


## The trees, planting them for a battle begun before they existed.
func trees() -> Array:
	if not G.has("trees"):
		var random := RandomNumberGenerator.new()
		random.seed = int(G.get("seed", 1916))
		G.trees = plant(random)
	return G.trees


## Holes deep enough to shelter a man: the painted holes of no man's land
## and every crater with some size to it. [x, y, rx, ry].
func holes() -> Array:
	var out: Array = []
	for h in MapArt.field_holes():
		out.append(h)
	for c in G.craters:
		if float(c.radius) >= 9.0:
			out.append([float(c.x), float(c.y), float(c.radius), float(c.depth)])
	return out


## Where a man going from `from` to `to` will take cover on the way: up to
## STOPS points, in the order he reaches them, each [x, y, seconds, pose], and
## true after that when he is down in a hole. He keeps clear of the places in
## `taken`, where others will lie.
func plan_cover(from: Vector2, to: Vector2, id: int, most := STOPS, taken: Array = []) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = id * 7919 + int(from.y * 13.0) + int(G.get("seconds", 0.0))
	var creeping := most > STOPS
	if most == 0:
		return []
	var span := to.x - from.x
	if absf(span) < 1.0:
		return []
	var dir := signf(span)
	var lo := minf(from.x, to.x)
	var hi := maxf(from.x, to.x)
	var candidates: Array = []
	for h in holes():
		var p := Vector2(h[0], h[1])
		if p.x < lo + 30.0 or p.x > hi - 30.0:
			continue
		var along := (p.x - from.x) / span
		var line_y := lerpf(from.y, to.y, along)
		var off := absf(p.y - line_y)
		if off > REACH * FAR_REACH:
			continue
		# Crouched down in it, helmet and rifle over the side facing the enemy.
		candidates.append([p + Vector2(dir * float(h[2]) * 0.2, float(h[3]) * NEAR_LIP), along, off, "kneel", true])
	for t in trees():
		if t.kind not in ["snag", "stump", "log", "rock", "tree", "wall_ruin"]:
			continue
		var p := Vector2(t.x, t.y)
		if p.x < lo + 30.0 or p.x > hi - 30.0:
			continue
		var along := (p.x - from.x) / span
		var off := absf(p.y - lerpf(from.y, to.y, along))
		if off > REACH * FAR_REACH:
			continue
		# Behind the trunk, from where the enemy is, and a shade beyond it, so
		# that it stands in front of him.
		candidates.append([p - Vector2(dir * ({"log": 7.0, "wall_ruin": 16.0}.get(t.kind, BEHIND_TRUNK)), 2.0), along, off - TRUNK_DRAW, "prone" if t.kind == "log" else "kneel", false])
	# Best of all a house: in by its door, and down at the wall facing the enemy.
	var ruins := Game.ruins.houses()
	for i in ruins.size():
		if not Ruins.standing(ruins[i]):
			continue
		for p: Vector2 in Game.ruins.places(i, dir):
			if p.x < lo + 30.0 or p.x > hi - 30.0:
				continue
			var along := (p.x - from.x) / span
			var off := absf(p.y - lerpf(from.y, to.y, along))
			if off <= REACH * FAR_REACH:
				candidates.append([p, along, off - Ruins.DRAW, "kneel", false, i])
	var stops: Array = []
	for k in most:
		var best = null
		var best_score := INF
		for c in candidates:
			var along: float = c[1]
			if along < 0.08 + k * 0.84 / most or along > 0.08 + (k + 1) * 0.84 / most:
				continue
			if _crowded(c[0], taken) or stops.any(func(q): return Vector2(q[0], q[1]).distance_to(c[0]) < ELBOW_ROOM.x):
				continue
			# Beyond his reach only when there is nothing nearer.
			var score: float = c[2] + random.randf() * 14.0 + (100.0 if c[2] > REACH else 0.0)
			if score < best_score:
				best_score = score
				best = c
		if best != null:
			stops.append([best[0].x, best[0].y, random.randf_range(HOLD.x, HOLD.y) * (1.7 if creeping else 1.0), best[3], best[4]] + best.slice(5))
		elif creeping or in_wheat(from.lerp(to, 0.08 + (k + 0.5) * 0.84 / most)):
			# No hole on his way: flat on his belly in a fold of the ground, or in the wheat.
			var at := from.lerp(to, 0.08 + (k + random.randf_range(0.3, 0.8)) * 0.84 / most)
			at.y += random.randf_range(-8.0, 8.0)
			# To one side or the other of a man already meaning to lie there.
			for shift in [0.0, ELBOW_ROOM.y, -ELBOW_ROOM.y, ELBOW_ROOM.y * 2.0, -ELBOW_ROOM.y * 2.0]:
				if not _crowded(at + Vector2(0.0, shift), taken):
					at.y += shift
					break
			stops.append([at.x, at.y, random.randf_range(HOLD.x, HOLD.y), "prone"])
	return stops


## Whether a man lying at p would lie on top of another.
static func _crowded(p: Vector2, taken: Array) -> bool:
	return taken.any(func(q: Vector2) -> bool: return absf(p.x - q.x) < ELBOW_ROOM.x and absf(p.y - q.y) < ELBOW_ROOM.y)
