class_name Mutiny
extends RefCounted
## When a man's spirit is all but gone (morale under BREAKING), he may break:
## fall back to the trench behind without orders, slip away down the
## communication trenches and desert, or climb out over the top alone to his
## death. Three or more broken men in one trench go together: a mutiny. Rare
## by design; most companies will never see it.

## Morale below which a man may break.
const BREAKING := 10.0
## Seconds between looks at the company.
const LOOK := 30.0
## Chance at each look that a broken man acts.
const CHANCE := 0.06
## Broken men in one trench that make a mutiny.
const MUTINY := 3

var G: Dictionary:
	get:
		return Game.G


func step(dt: float) -> void:
	if G.result != "":
		return
	G.mutinyClock = float(G.get("mutinyClock", Game.rnd(LOOK * 0.5, LOOK))) - dt
	if G.mutinyClock > 0.0:
		return
	G.mutinyClock = Game.rnd(LOOK * 0.8, LOOK * 1.2)
	var by_trench := {}
	for s in G.men:
		if broken(s):
			if not by_trench.has(s.t):
				by_trench[s.t] = []
			by_trench[s.t].append(s)
	# (--mutiny for captures: the broken act at the first look.)
	var chance := 1.0 if G.get("mutinyForce", false) else CHANCE
	for t in by_trench:
		var men: Array = by_trench[t]
		if men.size() >= MUTINY:
			if Game.rng.randf() < chance * 2.0:
				_mutiny(int(t), men)
			continue
		for s in men:
			if Game.rng.randf() < chance:
				_break(s)


## Whether a man is far enough gone to break, and free to.
static func broken(s: Dictionary) -> bool:
	return s.alive and s.side == 0 and not s.wounded and s.role == "line" and s.t >= 0 and s.t < Config.XS.size() \
		and Game.owner(s.t) == 0 and Game.soldier_morale(s) < BREAKING


func _break(s: Dictionary) -> void:
	var roll := Game.rng.randf()
	if roll < 0.5 and s.t > 0:
		fall_back(s)
	elif roll < 0.85 or s.t != G.F:
		desert(s)
	else:
		# Only from the front line: there is nothing but the enemy ahead.
		over_the_top(s)


## Broken men of one trench go together, as one.
func _mutiny(t: int, men: Array) -> void:
	var names := ", ".join(men.slice(0, 3).map(func(s): return Game.combat.label(s)))
	if t > 0 and Game.rng.randf() < 0.6:
		Game.msg("Mutiny in the %s: %s%s refuse to stay and fall back to the %s without orders." % [
			Game.tn(t), names, " and others" if men.size() > 3 else "", Game.tn(t - 1)])
		for s in men:
			fall_back(s, true)
	else:
		Game.msg("Mutiny in the %s: %s%s throw down their duties and make for the rear." % [
			Game.tn(t), names, " and others" if men.size() > 3 else ""])
		for s in men:
			desert(s, true)
	Game.toast("Mutiny")
	G.sides[0].morale = clampf(G.sides[0].morale - 3.0, 0.0, 100.0)


## Back to the trench behind, without orders.
func fall_back(s: Dictionary, quiet := false) -> void:
	var to: int = s.t - 1
	var start := Game.pos_of(s)
	var target = Game.choose_waiting_spot(to, start.y, [s.id])
	if target == null:
		target = Game.trench_billet(to, start.y)
	Game.combat.begin_retreat_walk(s, to, start, target)
	if not quiet:
		Game.msg("%s breaks and falls back to the %s without orders." % [Game.combat.label(s), Game.tn(to)])


## Away down the communication trenches, trench by trench, and gone.
func desert(s: Dictionary, quiet := false) -> void:
	_walk_away(s)
	if not quiet:
		Game.msg("%s slips away from the %s. He is making for the rear." % [Game.combat.label(s), Game.tn(s.t)])


func _walk_away(s: Dictionary) -> void:
	var start := Game.pos_of(s)
	if s.t > 0:
		var to: int = s.t - 1
		Game.combat.begin_retreat_walk(s, to, start, Game.trench_billet(to, start.y))
	else:
		# Out of the last trench and away across the open behind the lines.
		Game.combat.begin_retreat_walk(s, 0, start, {"x": Config.XS[0] - 190.0, "y": start.y}, false)
	G.retreats.back().fate = "desert"


## Over the parapet alone, toward the enemy wire, and cut down.
func over_the_top(s: Dictionary) -> void:
	var start := Game.pos_of(s)
	var y: float = start.y + Game.rnd(-20, 20)
	Game.combat.begin_retreat_walk(s, s.t, start, {"x": Config.XS[G.F] + Game.rnd(70, 140), "y": y}, false)
	var r: Dictionary = G.retreats.back()
	r.fate = "death"
	r.duration *= 1.6
	Game.msg("%s climbs out over the parapet alone and walks toward the enemy wire." % Game.combat.label(s))


## A walk of a broken man has ended (Combat.advance_retreat_walks).
func arrived(s: Dictionary, r: Dictionary) -> void:
	match str(r.get("fate", "")):
		"desert":
			if r.target.x > Config.XS[0] - 100.0:
				_walk_away(s)
			else:
				_gone(s)
		"death":
			var p := Vector2(r.target.x, r.target.y)
			Game.combat.casualty(s, p.x, p.y, "in no man's land, having gone over the top alone")


## A deserter is gone from the company for good.
func _gone(s: Dictionary) -> void:
	s.alive = false
	s.deserted = true
	Game.combat.leave_party(s)
	G.selection.erase(s.id)
	G.dayLosses += 1
	G.campaignLosses += 1
	G.sides[0].morale = clampf(G.sides[0].morale - 1.0, 0.0, 100.0)
	Game.msg("%s has deserted. He was last seen behind the lines." % Game.combat.label(s))
