class_name Ruins
extends RefCounted
## The ruined houses between the lines (FieldMap.houses). While its walls stand
## a house hides whoever is behind it, is the best cover there is on the way
## across, and gives a marksman a post: a man who goes out to it at night and
## fires on the trench opposite by day, until he is relieved, found or driven
## out. Both sides use them. High explosive brings a house down in two or three
## hits; the heap that is left is cover no better than a shell hole.
##
## Men go round a house, or in and out by the doorways in its two ends.

## Half the ground a house covers, along the map and down it (HOUSE in
## tools/pixel_models.py).
const HALF := Vector2(36.0, 22.0)
const NAMES := ["farmhouse", "cottage", "chapel"]
## Below this its walls are broken down; at 0 it is a heap.
const BROKEN := 60.0
## What a shell of ours and of theirs does to it, and how near one must fall.
const SHELL := [50.0, 35.0]
const SHELL_REACH := 10.0
## What a cellar leaves of the chance that a shell on the house hits a man in it.
const CELLAR := 0.5
## How much of the usual chance a shot has at a man inside: walls standing,
## broken down.
const COVER := [0.12, 0.2]
## How much further a man goes to reach a house than to reach a hole.
const DRAW := 34.0
## How wide of the walls men pass.
const BERTH := 9.0
## Map units a second: creeping out, and back again in the dark or by day.
const CREEP := 9.0
const RUN := 24.0
## Seconds between a marksman's shots at a trench, and at men in the open.
const SHOT_EVERY := Vector2(50.0, 85.0)
const SHOT_OPEN := Vector2(5.0, 8.0)
## His chance to hit: a man on the parapet (and for each step of experience),
## and one in the open, before the cover he has.
const HIT := 0.15
const HIT_EXPERIENCE := 0.04
const HIT_OPEN := 0.3
## Each shot makes it this much likelier that he is found; ours then draws
## shells, theirs is marked on the map.
const FOUND := 0.07
const FOUND_THEIRS := 0.5
## Seconds he stays before he comes in by night.
const WATCH := 900.0
## The chance a night brings an enemy marksman, and when he sets out.
const ENEMY_NIGHT := 0.6
const ENEMY_AT := 21.5 * 60.0
## Two men sent to clear a house kill or drive out its marksman this often.
const CLEAR := 0.8
const FIT_LEFT := 3

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.houses = []
	for h in Config.map.houses:
		G.houses.append({"x": h.x, "y": h.y, "kind": int(h.z), "hp": 100.0})
	G.posts = []
	G.ruinNight = -1


func houses() -> Array:
	return G.get("houses", [])


# ---------- the houses ----------

static func standing(h: Dictionary) -> bool:
	return h.hp > 0.0


## 0 standing, 1 broken down, 2 a heap: which picture it has.
static func state(h: Dictionary) -> int:
	return 0 if h.hp > BROKEN else (1 if h.hp > 0.0 else 2)


## Whether p is on ground a house of the map in play covers, or within `pad` of it.
static func on_ground(p: Vector2, pad := Vector2.ZERO) -> bool:
	for h in Config.map.houses:
		if absf(p.x - h.x) < HALF.x + pad.x and absf(p.y - h.y) < HALF.y + pad.y:
			return true
	return false


## The standing house p is inside of, or -1.
func inside(p: Vector2) -> int:
	var all := houses()
	for i in all.size():
		if standing(all[i]) and absf(p.x - all[i].x) < HALF.x and absf(p.y - all[i].y) < HALF.y:
			return i
	return -1


## Whether it stands between the two front lines, within the sector.
func between(i: int) -> bool:
	var h: Dictionary = houses()[i]
	return G.F >= 0 and G.F < 5 and h.x > Config.XS[G.F] + 40 and h.x < Config.XS[G.F + 1] - 40 and h.y > 0.0 and h.y < 520.0


## Where men can take cover in house i against an enemy who lies toward `dir`:
## two at the end wall facing him, two behind them.
func places(i: int, dir: float) -> Array:
	var h: Dictionary = houses()[i]
	var c := Vector2(h.x, h.y)
	return [c + Vector2(dir * 23.0, -8.0), c + Vector2(dir * 23.0, 7.0), c + Vector2(-dir * 8.0, -9.0), c + Vector2(-dir * 8.0, 6.0)]


