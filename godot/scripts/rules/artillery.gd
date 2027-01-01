class_name Artillery
extends RefCounted
## Shells, craters, gas, smoke, the field gun, Very lights and the weather.
## Ports artillery-and-gas.js, the shell parts of simulation.js and
## emplacements-and-wire.js (scatter, classification, wire and gun damage),
## enemyGasCheck() from enemy-actions.js, the Very lights of night-watch.js and
## the weather events of simulation.js.

const CRATER_LIMIT := 256
const SHELL_INTERVAL := 180.0
const SHELL_RELOAD := 20.0
const SHELL_MORALE_FLOOR := 35.0
const OPEN_ROLES := ["assault", "raid", "rescue"]
## Where shells leave from: the field guns behind the left, the enemy batteries off to the right.
const FRIENDLY_GUN := Vector2(-42, 274)
const ENEMY_GUN := Vector2(1000, 240)
## MW_COMBAT.artillery: scatter radius terms.
const SCATTER := {
	"base": 10.0, "rangePer100": 2.7, "wind": 6.0, "rain": 10.0, "storm": 8.0, "fog": 15.0, "night": 10.0,
	"equipment": 0.18, "enemy": 1.22, "min": 7.0, "max": 88.0,
}
## The share of rain that comes as a thunderstorm.
const STORM_CHANCE := 0.35
## Water in a trench (0-100) at which it is muddy, and flooded.
const MUDDY := 30.0
const FLOODED := 65.0
const WIRE_RADIUS := 22.0
const WIRE_CHANCE := 0.78
const WIRE_DAMAGE := 85.0
const GUN_HIT_RADIUS := 22.0
const FLARE_RISE := 1.2
const FLARE_END := 8.8
const FLARE_RELOAD := 45.0

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.shellSupply = 0.0
	G.nextFlare = Game.rnd(24, 45)
	G.nightWatch = {"nextFlareAt": 0.0, "dazzledUntil": 0.0}
	G.lastArtilleryTarget = null
	for k in ["artillery", "gas", "smoke"]:
		G.sides[0].cool[k] = 0.0
	G.ai.gasCool = 1800.0


# ---------- aiming (emplacements-and-wire.js) ----------

## Ports mwArtilleryScatter(): how far from the aim point a shell may land.
func scatter(x: float, y: float, side := 0) -> float:
	var origin := ENEMY_GUN if side else FRIENDLY_GUN
	var s: Dictionary = G.sides[side]
	var r: float = SCATTER.base + Vector2(x, y).distance_to(origin) / 100.0 * SCATTER.rangePer100 + SCATTER.wind \
		+ (SCATTER.rain if Game.is_rain() else 0.0) + (SCATTER.storm if Game.is_storm() else 0.0) + G.fog * SCATTER.fog \
		+ (SCATTER.night if Game.is_night() else 0.0) + (100.0 - s.get("equipment", 100.0)) * SCATTER.equipment
	if side:
		r *= SCATTER.enemy
	else:
		r *= Game.raids.scatter_factor()
	return clampf(r, SCATTER.min, SCATTER.max)


## Ports mwClassifyShell(): a trench hit, a communication-trench hit, or open ground.
func classify(sh: Dictionary) -> void:
	var nearest := 0
	var dist := INF
	for t in 6:
		var d := absf(Game.trench_x_at(t, sh.ty) - sh.tx)
		if d < dist:
			nearest = t
			dist = d
	sh.idx = nearest
	sh.kind = "trench" if dist < 22 else "ground"
	if sh.get("gas", false) or sh.get("smoke", false):
		sh.kind = "ground"
		return
	var best := {}
	var at := Vector2(sh.tx, sh.ty)
	for i in 5:
		for kind in ["top", "bottom"]:
			var pts: Array = Game.connection_travel_points(i, i + 1, kind)
			for j in range(1, pts.size()):
				var d := _segment_distance(at, pts[j - 1], pts[j])
				if d < 13 and (best.is_empty() or d < best.d):
					best = {"i": i, "route": kind, "d": d}
	if not best.is_empty():
		sh.kind = "link"
		sh.idx = best.i
		sh.route = best.route


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := 0.0 if ab.length_squared() == 0 else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Ports mwPrepareShell(): scatters the landing point and sets the flight.
func prepare_shell(sh: Dictionary) -> Dictionary:
	if sh.get("scatterApplied", false):
		return sh
	var tx: float = sh.tx
	var ty: float = sh.get("ty", sh.y)
	var r := scatter(tx, ty, sh.side)
	var angle := Game.rng.randf() * TAU
	var rad := sqrt(Game.rng.randf()) * r
	sh.intendedX = tx
	sh.intendedY = ty
	sh.scatterRadius = r
	sh.tx = tx + cos(angle) * rad
	sh.ty = ty + sin(angle) * rad
	sh.scatterApplied = true
	classify(sh)
	if not sh.has("flight"):
		sh.ox = sh.x
		sh.oy = sh.y
		sh.elapsed = 0.0
		sh.flight = maxf(0.7, Vector2(sh.tx - sh.x, sh.ty - sh.y).length() / 540.0)
		sh.arc = 48.0
	return sh


