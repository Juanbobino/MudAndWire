class_name TrenchLife
extends RefCounted
## Life in a quiet trench: men off watch light a cigarette, look about them,
## sit down to a hand of cards with the man next along, write a letter home,
## clean their rifles, or walk to another free place along the line. Anything dangerous (an assault, a raid, shells or
## gas nearby, stand-to in the front line) ends it at once.
## A sentry in the front line watches their parapet through a periscope.
## Ports updateTrenchLife(), setIdle(), beginWaitingSpotWalk() and
## advanceWaitingSpotWalks() of movement-and-work.js.

const NAMES := {"smoke": "having a smoke", "walk": "walking the trench", "look": "looking about", "cards": "playing cards", "chase": "chasing a rat",
	"letter": "writing a letter home", "clean": "cleaning his rifle", "brew": "brewing tea",
	"doze": "dozing", "watch": "on the periscope", "dig": "digging the sap"}
## Digging at the faces of the saps: men at each, never more than half of a
## trench's fit men; the length of a spell; how far apart they work; and how
## fast they walk to it, or run from it when there is danger.
const DIGGERS := 2
const DIG_SPELL := Vector2(35.0, 60.0)
const DIG_ROOM := 15.0
const DIG_WALK := 24.0
const DIG_RUN := 48.0
## A letter written lifts a man's spirits a little; a clean rifle steadies him.
const LETTER_MORALE := 3.0
## A mug of tea warms a man a little; a doze takes the edge off his fatigue.
const BREW_MORALE := 2.0
const DOZE_REST := 6.0
## Now and then a sniper's round smacks into the parapet beside a sentry on
## the periscope, and he ducks: a scare, never a hit.
const SNIPED := 0.35
## Rats: one scurries in every trench we hold, and four more run about the
## rear lines while the stores are infested. Each dashes to a new spot along
## the trench, then sits a while, on a track that is a pure function of time.
const RAT_LEG := 3.4
const RAT_DASH := 0.32
## How far behind his rat a chasing man runs, in seconds of its track.
const CHASE_LAG := 0.55
const CHASE_RUN := 60.0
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
	if s.id in G.selection and not digging(s):
		return true
	if G.result != "" or s.role != "line" or (G.standTo and s.t == G.F) \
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


## A sentry takes the periscope; a sniper may try for it once while he is on.
func begin_watch(s: Dictionary) -> void:
	var duration := Game.rnd(14, 24)
	set_idle(s, "watch", duration)
	s.idle.ping = s.idle.start + Game.rnd(4.0, duration - 4.0) if Game.rng.randf() < SNIPED else -1.0


## True while a sentry ducks from a sniper's round (2.4 s after it strikes).
static func ducking(a: Variant, now: float) -> bool:
	return a is Dictionary and a.kind == "watch" and float(a.get("ping", -1.0)) >= 0.0 \
		and now >= float(a.ping) and now < float(a.ping) + 2.4


func clear_idle(s: Dictionary, delay := true) -> void:
	if digging(s):
		_leave_face(s)
		return
	if chasing(s):
		_leave_chase(s)
		return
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
	if digging(s):
		return dig_position(s)
	if chasing(s):
		return chase_position(s, base)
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


# ---------- digging the saps ----------

static func digging(s: Dictionary) -> bool:
	var a = s.get("idle")
	return a != null and a.kind == "dig"


## Sends men to the faces that want them (Raids.link_faces).
func _man_faces() -> void:
	var faces: Array = Game.raids.link_faces()
	if faces.is_empty():
		return
	for t in [Raids.SAP_FROM, Raids.SAP_FROM + 1]:
		var fit: Array = Game.in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded)
		var busy := fit.filter(digging)
		var want := mini(ceili(fit.size() / 2.0), DIGGERS * 2)
		var free: Array = fit.filter(func(s): return s.get("idle") == null and not s.has("localWalk") and not s.id in G.selection \
			and s.get("resupplyTarget") == null and s.get("sleepOrder") == null and not danger(s) and G.seconds >= s.get("digNext", 0.0))
		# One man to every face first, then a mate for each.
		for place in DIGGERS:
			for k in faces.size():
				if faces[k].t != t or busy.size() >= want or free.is_empty():
					continue
				if busy.any(func(s): return s.idle.face == k and s.idle.place == place):
					continue
				if Combat.path_length_of(faces[k].pts) < 12.0 + place * DIG_ROOM + 9.0:
					continue
				var mouth: float = faces[k].pts[0].y
				free.sort_custom(func(a, b): return absf(Game.pos_of(a).y - mouth) < absf(Game.pos_of(b).y - mouth))
				var s: Dictionary = free.pop_front()
				var here := Game.pos_of(s)
				var way: Array = [Vector2(here.x, here.y)] + Game.trench_route_points(t, here.y, mouth)
				var spell := Game.rnd(DIG_SPELL.x, DIG_SPELL.y)
				set_idle(s, "dig", spell)
				s.idle.merge({"face": k, "place": place, "way": way, "row": mouth, "far": t != Raids.SAP_FROM, "gone": 0.0, "pts": way + faces[k].pts.slice(1)})
				busy.append(s)