## A shell bursts at (x, y). True if a house took it: it digs no hole then.
func struck(x: float, y: float, side: int) -> bool:
	var all := houses()
	for i in all.size():
		var h: Dictionary = all[i]
		if not standing(h) or absf(x - h.x) > HALF.x + SHELL_REACH or absf(y - h.y) > HALF.y + SHELL_REACH:
			continue
		h.hp = maxf(0.0, h.hp - SHELL[side])
		var fallen := not standing(h)
		if fallen:
			Game.msg("The %s between the lines comes down in a cloud of brick dust. Only a heap is left." % NAMES[h.kind])
		else:
			Game.msg("A shell bursts in the ruined %s. Part of its walls falls in." % NAMES[h.kind])
		var post = post_in(i)
		if post != null:
			for id in post.ids.duplicate():
				var s = Game.by_id(id)
				if s != null and Game.rng.randf() < (0.65 if fallen else 0.4) * (CELLAR if Config.map.cellars else 1.0):
					var p := Game.pos_of(s)
					Game.combat.casualty(s, p.x, p.y, "in a shelled house")
			post.ids = post.ids.filter(func(id): return Game.by_id(id).alive and Game.by_id(id).role == "marksman")
			if fallen:
				_go_back(post, "The house is down. %s makes for our line." if post.side == 0 else "")
		Game.vision.invalidate(true)
		return true
	return false


# ---------- round them and through them ----------

## Whether the way from a to b crosses the box round c, `half` to each side.
static func _crosses(a: Vector2, b: Vector2, c: Vector2, half: Vector2) -> bool:
	var from := 0.0
	var to := 1.0
	for axis in 2:
		var d := b[axis] - a[axis]
		var lo := c[axis] - half[axis] - a[axis]
		var hi := c[axis] + half[axis] - a[axis]
		if absf(d) < 1e-6:
			if lo >= 0.0 or hi <= 0.0:
				return false
			continue
		from = maxf(from, minf(lo / d, hi / d))
		to = minf(to, maxf(lo / d, hi / d))
	return from < to


static func _in_box(p: Vector2, c: Vector2, half: Vector2) -> bool:
	return absf(p.x - c.x) < half.x and absf(p.y - c.y) < half.y


## The corners to turn on the way from a to b, none of them inside a house.
func _round(a: Vector2, b: Vector2, depth := 0) -> Array:
	if depth > 3:
		return []
	var near = null
	for h in houses():
		if not standing(h):
			continue
		var c := Vector2(h.x, h.y)
		var wide := HALF + Vector2.ONE * (BERTH - 2.0)
		if _in_box(a, c, wide) or _in_box(b, c, wide):
			wide = HALF
		if _crosses(a, b, c, wide) and (near == null or a.distance_to(c) < a.distance_to(near)):
			near = c
	if near == null:
		return []
	var c: Vector2 = near
	var out := HALF + Vector2.ONE * BERTH
	var best: Array = []
	var shortest := INF
	for side in [-1.0, 1.0]:
		var turn: Array
		if absf(b.x - a.x) >= absf(b.y - a.y):
			var dir := 1.0 if b.x >= a.x else -1.0
			turn = [c + Vector2(-dir * out.x, side * out.y), c + Vector2(dir * out.x, side * out.y)]
		else:
			var dir := 1.0 if b.y >= a.y else -1.0
			turn = [c + Vector2(side * out.x, -dir * out.y), c + Vector2(side * out.x, dir * out.y)]
		# Already past the first corner, or done after it: no need of the other.
		var clear := HALF + Vector2.ONE * (BERTH - 2.0)
		if not _crosses(a, turn[1], c, clear):
			turn = [turn[1]]
		elif not _crosses(turn[0], b, c, clear):
			turn = [turn[0]]
		var length: float = a.distance_to(turn[0]) + turn[0].distance_to(turn[-1]) + turn[-1].distance_to(b)
		if length < shortest:
			shortest = length
			best = turn
	return _round(a, best[0], depth + 1) + best + _round(best[-1], b, depth + 1)


## The way on foot from a to b over the open, a left out: round the houses, and
## by a doorway out of one or into one.
func way(a: Vector2, b: Vector2) -> Array:
	if houses().is_empty():
		return [b]
	var from := inside(a)
	var to := inside(b)
	if from >= 0 and from == to:
		return [b]
	var out: Array = []
	var start := a
	if from >= 0:
		var h: Dictionary = houses()[from]
		var dir := 1.0 if b.x >= h.x else -1.0
		start = Vector2(h.x + dir * (HALF.x + BERTH), h.y)
		out = [Vector2(h.x + dir * (HALF.x - 5.0), h.y), start]
		if _in_doorway(a, h, dir):
			out = [start]
	var tail: Array = [b]
	var end := b
	if to >= 0:
		var h: Dictionary = houses()[to]
		var dir := 1.0 if start.x >= h.x else -1.0
		end = Vector2(h.x + dir * (HALF.x + BERTH), h.y)
		tail = [end, Vector2(h.x + dir * (HALF.x - 5.0), h.y), b]
		if _in_doorway(start, h, dir):
			return out + tail.slice(1)
	return out + _round(start, end) + tail