func _enemy_shell(tx: float, ty: float, extra := {}) -> Dictionary:
	var sh := {"x": ENEMY_GUN.x, "y": ENEMY_GUN.y, "tx": tx, "ty": ty, "side": 1, "kind": "trench"}
	sh.merge(extra, true)
	return prepare_shell(sh)


## Queues a shell in the air and tells the sound and effects layers.
func fire(sh: Dictionary) -> void:
	G.shells.append(sh)
	Game.raids.observe_enemy_shell(sh)
	Game.sound_event.emit("shell", sh.x, sh.side)


## The enemy's ranging shell on a trench, as fired before an attack.
func fire_at_trench(t: int, side := 1) -> void:
	fire(_enemy_shell(Config.XS[t], 240.0, {"idx": t, "side": side}))


# ---------- the player's field gun (emplacements-and-wire.js cannonAt) ----------

## Why the field gun cannot fire now, or "" if it can.
func gun_blocker() -> String:
	var s: Dictionary = G.sides[0]
	if not G.running or G.result != "":
		return "The battle is not running."
	if s.gunReload > 0 or s.shells < 1:
		return "The cannon is reloading or has no shells"
	return ""


## Ports cannonAt(): lays the gun on a map point; kind is "he", "smoke" or "gas".
func cannon_at(x: float, y: float, kind := "he") -> bool:
	var blocker := gun_blocker()
	if blocker != "":
		Game.toast(blocker)
		return false
	var s: Dictionary = G.sides[0]
	s.shells -= 1
	s.gunReload = SHELL_RELOAD
	s.cool[kind if kind in ["gas", "smoke"] else "artillery"] = SHELL_RELOAD
	var shell := prepare_shell({
		"x": FRIENDLY_GUN.x, "y": FRIENDLY_GUN.y, "ox": FRIENDLY_GUN.x, "oy": FRIENDLY_GUN.y,
		"tx": x, "ty": y, "flight": maxf(0.7, Vector2(x, y).distance_to(FRIENDLY_GUN) / 540.0),
		"elapsed": 0.0, "arc": 48.0, "side": 0, "kind": "ground",
		"gas": kind == "gas", "smoke": kind == "smoke", "cannon": true,
	})
	G.lastArtilleryTarget = {"x": x, "y": y, "r": shell.scatterRadius, "until": G.seconds + 15, "kind": kind}
	var rear_delay := 4.0 if Game.combat.isolated(G.F) else 0.0
	Game.later(4.0 + rear_delay * 2.0, "gun", {
		"shell": shell, "message": "The shell is away. Impact may scatter from the marked aim point.",
	})
	Game.msg("Gun crew laying the piece. Estimated scatter radius %dm; one shell committed." % roundi(shell.scatterRadius))
	return true


## A bombardment: BARRAGE_MAX high-explosive shells (at least BARRAGE_MIN,
## as many as are in hand) walked along BARRAGE_SPREAD of the line either
## side of the aim point, one every BARRAGE_GAP seconds. The gun then needs
## BARRAGE_RELOAD to cool and be laid again.
const BARRAGE_MIN := 3
const BARRAGE_MAX := 6
const BARRAGE_SPREAD := 70.0
const BARRAGE_GAP := 2.4
const BARRAGE_RELOAD := 90.0


func barrage_blocker() -> String:
	var b := gun_blocker()
	if b != "":
		return b
	if int(G.sides[0].shells) < BARRAGE_MIN:
		return "A bombardment needs at least %d shells" % BARRAGE_MIN
	return ""