## How far along his way a man at the digging is to stand.
func _dig_end(a: Dictionary) -> float:
	return maxf(0.0, Combat.path_length_of(a.pts) - 9.0 - a.place * DIG_ROOM)


func _advance_digging(dt: float) -> void:
	var faces: Array = []
	var asked := false
	for s in G.men:
		if not s.alive or s.role != "line" or not digging(s):
			continue
		if not asked:
			asked = true
			faces = Game.raids.link_faces()
		var a: Dictionary = s.idle
		if a.face < faces.size():
			# The face moves on as they dig, and they with it.
			a.pts = a.way + faces[a.face].pts.slice(1)
		a.gone = move_toward(a.gone, _dig_end(a), DIG_WALK * dt)


func dig_position(s: Dictionary) -> Dictionary:
	var a: Dictionary = s.idle
	var total := Combat.path_length_of(a.pts)
	var p := Combat.route_point(a.pts, a.gone / maxf(0.01, total))
	var there: bool = a.gone >= _dig_end(a) - 0.5
	return {"x": p.x, "y": p.y, "walk": not there, "flip": a.far, "frame": "work/dig" if there else ""}


## He goes back to his place: at a walk when his spell is up, at a run when
## there is danger.
func _leave_face(s: Dictionary) -> void:
	var a: Dictionary = s.idle
	var from := dig_position(s)
	var hurry := danger(s)
	s.idle = null
	s.idleNext = G.seconds + Game.rnd(8, 28)
	s.digNext = G.seconds + Game.rnd(20, 40)
	if s.role != "line" or not s.fixedSpot is Dictionary or not Game.valid_trench_billet(s.fixedSpot, s.t):
		return
	var pts: Array = [Vector2(from.x, from.y)]
	var left: float = a.gone
	var back: Array = []
	for i in range(1, a.pts.size()):
		var leg: float = (a.pts[i] as Vector2).distance_to(a.pts[i - 1])
		if left < leg:
			break
		left -= leg
		back.append(a.pts[i])
	back.reverse()
	pts.append_array(back)
	pts.append(Vector2(s.fixedSpot.x, s.fixedSpot.y))
	s.walkTarget = s.fixedSpot.duplicate()
	s.localWalk = {"pts": pts, "age": 0.0, "dur": maxf(0.6, Combat.path_length_of(pts) / (DIG_RUN if hurry else DIG_WALK)), "gait": "run" if hurry else ""}


## The rats about now: [{t, i}] by trench and number.
func rats() -> Array:
	var out := []
	if G.is_empty() or G.F < 0:
		return out
	for t in range(0, G.F + 1):
		out.append({"t": t, "i": t})
	if Game.campaign.rats_active():
		for i in 4:
			out.append({"t": mini(G.F, i % 2), "i": 10 + i})
	return out


static func _rat_spot(i: int, leg: int) -> float:
	var h := absi(hash([i, leg])) % 10007
	return 120.0 + float(h) / 10007.0 * 340.0


## Where rat i of trench t is at time `at`: {x, y, run, flip}.
static func rat_point(t: int, i: int, at: float) -> Dictionary:
	var u := at / RAT_LEG + i * 0.37
	var leg := floori(u)
	var f := u - leg
	var from := _rat_spot(i, leg - 1)
	var to := _rat_spot(i, leg)
	var k := clampf(f / RAT_DASH, 0.0, 1.0)
	var y := lerpf(from, to, k * k * (3.0 - 2.0 * k))
	# Rats keep to the foot of a wall, changing sides now and then.
	var side := 4.0 if absi(hash([i, leg, 7])) % 3 == 0 else -4.0
	return {"x": Game.trench_x_at(t, y) + side, "y": y, "run": f < RAT_DASH, "flip": to < from}


