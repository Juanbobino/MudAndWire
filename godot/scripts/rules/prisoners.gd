class_name Prisoners
extends RefCounted
## Prisoners, taken by both sides when a trench changes hands.
##
## When we take a trench, some of its defenders throw down their rifles
## instead of running: more when there is nowhere left to run or their
## morale has gone. The captain then decides what becomes of them:
## - sent back under escort: Battalion is glad of them, and a few hours
##   later their interrogation tells us what their side is preparing,
##   more precisely than any patrol;
## - shot: it is quick, and the men who did it never forget it. Company
##   morale falls hard, Battalion may hear of it, and for a week the enemy
##   gives no quarter: our men who would have been taken are shot, and
##   theirs fight on rather than surrender.
## Left undecided, the prisoners are sent back.
##
## When the enemy takes one of our trenches, men who cannot get away (the
## wounded, and some of the fit when the way back is cut) are taken
## prisoner. They are lost to the company, listed as prisoners of war.

const SURRENDER := 0.3
const SURRENDER_TRAPPED := 0.8
const SURRENDER_BROKEN := 0.25
## Seconds the captain has to decide before the prisoners are sent back.
const DECIDE := 60.0
## Seconds until the interrogation reports (about three game hours).
const INTERROGATE := 120.0
const SENT_MORALE := 2.0
const SENT_STANDING := 3.0
const SHOT_MORALE := -15.0
const SHOT_SHOOTERS := -12.0
const SHOT_LINE := -5.0
const SHOT_STANDING := -8.0
const SHOT_HEARD := 0.5
const NO_QUARTER_DAYS := 7
## Our men cut off when a trench falls: the chance a fit one is taken.
const TAKEN_FIT := 0.25
const TAKEN_MORALE := -2.0
const SHOT_AFTER_SURRENDER := -4.0
## The march back: one guard for every PER_GUARD prisoners, walking at
## MARCH_SPEED map units a second, the prisoners SPACING apart in file.
const PER_GUARD := 4
const MARCH_SPEED := 16.0
const SPACING := 14.0

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.prisonerChoice = null
	G.interrogation = null
	G.prisonersTaken = 0
	G.prisonersShot = 0
	G.menCaptured = 0
	G.noQuarterUntil = -1
	G.prisonerMarch = null
	G.enemyMarches = []


## For a week after we shoot prisoners, neither side takes any.
func no_quarter() -> bool:
	return G.dayCount <= int(G.get("noQuarterUntil", -1))


# ---------- enemy prisoners ----------

## We have taken trench t: which of its defenders surrender. They leave the
## field at once; the rest are left to retreat as before.
func surrender(losers: Array, t: int, capturers: Array) -> Array:
	if no_quarter():
		return []
	var trapped := t + 1 > 5
	var broken: bool = G.sides[1].morale < 30
	var chance := (SURRENDER_TRAPPED if trapped else SURRENDER) + (SURRENDER_BROKEN if broken else 0.0)
	var taken: Array = losers.filter(func(_s): return Game.rng.randf() < chance)
	if taken.is_empty():
		return []
	var spots: Array = []
	for s in taken:
		var p := Game.pos_of(s)
		spots.append({"x": float(p.x), "y": clampf(float(p.y), 90.0, 430.0)})
		s.alive = false
		s.role = "line"
		G.selection.erase(s.id)
	var c = G.prisonerChoice
	if c == null:
		G.prisonerChoice = {"n": taken.size(), "t": t, "at": G.seconds, "capturers": capturers.map(func(x): return x.id), "spots": spots}
	else:
		c.n += taken.size()
		c.capturers.append_array(capturers.map(func(x): return x.id))
		c.spots.append_array(spots)
	Game.msg(("One of the defenders throws down his rifle and puts his hands up in the %s. What is to be done with him?" % Game.tn(t)) if taken.size() == 1 \
		else ("%d of the defenders throw down their rifles and put their hands up in the %s. What is to be done with them?" % [taken.size(), Game.tn(t)]))
	return taken


## Every frame: the undecided are sent back; the interrogation reports.
func step(dt := 0.0) -> void:
	if G.result != "":
		return
	var c = G.prisonerChoice
	if c != null and G.seconds - float(c.at) >= DECIDE:
		send_back()
	march_step(dt)
	_enemy_march_step(dt)
	var q = G.interrogation
	if q != null and G.seconds >= float(q.at):
		G.interrogation = null
		interrogate(int(q.n))