func bombard_at(x: float, y: float) -> bool:
	var blocker := barrage_blocker()
	if blocker != "":
		Game.toast(blocker)
		return false
	var s: Dictionary = G.sides[0]
	var n := mini(BARRAGE_MAX, int(s.shells))
	s.shells -= n
	s.gunReload = BARRAGE_RELOAD
	s.cool.artillery = BARRAGE_RELOAD
	var rear_delay := 8.0 if Game.combat.isolated(G.F) else 0.0
	var r := 0.0
	for i in n:
		# Up and back along the line: the far end, the near end, the middle...
		var k := (float(i) / maxf(1.0, n - 1.0)) * 2.0 - 1.0
		var ty := clampf(y + k * BARRAGE_SPREAD * (1.0 if i % 2 == 0 else -1.0), 70.0, 460.0)
		var shell := prepare_shell({
			"x": FRIENDLY_GUN.x, "y": FRIENDLY_GUN.y, "ox": FRIENDLY_GUN.x, "oy": FRIENDLY_GUN.y,
			"tx": x + Game.rnd(-6, 6), "ty": ty, "flight": maxf(0.7, Vector2(x, ty).distance_to(FRIENDLY_GUN) / 540.0),
			"elapsed": 0.0, "arc": 48.0, "side": 0, "kind": "ground", "gas": false, "smoke": false, "cannon": true,
		})
		r = maxf(r, shell.scatterRadius)
		Game.later(4.0 + rear_delay + i * BARRAGE_GAP, "gun", {"shell": shell,
			"message": "Bombardment: shell %d of %d is away." % [i + 1, n]})
	G.lastArtilleryTarget = {"x": x, "y": y, "r": BARRAGE_SPREAD + r, "until": G.seconds + 4.0 + n * BARRAGE_GAP + 8.0, "kind": "he"}
	Game.msg("The battery opens a bombardment: %d shells along the line either side of the mark. The gun will need %ds before it can fire again." % [n, roundi(BARRAGE_RELOAD)])
	return true


# ---------- impacts (artillery-and-gas.js) ----------

## Ports addCrater(): a lasting shell hole; neighbours merge past the retained limit.
func add_crater(x: float, y: float, shell := {}) -> void:
	# A shell on a rock face only chips it.
	if not is_finite(x) or not is_finite(y) or Landscape.on_scarp(Vector2(x, y), 8.0):
		return
	var size := Game.rng.randf()
	var shape := Game.rng.randf()
	var payload := "grenade" if shell.get("grenade", false) else ("smoke" if shell.get("smoke", false) else ("gas" if shell.get("gas", false) else "he"))
	var radius: float
	match payload:
		"grenade":
			radius = 5.0 + size * 3.0
		"he":
			radius = 16.0 + size * 7.0
		_:
			radius = 7.0 + size * 4.0
	G.craters.append({
		"x": x, "y": y, "radius": radius, "depth": radius * (0.66 + shape * 0.13),
		"seed": floori(shape * 0x7fffffff), "kind": "mud" if payload in ["he", "grenade"] else "dry",
		"payload": payload, "day": G.dayCount,
	})
	if G.craters.size() > CRATER_LIMIT:
		var a := 0
		var b := 1
		var closest := INF
		for i in G.craters.size() - 2:
			for j in range(i + 1, G.craters.size() - 1):
				var p: Dictionary = G.craters[i]
				var q: Dictionary = G.craters[j]
				var d := pow(p.x - q.x, 2) + pow(p.y - q.y, 2)
				if d < closest:
					closest = d
					a = i
					b = j
		var p: Dictionary = G.craters[a]
		var q: Dictionary = G.craters[b]
		var merged := p.duplicate()
		merged.erase("art")
		merged.erase("mend")
		if not q.get("old", false):
			merged.erase("old")
		merged.x = (p.x + q.x) / 2.0
		merged.y = (p.y + q.y) / 2.0
		merged.radius = minf(36.0, maxf(p.radius, q.radius) + absf(p.x - q.x) / 2.0)
		merged.depth = minf(27.0, maxf(p.depth, q.depth) + absf(p.y - q.y) / 2.0)
		merged.kind = "mud"
		merged.payload = "he"
		G.craters[a] = merged
		G.craters.remove_at(b)
	Game.craters_changed.emit()


