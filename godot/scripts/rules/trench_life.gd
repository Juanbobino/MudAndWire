class_name TrenchLife
extends RefCounted
## Life in a quiet trench: men off watch light a cigarette, look about them,
## sit down to a hand of cards with the man next along, or walk to another
## free place along the line. Anything dangerous (an assault, a raid, shells or
## gas nearby, stand-to in the front line) ends it at once.
## Ports updateTrenchLife(), setIdle(), beginWaitingSpotWalk() and
## advanceWaitingSpotWalks() of movement-and-work.js.

const NAMES := {"smoke": "having a smoke", "walk": "walking the trench", "look": "looking about", "cards": "playing cards"}
## Card players sit this far either side of the trench line, facing each other.
const CARD_SEAT := 9.0
## Seconds to get up or sit down for a game.
const CARD_SETTLE := 1.6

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
	var partner = _partner(s)
	s.idle = null
	if partner != null:
		partner.idle = null
		partner.idleNext = G.seconds + Game.rnd(8, 28)
	if delay:
		s.idleNext = G.seconds + Game.rnd(8, 28)


func _partner(s: Dictionary) -> Variant:
	var a = s.get("idle")
	if a == null or a.kind != "cards":
		return null
	var p = Game.by_id(a.partner)
	return p if p != null and p.get("idle") != null and p.idle.kind == "cards" and p.idle.partner == s.id else null


## Two men of a rear trench on neighbouring places sit down to cards between them.
func begin_cards(a: Dictionary, b: Dictionary) -> void:
	var duration := Game.rnd(30, 55)
	var pa := Game.pos_of(a)
	var pb := Game.pos_of(b)
	var y: float = (pa.y + pb.y) / 2.0
	set_idle(a, "cards", duration)
	set_idle(b, "cards", duration)
	a.idle.partner = b.id
	b.idle.partner = a.id
	a.idle.seat = -1.0
	b.idle.seat = 1.0
	a.idle.y = y
	b.idle.y = y


## Where a man at cards sits, easing there from his place and back at the end;
## or {} when he is not at cards.
func idle_position(s: Dictionary, base: Dictionary) -> Dictionary:
	var a = visible_idle(s)
	if a == null or a.kind != "cards" or _partner(s) == null:
		return {}
	var seat := Vector2(Game.trench_x_at(s.t, a.y) + CARD_SEAT * a.seat, a.y)
	var home := Vector2(base.x, base.y)
	var into := clampf((G.seconds - a.start) / CARD_SETTLE, 0.0, 1.0)
	var out := clampf((a.end - G.seconds) / CARD_SETTLE, 0.0, 1.0)
	var q := minf(into, out)
	var p := home.lerp(seat, q)
	if q < 1.0:
		var leaving := out < into
		return {"x": p.x, "y": p.y, "walk": true, "flip": (seat.y < home.y) != leaving}
	return {"x": p.x, "y": p.y, "walk": false, "flip": a.seat > 0.0, "frame": "cards"}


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
			if s.get("idle") != null:
				continue
			var roll := Game.rnd(0.0, 1.0)
			if roll < 0.4:
				set_idle(s, "smoke", Game.rnd(16, 32))
				continue
			if roll < 0.6:
				set_idle(s, "look", Game.rnd(7, 14))
				continue
			if roll < 0.8 and t < G.F:
				var here_y: float = Game.pos_of(s).y
				var mates: Array = safe.filter(func(m): return m.id != s.id and m.get("idle") == null \
					and absf(Game.pos_of(m).y - here_y) <= 36.0)
				if not mates.is_empty():
					begin_cards(s, mates[0])
					continue
			var here := Game.pos_of(s)
			var reserved := Game.reserved_waiting_spots(t)
			var options: Array = Game.trench_waiting_spots(t).filter(func(q):
				return absf(q.y - here.y) >= 40.0 and not reserved.any(func(r): return Game.standing_overlap(q, r)))
			if options.is_empty():
				s.idleNext = G.seconds + Game.rnd(15, 35)
			else:
				begin_walk(s, Game.pick(options))