func send_back() -> void:
	var c = G.prisonerChoice
	if c == null:
		return
	G.prisonerChoice = null
	G.prisonersTaken += int(c.n)
	G.sides[0].morale = clampf(G.sides[0].morale + SENT_MORALE, 0, 100)
	Game.standing.change(SENT_STANDING, "")
	if not _start_march(c):
		_hand_over(int(c.n))
	Game.msg(("The prisoner is marched back down the communication trench under escort. Battalion's intelligence officer will question him." if c.n == 1 \
		else "The %d prisoners are marched back down the communication trench under escort. Battalion's intelligence officer will question them." % c.n))


## The prisoners reach the rear: questioning begins.
func _hand_over(n: int) -> void:
	var q = G.interrogation
	G.interrogation = {"n": n + (int(q.n) if q != null else 0), "at": G.seconds + INTERROGATE}


## The prisoners fall in, in file, guards ahead and behind, and walk back
## through our trenches to the rear. False when no route back is open.
func _start_march(c: Dictionary) -> bool:
	var spots: Array = c.get("spots", [])
	if spots.is_empty() or G.F < 0:
		return false
	var t: int = clampi(int(c.t), 0, G.F)
	var y := 0.0
	for p in spots:
		y += float(p.y)
	y /= spots.size()
	var start := Vector2(Game.trench_x_at(t, y), y)
	var route := Game.duties.rear_hospital_route(t, start)
	if route.is_empty():
		return false
	var fit: Array = Game.in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded and s.alive)
	fit.sort_custom(func(a, b): return c.capturers.has(a.id) and not c.capturers.has(b.id))
	var guards: Array = fit.slice(0, mini(ceili(spots.size() / float(PER_GUARD)), maxi(0, fit.size() - 2)))
	for s in guards:
		Game.clear_billet_movement(s)
		s.role = "escort"
		s.job = null
		G.selection.erase(s.id)
	var m = G.prisonerMarch
	if m != null:
		# A march is already under way: these follow on after it.
		_hand_over(spots.size())
		for s in guards:
			s.role = "line"
		return true
	G.prisonerMarch = {"pts": route.pts, "total": route.total, "dist": 0.0, "n": spots.size(), "home": t,
		"guards": guards.map(func(s): return s.id), "phase": "out", "spots": spots, "gather": 0.0}
	return true


## Every frame: the prisoners gather, walk back, and the guards return.
func march_step(dt: float) -> void:
	var m = G.prisonerMarch
	if m == null:
		return
	m.guards = m.guards.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and not s.wounded and s.role == "escort")
	var speed := MARCH_SPEED * (0.7 if Game.is_rain() else 1.0)
	match m.phase:
		"out":
			# A few seconds to fall in, then off down the trench.
			m.gather += dt
			if m.gather < 3.0:
				return
			m.dist += speed * dt
			if m.dist - (m.n - 1) * SPACING >= m.total:
				m.phase = "back"
				m.dist = m.total
				_hand_over(int(m.n))
				if m.guards.is_empty():
					G.prisonerMarch = null
		"back":
			m.dist -= speed * 1.4 * dt
			if m.dist <= 0.0 or m.guards.is_empty():
				var home: int = clampi(int(m.home), 0, maxi(0, G.F))
				for id in m.guards:
					var s = Game.by_id(id)
					s.role = "line"
					s.t = home
					Game.ensure_waiting_spot(s)
				G.prisonerMarch = null


## Where the prisoners are, to draw them: standing hands up where they
## gave in while the captain decides, then in file down the trench.
func figures() -> Array:
	var out: Array = []
	var c = G.get("prisonerChoice")
	if c != null:
		for i in c.get("spots", []).size():
			var p: Dictionary = c.spots[i]
			out.append({"key": "wait:%d" % i, "x": p.x, "y": p.y, "walk": false, "flip": false, "side": 1, "surrender": true})
	var m = G.get("prisonerMarch")
	if m != null and m.phase == "out":
		for i in int(m.n):
			var f := _in_file(m, i, "march:%d" % i)
			f.side = 1
			f.surrender = true
			out.append(f)
	# Ours, marched off by theirs. On our side "flip" faces a man left.
	var edge := _fog_edge()
	var marches: Array = G.get("enemyMarches", [])
	for j in marches.size():
		var em: Dictionary = marches[j]
		for i in int(em.n):
			var f := _in_file(em, i, "pow:%d:%d" % [j, i])
			f.flip = not f.flip
			f.side = 0
			f.surrender = true
			if f.x < edge:
				f.presence = clampf((edge - f.x) / FOG_FADE, 0.0, 1.0)
				out.append(f)
		for g in ceili(em.n / float(PER_GUARD)):
			var d: float = em.dist + SPACING if g % 2 == 0 else em.dist - em.n * SPACING
			d = clampf(d - (g / 2) * 5.0, 0.0, em.total)
			var q := Combat.route_point(em.pts, d / em.total)
			var ahead := Combat.route_point(em.pts, minf(1.0, (d + 2.0) / em.total))
			if em.gather >= 3.0 and q.x < edge:
				out.append({"key": "powguard:%d:%d" % [j, g], "x": q.x, "y": q.y, "walk": d < em.total, "flip": ahead.x > q.x, "side": 1, "surrender": false,
					"presence": clampf((edge - q.x) / FOG_FADE, 0.0, 1.0)})
	return out