func gas_protect(side: int) -> float:
	return minf(0.95, 0.8 * clampf(G.sides[side].get("gasMasks", 100.0), 0.0, 100.0) / 100.0 * Game.buildup.mask_factor(side))


func _morale_hit(side: int, amount: float) -> void:
	G.sides[side].morale = clampf(G.sides[side].morale - Game.combat.moral_loss(amount, side), 0.0, 100.0)


## Ports impact() with the wire and gun damage that emplacements-and-wire.js adds.
func impact(sh: Dictionary) -> void:
	sh.y = sh.get("ty", sh.y)
	var payload := "smoke" if sh.get("smoke", false) else ("gas" if sh.get("gas", false) else "he")
	G.blasts.append({"x": sh.tx, "y": sh.y, "age": 0.0, "payload": payload, "side": sh.side})
	if payload != "he" or not Game.ruins.struck(sh.tx, sh.y, sh.side):
		add_crater(sh.tx, sh.y, sh)
	Game.sound_event.emit("impact", sh.tx, sh.side)
	var big: bool = sh.side == 0
	if sh.get("cannon", false):
		# The battery's shot is down: its aim mark goes with it.
		G.lastArtilleryTarget = null
	if sh.get("smoke", false):
		G.smoke.append({"x": sh.tx, "y": sh.y, "age": 0.0, "wind": G.wind})
		Game.msg("The smoke shell bursts. A grey screen spreads and drifts on the wind; nobody on either side can shoot straight through it.")
		return
	if sh.get("gas", false):
		G.gas.append({"x": sh.tx, "y": sh.y, "wind": G.wind, "age": 0.0, "exp": 0.0, "seen": {}})
		Game.msg("Gas shell bursts at the target. The cloud drifts %s." % ("toward the enemy" if G.wind == 1 else "back toward your own line"))
		return
	if sh.side == 0:
		Game.buildup.shell_landed(sh.tx, sh.y)
	match sh.kind:
		"trench":
			_trench_hit(sh, big)
		"ground":
			_ground_hit(sh)
		_:
			_link_hit(sh, big)
	_wire_and_gun_damage(sh)


func _trench_hit(sh: Dictionary, big: bool) -> void:
	var t: int = sh.idx
	var T: Dictionary = G.trenches[t]
	var own := Game.owner(t)
	T.cond = maxf(0.0, T.cond - (35.0 if big else 25.0) * (1.0 - 0.12 * T.upgrade))
	T.supp = maxf(T.supp, 5.0 if big else 6.0)
	T.rifleStock = maxi(0, T.rifleStock - (10 if big else 5))
	if T.op and Game.rng.randf() < 0.25:
		T.op = false
		if own == 0:
			Game.msg("The observation post in your %s is destroyed." % Game.tn(t))
	var m: float = G.sides[own].morale
	if m > SHELL_MORALE_FLOOR:
		G.sides[own].morale = maxf(SHELL_MORALE_FLOOR, m - Game.combat.moral_loss(2.0 if T.cond >= 40 else 4.0, own))
	var n := 0
	for s in Game.shuffled(Game.in_t(t, own)):
		if n >= 2:
			break
		if Game.rng.randf() < (0.1 + 0.12 * (1.0 - T.cond / 100.0)) * (0.5 if T.dugout else 1.0):
			var at := Game.pos_of(s)
			Game.combat.casualty(s, at.x, at.y, "by shellfire")
			n += 1
	if own == 1:
		Game.msg("Shell impact observed on the enemy trench. Smoke and earth obscure the result.")
	else:
		Game.msg("Enemy shells hit your %s. The parapet is damaged and the men are pinned." % Game.tn(t))


