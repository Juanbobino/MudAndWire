class_name GunCrews
extends RefCounted
## The captain's machine-gun crews: manning a gun with selected riflemen,
## standing a crew down, and relieving a tired crew with rested men who walk
## over while the old gunners walk back to the billets they leave. Ports
## mwAssignGunCrew, the unmanMG action, mwRotateGun and mwGunReliefsStep of
## emplacements-and-wire.js.

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.gunReliefs = []


func reliefs() -> Array:
	if not G.has("gunReliefs"):
		G.gunReliefs = []
	return G.gunReliefs


## The relief under way at gun (t, index), or null.
func relief_at(t: int, index: int) -> Variant:
	var key := "%d:%d" % [t, index]
	for r in reliefs():
		if not r.done and r.trips.any(func(q): return q.emplacement == key):
			return r
	return null


func changing_crew(t: int, index: int) -> bool:
	return relief_at(t, index) != null


## Ports mwReliefCandidates(): fit, rested riflemen in this or a connected
## neighbouring trench, freshest first.
func relief_candidates(t: int) -> Array:
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0 and not s.wounded and s.role == "line" \
		and not s.has("localWalk") and not TrenchLife.digging(s) and absi(s.t - t) <= 1 and s.fat < 70 and Game.soldier_morale(s) >= 40 \
		and (s.t == t or Game.link_state(mini(t, s.t)) != "cut"))
	men.sort_custom(func(a, b): return a.fat < b.fat if a.fat != b.fat else Game.soldier_morale(a) > Game.soldier_morale(b))
	return men


## Why the crew cannot be rotated, or "".
func rotate_blocker(t: int, index: int) -> String:
	if Game.gun_crew(t, index).is_empty():
		return "No gunner assigned"
	if relief_candidates(t).is_empty():
		return "No rested, fit replacement in this or an adjacent connected trench"
	return ""


## Guns in trench t that stand without a crew.
func unmanned(t: int) -> Array:
	return Game.combat.guns(t).filter(func(g): return not g.mgDestroyed and Game.gun_crew(t, g.index).is_empty() and not changing_crew(t, g.index))


## Ports mwNearestUnmannedGun(): the empty gun nearest the selected men.
func nearest_unmanned(t: int, men: Array) -> Variant:
	var free := unmanned(t)
	if free.is_empty():
		return null
	var y := 0.0
	for s in men:
		y += Game.pos_of(s).y
	y = y / men.size() if not men.is_empty() else 258.0
	free.sort_custom(func(a, b): return absf(Combat.GUN_POSITIONS[a.index] - y) < absf(Combat.GUN_POSITIONS[b.index] - y))
	return free[0]


## Ports mwAssignGunCrew(): up to two selected riflemen of this trench man the gun.
func assign(t: int, index: int, men: Array) -> int:
	var gun = Game.combat.gun_state(t, index)
	if not G.running or t > G.F or gun == null or gun.mgDestroyed or changing_crew(t, index) or not Game.gun_crew(t, index).is_empty():
		return 0
	var crew: Array = men.filter(func(s): return s.alive and s.side == 0 and s.t == t and not s.wounded and s.role == "line").slice(0, 2)
	if crew.is_empty():
		Game.toast("Select available riflemen from this trench first")
		return 0
	for s in crew:
		Game.clear_billet_movement(s)
		s.role = "mg"
		s.mgGun = index
		s.job = null
	Game.set_selection([])
	Game.msg("%d soldier%s assigned to machine gun %d in %s." % [crew.size(), "" if crew.size() == 1 else "s", index + 1, Game.tn(t)])
	return crew.size()


## Crews the nearest empty gun with the selected riflemen (Crew machine gun).
func crew_nearest(men: Array) -> int:
	if men.is_empty() or Game.duties.hold_for_sleepers("gun", {}, men):
		return 0
	var t: int = men[0].t
	var gun = nearest_unmanned(t, men)
	if gun == null:
		Game.toast("Every gun in this trench is already crewed")
		return 0
	return assign(t, gun.index, men)


## The unmanMG action: the crew goes back to rifle duty.
func unman(t: int, index: int) -> void:
	if not G.running or changing_crew(t, index):
		return
	var crew := Game.gun_crew(t, index)
	for s in crew:
		s.role = "line"
		s.mgGun = 0
		s.job = null
		s.idleNext = G.seconds + Game.rnd(12, 30)
	if not crew.is_empty():
		Game.settle_friendly_billets()
		Game.msg("Machine gun %d in %s unmanned; crew returned to rifle duty." % [index + 1, Game.tn(t)])