func _in_file(m: Dictionary, i: int, key: String) -> Dictionary:
	if m.dist <= 0.0 or m.gather < 3.0:
		# Falling in: from where each gave in to the head of the route.
		var spot: Dictionary = m.spots[mini(i, m.spots.size() - 1)]
		var head: Vector2 = m.pts[0]
		var k := clampf(m.gather / 3.0, 0.0, 1.0)
		return {"key": key, "x": lerpf(spot.x, head.x, k), "y": lerpf(spot.y, head.y + i * 4.0, k), "walk": k < 1.0, "flip": spot.x < head.x}
	var d := clampf(m.dist - i * SPACING, 0.0, m.total)
	var q := Combat.route_point(m.pts, d / m.total)
	var ahead := Combat.route_point(m.pts, minf(1.0, (d + 2.0) / m.total))
	return {"key": key, "x": q.x, "y": q.y, "walk": m.dist - i * SPACING > 0.0 and d < m.total, "flip": ahead.x > q.x}


## Where a guard walks: one at the head of the file, the next at its tail.
func escort_position(s: Dictionary) -> Dictionary:
	var m = G.get("prisonerMarch")
	if m == null or not s.id in m.guards:
		return {}
	var i: int = m.guards.find(s.id)
	var d: float = m.dist + SPACING if i % 2 == 0 else m.dist - m.n * SPACING
	d = clampf(d - (i / 2) * 5.0, 0.0, m.total)
	if m.phase == "out" and m.gather < 3.0:
		var head: Vector2 = m.pts[0]
		return {"x": head.x + (8.0 if i % 2 == 0 else -8.0), "y": head.y - 6.0, "walk": false, "flip": false, "frame": "ready"}
	var q := Combat.route_point(m.pts, d / m.total)
	var ahead := Combat.route_point(m.pts, minf(1.0, (d + 2.0) / m.total))
	var back: bool = m.phase == "back"
	return {"x": q.x, "y": q.y, "walk": true, "flip": (ahead.x > q.x) == back}


func execute() -> void:
	var c = G.prisonerChoice
	if c == null:
		return
	G.prisonerChoice = null
	var n := int(c.n)
	G.prisonersShot += n
	for p in c.get("spots", []):
		G.dead.append({"x": p.x, "y": p.y, "side": 1, "witnessed": true, "id": -100 - G.prisonersShot, "at": G.seconds})
	G.sides[0].morale = clampf(G.sides[0].morale + SHOT_MORALE, 0, 100)
	var shooters: Array = []
	for id in c.capturers:
		var s = Game.by_id(id)
		if s != null and s.alive and s.side == 0 and not shooters.has(s):
			shooters.append(s)
			s.morale = clampf(Game.soldier_morale(s) + SHOT_SHOOTERS, 0, 100)
			s.shotPrisoners = true
	for s in G.men:
		if s.alive and s.side == 0 and not shooters.has(s):
			s.morale = clampf(Game.soldier_morale(s) + SHOT_LINE, 0, 100)
	G.noQuarterUntil = G.dayCount + NO_QUARTER_DAYS
	Game.msg("%s taken behind the traverse and shot. Nobody speaks afterwards. The men who did it will not look at each other." % ("The prisoner is" if n == 1 else "The %d prisoners are" % n))
	if Game.rng.randf() < SHOT_HEARD:
		Game.standing.change(SHOT_STANDING, "")
		Game.msg("Word of the shooting reaches Battalion. A major comes up to ask questions, and writes down the answers.")
	Game.msg("Across the wire they will hear of it. For a week, expect no quarter given, and none asked.")