func _ground_hit(sh: Dictionary) -> void:
	for t in [sh.idx, sh.idx + 1]:
		if t < 0 or t >= 6:
			continue
		for s in Game.shuffled(Game.in_t(t, Game.owner(t))):
			var p := Game.pos_of(s)
			if absf(p.x - sh.tx) < 55 and absf(p.y - sh.y) < 80 and Game.rng.randf() < 0.34:
				Game.combat.casualty(s, p.x, p.y, "by a direct artillery strike")
	var note := "The shell lands in open ground, throwing mud and debris across the battlefield."
	for s in G.men.filter(func(x): return x.alive and x.role in OPEN_ROLES):
		var p := Game.pos_of(s)
		if absf(p.x - sh.tx) < 50 and absf(p.y - sh.y) < 70 and Game.rng.randf() < 0.4:
			var observed: bool = Game.vision.witnessed(s)
			Game.combat.casualty(s, p.x, p.y, "by shellfire in the open")
			if s.side == 1 and observed:
				note = "The barrage lands among the observed enemy wave in the open."
	Game.msg(note)


func _nearest_route(i: int, x: float, y: float) -> String:
	var best := "bottom"
	var dist := INF
	for kind in ["top", "bottom"]:
		var pts: Array = Game.connection_travel_points(i, i + 1, kind)
		var mid: Vector2 = Combat.route_point(pts, 0.53)
		var d := mid.distance_to(Vector2(x, y))
		if d < dist:
			dist = d
			best = kind
	return best


## Ports mwDamageRoute().
func damage_route(i: int, kind: String, amount: float) -> void:
	var r: Dictionary = G.links[i].routes[kind]
	r.hp = clampf(r.hp - amount, 0.0, 100.0)
	if r.hp < 30:
		r.dug = false
	G.links[i].hp = maxf(G.links[i].routes.top.hp, G.links[i].routes.bottom.hp)


func _link_hit(sh: Dictionary, big: bool) -> void:
	var i: int = sh.idx
	var kind: String = sh.get("route", _nearest_route(i, sh.tx, sh.y))
	damage_route(i, kind, 100.0 if big else 60.0)
	var mine: bool = i < G.F
	for s in G.men.filter(func(x): return x.alive and (x.role == "move" or x.role == "work")):
		var p := Game.pos_of(s)
		if Vector2(p.x - sh.tx, p.y - sh.y).length() < 55 and Game.rng.randf() < 0.2:
			Game.combat.casualty(s, p.x, p.y, "in a shelled communication trench")
	if mine:
		var other := "Both paths are cut; repair one to restore passage." if Game.link_state(i) == "cut" \
			else "The other path remains available; parties reroute."
		Game.msg("The %s communication trench behind %s is %s. %s" % [kind, Game.tn(i + 1), Game.route_state(i, kind), other])
	else:
		Game.msg("Shell impact on the enemy communication route; its supply situation is uncertain.")


func _wire_and_gun_damage(sh: Dictionary) -> void:
	var y: float = sh.y
	var nearest := {}
	for t in 6:
		var i: int = Game.combat.wire_section(y)
		var yy := (i + 0.5) * 520.0 / Combat.WIRE_SECTIONS
		var cx: float = Game.combat.wire_x(t)
		var xs := [cx - 20, cx + 20] if absf(cx - Config.XS[t]) == 75 else [cx]
		for x in xs:
			var d := Vector2(x - sh.tx, maxf(0.0, absf(y - yy) - 13)).length()
			if d <= WIRE_RADIUS and (nearest.is_empty() or d < nearest.d):
				nearest = {"t": t, "d": d}
	if not nearest.is_empty() and Game.rng.randf() < WIRE_CHANCE:
		var cut: float = Game.combat.cut_wire(nearest.t, y, WIRE_DAMAGE)
		if cut > 0 and Game.owner(nearest.t) == 0:
			Game.msg("Shellfire tears a section of your %s wire. Repair it through Trench works." % Game.tn(nearest.t))
	for t in 6:
		for gun in Game.combat.guns(t):
			if gun.mgDestroyed:
				continue
			var p: Dictionary = Game.combat.gun_position(t, gun.index)
			var d := Vector2(p.x - sh.tx, p.y - y).length()
			if d > GUN_HIT_RADIUS:
				continue
			gun.mgCondition = maxf(0.0, gun.mgCondition - (100.0 if d < 9 else 65.0))
			if gun.mgCondition <= 0 or d < 9:
				var a0 = G.assault[0]
				Game.combat.destroy_gun(t, gun.index, Game.owner(t) == 0 or (a0 != null and a0.engaged and a0.to == t), "shellfire")


