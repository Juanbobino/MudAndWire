class_name TrenchFight
extends RefCounted
## The hand-to-hand fight for a trench, once attackers have got into it.
##
## Who wins is a matter of men. Each man picks an opponent, runs to him along
## the trench and fights him with the bayonet for some seconds, until one of
## them goes down; the victor looks for the next. Men with nobody to fight
## double up on an opponent a comrade is fighting. The stronger man (fresher,
## braver, more experienced; see `odds`) is the likelier to win his bout.
##
## A side breaks and runs once half the men it began with are down and it is
## outnumbered; a side with no man left on his feet has lost. Nothing else
## ends the fight: no clock and no hidden dice. The bar at the top of the
## screen (Hud) shows the men left on both sides and where each breaks.

## How long two men fight before one goes down (battle seconds).
const BOUT := Vector2(6.5, 11.5)
## Seconds between blows, and before a victor turns on the next man.
const BLOW := Vector2(0.75, 1.25)
const BREATH := 0.8
## Speed along the trench to an opponent, across it, and back to his place
## when it is over (map units a second).
const RUN := 46.0
const ACROSS := 18.0
const WALK := 24.0
## Opponents stand this far either side of the trench's centre-line, and as
## far apart along it as sets them face to face (map units).
const HALF_GAP := 8.0
const STAGGER := 5.0
## Room between bouts, and between a man and the comrade who joins him.
const BOUT_ROOM := 46.0
const BESIDE := 15.0
## Men of a side on one opponent, at most.
const ON_ONE := 2
## The stretch of trench fought over.
const ENDS := Vector2(92.0, 456.0)
## Seconds the winners take to make sure of an empty trench.
const SECURE := 1.4
## Seconds the outcome stays on the screen.
const REPORTED := 9.0
## Shots sent after a side that runs, and the seconds between them.
const PARTING_SHOTS := 3
const PARTING := Vector2(0.7, 1.4)

var G: Dictionary:
	get:
		return Game.G


# ---------- who is in it ----------

func attackers(a: Dictionary) -> Array:
	return a.ids.map(Game.by_id).filter(func(s): return s != null and s.alive and not s.wounded)


func defenders(a: Dictionary) -> Array:
	return Game.in_t(a.to, 1 - a.side).filter(func(s): return not s.wounded)


func of_side(a: Dictionary, side: int) -> Array:
	return attackers(a) if side == a.side else defenders(a)


## The fight going on in trench t (or anywhere), or null.
func going_on(t := -1) -> Variant:
	for a in G.assault:
		if a != null and a.engaged and not a.returning and (t < 0 or a.to == t):
			return a
	return null


## Whether he is fighting hand to hand now.
func fighting(s: Dictionary) -> bool:
	var m = s.get("melee")
	return m != null and not m.home and s.alive and not s.wounded


# ---------- the rule ----------

## The number of men at which a side that began with n breaks, if outnumbered.
static func breaking_point(n: int) -> int:
	return floori(n / 2.0)


static func breaks(left: int, began: int, foes: int) -> bool:
	return left < foes and left <= breaking_point(began)


## Which side has lost the fight: 0, 1, or -1 while it goes on.
func beaten(a: Dictionary) -> int:
	var n := [of_side(a, 0).size(), of_side(a, 1).size()]
	for side in 2:
		if n[side] == 0 or breaks(n[side], a.began[side], n[1 - side]):
			return side
	return -1


## A man's strength in a bout, with what his side brings to the fight.
func strength(s: Dictionary, a: Dictionary) -> float:
	return maxf(0.05, Game.combat.weight(s)) * (side_strength(a) if s.side == a.side else trench_strength(a))


## What the attackers bring: their company's morale, less what uncut wire
## did to them as they came in.
func side_strength(a: Dictionary) -> float:
	return (0.65 + G.sides[a.side].morale / 200.0) * (1.0 - a.wirePen)