## The prisoners are questioned: the enemy's preparations, closely, and his
## strength and stores.
func interrogate(n: int) -> void:
	var lines: Array = []
	if Game.buildup.learn("prisoner"):
		lines.append("They give away the attack being prepared.")
	else:
		var intel = Game.raids.report_preparations("Prisoner interrogation", "Probable", "prisoners:%d" % G.dayCount)
		lines.append("They know of no attack being prepared." if intel == null else String(intel.text))
	var enemy: int = G.men.filter(func(s): return s.alive and s.side == 1).size()
	lines.append("Their strength in the sector: %d–%d men." % [maxi(1, floori(enemy * 0.9)), ceili(enemy * 1.1)])
	lines.append("Rations on their side are %s." % Raids._stock_word(Game.raids._enemy_stock()))
	Game.campaign.spot_enemy_operations("The prisoners' interrogation")
	Game.raids.notes("Interrogation of %d prisoner%s" % [n, "" if n == 1 else "s"], lines)
	Game.standing.on_observations()
	Game.msg("Interrogation report: %s" % " ".join(lines))


# ---------- our men taken ----------

## The enemy has taken one of our trenches and this man could not get out.
## Taken prisoner, or shot while no quarter is given.
func taken(s: Dictionary, t: int) -> void:
	var at := Game.pos_of(s)
	var spot := {"x": float(at.x), "y": clampf(float(at.y), 90.0, 430.0)}
	s.alive = false
	s.role = "line"
	s.injury = null
	s.rescuedBy = null
	G.selection.erase(s.id)
	G.dayLosses += 1
	G.campaignLosses += 1
	if no_quarter():
		G.fallen.append("%s — shot after surrendering in the %s" % [Game.combat.label(s), Config.TN[t]])
		G.sides[0].morale = clampf(G.sides[0].morale + SHOT_AFTER_SURRENDER, 0, 100)
		G.dead.append({"x": spot.x, "y": spot.y, "side": 0, "witnessed": true, "id": s.id, "at": G.seconds})
		Game.command.record_result("death", Game.combat.label(s))
		Game.campaign.on_result("death", s, "shot after surrendering")
		G.mail.push_front({"day": G.dayCount, "text": "You write to the family of %s." % Game.combat.label(s)})
		Game.msg("%s puts his hands up in the %s and is shot where he stands." % [Game.combat.label(s), Game.tn(t)])
		return
	G.menCaptured += 1
	G.fallen.append("%s — taken prisoner when the %s fell" % [Game.combat.label(s), Config.TN[t]])
	G.sides[0].morale = clampf(G.sides[0].morale + TAKEN_MORALE, 0, 100)
	Game.msg("%s is taken prisoner in the %s and marched away toward their lines." % [Game.combat.label(s), Game.tn(t)])
	_march_away(spot, t)


# ---------- our men marched away ----------

## Our men taken in trench t fall in and are marched east through the
## enemy's trenches into their rear, a guard for every four, until the fog
## over their lines swallows them. Men taken together walk together.
func _march_away(spot: Dictionary, t: int) -> void:
	var marches: Array = G.get("enemyMarches", [])
	for m in marches:
		if m.t == t and m.at == G.seconds:
			m.spots.append(spot)
			m.n += 1
			return
	var y: float = spot.y
	var head := Vector2(Game.trench_x_at(t, y), y)
	var pts: Array = [head]
	var here := head
	for k in range(t, 5):
		var kind := "top" if here.y < 275.0 else "bottom"
		var c: Array = Game.connection_travel_points(k, k + 1, kind)
		pts += Game.trench_route_points(k, here.y, c[0].y) + c
		here = c[c.size() - 1]
	pts += Game.trench_route_points(5, here.y, 258.0)
	pts.append(Vector2(Config.XS[5] + 140.0, 258.0))
	marches.append({"t": t, "at": G.seconds, "pts": pts, "total": Duties.path_length(pts), "dist": 0.0, "n": 1,
		"spots": [spot], "gather": 0.0})
	G.enemyMarches = marches


func _enemy_march_step(dt: float) -> void:
	var marches: Array = G.get("enemyMarches", [])
	for m in marches.duplicate():
		m.gather += dt
		if m.gather >= 3.0:
			m.dist += MARCH_SPEED * (0.7 if Game.is_rain() else 1.0) * dt
		if m.dist - (m.n - 1) * SPACING >= m.total:
			marches.erase(m)


## Map units over which a file fades into the fog.
const FOG_FADE := 60.0


## Past this x our men are lost in the fog over the enemy rear.
func _fog_edge() -> float:
	var t: int = Game.raids.fogged_from()
	return Config.XS[t] - 30.0 if t <= 5 and not Game.raids.rear_revealed() else INF