## Rarely, a man off watch near a rat goes after it. Danger ends the chase at
## once, like any idle activity.
func begin_chase(s: Dictionary) -> bool:
	var here := Game.pos_of(s)
	for r in rats():
		if r.t != s.t:
			continue
		var p := rat_point(r.t, r.i, G.seconds)
		if absf(p.y - here.y) < 110.0:
			set_idle(s, "chase", Game.rnd(6, 10))
			s.idle.rat = r.i
			s.idle.y = here.y
			s.idle.ahead = here.y
			s.idleNext = G.seconds + Game.rnd(120, 300)
			return true
	return false


static func chasing(s: Dictionary) -> bool:
	var a = s.get("idle")
	return a != null and a.kind == "chase"


## A man after a rat runs along the trench toward where it was a moment ago,
## no faster than a man can.
func _advance_chases(dt: float) -> void:
	for s in G.men:
		if s.alive and s.role == "line" and chasing(s):
			var a: Dictionary = s.idle
			var r := rat_point(s.t, a.rat, maxf(a.start, G.seconds - CHASE_LAG))
			a.y = move_toward(float(a.y), r.y, CHASE_RUN * dt)
			a.ahead = r.y


## Where a man chasing a rat is, easing off from his place.
func chase_position(s: Dictionary, base: Dictionary) -> Dictionary:
	var a: Dictionary = s.idle
	var on := Vector2(Game.trench_x_at(s.t, a.y), a.y)
	# He leaves the side of the trench he stood at for the middle of it.
	var aside: float = float(base.x) - Game.trench_x_at(s.t, base.y)
	var p := on + Vector2(aside * (1.0 - clampf((G.seconds - a.start) / 1.2, 0.0, 1.0)), 0.0)
	return {"x": p.x, "y": p.y, "walk": true, "flip": a.ahead < a.y}


## The rat got away, or there is danger: he goes back along the trench.
func _leave_chase(s: Dictionary) -> void:
	var a: Dictionary = s.idle
	var from := Vector2(Game.trench_x_at(s.t, a.y), a.y)
	var hurry := danger(s)
	s.idle = null
	if s.role != "line" or not s.fixedSpot is Dictionary or not Game.valid_trench_billet(s.fixedSpot, s.t):
		return
	var pts: Array = [from] + Game.trench_route_points(s.t, from.y, s.fixedSpot.y) + [Vector2(s.fixedSpot.x, s.fixedSpot.y)]
	s.walkTarget = s.fixedSpot.duplicate()
	s.localWalk = {"pts": pts, "age": 0.0, "dur": maxf(0.6, Combat.path_length_of(pts) / (DIG_RUN if hurry else DIG_WALK)), "gait": "run" if hurry else ""}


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
	return {"x": p.x, "y": p.y, "walk": true, "flip": s.walkTarget.y < w.pts[0].y, "frame": w.get("gait", "")}


## Ports advanceWaitingSpotWalks(), every frame.
func step(dt: float) -> void:
	_advance_digging(dt)
	_advance_chases(dt)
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
		if s.get("idle") != null and (s.role != "line" or danger(s) or (digging(s) and s.wounded) or G.seconds >= s.idle.end):
			clear_idle(s)
	_man_faces()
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
			if roll < 0.035 and begin_chase(s):
				continue
			if roll < 0.4:
				# Behind the front line most of them sit down to it.
				set_idle(s, "smoke", Game.rnd(16, 32))
				s.idle.sit = t < G.F and Game.rng.randf() < 0.65
				continue
			if roll < 0.52 and t == G.F and not Game.is_night():
				begin_watch(s)
				continue
			if roll < 0.52:
				set_idle(s, "look", Game.rnd(7, 14))
				continue
			if roll < 0.66 and t < G.F:
				# Sitting down alone: a letter home, the rifle to clean, a brew,
				# or forty winks (likelier in the small hours).
				var pick := Game.rng.randf()
				var sleepy := 0.45 if Game.is_night() else 0.18
				var task: String = "doze" if pick < sleepy else ["letter", "clean", "brew"][int((pick - sleepy) / (1.0 - sleepy) * 3.0) % 3]
				set_idle(s, task, Game.rnd(25, 45) if task != "doze" else Game.rnd(40, 70))
				match task:
					"letter":
						G.dayLetters = int(G.get("dayLetters", 0)) + 1
						s.morale = clampf(Game.soldier_morale(s) + LETTER_MORALE, 0, 100)
					"brew":
						s.morale = clampf(Game.soldier_morale(s) + BREW_MORALE, 0, 100)
					"doze":
						s.fat = maxf(0.0, float(s.get("fat", 0.0)) - DOZE_REST)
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