## What the defenders have of their trench: a whole parapet and a finished
## position are worth a good deal, and so is having stood to.
func trench_strength(a: Dictionary) -> float:
	var T: Dictionary = G.trenches[a.to]
	var def: int = 1 - a.side
	return (0.65 + G.sides[def].morale / 200.0) * (0.7 + 0.3 * T.cond / 100.0) * (0.6 + 0.4 * T.consol / 100.0) \
		* (1.2 if def == 0 and G.standTo else 1.0)


## Our average man's chance in a bout with their average man.
func odds(a: Dictionary) -> float:
	var mean := [0.0, 0.0]
	for side in 2:
		var men := of_side(a, side)
		for s in men:
			mean[side] += strength(s, a) / men.size()
	return mean[0] / maxf(0.01, mean[0] + mean[1])


## What tells for us and against us, in a few words each.
func reasons(a: Dictionary) -> Dictionary:
	var good: Array[String] = []
	var bad: Array[String] = []
	var ours := of_side(a, 0)
	var tired := 0.0
	var skill := 0.0
	for s in ours:
		tired += float(s.fat) / ours.size()
		skill += float(s.xp) / ours.size()
	if tired >= 35.0:
		bad.append("our men are winded" if a.side == 0 and a.get("pace", "") == "rush" else "our men are tired")
	if skill >= 1.0:
		good.append("our men are experienced")
	if G.sides[0].morale >= 65:
		good.append("morale is high")
	elif G.sides[0].morale < 45:
		bad.append("morale is low")
	var T: Dictionary = G.trenches[a.to]
	if a.side == 0:
		if T.cond < 55:
			good.append("shelling has wrecked their trench")
		elif T.cond > 80:
			bad.append("their trench is undamaged")
		if a.wire0 > 50:
			bad.append("uncut wire broke up the wave")
	else:
		if G.standTo:
			good.append("we had stood to")
		if T.cond < 55:
			bad.append("our trench is wrecked")
		if T.consol < 60:
			bad.append("the position is not dug in")
		if a.wire0 > 50:
			good.append("our wire broke them up")
	return {"good": good, "bad": bad}


# ---------- the course of it ----------

func begin(a: Dictionary) -> void:
	a.began = [of_side(a, 0).size(), of_side(a, 1).size()]
	a.bouts = []
	G.fightReport = null
	for side in 2:
		for s in of_side(a, side):
			_enter(s, a)


## A man joins the fight from wherever he is in the trench.
func _enter(s: Dictionary, a: Dictionary) -> void:
	var p := Game.pos_of(s)
	Game.clear_billet_movement(s)
	s.job = null
	s.idle = null
	s.melee = {"t": a.to, "y": float(p.y), "off": clampf(p.x - Game.trench_x_at(a.to, p.y), -12.0, 12.0),
		"goalY": float(p.y), "goalOff": -HALF_GAP if s.side == 0 else HALF_GAP,
		"foe": -1, "act": "", "actAt": -10.0, "freeAt": G.seconds + Game.rng.randf() * 0.5, "moving": false, "home": false}


func step(dt: float) -> void:
	for side in 2:
		var a = G.assault[side]
		if a != null and a.engaged and not a.returning:
			_fight(side, a, dt)
	for s in G.men:
		if s.get("melee") != null:
			_move(s, dt)
	_pursue(dt)


func _fight(side: int, a: Dictionary, dt: float) -> void:
	a.engageTime += dt
	var att := attackers(a)
	var defs := defenders(a)
	for s in att + defs:
		if s.get("melee") == null or s.melee.home:
			# Reinforcements, come up the trench.
			_enter(s, a)
	if att.is_empty():
		return
	if defs.is_empty():
		a.resolveClock += dt
		if a.resolveClock >= SECURE:
			Game.combat.trench_won(side, a)
		return
	a.resolveClock = 0.0
	_pair_off(a, att, defs)
	for b in a.bouts:
		_bout(a, b, dt)
	var lost := beaten(a)
	if lost == 1 - side:
		if not defenders(a).is_empty():
			Game.combat.trench_won(side, a)
	elif lost == side and not attackers(a).is_empty():
		Game.combat.withdraw_from_trench(side, a)