## Whether p is on the doorstep of house h at the end toward `dir`, or in the door.
static func _in_doorway(p: Vector2, h: Dictionary, dir: float) -> bool:
	var past: float = (p.x - h.x) * dir - HALF.x
	return past >= -5.0 and past <= BERTH + 0.01 and absf(p.y - h.y) < 5.0


## A path of points with the houses in its way gone round.
func around(pts: Array) -> Array:
	if houses().is_empty() or pts.size() < 2:
		return pts
	var out: Array = [pts[0]]
	for i in range(1, pts.size()):
		out.append_array(way(pts[i - 1], pts[i]))
	return out


## Where a man making for `to` is after `step` more map units.
func toward(from: Vector2, to: Vector2, step: float) -> Vector2:
	var at := from
	for p: Vector2 in way(from, to):
		var d := at.distance_to(p)
		if d >= step:
			return at.move_toward(p, step)
		step -= d
		at = p
	return at


# ---------- marksmen ----------

## The post in house i, or null.
func post_in(i: int) -> Variant:
	for p in G.get("posts", []):
		if p.house == i and p.phase == "in":
			return p
	return null


func _post_of(s: Dictionary) -> Variant:
	for p in G.get("posts", []):
		if s.id in p.ids:
			return p
	return null


## Our men out at a house or on the way, or null.
func ours() -> Variant:
	for p in G.get("posts", []):
		if p.side == 0:
			return p
	return null


## The enemy marksman in house i whom we know of, or null.
func known_enemy(i: int) -> Variant:
	var p = post_in(i)
	return p if p != null and p.side == 1 and p.known else null


func _fit(side: int) -> Array:
	var t: int = G.F if side == 0 else G.F + 1
	return Game.in_t(t, side).filter(func(s): return s.role == "line" and not s.wounded and s.rounds > 0)


## Why nobody can be sent to house i now, or "".
func blocker(i: int, number := 1) -> String:
	if not G.running or G.result != "":
		return "Resume the line first"
	if not between(i):
		return "It does not stand between the lines"
	if not standing(houses()[i]):
		return "Nothing is left of it to hide in"
	if ours() != null:
		return "Your men are already out at a house"
	if not Game.is_night():
		return "Nobody gets there by day. Wait until dark"
	if G.attackPending or G.rotation != null or G.assault.any(func(a): return a != null):
		return "Wait until the line is quiet"
	if _fit(0).size() < number + FIT_LEFT:
		return "The front line has no men to spare"
	return ""


## Sends the best shot of the front line to house i, or two men to clear it.
func send(i: int, clear := false) -> bool:
	var why := blocker(i, 2 if clear else 1)
	if why != "":
		Game.toast(why)
		return false
	var men := _fit(0)
	var chosen := Game.selected_men().filter(func(s): return s in men)
	# The best shot first, and of two as good the one less tired.
	men.sort_custom(func(a, b): return a.xp > b.xp if a.xp != b.xp else a.fat < b.fat)
	men = (chosen + men.filter(func(s): return not s in chosen)).slice(0, 2 if clear else 1)
	_set_out(0, i, men, clear)
	Game.msg("%s and %s go over with bombs to clear the ruined %s." % [Game.combat.label(men[0]), Game.combat.label(men[1]), NAMES[houses()[i].kind]] if clear \
		else "%s slips over the parapet with his rifle for the ruined %s. He stays until tomorrow night." % [Game.combat.label(men[0]), NAMES[houses()[i].kind]])
	return true


func _set_out(side: int, i: int, men: Array, clear := false) -> void:
	var dir := 1.0 if side == 0 else -1.0
	var at := {}
	var goals := {}
	for k in men.size():
		var s: Dictionary = men[k]
		var p := Game.pos_of(s)
		at[s.id] = Vector2(p.x, p.y)
		goals[s.id] = places(i, dir)[k]
		Game.clear_billet_movement(s)
		s.role = "marksman"
		s.job = null
		G.selection.erase(s.id)
	G.posts.append({"side": side, "house": i, "ids": men.map(func(s): return s.id), "at": at, "goals": goals, "phase": "out",
		"clear": clear, "front": G.F, "since": 0.0, "clock": Game.rnd(12.0, 25.0), "shots": 0, "known": false})