## Ports gasTick(): a cloud drifts on the wind and poisons the men it reaches.
func gas_tick(c: Dictionary, dt: float) -> void:
	c.x += c.wind * 40.0 * HighGround.drift(Vector2(c.x, c.y), c.wind) * dt
	c.age += dt
	c.exp += dt
	if c.exp < 0.9:
		return
	c.exp = 0.0
	for t in 6:
		if absf(c.x - Config.XS[t]) >= 55:
			continue
		var own := Game.owner(t)
		var occ := Game.in_t(t, own).filter(func(s):
			var p := Game.pos_of(s)
			return absf(p.x - c.x) < 58 and absf(p.y - c.y) < 94)
		if occ.is_empty():
			continue
		if not c.seen.has(t):
			c.seen[t] = true
			Game.msg("Gas rolls through your %s. Masks on." % Game.tn(t) if own == 0 else "The gas reaches the enemy trench.")
		var v: Dictionary = Game.pick(occ)
		var p := Game.pos_of(v)
		if Game.rng.randf() >= gas_protect(own):
			Game.combat.casualty(v, p.x, p.y, "by gas")
			_morale_hit(own, 2.0)
	for s in G.men.filter(func(x): return x.alive and (x.role == "assault" or x.role == "move")):
		var p := Game.pos_of(s)
		if absf(p.x - c.x) < 56 and absf(p.y - c.y) < 88 and Game.rng.randf() >= gas_protect(s.side):
			Game.combat.casualty(s, p.x, p.y, "by gas in the open")
			_morale_hit(s.side, 2.0)


# ---------- per-frame step (simulation.js tick) ----------

func step(dt: float) -> void:
	_weather_step(dt)
	G.nextShell -= dt
	if G.nextShell <= 0 and G.F >= 0:
		G.nextShell = Game.rnd(600, 900) * Game.postings.shelling()
		_enemy_bombardment()
	for sh in G.shells:
		sh.elapsed += dt
		var p := clampf(sh.elapsed / sh.flight, 0.0, 1.0)
		sh.x = sh.ox + (sh.tx - sh.ox) * p
		sh.y = sh.oy + (sh.ty - sh.oy) * p - sin(p * PI) * sh.get("arc", 48.0)
		if p >= 1:
			sh.done = true
			impact(sh)
	G.shells = G.shells.filter(func(x): return not x.get("done", false))
	for b in G.blasts:
		b.age += dt
	G.blasts = G.blasts.filter(func(b): return b.age < 0.8)
	for c in G.gas:
		gas_tick(c, dt)
	G.gas = G.gas.filter(func(c): return c.age < 11)
	flare_step(dt)


func _enemy_bombardment() -> void:
	var F: int = G.F
	var r := Game.rng.randf()
	if r < 0.4 or F == 0:
		fire_at_trench(F)
	elif r < 0.78:
		var i: int = F - 1 if Game.rng.randf() < 0.6 else floori(Game.rng.randf() * F)
		var route := "top" if Game.rng.randf() < 0.5 else "bottom"
		var target: Vector2 = Combat.route_point(Game.connection_travel_points(i, i + 1, route), 0.53)
		fire(_enemy_shell(target.x, target.y, {"kind": "link", "idx": i, "route": route}))
	else:
		fire_at_trench(F - 1)


## The battery wagon and the gun's reload (supplyReadinessStep).
func sim_step(step: float) -> void:
	var p: Dictionary = G.sides[0]
	p.gunReload = maxf(0.0, p.gunReload - step)
	G.shellSupply += step
	while G.shellSupply >= SHELL_INTERVAL:
		G.shellSupply -= SHELL_INTERVAL
		if p.shells < p.shellCapacity:
			p.shells += 1
			if p.shells == 1:
				Game.msg("Battery wagon: one artillery shell delivered. The guns can fire again.")


## Ports enemyGasCheck(): from day 3, gas when the wind blows toward our line.
func enemy_gas_check(step: float) -> void:
	var A: Dictionary = G.ai
	A.gasCool = A.get("gasCool", 1800.0) - step
	if A.gasCool > 0 or G.dayCount < 3 or G.wind != -1 or Game.is_rain() or G.F < 0 \
			or G.assault.any(func(a): return a != null) or G.attackPending:
		return
	if Game.rng.randf() >= 0.002 * step:
		return
	A.gasCool = Game.rnd(1800, 2700)
	var t: int = G.F
	var y := Game.rnd(150, 370)
	fire(_enemy_shell(Config.XS[t] + Game.rnd(15, 45), y, {"y": y, "kind": "ground", "idx": t, "gas": true}))
	G.timeSpeed = 1
	Game.msg("Gas shells! The enemy is firing gas onto your %s with the wind behind it. Masks are %d%% serviceable; men may need to clear the trenches it drifts through." % [Game.tn(t), roundi(G.sides[0].gasMasks)])
	Game.toast("GAS ALARM · masks on")