## Bouts whose men are down are closed; the free men find opponents.
func _pair_off(a: Dictionary, att: Array, defs: Array) -> void:
	for b in a.bouts:
		for side in 2:
			b.men[side] = b.men[side].filter(func(id): return Game.by_id(id) != null and fighting(Game.by_id(id)))
		if b.men[0].is_empty() or b.men[1].is_empty():
			for id in b.men[0] + b.men[1]:
				var m: Dictionary = Game.by_id(id).melee
				m.foe = -1
				m.freeAt = G.seconds + BREATH
			b.done = true
		else:
			for side in 2:
				for id in b.men[side]:
					Game.by_id(id).melee.foe = b.men[1 - side][0]
	a.bouts = a.bouts.filter(func(b): return not b.get("done", false))
	var idle := func(s): return s.melee.foe < 0 and s.melee.freeAt <= G.seconds
	var free := [[], []]
	free[a.side] = att.filter(idle)
	free[1 - a.side] = defs.filter(idle)
	while not free[0].is_empty() and not free[1].is_empty():
		var pair := [free[0][0], free[1][0]]
		for x in free[0]:
			for y in free[1]:
				if absf(x.melee.y - y.melee.y) < absf(pair[0].melee.y - pair[1].melee.y):
					pair = [x, y]
		for side in 2:
			free[side].erase(pair[side])
			pair[side].melee.foe = pair[1 - side].id
		a.bouts.append({"men": [[pair[0].id], [pair[1].id]], "y": _room(a, (pair[0].melee.y + pair[1].melee.y) / 2.0),
			"age": 0.0, "last": Game.rnd(BOUT.x, BOUT.y), "blow": 0.3})
		_take_places(a.bouts.back(), a.to)
	# Nobody left to fight alone: lend a hand to the nearest comrade.
	for side in 2:
		for s in free[side]:
			var best = null
			for b in a.bouts:
				if b.men[side].size() < ON_ONE and (best == null or absf(b.y - s.melee.y) < absf(best.y - s.melee.y)):
					best = b
			if best != null:
				best.men[side].append(s.id)
				s.melee.foe = best.men[1 - side][0]
				_take_places(best, a.to)


## The nearest place to y along the trench with room for two more to fight.
func _room(a: Dictionary, y: float) -> float:
	for k in 36:
		for way in [1.0, -1.0]:
			var at: float = y + way * k * 10.0
			if at >= ENDS.x and at <= ENDS.y and not a.bouts.any(func(b): return absf(b.y - at) < BOUT_ROOM):
				return at
	return clampf(y, ENDS.x, ENDS.y)


## Our men on the left of the trench and theirs on the right, set along it so
## that its slant opens the distance between them; helpers beside the first.
func _take_places(b: Dictionary, t: int) -> void:
	var slant := 1.0 if Game.trench_x_at(t, b.y + 6.0) >= Game.trench_x_at(t, b.y - 6.0) else -1.0
	for side in 2:
		var way := slant * (-1.0 if side == 0 else 1.0)
		for k in b.men[side].size():
			var m: Dictionary = Game.by_id(b.men[side][k]).melee
			m.goalY = b.y + way * (STAGGER + k * BESIDE)
			m.goalOff = -HALF_GAP if side == 0 else HALF_GAP


func _in_place(s: Dictionary) -> bool:
	return absf(s.melee.y - s.melee.goalY) < 1.0 and absf(s.melee.off - s.melee.goalOff) < 1.0