## Ports mwRotateGun(): each tired gunner is paired with a rested rifleman;
## the relief walks to the gun and the gunner walks to the relief's billet,
## so neither trench gains or loses a man.
func rotate(t: int, index: int) -> void:
	if not G.running:
		Game.toast("Resume the battle before relieving the gun")
		return
	if changing_crew(t, index):
		Game.toast("This machine-gun crew is already changing over")
		return
	var old := Game.gun_crew(t, index)
	var fresh := relief_candidates(t)
	if old.is_empty() or fresh.is_empty():
		Game.toast("This gun has no crew to relieve" if old.is_empty() else "No fit, rested relief in this or an adjacent connected trench")
		return
	var key := "%d:%d" % [t, index]
	var pairs := 0
	for i in mini(old.size(), fresh.size()):
		var outgoing: Dictionary = old[i]
		var replacement: Dictionary = fresh[i]
		var home = Game.ensure_waiting_spot(replacement)
		if home == null:
			continue
		var gun_spot := Game.machine_gun_crew_spot(outgoing)
		var trips := []
		for leg in [[replacement, gun_spot, "mg", index, 4.0], [outgoing, home, "line", 0, -4.0]]:
			var s: Dictionary = leg[0]
			var dest: Dictionary = leg[1]
			var start := Game.pos_of(s)
			var route := Game.make_move_route(Vector2(start.x, start.y), Vector2(dest.x, dest.y), s.t, int(dest.t), true)
			if route.is_empty():
				route = {"pts": [Vector2(start.x, start.y), Vector2(dest.x, dest.y)], "total": Vector2(start.x, start.y).distance_to(Vector2(dest.x, dest.y)), "penalty": 1.0}
			trips.append({
				"id": s.id, "from": s.t, "to": int(dest.t), "target": dest.duplicate(), "role": leg[2], "gun": leg[3],
				"homeTrench": s.t, "originalRole": s.role, "originalSpot": s.fixedSpot.duplicate() if s.fixedSpot is Dictionary else null,
				"emplacement": key, "route": route.pts, "link": mini(s.t, int(dest.t)) if s.t != int(dest.t) else -1,
				"connection": route.get("connection", ""), "age": 0.0,
				"duration": maxf(6.0, route.total / 20.0 * route.get("penalty", 1.0)) * (1.5 if Game.is_rain() else 1.0),
			})
		for q in trips:
			var s = Game.by_id(q.id)
			Game.clear_billet_movement(s)
			s.role = "gunRelief"
			s.moveTarget = q.target.duplicate()
			G.selection.erase(s.id)
		reliefs().append({"trips": trips, "done": false, "returning": false, "blocked": false})
		pairs += 1
	if pairs == 0:
		Game.toast("No clear relief billet is available. The crew stays at the gun.")
		return
	Game.msg("%d machine-gun crew pair%s changing over in %s. The relief walks to the gun; the old crew returns to the vacated billets." % [
		pairs, "" if pairs == 1 else "s", Game.tn(t)])


## Ports mwBeginGunReliefReturn(): both men walk back the way they came.
func _turn_back(r: Dictionary, reason: String) -> void:
	if r.returning:
		return
	r.returning = true
	for q in r.trips:
		var travelled := clampf(q.age / q.duration, 0.0, 1.0)
		var at := Combat.route_point(q.route, travelled)
		var back := [at]
		for i in range(q.route.size() - 1, -1, -1):
			if float(i) / maxf(1.0, q.route.size() - 1) <= travelled:
				back.append(q.route[i])
		q.route = back
		q.age = 0.0
		q.duration = maxf(2.0, Duties.path_length(back) / 20.0)
		q.to = q.homeTrench
		q.role = "line" if q.originalRole == "mg" else q.originalRole
		q.gun = 0
	Game.msg(reason + " The crew is walking back; no one will be assigned to the wreck.")


## Ports mwGunReliefsStep(): the walkers move, halt at a cut connection and
## take up their new posts together.
func step(dt: float) -> void:
	var list := reliefs()
	if list.is_empty():
		return
	for r in list:
		if r.done:
			continue
		if not r.returning:
			for q in r.trips:
				if q.role == "mg":
					var gun = Game.combat.gun_state(q.to, q.gun)
					if gun == null or gun.mgDestroyed or Game.owner(q.to) != 0:
						_turn_back(r, "The emplacement was destroyed or captured during the crew change.")
						break
		r.blocked = r.trips.any(func(q): return q.link >= 0 and q.connection != "" and Game.route_state(q.link, q.connection) == "cut")
		if r.blocked:
			continue
		for q in r.trips:
			q.age = minf(q.duration, q.age + dt)
		if not r.trips.all(func(q): return q.age >= q.duration):
			continue
		for q in r.trips:
			var s = Game.by_id(q.id)
			if s == null or not s.alive or s.wounded or s.role != "gunRelief":
				continue
			s.t = q.to
			s.role = q.role
			s.mgGun = q.gun
			if r.returning:
				s.fixedSpot = q.originalSpot
			else:
				s.fixedSpot = q.target.duplicate() if q.role == "line" else q.originalSpot
			s.moveTarget = null
			s.idleNext = G.seconds + 30.0
		r.done = true
		Game.settle_friendly_billets()
	G.gunReliefs = list.filter(func(r): return not r.done)


## Where a man changing over at a gun is now.
func position(s: Dictionary) -> Dictionary:
	for r in reliefs():
		for q in r.trips:
			if q.id == s.id:
				var p := Combat.route_point(q.route, q.age / maxf(0.001, q.duration))
				var ahead := Combat.route_point(q.route, minf(1.0, (q.age + 0.3) / maxf(0.001, q.duration)))
				return {"x": p.x, "y": p.y, "walk": q.age < q.duration and not r.blocked, "flip": ahead.x < p.x}
	return {}
