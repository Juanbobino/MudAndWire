class_name OverTheTop
## Men sent to the next line across the open ground instead of by the
## connection: along to a ladder, up it one after another, over at the run and
## down into the other trench. While they are out the enemy's front line fires
## on them, if it can see them. A move ordered so has `over` set (Game.G.moves).

const WALK := 24.0
const RUN := 36.0
## Seconds up a ladder, or scrambling out of the back of a trench; and
## between one man and the next at the same ladder.
const CLIMB := 1.4
const SCRAMBLE := 1.8
const GAP := 1.5
## How far a man is from the line of a trench at its lip.
const LIP := 21.0
## Seconds between shots at them; by night without a flare only some are fired.
const SHOT := Vector2(1.0, 2.2)
const NIGHT_SHOT := 0.25

static var _next_shot := 0.0


## One man's way: {pts, total, climbAt, foot, lip, ladder}. `climbAt` (when he
## starts up) and the rest of his timing are set by time().
static func route(start: Vector2, stop: Vector2, from: int, to: int) -> Dictionary:
	var way := signf(Config.XS[to] - Config.XS[from])
	var ladder := TrenchTerrain.facing(from) == way
	var row := clampf(start.y, 110.0, 440.0)
	if ladder:
		var rows: Array = Array(Combat.LADDER_ROWS).duplicate()
		rows.sort_custom(func(a, b): return absf(a - start.y) < absf(b - start.y))
		row = rows[0]
	var foot := Vector2(Game.trench_x_at(from, row) + (TrenchTerrain.STEP_OFFSET * way if ladder else 0.0), row)
	var lip := Vector2(Game.trench_x_at(from, row) + LIP * way, row)
	var far_y := lerpf(row, clampf(stop.y, 100.0, 450.0), 0.35)
	var edge := Vector2(Game.trench_x_at(to, far_y) - LIP * way, far_y)
	var before: Array = [start] + Game.trench_route_points(from, start.y, row) + [foot]
	var after: Array = [Vector2(Game.trench_x_at(to, far_y), far_y)] + Game.trench_route_points(to, far_y, stop.y) + [stop]
	var pts := before + [lip, edge] + after
	return {"pts": pts, "total": Combat.path_length_of(pts), "connection": "over", "before": before, "after": [edge] + after,
		"foot": foot, "lip": lip, "edge": edge, "ladder": ladder, "climbAt": 0.0}


## Sets when each goes up, in turn at each ladder; returns when the last is in.
static func time(routes: Array, slow: float) -> float:
	var free := {}
	var order := range(routes.size())
	order.sort_custom(func(a, b): return Combat.path_length_of(routes[a].before) < Combat.path_length_of(routes[b].before))
	var longest := 1.0
	for j in order:
		var r: Dictionary = routes[j]
		r.slow = slow
		r.climbAt = maxf(Combat.path_length_of(r.before) / WALK * slow, float(free.get(r.foot.y, 0.0)))
		free[r.foot.y] = r.climbAt + GAP
		r.up = r.climbAt + (CLIMB if r.ladder else SCRAMBLE)
		r.over = r.up + (r.edge as Vector2).distance_to(r.lip) / RUN * slow
		r.end = r.over + Combat.path_length_of(r.after) / WALK * slow
		longest = maxf(longest, r.end)
	return longest


static func pose(m: Dictionary, j: int) -> Dictionary:
	var r: Dictionary = m.routes[j]
	var flip: bool = (m.to < m.from) == (m.side == 0)
	var age: float = m.age
	if age < r.climbAt:
		var walk: float = Combat.path_length_of(r.before) / WALK * float(r.slow)
		var f := 1.0 - (float(r.climbAt) - age) / maxf(0.01, walk)
		var p := Combat.route_point(r.before, clampf(f, 0.0, 1.0))
		return {"x": p.x, "y": p.y, "walk": f > 0.0, "flip": flip}
	if age < r.up:
		var f: float = (age - float(r.climbAt)) / (float(r.up) - float(r.climbAt))
		var p := (r.foot as Vector2).lerp(r.lip, f)
		var up := {"x": p.x, "y": p.y, "walk": not r.ladder, "flip": flip}
		if r.ladder:
			up.merge({"ladder": true, "climb": f, "climbTop": [r.lip.x, r.lip.y], "cover": false})
		return up
	if age < r.over:
		var p := (r.lip as Vector2).lerp(r.edge, (age - float(r.up)) / (float(r.over) - float(r.up)))
		return {"x": p.x, "y": p.y, "walk": true, "flip": flip, "frame": "run"}
	var p := Combat.route_point(r.after, clampf((age - float(r.over)) / maxf(0.01, float(r.end) - float(r.over)), 0.0, 1.0))
	return {"x": p.x, "y": p.y, "walk": age < r.end, "flip": flip}


## Whether a man is out in the open on such a move now.
static func in_open(s: Dictionary) -> bool:
	if s.role != "move":
		return false
	for m in Game.G.moves:
		if m.get("over", false) and m.ids.has(s.id):
			var p := Game.pos_of(s)
			return absf(p.x - Game.trench_x_at(m.from, p.y)) > LIP - 3.0 and absf(p.x - Game.trench_x_at(m.to, p.y)) > LIP - 3.0
	return false


## The nearer of the two trenches to a man caught between them.
static func nearest_trench(s: Dictionary) -> int:
	for m in Game.G.moves:
		if m.ids.has(s.id):
			var p := Game.pos_of(s)
			return m.from if absf(p.x - Game.trench_x_at(m.from, p.y)) < absf(p.x - Game.trench_x_at(m.to, p.y)) else m.to
	return Game.G.F


## Upright on the open ground a man is seen over the parapets between, and his
## running catches the eye further off than a man lying still.
const SEEN_RUNNING := 1.5


static func seen_by(obs: Dictionary, target: Dictionary) -> bool:
	if not SoldierVision.observer(obs) or not in_open(target):
		return false
	var a := Game.pos_of(obs)
	var b := Game.pos_of(target)
	return Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) < Game.vision.sight_range(obs, Vector2(b.x, b.y)) * SEEN_RUNNING


## The enemy's front line fires on whoever is out.
static func step(dt: float) -> void:
	var G := Game.G
	if G.moves.is_empty() or not G.moves.any(func(m): return m.get("over", false)):
		_next_shot = 0.4
		return
	_next_shot -= dt
	if _next_shot > 0.0:
		return
	_next_shot = Game.rnd(SHOT.x, SHOT.y)
	var t: int = G.F + 1
	if t >= Config.XS.size() or G.trenches[t].supp > 0:
		return
	var lit: bool = G.flare != null and G.flare.get("lit", false)
	if Game.is_night() and not lit and Game.rng.randf() > NIGHT_SHOT:
		return
	var out: Array = G.men.filter(func(s): return s.alive and s.side == 0 and in_open(s))
	var rifles: Array = Game.in_t(t, 1).filter(func(s): return s.role == "line" and not s.wounded and s.rounds > 0)
	if not out.is_empty() and not rifles.is_empty():
		Game.combat.fire_rifle_round(Game.pick(rifles), Game.pick(out))