## Two men (or three) at it: blow and parry in turn, until one goes down.
func _bout(a: Dictionary, b: Dictionary, dt: float) -> void:
	var men := [b.men[0].map(Game.by_id), b.men[1].map(Game.by_id)]
	if not _in_place(men[0][0]) or not _in_place(men[1][0]):
		return
	b.age += dt
	b.blow -= dt
	var ending: bool = b.age >= b.last
	if b.blow > 0.0 and not ending:
		return
	b.blow = Game.rnd(BLOW.x, BLOW.y)
	var power := [0.0, 0.0]
	for side in 2:
		for s in men[side]:
			if _in_place(s):
				power[side] += strength(s, a)
	var giving := 0 if Game.rng.randf() < power[0] / (power[0] + power[1]) else 1
	var ready: Array = men[giving].filter(_in_place)
	var striker: Dictionary = Game.pick(ready)
	var struck: Dictionary = men[1 - giving][0]
	Game.combat.strike(striker, struck)
	_act(striker, "thrust" if Game.rng.randf() < 0.65 else "swing")
	var p := Game.pos_of(struck)
	Game.sound_event.emit("bayonet", float(p.x), giving)
	if not ending:
		_act(struck, "parry")
		return
	b.age = 0.0
	b.last = Game.rnd(BOUT.x, BOUT.y)
	Game.combat.casualty(struck, p.x, p.y, "with the bayonet in the trench fighting")
	var T: Dictionary = G.trenches[a.to]
	T.cond = maxf(0.0, T.cond - Game.rnd(0.8, 2.2))


func _act(s: Dictionary, act: String) -> void:
	s.melee.act = act
	s.melee.actAt = G.seconds


## Along the trench to his place in the fight, or home when it is over.
func _move(s: Dictionary, dt: float) -> void:
	var m: Dictionary = s.melee
	if not s.alive or s.wounded or s.role in Config.OFF_MAP and s.role != "assault" or (m.home and (s.t != m.t or s.role == "assault")):
		s.melee = null
		return
	if m.home:
		s.melee = null
		var base := Game.pos_of(s)
		s.melee = m
		m.goalY = float(base.y)
		m.goalOff = clampf(base.x - Game.trench_x_at(m.t, base.y), -14.0, 14.0)
		if _in_place(s) or base.get("walk", false):
			s.melee = null
			return
	var before := Vector2(m.off, m.y)
	m.y = move_toward(m.y, m.goalY, (WALK if m.home else RUN) * dt)
	# Down the middle of the trench while he runs, to its side as he gets there.
	var side_goal: float = m.goalOff if absf(m.y - m.goalY) < 12.0 else m.goalOff * 0.3
	m.off = move_toward(m.off, side_goal, ACROSS * dt)
	m.moving = absf(m.y - before.y) > 0.01 or absf(m.off - before.x) > 0.01


## The fight is over: those who hold the trench walk back to their places.
func stand_down(t: int) -> void:
	for s in G.men:
		if s.get("melee") == null:
			continue
		if s.alive and not s.wounded and s.t == t and s.role in ["line", "mg", "work"]:
			s.melee.home = true
			s.melee.foe = -1
			s.melee.act = ""
		else:
			s.melee = null


## Where a man in the fight (or walking back from it) is, or {}.
func position(s: Dictionary) -> Dictionary:
	var m = s.get("melee")
	if m == null or s.wounded or not s.alive:
		return {}
	var x: float = Game.trench_x_at(m.t, m.y) + m.off
	var flip := false
	if m.home:
		flip = (Game.trench_x_at(m.t, m.goalY) + m.goalOff - x) * (1.0 if s.side == 0 else -1.0) < 0.0
	elif m.foe >= 0 and Game.by_id(m.foe) != null:
		# Facing his man.
		var foe = Game.by_id(m.foe).get("melee")
		if foe != null:
			flip = (Game.trench_x_at(foe.t, foe.y) + foe.off - x) * (1.0 if s.side == 0 else -1.0) < 0.0
	return {"x": x, "y": m.y, "walk": m.moving, "flip": flip and (m.moving or m.home), "frame": "run" if m.moving and not m.home else ""}


# ---------- the outcome ----------

## Keeps the outcome, and the numbers behind it, for the bar.
func report(a: Dictionary, taken: bool) -> void:
	var left := [of_side(a, 0).size(), of_side(a, 1).size()]
	var loser: int = 1 - a.side if taken else a.side
	G.fightReport = {"at": G.seconds, "t": a.to, "side": a.side, "taken": taken, "won": loser == 1,
		"left": left, "began": a.began.duplicate(), "why": why(a.began, left, loser)}