func recall() -> void:
	var p = ours()
	if p != null and p.phase != "back":
		_go_back(p, "%s is called in." + ("" if Game.is_night() else " He has to cross by daylight."))


func _go_back(p: Dictionary, words := "") -> void:
	p.phase = "back"
	if words != "" and not p.ids.is_empty():
		Game.msg(words % Game.combat.label(Game.by_id(p.ids[0])))


## Every frame.
func step(dt: float) -> void:
	if houses().is_empty() or G.F < 0:
		return
	_enemy_night()
	for p in G.posts.duplicate():
		_post_step(p, dt)
	G.posts = G.posts.filter(func(p): return not p.ids.is_empty())


func _enemy_night() -> void:
	if G.ruinNight == G.dayCount or G.dayMinute < ENEMY_AT or Game.sandbox.flag("frozen"):
		return
	G.ruinNight = G.dayCount
	if Game.rng.randf() < ENEMY_NIGHT:
		enemy_out()


## An enemy marksman sets out for a house that stands empty. False if none can.
func enemy_out() -> bool:
	if G.posts.any(func(p): return p.side == 1) or G.assault.any(func(a): return a != null) or G.F >= 5:
		return false
	var free: Array = range(houses().size()).filter(func(i): return between(i) and standing(houses()[i]) and post_in(i) == null)
	var men := _fit(1)
	if free.is_empty() or men.size() < FIT_LEFT + 1:
		return false
	_set_out(1, Game.pick(free), [Game.pick(men)])
	return true


func _post_step(p: Dictionary, dt: float) -> void:
	p.ids = p.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and s.role == "marksman")
	if p.ids.is_empty():
		return
	if p.front != G.F:
		_cut_off(p)
		return
	match p.phase:
		"out", "back":
			_walk(p, dt)
		"in":
			p.since += dt
			if _overrun(p):
				return
			if p.since > WATCH and Game.is_night() and G.dayMinute > ENEMY_AT:
				_go_back(p, "%s has done his watch in the ruin and comes in." if p.side == 0 else "")
				return
			p.clock -= dt
			if p.clock <= 0.0:
				_fire(p)


## The front moved while they were out: ours come in if the way is open.
func _cut_off(p: Dictionary) -> void:
	var gained: bool = G.F > p.front
	for id in p.ids.duplicate():
		var s: Dictionary = Game.by_id(id)
		var at: Vector2 = p.at[id]
		if p.side == 0 and gained:
			Game.combat.walk_to_billet(s, p.front, at)
		elif p.side == 1 and not gained and p.phase != "in":
			_home(s, p)
		elif p.side == 1 and not gained:
			p.front = G.F
			_go_back(p)
			return
		else:
			Game.combat.casualty(s, at.x, at.y, "cut off between the lines")
			if s.alive and s.role == "marksman":
				Game.combat.walk_to_billet(s, maxi(0, G.F), at)
	p.ids = []


func _walk(p: Dictionary, dt: float) -> void:
	var out: bool = p.phase == "out"
	var there := true
	for id in p.ids.duplicate():
		var s: Dictionary = Game.by_id(id)
		var at: Vector2 = p.at[id]
		if Game.flare_light_at(at.x, at.y) or not Game.is_night():
			# Seen in the open: by a flare he lies flat and hopes.
			if Game.rng.randf() < (0.012 if Game.is_night() else 0.03) * dt:
				Game.combat.casualty(s, at.x, at.y, "between the lines")
				if not s.alive or s.role != "marksman":
					continue
			if out and Game.is_night():
				there = false
				continue
		var goal: Vector2 = p.goals[id] if out else _door_home(p, at)
		var speed := (CREEP if out or Game.is_night() else RUN) * (0.8 if Game.is_rain() else 1.0)
		p.at[id] = toward(at, goal, speed * dt)
		if p.at[id].distance_to(goal) > 0.5:
			there = false
		elif not out:
			p.ids.erase(id)
			_home(s, p)
	if out and there and not p.ids.is_empty():
		_arrive(p)