# ---------- weather (simulation.js) ----------

## Rain fills the trenches and turns the field to mud; dry weather and drains
## empty them again (weatherGround of friendly-raids.js).
func ground_step(step: float) -> void:
	var rain: bool = Game.is_rain()
	G.mud = clampf(float(G.get("mud", 0.0)) + (0.15 if rain else -0.08) * step, 0.0, 100.0)
	for t in 6:
		var T: Dictionary = G.trenches[t]
		var own: bool = Game.owner(t) == 0
		if rain:
			# Third-level duckboards and a sump each keep out much of it.
			T.water = minf(100.0, T.water + 0.17 * (0.6 if T.upgrade >= 3 else 1.0) * (0.6 if T.drain else 1.0) * HighGround.wet(t) * step)
		else:
			T.water = maxf(0.0, T.water - (0.09 if T.drain else (0.05 if own else 0.08)) * HighGround.dry(t) * step)
		if T.water >= FLOODED and T.cond > 30.0:
			T.cond = maxf(30.0, T.cond - 0.008 * step)
		var level := 2 if T.water >= FLOODED else (1 if T.water >= MUDDY else 0)
		var before := int(T.get("waterNote", 0))
		if own and level > before:
			Game.msg(("Your %s is flooding. The men stand in water, every move through it is slow and the walls are slumping. Dig drainage to carry it off." if level == 2 \
				else "Your %s is turning to mud. Men tire faster there and rest badly. Drainage would keep it drier.") % Game.tn(t))
		elif own and level == 0 and before > 0:
			Game.msg("Your %s has dried out." % Game.tn(t))
		T.waterNote = level


func _weather_step(dt: float) -> void:
	ground_step(dt)
	G.weatherLeft = maxf(0.0, G.weatherLeft - dt)
	if Game.is_rain() and G.weatherLeft == 0:
		G.weather = "Clear"
		Game.msg("The storm blows itself out and the rain eases; movement returns to normal." if G.get("storm", false) \
			else "The heavy rain eases; movement returns to normal.")
		G.storm = false
	G.nextEvent -= dt
	if G.nextEvent > 0:
		return
	var event := Game.rng.randf()
	var wet: bool = Game.postings.value("wet", false)
	if event < (0.85 if wet else 0.55):
		G.weather = "Heavy rain"
		G.weatherLeft = Game.rnd(120, 240)
		# Now and then the rain comes with a storm: thunder, lightning and a
		# hard wind, and the guns shoot wider still.
		G.storm = Game.rng.randf() < STORM_CHANCE
		if G.storm:
			Game.msg("A THUNDERSTORM breaks over the sector. Lightning, a hard wind and driving rain: the trenches flood, movement slows and the guns shoot wide.")
		else:
			Game.msg("HEAVY RAIN settles over the sector. The approaches and communication trenches turn to mud; movement and recovery slow.")
	elif event < 0.88:
		G.wind *= -1
		Game.msg("The wind shifts %s. Check it before ordering gas." % ("toward the enemy" if G.wind == 1 else "back toward your trenches"))
	else:
		var side: Dictionary = G.sides[0]
		var loss := mini(2, floori(side.rations))
		Game.command.ration_change(-loss, "Damp stores spoilage")
		side.equipment = maxf(0.0, side.equipment - 2)
		Game.msg("A damp stores inspection finds spoiled rations and corroded fittings. %d rations and some equipment readiness are lost." % loss)
	G.nextEvent = Game.rnd(240, 420) if wet else Game.rnd(300, 600)


# ---------- Very lights (night-watch.js) ----------

func launch_very_light(ours: bool, x: float, y: float, manual := false) -> void:
	G.flare = {"age": 0.0, "lit": false, "ours": ours, "x": x, "y": y, "manual": manual}
	G.nightWatch.dazzledUntil = G.seconds + 3.5
	if not ours:
		Game.msg("An enemy Very light rises over no man's land. Go to ground if your raiders are under it.")
		Game.toast("ENEMY FLARE · raiders risk discovery")
	Game.sound_event.emit("flare", x, 0 if ours else 1)