## Why the loser lost: his men were all down, or his side broke.
static func why(began: Array, left: Array, loser: int) -> String:
	var them := "they" if loser == 1 else "your men"
	if began[loser] == 0:
		return "nobody held it"
	if left[loser] == 0:
		return "%s had no man left standing" % them
	return "%s broke with %d of %d left against %d" % [them, left[loser], began[loser], left[1 - loser]]


## The winners send a few shots after the men who run.
func chase(side: int, shooters: Array, runners: Array) -> void:
	G.parting = {"side": side, "shooters": shooters.map(func(s): return s.id), "runners": runners.map(func(s): return s.id),
		"left": PARTING_SHOTS, "clock": 1.6}


func _pursue(dt: float) -> void:
	var c = G.get("parting")
	if c == null:
		return
	c.clock -= dt
	if c.clock > 0.0:
		return
	c.clock = Game.rnd(PARTING.x, PARTING.y)
	c.left -= 1
	var shooters: Array = c.shooters.map(Game.by_id).filter(func(s): return s != null and s.alive and not s.wounded and s.role == "line" and s.rounds > 0)
	var runners: Array = c.runners.map(Game.by_id).filter(func(s): return s != null and s.alive and s.role == "retreat")
	if shooters.is_empty() or runners.is_empty() or c.left < 0:
		G.parting = null
		return
	Game.combat.fire_rifle_round(Game.pick(shooters), Game.pick(runners))


# ---------- running for it ----------

## A man this near an end of the trench runs by the connection there; the
## others go up over the back of it and straight across.
const NEAR_LINK := 48.0
## Speed over the open and through a trench, and seconds to scramble out.
const FLEE := 38.0
const SCRAMBLE := 1.1

## Sends a beaten man from trench s.t to trench `to`, one line back.
func flee(s: Dictionary, to: int) -> void:
	var p := Game.pos_of(s)
	var from := Vector2(p.x, p.y)
	var t: int = s.t
	var target = Game.choose_waiting_spot(to, clampf(from.y, Config.BILLET_ROWS[0], Config.BILLET_ROWS[-1]), [s.id])
	if target == null:
		target = Game.trench_billet(to, Config.BILLET_ROWS[(s.id + 3) % Config.BILLET_ROWS.size()])
	s.melee = null
	var kind := ""
	if mini(t, to) == Raids.SAP_FROM:
		for k in Raids.LINK_ROWS:
			if absf(from.y - Raids.LINK_ROWS[k]) <= NEAR_LINK:
				kind = k
	elif from.y <= 80.0 + NEAR_LINK:
		kind = "top"
	elif from.y >= 470.0 - NEAR_LINK:
		kind = "bottom"
	var slow := s.wounded as bool
	if kind != "" and Game.route_state(mini(t, to), kind) == "cut":
		kind = ""
	if kind != "" or (slow and Game.link_state(mini(t, to)) != "cut"):
		Game.combat.begin_retreat_walk(s, to, p, target, true)
		if not slow:
			var r: Dictionary = G.retreats.back()
			r.duration = maxf(2.0, Combat.path_length_of(r.path) / FLEE)
			r.gait = "run"
			r.age = -Game.rng.randf() * 0.6
		return
	# Up over the back of the trench, across, and down into the next.
	var dir := signf(Config.XS[to] - Config.XS[t])
	var lip := Vector2(Game.trench_x_at(t, from.y) + dir * 21.0, from.y)
	var spot := Vector2(target.x, target.y)
	var far_y := lerpf(from.y, spot.y, 0.7)
	var edge := Vector2(Game.trench_x_at(to, far_y) - dir * 21.0, far_y)
	var pts: Array = [from, lip, edge, Vector2(Game.trench_x_at(to, far_y), far_y)] + Game.trench_route_points(to, far_y, spot.y) + [spot]
	Game.combat.walk_path(s, to, pts, target, FLEE * (0.4 if slow else 1.0))
	var run: Dictionary = G.retreats.back()
	run.gait = "limp" if slow else "run"
	run.scramble = SCRAMBLE
	run.duration += SCRAMBLE
	run.age = -Game.rng.randf() * 0.9