func _door_home(p: Dictionary, at: Vector2) -> Vector2:
	var y := clampf(at.y, 24.0, 496.0)
	return Vector2(Game.trench_x_at(p.front if p.side == 0 else p.front + 1, y), y)


## Back in his trench.
func _home(s: Dictionary, p: Dictionary) -> void:
	if s.side == 0:
		Game.combat.walk_to_billet(s, maxi(0, G.F), p.at[s.id])
		s.fat = clampf(s.fat + 15.0, 0.0, 100.0)
		if p.shots >= 4 and s.xp < 2 and Game.rng.randf() < 0.5:
			s.xp += 1
	else:
		s.role = "line"
		s.t = mini(5, G.F + 1)
		s.fixedSpot = null


func _arrive(p: Dictionary) -> void:
	var there = post_in(p.house)
	if not standing(houses()[p.house]):
		_go_back(p)
		return
	if there != null:
		if there.side == p.side:
			_go_back(p)
			return
		if not _fight(p, there):
			return
	if p.clear:
		_go_back(p, "The house is %s. %%s comes in." % ("clear" if there != null else "empty"))
		return
	p.phase = "in"
	p.since = 0.0
	if p.side == 0:
		Game.msg("%s is in the ruined %s. From first light he fires on their front line." % [Game.combat.label(Game.by_id(p.ids[0])), NAMES[houses()[p.house].kind]])


## The two sides meet in a house. True if those who came have it.
func _fight(p: Dictionary, held: Dictionary) -> bool:
	var won := Game.rng.randf() < (CLEAR if p.clear else 0.5)
	var beaten: Dictionary = held if won else p
	for id in beaten.ids.duplicate():
		if Game.rng.randf() < 0.75:
			var at: Vector2 = beaten.at[id]
			Game.combat.casualty(Game.by_id(id), at.x, at.y, "fighting for a ruined house")
	_go_back(beaten)
	var ours_won: bool = won == (p.side == 0)
	Game.msg("Bombs and shouting in the ruined %s: %s" % [NAMES[houses()[p.house].kind], "the enemy marksman is out of it." if ours_won else "our men are driven out."])
	if ours_won:
		G.sides[0].morale = clampf(G.sides[0].morale + 2.0, 0.0, 100.0)
	return won


## Attackers reach the house: its marksman is killed, or runs for it.
func _overrun(p: Dictionary) -> bool:
	var a = G.assault[1 - p.side]
	if a == null or a.engaged:
		return false
	var h: Dictionary = houses()[p.house]
	for id in a.ids:
		var s = Game.by_id(id)
		if s == null or not s.alive or s.role != "assault":
			continue
		var at := Game.pos_of(s)
		if _in_box(Vector2(at.x, at.y), Vector2(h.x, h.y), HALF + Vector2.ONE * BERTH):
			var man: Dictionary = Game.by_id(p.ids[0])
			if Game.rng.randf() < 0.5:
				Game.combat.casualty(man, p.at[man.id].x, p.at[man.id].y, "when the house was overrun")
			_go_back(p, "They are on top of the house. %s runs for our line." if p.side == 0 and man.alive and man.role == "marksman" else "")
			return true
	return false


## A marksman picks his man: one in the open if he can see any, or else one on
## the parapet opposite, and that only by daylight.
func _fire(p: Dictionary) -> void:
	var s: Dictionary = Game.by_id(p.ids[0])
	var at: Vector2 = p.at[s.id]
	var a = G.assault[1 - p.side]
	if a != null and not a.engaged:
		var open: Array = a.ids.map(Game.by_id).filter(func(x): return x != null and x.alive and x.role == "assault" and Game.vision.can_see(s, x))
		if not open.is_empty():
			var man: Dictionary = Game.pick(open)
			_shot(p, s, at, man, HIT_OPEN * Game.combat.cover_factor(man))
			p.clock = Game.rnd(SHOT_OPEN.x, SHOT_OPEN.y)
			return
	p.clock = Game.rnd(SHOT_EVERY.x, SHOT_EVERY.y)
	if Game.is_night() or s.rounds <= 0 or G.assault.any(func(x): return x != null):
		p.clock = 6.0
		return
	var t: int = G.F + 1 if p.side == 0 else G.F
	var men: Array = Game.in_t(t, 1 - p.side).filter(func(x): return x.role in ["line", "mg"] and not x.wounded)
	if men.is_empty():
		return
	var target: Dictionary = Game.pick(men)
	var worth := HIT + HIT_EXPERIENCE * int(s.xp)
	# A better parapet hides them better.
	_shot(p, s, at, target, worth * (1.0 - 0.15 * G.trenches[t].upgrade) * (0.7 if Game.is_rain() else 1.0) * Game.combat.fog_hit())
	p.shots += 1
	if p.side == 1 and not p.known and Game.rng.randf() < FOUND_THEIRS:
		p.known = true
		Game.msg("An enemy marksman is firing from the ruined %s. Shell it, or send two men to clear it after dark: click the house." % NAMES[houses()[p.house].kind])
		Game.toast("Enemy marksman in the ruined " + NAMES[houses()[p.house].kind])
	elif p.side == 1 and p.shots == 1:
		Game.msg("A single shot cracks over the front line from somewhere between the trenches. A marksman?")
	elif p.side == 0 and Game.rng.randf() < FOUND * p.shots:
		p.shots = 1
		_shell(p.house)