## Why the forward sentry cannot fire a Very light now, or "" if he can.
func flare_blocker() -> String:
	if not G.running or G.result != "":
		return "Resume the line before firing a flare."
	if not Game.is_night() or G.F < 0 or G.F >= 5:
		return "Very lights are available from the forward trench after dark."
	if G.seconds < G.nightWatch.nextFlareAt:
		return "Flare pistol reloading · %ds" % ceili(G.nightWatch.nextFlareAt - G.seconds)
	if G.flare != null:
		return "Wait until the current Very light falls."
	if G.sides[0].ammo < 1:
		return "A Very light requires 1 work munition."
	if not Game.in_t(G.F, 0).any(func(s): return not s.wounded and s.role in ["line", "mg"]):
		return "The forward trench needs an available sentry."
	return ""


## Ports orderVeryLight().
func order_very_light() -> bool:
	var blocker := flare_blocker()
	if blocker != "":
		Game.toast(blocker)
		return false
	G.sides[0].ammo -= 1
	G.nightWatch.nextFlareAt = G.seconds + FLARE_RELOAD
	var x := (Config.XS[G.F] + Config.XS[G.F + 1]) / 2.0
	launch_very_light(true, x, 260.0, true)
	Game.msg("The forward sentry fires a Very light. One munition used; 45s reload. Looking out briefly dazzles the watch. Friendly raiders inside its light will also be exposed.")
	return true


## Ports flareStep() (raid discovery comes with raids).
func flare_step(dt: float) -> void:
	if G.flare != null:
		var f: Dictionary = G.flare
		f.age += dt
		f.lit = f.age >= FLARE_RISE and f.age < FLARE_END
		var r = G.raid
		if f.lit and r != null and not r.spotted and r.ids.any(func(id):
				var p := Game.pos_of(Game.by_id(id))
				return Game.flare_light_at(p.x, p.y)):
			if not r.frozen and not f.get("friendlyWarned", false):
				f.friendlyWarned = true
				Game.msg("The flare lights your moving patrol. Hold Space to stay flat while it passes.")
			elif r.frozen and not f.get("groundedWarned", false):
				f.groundedWarned = true
				Game.msg("Light sweeps over the grounded patrol. Staying still sharply lowers detection.")
		if f.age >= FLARE_END:
			G.flare = null
		return
	if Game.is_night() and (G.raid != null or not G.rescues.is_empty() or G.eraid != null) and G.F < 5 and G.F >= 0:
		G.nextFlare -= dt
		if G.nextFlare <= 0:
			G.nextFlare = Game.rnd(18, 32) if G.raid != null or not G.rescues.is_empty() else Game.rnd(24, 45)
			var ours: bool = G.eraid != null and not (G.raid != null or not G.rescues.is_empty())
			launch_very_light(ours, (Config.XS[G.F] + Config.XS[G.F + 1]) / 2.0 + Game.rnd(-80, 80), Game.rnd(180, 340))


## Where a Very light is drawn (flareSvg): x, the original 2D map y (the flare
## rises up the screen, then drifts down), and its height for the 2.5D view.
func flare_pose(f: Dictionary) -> Vector3:
	var source: float = Config.XS[maxi(0, G.F)] if f.ours else Config.XS[mini(5, G.F + 1)]
	var rise := minf(1.0, f.age / FLARE_RISE)
	var descent := maxf(0.0, f.age - FLARE_RISE) * 6.0
	if f.age < FLARE_RISE:
		return Vector3(source + (f.x - source) * rise, f.y + 80.0 * (1.0 - rise), 95.0 * rise)
	return Vector3(f.x + sin(f.age * 0.7) * 5.0, f.y - 25.0 + descent, 95.0 - descent)


## How bright a Very light is now, 0..1 (flareSvg fade and flicker).
func flare_brightness(f: Dictionary) -> float:
	var fade: float = maxf(0.0, (FLARE_END - f.age) / 2.0) if f.age > 6.8 else minf(1.0, f.age / 0.25)
	return fade * (0.91 + 0.09 * sin(f.age * 23.0))
