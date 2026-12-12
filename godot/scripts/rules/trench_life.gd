class_name TrenchLife
extends RefCounted
## Life in a quiet trench: men off watch light a cigarette or walk to another
## free place along the line. Anything dangerous (an assault, a raid, shells or
## gas nearby, stand-to in the front line) ends it at once.
## Ports updateTrenchLife(), setIdle(), beginWaitingSpotWalk() and
## advanceWaitingSpotWalks() of movement-and-work.js.

const NAMES := {"smoke": "having a smoke", "walk": "walking the trench"}

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.lifeClock = Game.rnd(4, 7)


## Ports trenchLifeDanger(): true when a man must stay at his post.
func danger(s: Dictionary) -> bool:
	if G.result != "" or s.role != "line" or s.id in G.selection or (G.standTo and s.t == G.F) \
			or G.attackPending or G.raid != null or G.assault[0] != null or G.assault[1] != null:
		return true
	if s.t < 0 or s.t >= G.trenches.size() or G.trenches[s.t].get("supp", 0.0) > 0:
		return true
	var x: float = Config.XS[s.t]
	for c in G.gas:
		if absf(c.x - x) < 105.0:
			return true
	for sh in G.shells:
		if absf(sh.tx - x) < 65.0:
			return true
	return false


## Ports visibleIdle(): the idle activity shown now, or null.
func visible_idle(s: Dictionary) -> Variant:
	var a = s.get("idle")
	if a == null or G.seconds < a.start or G.seconds >= a.end or danger(s):
		return null
	return a


func set_idle(s: Dictionary, kind: String, duration: float) -> void:
	s.idle = {"kind": kind, "start": G.seconds, "end": G.seconds + duration}
	s.idleNext = s.idle.end + Game.rnd(8, 28)


func clear_idle(s: Dictionary, delay := true) -> void:
	s.idle = null
	if delay:
		s.idleNext = G.seconds + Game.rnd(8, 28)


## Ports beginWaitingSpotWalk(): a stroll along the trench to a free place.
func begin_walk(s: Dictionary, target: Dictionary) -> void:
	if not Game.valid_trench_billet(target, s.t):
		return
	var start := Game.pos_of(s)
	var pts: Array = [Vector2(start.x, start.y)]
	pts.append_array(Game.trench_route_points(s.t, start.y, target.y))
	pts.append(Vector2(target.x, target.y))
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	s.idle = null
	s.walkTarget = target.duplicate()
	s.localWalk = {"pts": pts, "age": 0.0, "dur": maxf(4.0, total / 12.0)}
	s.idleNext = G.seconds + Game.rnd(25, 50)


## Where a strolling man is, for Game.pos_of().
func walk_position(s: Dictionary) -> Dictionary:
	var w: Dictionary = s.localWalk
	var p := Combat.route_point(w.pts, w.age / w.dur)
	return {"x": p.x, "y": p.y, "walk": true, "flip": s.walkTarget.y < w.pts[0].y}


## Ports advanceWaitingSpotWalks(), every frame.
func step(dt: float) -> void:
	for s in G.men:
		if not s.alive or not s.has("localWalk"):
			continue
		if s.role != "line" or not Game.valid_trench_billet(s.get("walkTarget"), s.t):
			s.erase("localWalk")
			s.erase("walkTarget")
			continue
		s.localWalk.age += dt
		if s.localWalk.age >= s.localWalk.dur:
			s.fixedSpot = s.walkTarget.duplicate()
			s.erase("localWalk")
			s.erase("walkTarget")
			s.idleNext = G.seconds + Game.rnd(12, 35)


## Ports updateTrenchLife(), on the simulation step.
func sim_step(dt: float) -> void:
	for s in G.men:
		if s.get("idle") != null and (s.role != "line" or danger(s) or G.seconds >= s.idle.end):
			clear_idle(s)
	G.lifeClock = maxf(0.0, G.get("lifeClock", 0.0) - dt)
	if G.lifeClock > 0.0:
		return
	G.lifeClock = Game.rnd(4, 7)
	for t in range(0, G.F + 1):
		var safe: Array = Game.in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded \
			and not s.has("localWalk") and s.get("resupplyTarget") == null and not danger(s) and G.seconds >= s.get("idleNext", 0.0))
		for s in Game.shuffled(safe).slice(0, 2):
			if Game.rnd(0.0, 1.0) < 0.55:
				set_idle(s, "smoke", Game.rnd(16, 32))
				continue
			var here := Game.pos_of(s)
			var reserved := Game.reserved_waiting_spots(t)
			var options: Array = Game.trench_waiting_spots(t).filter(func(q):
				return absf(q.y - here.y) >= 40.0 and not reserved.any(func(r): return Game.standing_overlap(q, r)))
			if options.is_empty():
				s.idleNext = G.seconds + Game.rnd(15, 35)
			else:
				begin_walk(s, Game.pick(options))