func _shot(p: Dictionary, s: Dictionary, from: Vector2, target: Dictionary, chance: float) -> void:
	var q := Game.pos_of(target)
	var to := Vector2(q.x, q.y)
	var u := (to - from).normalized()
	s.rounds = maxi(0, s.rounds - 1)
	G.bullets.append({
		"x": from.x + u.x * 7.0, "y": from.y + u.y * 4.0, "originX": from.x, "originY": from.y,
		"tx": to.x, "ty": to.y, "vx": u.x * Combat.RIFLE_SPEED, "vy": u.y * Combat.RIFLE_SPEED, "ux": u.x, "uy": u.y,
		"side": p.side, "id": target.id, "rifle": true, "machineGun": false,
		"visionValidated": true, "shooter": s.id, "hit": Game.rng.randf() < chance,
	})
	s.visionFiredAt = G.seconds
	s.firedAt = G.seconds
	Game.vision.invalidate()
	Game.sound_event.emit("rifle", from.x, p.side)


## The enemy has found our marksman and turns his guns on the house.
func _shell(i: int) -> void:
	var h: Dictionary = houses()[i]
	Game.msg("The enemy has seen where the shots come from. His guns range on the ruined %s." % NAMES[h.kind])
	for k in 2:
		Game.artillery.fire(Game.artillery._enemy_shell(h.x + Game.rnd(-12, 12), h.y + Game.rnd(-10, 10)))


## Where a man at a house, or on his way, is.
func position(s: Dictionary) -> Dictionary:
	var p = _post_of(s)
	if p == null:
		return {}
	var at: Vector2 = p.at[s.id]
	if p.phase == "in":
		return {"x": at.x, "y": at.y, "walk": false, "flip": false, "cover": true, "frame": "kneel"}
	var flat: bool = p.phase == "out" and Game.is_night() and Game.flare_light_at(at.x, at.y)
	return {"x": at.x, "y": at.y, "walk": not flat, "flip": p.phase == "back", "frame": "prone" if flat else ("stoop" if Game.is_night() else "run")}


## For the sandbox: a man of `side` straight into an empty house.
func put_in(side: int) -> String:
	var free: Array = range(houses().size()).filter(func(i): return between(i) and standing(houses()[i]) and post_in(i) == null)
	if free.is_empty():
		return "no house stands empty between the lines. Start a sandbox game on The village."
	if G.posts.any(func(p): return p.side == side):
		return "there is one out already."
	var men := _fit(side)
	if men.is_empty():
		return "nobody is fit to go."
	_set_out(side, free[0], [men[0]])
	var p: Dictionary = G.posts.back()
	p.at = p.goals.duplicate()
	p.phase = "in"
	p.known = true
	return "a marksman is in the ruined %s." % NAMES[houses()[p.house].kind]


## The company leaves the line, or the ground changes: nobody is out any more.
func clear() -> void:
	for p in G.get("posts", []):
		for id in p.ids:
			var s = Game.by_id(id)
			if s != null and s.alive and s.role == "marksman":
				s.role = "line"
				s.t = clampi(G.F if p.side == 0 else G.F + 1, 0, 5)
				s.fixedSpot = null
	G.posts = []


## What stands over the houses on the map (BuildupMarks).
func marks() -> Array:
	var out: Array = []
	for p in G.get("posts", []):
		if p.phase == "in" and (p.side == 0 or p.known):
			var h: Dictionary = houses()[p.house]
			out.append({"x": h.x, "y": h.y - 8.0, "kind": "marksman", "label": "OUR MARKSMAN" if p.side == 0 else "ENEMY MARKSMAN"})
	return out
