class_name Combat
extends RefCounted
## Combat rules, ported from the original modules:
##   simulation.js           bullets, rifle fire, simStep (guns, supply flow, consolidation, end)
##   assaults.js             launch, crossing, trench fight, capture, withdrawal, retreat walks
##   casualties-and-rotation.js  casualty, wound, leaveParty
##   emplacements-and-wire.js    guns (first and extra), wire sections, mwCombatStep
##   grenades.js             automatic grenades during assaults
##   enemy-actions.js        the enemy's assault timer and garrison moves
##   orders.js               the friendly assault and recall orders
## Rules match the original; systems not yet ported (artillery, gas, raids,
## rescue parties, hospital runs) are noted where the original calls them.

const OPEN_ROLES: Array[String] = ["assault", "raid", "rescue"]

## MW_COMBAT from emplacements-and-wire.js.
const WIRE_SECTIONS := 20
const GUN_POSITIONS: Array[float] = [264.0, 370.0, 159.0]
## The scaling ladders on each trench's fire step, clear of the guns: an
## assault party climbs out two at a time at the nearest one.
const LADDER_ROWS: Array[float] = [128.0, 217.0, 315.0, 410.0]
const GUN_CAPACITY := 120
const GUN_REBUILD_DAYS := 3
const ENEMY_GUN_COUNTS := {"reserve": 1, "line": 1, "front": 2, "verdun": 3}

## MW_GRENADE from grenades.js.
const GRENADE_CARRY := 2
const GRENADE_RANGE := 76.0
const GRENADE_FLIGHT := 0.72
const GRENADE_FUSE := 1.55
const GRENADE_BLAST := 27.0
const GRENADE_ISSUE := 9.0
const GRENADE_TRANSFER := 18.0

const RIFLE_SPEED := 780.0
const MG_SPEED := 1300.0

var G: Dictionary:
	get:
		return Game.G


# ---------- state ----------

## Combat fields added to a fresh game (initial-state.js, mwCombatState, mwGrenadeState).
func init_state() -> void:
	G.rifleClock = [1.4, 2.1]
	G.rifleNext = [-1, -1]
	G.ai = {"timer": Game.rnd(600, 900), "phase": "wait", "reinf": Game.rnd(600, 900), "shuffle": 45.0}
	G.snipe = 6.0
	G.flow = 0.0
	G.flowN = 0
	G.regen = 0.0
	G.iso = 0.0
	G.isoWarned = false
	G.mud = 0.0
	G.mail = []
	G.hit = null
	G.grenadeShots = []
	G.grenadeBursts = []
	G.grenadeNextAt = [0.0, 0.0]
	G.grenadeTransfer = 0.0
	G.mwGunSupplyClock = 0.0
	G.sides[0].cool = {"attack": 0.0}
	for t in 6:
		var T: Dictionary = G.trenches[t]
		T.extraGuns = []
		T.mgCondition = 100.0
		T.mgDestroyed = false
		T.mgObserved = false
		T.mgRebuildDay = 0
		T.mgCover = 0.0
		T.grenadeStock = 18 if t == 0 or t == 5 else (8 if t == 1 or t == 4 else 0)
		T.wireSections = []
		T.wireSections.resize(WIRE_SECTIONS)
		T.wireSections.fill(T.wire)
		T.wireAggregate = T.wire
	for t in range(G.F + 1, 6):
		var want: int = ENEMY_GUN_COUNTS.get(G.difficulty, 1)
		while guns(t).size() < want:
			var g := fresh_gun()
			g.mgAmmo = 60
			G.trenches[t].extraGuns.append(g)
	for s in G.men:
		s.grenades = 1 if s.role == "line" and ((s.side == 0 and s.t == G.F) or (s.side == 1 and s.t == G.F + 1)) else 0


static func fresh_gun() -> Dictionary:
	return {"mgAmmo": 0, "mgCapacity": GUN_CAPACITY, "mgCondition": 100.0, "mgClock": 0.0,
		"mgJam": 0.0, "mgDestroyed": false, "mgObserved": false, "mgRebuildDay": 0, "mgCover": 0.0}


# ---------- small rules (supplies-and-calendar.js, configuration.js) ----------

func moral_loss(amount: float, side := 0) -> float:
	return amount * (Config.DIFFICULTY_LEVELS[G.difficulty].moraleLoss if side == 0 else 1.0)


## Ports weight(): a soldier's fighting value.
const TRUST_WEIGHT := 0.05
const MENTOR_WEIGHT := 1.1


func weight(s: Dictionary) -> float:
	if s.wounded:
		return 0.0
	var ammunition := 1.0 if s.role == "mg" or s.rounds > 0 else 0.45
	var morale_factor := 0.35 + 0.65 * Game.soldier_morale(s) / 100.0
	if s.side == 1:
		morale_factor /= 0.8375
	var w: float = [1.0, 1.15, 1.3][s.xp] * ammunition * morale_factor
	w *= 1.0 if s.fat < 35 else (0.85 if s.fat < 70 else 0.6)
	if s.shaken > 0:
		w *= 0.75
	if pinned(s):
		w *= 0.85
	if veteran(s):
		w *= 1.1
	# How his captain has spoken to him, and an old hand at his side.
	w *= 1.0 + TRUST_WEIGHT * float(s.get("tourTrust", 0))
	if s.get("mentorId") != null:
		var mentor = Game.by_id(s.mentorId)
		if mentor != null and mentor.alive and not mentor.wounded and mentor.t == s.t:
			w *= MENTOR_WEIGHT
	if s.role == "work":
		w *= 0.5
	return w


func sum_w(men: Array) -> float:
	var total := 0.0
	for s in men:
		total += weight(s)
	return total


func fog_hit() -> float:
	return 1.0 - 0.55 * G.fog


func in_smoke(x: float, y: float) -> bool:
	for c in G.smoke:
		if pow((x - c.x) / 72.0, 2) + pow((y - c.y) / 115.0, 2) < 1.0:
			return true
	return false


## Ports smoked(): does smoke lie across this line?
func smoked(x1: float, y1: float, x2: float, y2: float) -> bool:
	if G.smoke.is_empty():
		return false
	for i in 9:
		var p := i / 8.0
		if in_smoke(x1 + (x2 - x1) * p, y1 + (y2 - y1) * p):
			return true
	return false


func label(s: Dictionary) -> String:
	return "%s %s" % [Config.RANK[s.xp], s.get("name", "enemy soldier")]


func wire_x(t: int) -> float:
	var off := 75.0 if (Game.owner(t) == 0 and t == 2) or (Game.owner(t) == 1 and t == 3) else 50.0
	return Config.XS[t] + (1.0 if Game.owner(t) == 0 else -1.0) * off


func assault_in_trench(s: Variant) -> bool:
	return s != null and s.role == "assault" and G.assault[s.side] != null and G.assault[s.side].engaged


## Ports routePoint(): the point a fraction p along a polyline.
static func route_point(points: Array, p: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var left := total * clampf(p, 0.0, 1.0)
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var d := a.distance_to(b)
		if left <= d or i == points.size() - 1:
			return a.lerp(b, minf(1.0, left / d) if d > 0.0 else 1.0)
		left -= d
	return points[points.size() - 1]


# ---------- machine guns (emplacements-and-wire.js) ----------

func gun_state(t: int, index := 0) -> Variant:
	var T: Dictionary = G.trenches[t]
	if index == 0:
		return T
	return T.extraGuns[index - 1] if index - 1 < T.extraGuns.size() else null


func guns(t: int) -> Array:
	var T: Dictionary = G.trenches[t]
	var out: Array = [T] + T.extraGuns
	for i in out.size():
		out[i].t = t
		out[i].index = i
	return out


func gun_crew(t: int, index := 0) -> Array:
	var side := Game.owner(t)
	return G.men.filter(func(s): return s.alive and not s.wounded and s.t == t and s.role == "mg" and s.side == side and int(s.get("mgGun", 0)) == index)


func gun_active(t: int, index := 0) -> bool:
	var g = gun_state(t, index)
	return g != null and not g.mgDestroyed and not gun_crew(t, index).is_empty() \
		and G.trenches[t].supp <= 0 and g.mgAmmo >= 5 and G.seconds >= g.mgJam


func gunner_readiness(t: int, index := 0) -> float:
	var crew := gun_crew(t, index)
	if crew.is_empty():
		return 0.25
	var total := 0.0
	for s in crew:
		total += (1.0 - 0.006 * maxf(0.0, s.fat - 25.0)) * maxf(0.4, Game.soldier_morale(s) / 80.0)
	return maxf(0.28, total / crew.size())


func gun_position(t: int, index := 0) -> Dictionary:
	var direction := 1.0 if Game.owner(t) == 0 else -1.0
	var y: float = GUN_POSITIONS[index] if index < GUN_POSITIONS.size() else GUN_POSITIONS[0]
	return {"x": Game.trench_x_at(t, y - 6.0) + direction * 14.0, "y": y, "direction": direction}


func gun_muzzle(t: int, index := 0) -> Vector2:
	var gun := gun_position(t, index)
	return Vector2(gun.x + gun.direction * 26.0, gun.y - 6.0)


func destroy_gun(t: int, index := 0, observed := true, cause := "shellfire") -> bool:
	var gun = gun_state(t, index)
	if gun == null or gun.mgDestroyed:
		return false
	gun.mgDestroyed = true
	gun.mgCondition = 0.0
	var p := gun_position(t, index)
	gun.mgObserved = Game.owner(t) == 0 or (observed and Game.vision.point_seen(0, p.x, p.y))
	gun.mgAmmo = 0
	gun.mgRebuildDay = G.dayCount + GUN_REBUILD_DAYS
	for s in gun_crew(t, index):
		s.role = "line"
		s.mgGun = 0
		s.job = null
	if gun.mgObserved:
		Game.msg("%s machine gun %d in %s destroyed by %s." % ["Your" if Game.owner(t) == 0 else "Enemy", index + 1, Game.tn(t), cause])
	return true


## Ports openMachineGunTarget(): only men in the open can be hit by a gun.
func open_gun_target(s: Dictionary) -> bool:
	return s.role == "assault" and not assault_in_trench(s)


func _gun_bullet(side: int, muzzle: Vector2, target: Vector2, id: int, hit: bool) -> void:
	var d := target - muzzle
	var u := d / maxf(d.length(), 1.0)
	G.bullets.append({
		"x": muzzle.x, "y": muzzle.y, "originX": muzzle.x, "originY": muzzle.y,
		"machineGun": true, "rifle": false, "side": side, "tx": target.x, "ty": target.y,
		"ux": u.x, "uy": u.y, "vx": u.x * MG_SPEED, "vy": u.y * MG_SPEED,
		"id": id, "visionValidated": true, "hit": hit,
	})
	Game.sound_event.emit("machinegun", muzzle.x, side)


func _gun_hit_chance(t: int, index: int, muzzle: Vector2, target: Dictionary) -> float:
	return 0.8 * gunner_readiness(t, index) * (0.6 if Game.is_night() else 1.0) * (0.85 if Game.is_rain() else 1.0) \
		* (0.25 if smoked(muzzle.x, muzzle.y, target.x, target.y) else 1.0) * fog_hit()


func extra_gun_burst(t: int, gun: Dictionary, target: Dictionary) -> void:
	if not Game.vision.gun_can_see(t, gun.index, target):
		return
	var side := Game.owner(t)
	var crew := gun_crew(t, gun.index)
	var m := gun_muzzle(t, gun.index)
	var p := Game.pos_of(target)
	var dx: float = p.x - m.x
	if Vector2(dx, p.y - m.y).length() < 1.0 or gun_position(t, gun.index).direction * dx < 0:
		return
	var veteran := 1.15 if crew.any(func(s): return s.xp == 2) else 1.0
	var garrison := Game.in_t(t, side).size()
	gun.mgAmmo -= 5
	Game.vision.gun_fired(t, gun.index)
	gun.mgClock = maxf(4.0, 18.0 / sqrt(maxi(1, garrison) * crew.size())) / veteran / gunner_readiness(t, gun.index)
	_gun_bullet(side, m, Vector2(p.x, p.y), target.id, Game.rng.randf() < _gun_hit_chance(t, gun.index, m, p) * cover_factor(target))


func extra_gun_cover(t: int, gun: Dictionary) -> void:
	var side := Game.owner(t)
	var a = G.assault[side]
	if a == null or a.from != t or a.returning or a.engaged or gun.mgCover > 0 or not gun_active(t, gun.index):
		return
	var y := Game.rnd(120, 400)
	gun.mgCover = 12.0
	gun.mgAmmo -= 5
	Game.vision.gun_fired(t, gun.index)
	G.trenches[a.to].supp = maxf(G.trenches[a.to].supp, 1.0)
	_gun_bullet(side, gun_muzzle(t, gun.index), Vector2(Config.XS[a.to], y), 0, false)


## Ports mwCombatStep(): ammunition for extra guns, enemy crews, standing watch.
func gun_step(dt: float) -> void:
	G.mwGunSupplyClock += dt
	var flow: bool = G.mwGunSupplyClock >= 18.0
	if flow:
		G.mwGunSupplyClock = fmod(G.mwGunSupplyClock, 18.0)
	for t in 6:
		var T: Dictionary = G.trenches[t]
		var all := guns(t)
		if flow and all.size() > 1:
			var extra := all.slice(1)
			var cursor: int = int(T.get("mgFeedCursor", 0)) % extra.size()
			for i in extra.size():
				var gun: Dictionary = extra[(cursor + i) % extra.size()]
				if not gun.mgDestroyed and gun.mgAmmo <= gun.mgCapacity - 5 and T.mgAmmo >= 10:
					T.mgAmmo -= 5
					gun.mgAmmo += 5
			T.mgFeedCursor = (cursor + 1) % extra.size()
		for gun in all:
			if gun.index > 0:
				gun.mgClock = maxf(0.0, gun.mgClock - dt)
				gun.mgCover = maxf(0.0, gun.mgCover - dt)
			if gun.mgDestroyed:
				if Game.owner(t) == 1 and G.dayCount >= gun.mgRebuildDay and T.consol >= 100:
					gun.mgDestroyed = false
					gun.mgCondition = 100.0
					gun.mgObserved = false
					gun.mgAmmo = 0
				continue
			if Game.owner(t) == 1 and gun_crew(t, gun.index).is_empty():
				for c in Game.in_t(t, 1):
					if c.role == "line" and not c.wounded:
						c.role = "mg"
						c.mgGun = gun.index
						break
			if not gun_active(t, gun.index):
				continue
			var incoming = G.assault[1 - Game.owner(t)]
			if gun.index == 0 and incoming != null and incoming.to == t:
				continue
			if gun.index > 0:
				extra_gun_cover(t, gun)
			if gun.mgClock > 0 or not gun_active(t, gun.index):
				continue
			var targets: Array = G.men.filter(func(s): return s.alive and s.side != Game.owner(t) and open_gun_target(s) \
				and absf(Game.pos_of(s).x - Config.XS[t]) < 550 and Game.vision.gun_can_see(t, gun.index, s))
			if not targets.is_empty():
				extra_gun_burst(t, gun, Game.pick(targets))


# ---------- wire (emplacements-and-wire.js) ----------

func wire_section(y: float) -> int:
	return clampi(floori(clampf(y, 0.0, 519.0) / 520.0 * WIRE_SECTIONS), 0, WIRE_SECTIONS - 1)


func cut_wire(t: int, y: float, amount: float) -> float:
	var T: Dictionary = G.trenches[t]
	var idx := wire_section(y)
	var old: float = T.wireSections[idx]
	T.wireSections[idx] = maxf(0.0, old - amount)
	_sync_wire(T)
	return old - T.wireSections[idx]


func _sync_wire(T: Dictionary) -> void:
	var total := 0.0
	for v in T.wireSections:
		total += v
	T.wire = total / T.wireSections.size()
	T.wireAggregate = T.wire


## Ports mwSyncWire(): spreads a change made to the average wire across the sections.
func sync_wire(t: int) -> void:
	var T: Dictionary = G.trenches[t]
	if absf(T.wire - T.wireAggregate) > 0.001:
		var diff: float = T.wire - T.wireAggregate
		for i in T.wireSections.size():
			T.wireSections[i] = clampf(T.wireSections[i] + diff, 0.0, 100.0)
	_sync_wire(T)


# ---------- rifles and bullets (simulation.js) ----------

func visible_combat_target(shooter_side: int, target: Variant) -> bool:
	if target == null or not target.alive or target.side == shooter_side or target.role in ["recon", "reserve", "assaultAssembly"]:
		return false
	return Game.vision.target_detected(shooter_side, target)


## Ports fireRifleRound() with the sight check of soldier-vision.js.
func fire_rifle_round(shooter: Dictionary, target: Dictionary) -> void:
	if not Game.vision.can_target(shooter, target):
		return
	if face_to_face(shooter, target):
		# Inside the trench, man to man: the bayonet, not a shot. The same
		# chance of bringing him down as the round would have had.
		var at := Game.pos_of(shooter)
		var to := Game.pos_of(target)
		var reach := Vector2(to.x - at.x, to.y - at.y).length()
		var odds := clampf(0.32 * (1.0 - reach / 720.0) * (0.72 if Game.is_rain() else 1.0) * (0.68 if Game.is_night() else 1.0), 0.08, 0.34)
		var nerve := 0.35 + 0.65 * Game.soldier_morale(shooter) / 100.0 if shooter.side == 0 else 1.0
		strike(shooter, target)
		if Game.rng.randf() < odds * nerve * fog_hit():
			casualty(target, to.x, to.y, "with the bayonet in the trench fighting")
		return
	if shooter.rounds <= 0:
		return
	shooter.rounds -= 1
	if shooter.side == 0 and shooter.rounds == 0:
		Game.msg("%s has no rifle rounds left. Order him back to a rear stock to rearm." % label(shooter))
	var from := Game.pos_of(shooter)
	var to := Game.pos_of(target)
	var d := Vector2(to.x - from.x, to.y - from.y)
	var length := maxf(d.length(), 1.0) if d.length() > 0.0 else 1.0
	var u := d / length
	var accuracy := clampf(0.32 * (1.0 - length / 720.0) * (0.72 if Game.is_rain() else 1.0) * (0.68 if Game.is_night() else 1.0), 0.08, 0.34)
	var morale := 0.35 + 0.65 * Game.soldier_morale(shooter) / 100.0 if shooter.side == 0 else 1.0
	var smoke := 0.3 if smoked(from.x, from.y, to.x, to.y) else 1.0
	G.bullets.append({
		"x": from.x + u.x * 7.0, "y": from.y + u.y * 4.0, "originX": from.x, "originY": from.y,
		"tx": to.x, "ty": to.y, "vx": u.x * RIFLE_SPEED, "vy": u.y * RIFLE_SPEED, "ux": u.x, "uy": u.y,
		"side": shooter.side, "id": target.id, "rifle": true, "machineGun": false,
		"visionValidated": true, "shooter": shooter.id,
		"hit": Game.rng.randf() < accuracy * morale * smoke * fog_hit() * cover_factor(target),
	})
	shooter.visionFiredAt = G.seconds
	shooter.firedAt = G.seconds
	Game.vision.invalidate()
	Game.sound_event.emit("rifle", from.x, shooter.side)


## Whether two men face each other inside a trench being fought over: one
## an attacker in it, the other one of its defenders.
func face_to_face(a: Dictionary, b: Dictionary) -> bool:
	if a.side == b.side:
		return false
	return (in_close_fight(a) and in_close_fight(b))


## Whether a man is in the hand-to-hand fight for a trench: an attacker who
## has got into it, or a defender of a trench the enemy has got into.
func in_close_fight(s: Dictionary) -> bool:
	if not s.alive or s.wounded:
		return false
	if assault_in_trench(s):
		return G.assault[s.side].engaged
	var a = G.assault[1 - s.side]
	return a != null and a.engaged and not a.returning and s.role == "line" and s.t == a.to


## A man lunges at another with the bayonet (shown by Battlefield).
func strike(striker: Dictionary, target: Dictionary) -> void:
	var to := Game.pos_of(target)
	striker.meleeAt = G.seconds
	striker.meleeX = to.x
	striker.meleeY = to.y
	striker.visionFiredAt = G.seconds
	Game.vision.invalidate()


## Ports rifleCombatStep(): during an assault each side fires one aimed round every 2-3 s.
func rifle_combat_step(step: float) -> void:
	for side in 2:
		G.rifleClock[side] = maxf(0.0, G.rifleClock[side] - step)
		if G.rifleClock[side] > 0:
			continue
		var targets := []
		for a in G.assault:
			if a == null:
				continue
			for id in a.ids:
				var x = Game.by_id(id)
				if x != null and x.alive and visible_combat_target(side, x):
					targets.append(x)
		for x in G.men:
			if x.alive and x.side != side and x.role == "line" and visible_combat_target(side, x):
				targets.append(x)
		var shooters := []
		var own = G.assault[side]
		if own != null:
			for id in own.ids:
				var x = Game.by_id(id)
				if x != null and x.alive and not x.wounded:
					shooters.append(x)
		for a in G.assault:
			if a != null:
				for x in Game.in_t(a.to, side):
					if x.role == "line" and not x.wounded:
						shooters.append(x)
		if shooters.is_empty() or targets.is_empty():
			G.rifleClock[side] = 0.45
			continue
		# A man out of rounds still has his bayonet in the trench fight.
		var armed := shooters.filter(func(x): return x.rounds > 0 or in_close_fight(x))
		if armed.is_empty():
			G.rifleClock[side] = 1.0
			continue
		# The man who rose to aim last time fires if he still can; then the next
		# man is chosen now, so he can be seen to rise before his shot.
		var planned = Game.by_id(int(shooter_plan(side)))
		var shooter: Dictionary = planned if planned != null and planned in armed else Game.pick(armed)
		var from := Game.pos_of(shooter)
		var visible := targets.filter(func(x):
			var p := Game.pos_of(x)
			return Vector2(p.x - from.x, p.y - from.y).length() < 520.0 \
				and (shooter.rounds > 0 or face_to_face(shooter, x)))
		if visible.is_empty():
			G.rifleClock[side] = 0.7
		else:
			fire_rifle_round(shooter, Game.pick(visible))
			G.rifleClock[side] = Game.rnd(2.2, 3.2) / _volume(side)
			var next: Dictionary = Game.pick(armed)
			G.rifleNext[side] = next.id
			next.aimAt = G.seconds + G.rifleClock[side]


## How fast a garrison under assault gets its rounds off, against the usual
## five rifles on the parapet.
func _volume(side: int) -> float:
	var a = G.assault[1 - side]
	if a == null or a.engaged:
		return 1.0
	var rifles: int = Game.in_t(a.to, side).filter(func(s): return s.role == "line" and not s.wounded).size()
	return clampf(sqrt(rifles / 5.0), 0.6, 1.5)


## The id of the man of `side` chosen to fire the next rifle round, or -1.
func shooter_plan(side: int) -> int:
	if not G.has("rifleNext"):
		G.rifleNext = [-1, -1]
	return int(G.rifleNext[side])


## Moves bullets and resolves hits on arrival (from tick()).
func bullet_step(dt: float) -> void:
	for b in G.bullets:
		var travel := dt * (0.5 if b.machineGun and G.timeSpeed == 8 else 1.0)
		var speed_squared: float = b.vx * b.vx + b.vy * b.vy
		var time_to_target: float = ((b.tx - b.x) * b.vx + (b.ty - b.y) * b.vy) / speed_squared
		if time_to_target > travel:
			b.x += b.vx * travel
			b.y += b.vy * travel
			continue
		b.x = b.tx
		b.y = b.ty
		b.done = true
		G.impacts.append({"x": b.tx, "y": b.ty, "age": 0.0, "kind": "rifle" if b.rifle else "mg", "ux": b.get("ux", 0.0), "uy": b.get("uy", 0.0)})
		pin_near(b.tx, b.ty, b.side, PIN_TIME if not b.rifle else (1.2 if Game.rng.randf() < 0.25 else 0.0))
		if not b.hit or not b.id:
			continue
		var target = Game.by_id(b.id)
		if target == null or not target.alive:
			continue
		var p := Game.pos_of(target)
		if b.rifle and Vector2(p.x - b.tx, p.y - b.ty).length() >= 14.0:
			continue
		if not b.rifle and not open_gun_target(target):
			continue
		if not b.rifle and target.role == "assault" and G.assault[target.side] != null:
			G.assault[target.side].mgLoss += 1
		casualty(target, p.x, p.y, "by rifle fire" if b.rifle else "by machine-gun fire in the open")
	G.bullets = G.bullets.filter(func(b): return not b.get("done", false))
	for p in G.impacts:
		p.age += dt
	G.impacts = G.impacts.filter(func(p): return p.age < 0.38)


## Rounds striking close by pin men in their trench: for a moment they keep
## their heads down instead of standing to the parapet, and shoot less well.
## A machine gun's burst pins (PIN_TIME); a rifle round now and then makes a
## man duck for a second.
func pin_near(x: float, y: float, firing_side: int, time: float) -> void:
	if time <= 0.0:
		return
	for s in G.men:
		if not s.alive or s.wounded or s.side == firing_side or s.role != "line" or s.t < 0:
			continue
		var p := Game.pos_of(s)
		if absf(p.x - x) < PIN_REACH and absf(p.y - y) < PIN_REACH * 1.6:
			s.pinnedUntil = G.seconds + time


static func pinned(s: Dictionary) -> bool:
	return float(s.get("pinnedUntil", -1.0)) > Game.G.seconds


# ---------- casualties (casualties-and-rotation.js) ----------

func leave_party(s: Dictionary) -> void:
	var a = G.assault[s.side]
	if a != null:
		a.ids.erase(s.id)
	for r in G.rescues:
		if r.bearer == s.id:
			Game.duties.drop_rescue(r)
			break
	# Whoever he was carrying is left where the two of them were. A raid
	# party sees to its own (Raids._drop).
	for w in G.men:
		if w.alive and w.get("rescuedBy") == s.id:
			var at := Game.pos_of(w)
			w.injury = {"x": at.x, "y": at.y}
			if s.role != "raid":
				w.rescuedBy = null
				w.role = "down"
				for wave in G.assault:
					if wave != null:
						wave.ids.erase(w.id)
	G.retreats = G.retreats.filter(func(r): return r.id != s.id)


func wound(s: Dictionary, x: float, y: float, cause: String, gas := false) -> void:
	if s.side == 0 and Game.sandbox.flag("immortal"):
		return
	var contact: bool = s.side == 0 and assault_in_trench(s)
	var open: bool = s.side == 0 and s.role in OPEN_ROLES and not contact and s.get("rescuedBy") == null
	if s.side == 0 and not s.wounded and s.alive:
		G.serviceRecord.wounds += 1
	s.wounded = true
	s.heal = 0.0
	s.job = null
	s.severe = not gas and Game.rng.randf() < (0.5 if open else 0.3)
	# He is hurt where he stands, and stays there until he moves himself or
	# is moved: nobody is put back in his place in the line.
	s.hitAt = G.seconds
	s.hitLow = lying_flat(s)
	leave_party(s)
	G.selection.erase(s.id)
	if (open or contact) and not s.severe:
		# Able to move: he makes his own way back over the open.
		var home: int = clampi(G.assault[0].from if contact else G.F, 0, maxi(0, G.F))
		start_back(s, home, Vector2(x, y))
		Game.msg("%s is %s and %s back to the trench." % [label(s), "caught by gas" if gas else "lightly wounded %s" % cause,
			"crawls" if G.retreats.back().gait == "crawl" else "limps"])
	elif open or contact:
		s.role = "down"
		s.bleed = 0.0
		s.injury = {"x": x, "y": y}
		if open:
			Game.msg("%s is badly wounded and lying out in no man's land. Only a stretcher party can bring him in." % label(s))
		else:
			Game.msg("%s is badly wounded %s and lies where he fell." % [label(s), cause])
	else:
		if s.role != "move" or s.severe:
			if s.role == "move":
				Game.duties.leave_moves(s)
			s.role = "line"
			s.injury = {"x": x, "y": y} if s.side == 0 else null
		if s.side == 0:
			Game.msg("%s is overcome by gas." % label(s) if gas else "%s is %s wounded %s." % [label(s), "badly" if s.severe else "lightly", cause])
			_dress(s)
			Game.duties.queue_hospital_evac(s)
	if s.side == 0:
		G.sides[0].morale = clampf(G.sides[0].morale - moral_loss(1), 0, 100)


## He is dressed where he is before anyone moves him on (EVAC_WAIT).
func _dress(s: Dictionary) -> void:
	var wait: Array = EVAC_WAIT.severe if s.severe else EVAC_WAIT.light
	s.evacAt = G.seconds + Game.rnd(wait[0], wait[1])


## Real pace of a wounded man over the ground, map units a second.
const CRAWL_SPEED := 8.0
const LIMP_SPEED := 14.0
## He lies stunned for this long before he starts.
const STUNNED := 1.6
## An unhurt man walking back alone.
const WALK_SPEED := 28.0


## A lightly wounded man sets off for trench `to`, limping or on his belly,
## straight back from where he was hit.
func start_back(s: Dictionary, to: int, from: Vector2) -> void:
	var gait := "crawl" if Game.rng.randf() < 0.5 else "limp"
	var edge := Vector2(Game.trench_x_at(to, from.y), from.y)
	walk_path(s, to, [from, edge], {"x": edge.x, "y": edge.y}, CRAWL_SPEED if gait == "crawl" else LIMP_SPEED)
	var r: Dictionary = G.retreats.back()
	r.gait = gait
	r.age = -STUNNED


## Sends a man along `pts` to a standing place in trench `to`.
func walk_path(s: Dictionary, to: int, pts: Array, spot: Dictionary, speed := WALK_SPEED) -> void:
	begin_retreat_walk(s, to, {"x": pts[0].x, "y": pts[0].y}, spot, false)
	var r: Dictionary = G.retreats.back()
	r.path = pts
	r.duration = maxf(0.5, path_length_of(pts) / speed) * (1.3 if Game.is_rain() else 1.0)


static func path_length_of(pts: Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


## A man back from no man's land walks along trench `t` to a free place.
func walk_to_billet(s: Dictionary, t: int, from: Vector2) -> void:
	var preferred: float = s.fixedSpot.y if s.fixedSpot is Dictionary else from.y
	var spot = Game.choose_waiting_spot(t, preferred, [s.id])
	if spot == null:
		spot = Game.trench_billet(t, preferred)
	walk_path(s, t, [from] + Game.trench_route_points(t, from.y, spot.y) + [Vector2(spot.x, spot.y)], spot)


## Lays a man down where he is, in or by trench `t`, to wait for bearers.
func lay_down(s: Dictionary, t: int, at: Vector2) -> void:
	s.rescuedBy = null
	s.role = "line"
	s.t = t
	s.injury = {"x": at.x, "y": at.y}


## Ports casualty(): a friendly soldier hit for the first time is wounded 42% of the time.
func casualty(s: Variant, x: float, y: float, cause: String) -> void:
	if s == null or not s.alive or (s.side == 0 and Game.sandbox.flag("immortal")):
		return
	var side: int = s.side
	var witnessed := Game.vision.witnessed(s)
	if witnessed:
		G.hit = {"x": x, "y": y, "at": G.seconds}
	if side == 0 and not s.wounded and Game.rng.randf() < 0.42:
		wound(s, x, y, cause)
		return
	var flat := lying_flat(s)
	s.alive = false
	leave_party(s)
	G.selection.erase(s.id)
	# A man already on the ground does not fall (CombatEffects._draw_dead).
	var crawling: bool = s.role == "retreat" and s.wounded
	G.dead.append({"x": x, "y": y, "side": side, "witnessed": witnessed, "id": s.id, "at": G.seconds,
		"low": flat or crawling or s.injury != null or s.rescuedBy != null or s.role in ["down", "hospital", "sleep"]})
	if G.dead.size() > 40:
		G.dead.pop_front()
	if side == 0:
		G.dayLosses += 1
		G.campaignLosses += 1
	elif witnessed:
		G.dayEnemyLosses = int(G.get("dayEnemyLosses", 0)) + 1
	G.sides[side].morale = clampf(G.sides[side].morale - moral_loss(4 if side == 0 and s.xp == 2 else 2, side), 0, 100)
	if side == 0:
		Game.command.record_result("death", label(s))
		Game.campaign.on_result("death", s, cause)
		G.mail.push_front({"day": G.dayCount, "text": "You write to the family of %s." % label(s)})
		G.fallen.append("%s — %s" % [label(s), cause])
		Game.msg("%s%s is killed %s." % [label(s), ", a %s soldier," % Config.XPN[s.xp] if s.xp else "", cause])
		if veteran(s):
			# A veteran's loss is felt along the trench.
			for m in Game.in_t(s.t, 0):
				m.morale = clampf(Game.soldier_morale(m) - VETERAN_LOSS, 0, 100)
			Game.msg("The men of the %s take the loss of %s hard." % [Game.tn(s.t), label(s)])


# ---------- assaults (assaults.js) ----------

func cross_time(a: int, b: int) -> float:
	return maxf(28.0, absf(Config.XS[b] - Config.XS[a]) / 16.0) / (0.65 if Game.is_rain() else 1.0) \
		* (1.0 + 0.5 * G.trenches[b].wire / 100.0) * (1.0 + 0.4 * G.mud / 100.0)


## What the men and guns of a trench can bring to bear on a crossing,
## 0 (next to nothing) to 1 (a full garrison and its machine guns).
static func firepower_of(men: float, gun_n: int) -> float:
	return clampf((men - 2.0) / 7.0, 0.0, 1.0) * 0.75 + 0.25 * mini(gun_n, 1)


func firepower(t: int) -> float:
	var fit: Array = Game.in_t(t, Game.owner(t)).filter(func(s): return s.role in ["line", "mg"] and not s.wounded and not pinned(s))
	var active: Array = guns(t).filter(func(g): return gun_active(t, g.index))
	return firepower_of(fit.size(), active.size())


static func pace_of(a: Dictionary) -> Dictionary:
	return PACES[a.get("pace", "steady")]


## How easily a man crossing is hit for the pace of his party, against the
## firepower of the trench he makes for. Falling back, all are alike.
func pace_factor(a: Dictionary) -> float:
	if a.returning:
		return 1.0
	var pace := pace_of(a)
	return lerpf(pace.thin, pace.massed, firepower(a.to))


## The pace that suits a trench of this firepower.
static func pace_for(fire: float) -> String:
	return "rush" if fire < THIN_FIRE else ("cautious" if fire > HEAVY_FIRE else "steady")


## The pace the enemy chooses against our front line. They judge it as we do
## theirs: from across the wire they may be ENEMY_MISJUDGES men out either
## way, unless a raiding party of theirs has got home from it since yesterday.
func enemy_pace() -> String:
	var t: int = G.F
	var men: int = Game.in_t(t, 0).filter(func(s): return s.role in ["line", "mg"] and not s.wounded).size()
	if G.dayCount - int(G.ai.get("sawOurs", -10)) > 1:
		men = maxi(0, men + Game.rng.randi_range(-ENEMY_MISJUDGES, ENEMY_MISJUDGES))
	return pace_for(firepower_of(men, guns(t).filter(func(g): return not g.mgDestroyed).size()))


## What scouting says of the trench the next assault goes for, or null when
## nobody has looked lately (Raids.note_garrison).
func scouted_garrison() -> Variant:
	var e = G.get("garrisonSeen")
	if e == null or e.t != G.F + 1 or G.dayCount - int(e.day) > 1:
		return null
	return e


## The pace the scouting speaks for ("" when there is none), and why.
func pace_advice() -> Dictionary:
	var e = scouted_garrison()
	if e == null:
		return {"pace": "", "text": "Nobody has scouted their trench lately: you would be guessing. A night raid to scout it, a patrol or an aerial observer can tell you how strongly it is held."}
	var fire := firepower_of((e.lo + e.hi) / 2.0, e.guns)
	var pace := pace_for(fire)
	return {"pace": pace, "text": "%s: %d–%d men, %s seen (%s). %s" % [e.source, e.lo, e.hi,
		"no machine gun" if e.guns == 0 else ("1 machine gun" if e.guns == 1 else "%d machine guns" % e.guns),
		"today" if e.day == G.dayCount else "yesterday",
		{"rush": "Thinly held: a rush should be on them before they can stop it.", "steady": "Moderately held: no pace has a clear advantage.",
			"cautious": "Strongly held: a rush would be cut down. Go carefully, or shell them first."}[pace]]}


## Ports forecast() from assaults.js: crossing readiness rating and tactical notes.
func forecast(men: Array) -> Dictionary:
	var to: int = G.F + 1
	var T: Dictionary = G.trenches[to]
	var n := men.size()
	var fit: Array = men.filter(func(s): return s.alive and not s.wounded)
	var avg_morale := 0.0
	var avg_fatigue := 100.0
	var ammo_ready := 0.0
	if not fit.is_empty():
		var m_sum := 0.0
		var f_sum := 0.0
		var armed := 0
		for s in fit:
			m_sum += Game.soldier_morale(s)
			f_sum += float(s.fat)
			if s.rounds > 0:
				armed += 1
		avg_morale = m_sum / fit.size()
		avg_fatigue = f_sum / fit.size()
		ammo_ready = float(armed) / fit.size()
	var cross: float = cross_time(G.F, to) * PACES[G.get("attackPace", "steady")].time
	var wire := clampf(float(T.get("wire", 0.0)), 0.0, 100.0)
	var known_intel := false
	for r in G.get("captainKnowledge", {}).get("reports", []):
		if r.expiresDay >= G.dayCount:
			var hay := (String(r.get("text", "")) + " " + String(r.get("source", ""))).to_lower()
			if "strength" in hay or "preparation" in hay or "attack" in hay:
				known_intel = true
				break
	var readiness := (minf(1.0, n / 6.0) * 0.34 + avg_morale / 100.0 * 0.28 + (1.0 - avg_fatigue / 100.0) * 0.20 + ammo_ready * 0.18) \
		* (1.0 - 0.28 * wire / 100.0) * (0.9 if Game.is_rain() else 1.0) * (0.95 if Game.is_night() else 1.0)
	var why: Array[String] = [
		"%d selected · %d fit to cross" % [n, fit.size()],
		"morale %d%% · fatigue %d%%" % [roundi(avg_morale), roundi(avg_fatigue)],
		"%d%% have rifle rounds" % roundi(ammo_ready * 100.0),
		"visible wire remains at %d%%" % roundi(wire) if wire > 0.0 else "no visible wire on the approach",
		"their trench has been scouted" if scouted_garrison() != null else "recent enemy report available" if known_intel else "enemy strength and gun crews are unconfirmed",
		"about %d s in the open" % roundi(cross),
	]
	if Game.is_rain() or float(G.get("mud", 0.0)) > 40.0:
		why.append("mud slows the crossing")
	if smoked(Config.XS[G.F], 260.0, Config.XS[to], 260.0):
		why.append("smoke screens the crossing")
	var rating := "FAVOURABLE" if readiness >= 0.76 else ("UNCERTAIN" if readiness >= 0.5 else "POOR")
	return {"rating": rating, "why": " · ".join(why)}


func assault_x(a: Dictionary, p: float) -> float:
	var distance: float = Config.XS[a.to] - Config.XS[a.from]
	var edge := signf(distance) * 24.0
	return Config.XS[a.from] + edge + (distance - 2.0 * edge) * p


func assault_edge_x(t: int, start: Dictionary, direction: float) -> float:
	var edge := Game.trench_x_at(t, start.y) + direction * 12.0
	return maxf(start.x, edge) if direction > 0 else minf(start.x, edge)


## Seconds between pairs leaving a ladder, and for one man to climb it.
const LADDER_GAP := 1.6
const LADDER_CLIMB := 1.4
## Seconds between men entering the sap, and to scramble out at its head.
const SAP_GAP := 1.2
const SAP_CLIMB := 1.0
## Seconds a man stands gripping the ladder before he climbs.
const LADDER_GRIP := 0.5
## How an assault party crosses, as the captain orders it (G.attackPace).
## time: its crossing against the steady one. thin, massed: how easily its men
## are hit, facing a trench with little firepower and with a great deal.
## Running men are across before a few rifles can settle on them, but upright
## and bunched they are mown down by many; men who crawl from hole to hole
## give a few riflemen time to pick them off, yet live through heavy fire.
const PACES := {
	"rush": {"name": "Rush", "time": 0.45, "thin": 0.8, "massed": 4.5, "stops": 0, "cover": 0.0,
		"note": "Flat out, no stopping. Across before a thin garrison can take aim, but cut down by massed fire. The men arrive winded."},
	"steady": {"name": "Steady", "time": 1.0, "thin": 1.0, "massed": 1.0, "stops": 2, "cover": 0.35,
		"note": "At the walk, with a stop or two in shell holes. No great risk or gain either way."},
	"cautious": {"name": "Cautious", "time": 1.7, "thin": 0.75, "massed": 0.36, "stops": 5, "cover": 0.5,
		"note": "Bent low from hole to hole. The best hope against strong fire, but a long time in the open for a few good shots."},
}
const PACE_ORDER := ["rush", "steady", "cautious"]
const ENEMY_MISJUDGES := 2
## How an enemy assault is reported as it leaves their trench.
const ENEMY_COMING := {
	"rush": "%d men leave their trench and run at the %s.",
	"steady": "%d men leave their trench and advance on the %s.",
	"cautious": "%d men leave their trench and work from hole to hole toward the %s.",
}
## Fatigue a rush costs each man by the time he drops into their trench.
const RUSH_WINDED := 15.0
## Below and above these firepowers a rush, or caution, is the better choice.
const THIN_FIRE := 0.45
const HEAVY_FIRE := 0.75
## How long a machine-gun burst keeps men's heads down, and how close
## (map units) it must strike.
const PIN_TIME := 2.5
const PIN_REACH := 26.0
## Actions survived before a man counts as a veteran, and the morale his
## trenchmates lose when one falls.
const VETERAN_ACTIONS := 3
const VETERAN_LOSS := 5.0


## The ladder plan for a party going over the top from trench t: the men are
## shared out evenly over the ladders, each to the nearest ladder that still
## has room, and at each ladder they queue in single file along the fire
## step, nearest first, climbing out one at a time.
func ladder_plan(t: int, ids: Array, starts: Dictionary) -> Dictionary:
	var start_y := func(id) -> float: return float(starts.get(id, {"y": 258.0}).y)
	var plan := {}
	# Up the sap first: the men nearest its mouth, in single file.
	var file_n: int = mini(Game.raids.sap_file(t), ids.size() - 1) if t == G.F else 0
	if file_n > 0:
		var nearest: Array = ids.duplicate()
		nearest.sort_custom(func(a, b): return absf(start_y.call(a) - Raids.SAP_Y) < absf(start_y.call(b) - Raids.SAP_Y))
		var pts: Array = Raids.sap_points(Game.raids.sap_length())
		for k in file_n:
			var id = nearest[k]
			plan[id] = {"ladder": Raids.SAP_Y, "col": 0.0, "row": k, "behind": -1.0,
				"delay": k * SAP_GAP, "sap": true, "sapPts": pts,
				"sapY": Raids.SAP_Y + (k - (file_n - 1) / 2.0) * 14.0}
		ids = ids.filter(func(id): return not plan.has(id))
	var room := ceili(float(ids.size()) / LADDER_ROWS.size())
	var choices := []
	for id in ids:
		for y in LADDER_ROWS:
			choices.append([absf(y - start_y.call(id)), id, y])
	choices.sort_custom(func(a, b): return a[0] < b[0])
	var queues := {}
	var placed := {}
	for c in choices:
		if placed.has(c[1]) or queues.get(c[2], []).size() >= room:
			continue
		if not queues.has(c[2]):
			queues[c[2]] = []
		queues[c[2]].append(c[1])
		placed[c[1]] = true
	for ladder in queues:
		var queue: Array = queues[ladder]
		queue.sort_custom(func(a, b): return absf(start_y.call(a) - ladder) < absf(start_y.call(b) - ladder))
		for k in queue.size():
			# The queue runs back along the step on the side the men came from.
			var behind := 1.0 if start_y.call(queue[k]) >= ladder else -1.0
			plan[queue[k]] = {"ladder": ladder, "col": 0.0, "row": k, "behind": behind,
				"delay": k * LADDER_GAP}
	return plan


## Where a man waits his turn on the fire step: in single file back from the
## foot of the ladder, each a pace further along the trench.
func ladder_queue_point(t: int, entry: Dictionary, rows_gone := 0) -> Vector2:
	var row := maxi(0, int(entry.row) - rows_gone)
	var y: float = entry.ladder + entry.col * 4.5 + row * 10.0 * entry.behind
	var x := Game.trench_x_at(t, y) + TrenchTerrain.facing(t) * TrenchTerrain.STEP_OFFSET
	return Vector2(x, y)


func assault_soldier_position(a: Dictionary, s: Dictionary) -> Dictionary:
	var lane = a.lanes.get(s.id)
	if lane == null:
		return {"x": assault_x(a, a.pos), "y": 85.0 + int(a.slot.get(s.id, 0)) % 10 * 40.0}
	if a.engaged:
		var phase: float = a.engageTime * 1.2 + s.id * 0.7
		var step_phase: float = fmod(a.engageTime + s.id * 0.83, 5.8)
		var direction := 1.0 if a.side == 0 else -1.0
		# Pressing along the trench floor: a short shuffle forward and back,
		# never up its walls.
		var step := sin(step_phase / 1.8 * PI) if step_phase < 1.8 else 0.0
		var y: float = lane.y + sin(phase) * 1.2 * step
		return {"x": Game.trench_x_at(a.to, y) - direction * (7.0 - step * 2.0), "y": y, "walk": step_phase < 1.8}
	if not lane.has("ladder"):
		return _covered(lane, s.id, Vector2(lane.x, lane.y), Vector2(lane.targetX, lane.y), a.pos,
			maxf(1.0, a.get("crossTime", 40.0)))
	return _crossing(a, lane, a.pos * maxf(1.0, a.get("crossTime", 40.0)), s.id)


## Where a man going over by a ladder is, `travel` seconds into the attack:
## waiting on the fire step, climbing, then out into his lane, to reach the
## far trench when the attack does.
func _crossing(a: Dictionary, lane: Dictionary, travel: float, id := -1) -> Dictionary:
	if lane.get("sap", false):
		return _sap_crossing(a, lane, travel, id)
	var climb_start: float = lane.delay
	var climb_end: float = climb_start + LADDER_CLIMB
	var top := Vector2(Game.trench_x_at(a.from, lane.ladder) + float(lane.facing) * 21.0, lane.ladder + lane.col * 2.0)
	if travel < climb_start:
		var q := ladder_queue_point(a.from, lane, int(travel / LADDER_GAP))
		if climb_start - travel < LADDER_GRIP:
			# At the foot, hands already up on the rungs.
			return {"x": q.x, "y": q.y, "walk": false, "ladder": true, "grip": true, "climbTop": [top.x, top.y]}
		return {"x": q.x, "y": q.y, "walk": false, "ladder": true}
	if travel < climb_end:
		var foot := ladder_queue_point(a.from, lane, 999)
		var f := (travel - climb_start) / LADDER_CLIMB
		var p := foot.lerp(top, f)
		return {"x": p.x, "y": p.y, "walk": false, "ladder": true, "climb": f,
			"climbFoot": [foot.x, foot.y], "climbTop": [top.x, top.y]}
	var cross := maxf(1.0, a.get("crossTime", 40.0))
	# Out of the trench at climb_end, in at the far trench at cross.
	var q := clampf((travel - climb_end) / maxf(0.01, cross - climb_end), 0.0, 1.0)
	return _covered(lane, id, top, Vector2(lane.targetX, lane.y), q, maxf(1.0, cross - climb_end))


## Where a man going by the sap is, `travel` seconds into the attack: waiting
## his turn at its mouth, filing up it under cover, scrambling out at its
## head, then over the open that is left, arriving with the rest.
func _sap_crossing(a: Dictionary, lane: Dictionary, travel: float, id: int) -> Dictionary:
	var start: float = lane.delay
	if travel < start:
		var q := ladder_queue_point(a.from, lane, int(travel / SAP_GAP))
		return {"x": q.x, "y": q.y, "walk": false, "ladder": true}
	var pts: Array = lane.sapPts
	var head: Vector2 = pts[pts.size() - 1]
	var top := head + Vector2(8.0, lane.sapY - head.y).limit_length(8.0)
	var target := Vector2(lane.targetX, lane.y)
	var in_len := maxf(1.0, Duties.path_length(pts))
	var open_len := maxf(1.0, top.distance_to(target))
	var moving := maxf(2.0, maxf(1.0, a.get("crossTime", 40.0)) - start - SAP_CLIMB)
	var t_in := moving * in_len / (in_len + open_len)
	var t := travel - start
	if t < t_in:
		var p := Combat.route_point(pts, t / t_in)
		return {"x": p.x, "y": p.y, "walk": true, "sap": true}
	if t < t_in + SAP_CLIMB:
		var f := (t - t_in) / SAP_CLIMB
		var c := head.lerp(top, f)
		return {"x": c.x, "y": c.y, "walk": false, "ladder": true, "climb": f, "sap": true,
			"climbFoot": [head.x, head.y], "climbTop": [top.x, top.y]}
	var q := clampf((t - t_in - SAP_CLIMB) / maxf(0.01, moving - t_in), 0.0, 1.0)
	return _covered(lane, id, top, target, q, maxf(1.0, moving - t_in))


## The places where the others of his attack mean to take cover.
func _cover_taken(id: int) -> Array:
	var taken: Array = []
	for a in G.assault:
		if a == null or not a.lanes.has(id):
			continue
		for other in a.lanes:
			if other != id:
				for stop in a.lanes[other].get("cover", []):
					taken.append(Vector2(stop[0], stop[1]))
	return taken


## Where a man crossing from `from` to `to` is at fraction q of his crossing
## (`seconds` long): he makes for the cover Landscape.plan_cover picks on his
## line, drops into it for its seconds, and pushes on, keeping to the same
## arrival as the rest. In cover, "cover" is set and he is down low.
func _covered(lane: Dictionary, id: int, from: Vector2, to: Vector2, q: float, seconds: float) -> Dictionary:
	if not lane.has("cover"):
		lane.cover = Game.landscape.plan_cover(from, to, id, int(PACES[lane.get("pace", "steady")].stops), _cover_taken(id))
	var most: float = PACES[lane.get("pace", "steady")].cover
	var gait: String = {"rush": "run", "cautious": "stoop"}.get(lane.get("pace", "steady"), "")
	var stops: Array = lane.cover
	if stops.is_empty():
		return {"x": lerpf(from.x, to.x, q), "y": lerpf(from.y, to.y, q), "frame": gait}
	var points: Array = [from]
	var holds: Array = []
	var held := 0.0
	for stop in stops:
		points.append(Vector2(stop[0], stop[1]))
		holds.append(float(stop[2]) / seconds)
		held += holds.back()
	points.append(to)
	holds.append(0.0)
	# Never more than the pace allows of the crossing spent lying down.
	if held > most:
		for k in holds.size():
			holds[k] *= most / held
		held = most
	var total := 0.0
	for k in points.size() - 1:
		total += (points[k] as Vector2).distance_to(points[k + 1])
	var moving := 1.0 - held
	var t := q
	for k in points.size() - 1:
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var leg := moving * a.distance_to(b) / maxf(1.0, total)
		if t <= leg:
			var p := a.lerp(b, t / maxf(1e-4, leg))
			return {"x": p.x, "y": p.y, "frame": gait}
		t -= leg
		if t <= holds[k]:
			return {"x": b.x, "y": b.y, "walk": false, "cover": true, "frame": stops[k][3] if stops[k].size() > 3 else "prone"}
		t -= holds[k]
	return {"x": to.x, "y": to.y}


## Seconds a wounded man waits, being dressed where he fell, before he is
## walked or carried back to the aid post.
const EVAC_WAIT := {"light": [25.0, 40.0], "severe": [45.0, 75.0]}


## Whether a man is flat on his belly in the open.
func lying_flat(s: Dictionary) -> bool:
	return s.role in ["assault", "raid"] and s.alive and Game.pos_of(s).get("frame", "") == "prone"


## Whether a man is down in cover on his way across (Landscape.COVER_HIT).
func in_cover(s: Dictionary) -> bool:
	if s.role != "assault" or not s.alive:
		return false
	var a = G.assault[s.side]
	if a == null or a.engaged:
		return false
	return assault_soldier_position(a, s).get("cover", false)


## How much of the usual chance a shot at him has: less down in cover, far
## less filing up the sap.
func cover_factor(s: Dictionary) -> float:
	if s.role == "assault" and s.alive and G.assault[s.side] != null and not G.assault[s.side].engaged:
		var p := assault_soldier_position(G.assault[s.side], s)
		if p.get("sap", false):
			return Raids.SAP_COVER
		return (Landscape.COVER_HIT if p.get("cover", false) else 1.0) * pace_factor(G.assault[s.side])
	return Landscape.COVER_HIT if in_cover(s) else 1.0


func begin_retreat_walk(s: Variant, to: int, start: Dictionary, target: Dictionary, via_trench := true) -> void:
	if s == null or not s.alive or to < 0 or to >= Config.XS.size():
		return
	var a := Vector2(start.x, start.y)
	var b := Vector2(target.x, target.y)
	var route := Game.make_move_route(a, b, s.t, to) if via_trench and absi(s.t - to) == 1 \
		else {"pts": [a, b], "total": a.distance_to(b)}
	Game.clear_billet_movement(s)
	s.fixedSpot = null
	s.injury = null
	s.role = "retreat"
	s.job = null
	var spot := target.duplicate()
	spot.t = to
	s.moveTarget = spot
	G.retreats.append({
		"id": s.id, "to": to, "target": spot.duplicate(), "path": route.pts, "age": 0.0,
		"duration": maxf(12.0 if via_trench else 3.0, route.total / (32.0 if via_trench else 9.0)) * (1.3 if Game.is_rain() else 1.0),
	})


func advance_retreat_walks(dt: float) -> void:
	if G.retreats.is_empty():
		return
	var broken: Array = []
	var lost: Array = []
	for r in G.retreats:
		var s = Game.by_id(r.id)
		if s == null or not s.alive:
			r.done = true
			continue
		r.age += dt
		if r.age < r.duration:
			continue
		r.done = true
		s.t = r.to
		s.role = "line"
		s.moveTarget = null
		if s.side == 0 and not r.has("fate") and r.to > G.F and G.F >= 0:
			# The trench he was making for is lost.
			lost.append([s, r])
			continue
		if s.wounded and s.side == 0:
			var end: Vector2 = r.path[-1]
			lay_down(s, r.to, end)
			_dress(s)
			continue
		s.fixedSpot = r.target.duplicate()
		for w in G.men:
			if w.alive and w.get("rescuedBy") == s.id:
				var at := Game.pos_of(w)
				lay_down(w, r.to, Vector2(at.x, at.y))
				_dress(w)
		s.idleNext = G.seconds + Game.rnd(12, 30)
		r.done = true
		if r.has("fate"):
			broken.append([s, r])
	G.retreats = G.retreats.filter(func(r): return not r.get("done", false))
	for pair in lost:
		var end: Vector2 = pair[1].path[-1]
		if pair[0].wounded:
			pair[0].injury = {"x": end.x, "y": end.y}
			Game.prisoners.taken(pair[0], pair[1].to)
		else:
			walk_to_billet(pair[0], G.F, end)
	# Deserters walk on, and a man gone over alone falls (Mutiny).
	for pair in broken:
		Game.mutiny.arrived(pair[0], pair[1])


func launch(side: int, ids: Array, stage: Variant = null, pace := "") -> void:
	G.timeSpeed = 1
	var from: int = G.F if side == 0 else G.F + 1
	var to: int = G.F + 1 if side == 0 else G.F
	var direction := 1.0 if side == 0 else -1.0
	var slot := {}
	var lanes := {}
	var starts := {}
	for id in ids:
		var s0 = Game.by_id(id)
		if stage != null and stage.has("origins"):
			starts[id] = stage.origins.get(id, Game.pos_of(s0))
		else:
			starts[id] = stage.starts.get(id, Game.pos_of(s0)) if stage != null else Game.pos_of(s0)
	var plan: Dictionary = stage.plan if stage != null and stage.has("plan") else ladder_plan(from, ids, starts)
	if stage != null and stage.has("pace"):
		pace = stage.pace
	if pace == "":
		pace = G.get("attackPace", "steady") if side == 0 else "steady"
	for i in ids.size():
		var s: Dictionary = Game.by_id(ids[i])
		var start: Dictionary = starts[s.id]
		slot[s.id] = i
		lanes[s.id] = {
			"x": assault_edge_x(from, start, direction) if stage != null else start.x,
			"y": start.y,
			"targetX": Game.trench_x_at(to, start.y) - direction * 12.0,
			"pace": pace,
		}
		if plan.has(s.id):
			lanes[s.id].merge(plan[s.id])
			lanes[s.id].facing = TrenchTerrain.facing(from)
			if plan[s.id].get("sap", false):
				lanes[s.id].y = plan[s.id].sapY
				lanes[s.id].targetX = Game.trench_x_at(to, plan[s.id].sapY) - direction * 12.0
		Game.clear_billet_movement(s)
		s.role = "assault"
		s.job = null
	G.assault[side] = {
		"ids": ids.duplicate(), "slot": slot, "lanes": lanes, "side": side, "from": from, "to": to,
		"pos": 0.0, "oldPos": 0.0, "elapsed": 0.0, "returning": false, "engaged": false,
		"engageTime": 0.0, "resolveClock": 0.0, "clash": 0.0,
		"contactAttackers": 0, "contactDefenders": 0, "n": ids.size(), "n0": ids.size(),
		"mgLoss": 0, "cond0": G.trenches[to].cond, "wire0": 0.0, "wirePen": 0.0,
		"approachGrenades": 0, "repulseCounted": false, "pace": pace, "crossTime": cross_time(from, to) * PACES[pace].time,
	}
	Game.vision.invalidate()
	Game.assault_launched.emit(side)


func end_assault(side: int, cool: float) -> void:
	var a = G.assault[side]
	if a != null:
		_count_actions(a)
	if side == 1 and a != null and a.to <= G.F and (a.returning or a.ids.is_empty()):
		Game.command.record_result("repulse")
	G.assault[side] = null
	if side == 0:
		G.sides[0].cool.attack = maxf(600.0, cool)
	else:
		G.ai.timer = Game.rnd(1200, 1800)
		G.ai.phase = "wait"
		Game.buildup.on_assault_end()


## Every man of ours who comes through an assault (going over, or holding
## the trench it fell on) has one more action behind him; after
## VETERAN_ACTIONS he is a veteran.
func _count_actions(a: Dictionary) -> void:
	var through: Array = []
	if a.side == 0:
		through = a.ids.map(func(id): return Game.by_id(id))
	elif a.to <= G.F:
		through = Game.in_t(a.to, 0)
	for s in through:
		if s != null and s.alive and s.side == 0:
			s.actions = int(s.get("actions", 0)) + 1
			if int(s.actions) == VETERAN_ACTIONS:
				Game.msg("%s has come through %d actions: the men look to him now." % [label(s), VETERAN_ACTIONS])


static func veteran(s: Dictionary) -> bool:
	return int(s.get("actions", 0)) >= VETERAN_ACTIONS


func send_home(side: int, a: Dictionary, lost: int) -> void:
	for id in a.ids:
		var s = Game.by_id(id)
		if s == null or not s.alive:
			continue
		if s.rescuedBy != null and Game.by_id(s.rescuedBy) != null and Game.by_id(s.rescuedBy).alive:
			# Carried the rest of the way by the man who has him.
			s.role = "down"
			s.t = a.from
			continue
		var start := assault_soldier_position(a, s)
		var preferred: float = s.fixedSpot.y if s.fixedSpot is Dictionary else start.y
		var target = Game.choose_waiting_spot(a.from, preferred, [s.id])
		if target == null:
			target = Game.trench_billet(a.from, preferred)
		s.t = a.from
		begin_retreat_walk(s, a.from, start, target, false)
		s.rescuedBy = null
		if side == 0:
			s.fat = clampf(s.fat + 10, 0, 100)
			if lost >= a.n / 2.0:
				s.shaken = 30.0


func assault_why(a: Dictionary) -> String:
	var w := []
	w.append("%d of %d reached the trench" % [a.contactAttackers, a.n0] if a.contactAttackers else "none of the %d reached the trench" % a.n0)
	if a.mgLoss:
		w.append("%d were hit by the machine gun in the open" % a.mgLoss)
	if a.wire0 > 50:
		w.append("the wire was uncut")
	if a.contactDefenders:
		w.append("defenders resisted inside the trench; their full strength was unconfirmed")
	if a.cond0 > 60:
		w.append("the parapet was largely intact")
	return "Why: " + "; ".join(w) + "."


func begin_trench_fight(side: int, a: Dictionary) -> void:
	if a.engaged:
		return
	a.engaged = true
	if a.get("pace", "steady") == "rush":
		for id in a.ids:
			var s = Game.by_id(id)
			if s != null:
				s.fat = clampf(s.fat + RUSH_WINDED, 0, 100)
	Game.vision.invalidate()
	a.engageTime = 0.0
	a.resolveClock = 0.0
	a.clash = 0.0
	a.contactAttackers = a.ids.filter(func(id): return Game.by_id(id) != null and Game.by_id(id).alive).size()
	a.contactDefenders = Game.in_t(a.to, 1 - side).filter(func(s): return not s.wounded).size()
	a.wire0 = G.trenches[a.to].wire
	a.wirePen = 0.3 * a.wire0 / 100.0
	if a.wire0 > 50 and a.contactDefenders:
		Game.msg("The wave is hung up in uncut wire at the parapet and gets into the trench piecemeal." if side == 0 else "The enemy wave is caught in your wire as it reaches the parapet.")
	if not a.contactDefenders:
		Game.msg("The wave reaches the %s and checks the position." % Game.tn(a.to))
		return
	if side == 0:
		Game.msg("Your men reach the %s. Enemy defenders rise from cover: the trench is now contested." % Game.tn(a.to))
		Game.toast("Trench contested — close fighting underway")
	else:
		Game.msg("Enemy troops get into your %s. Both sides are fighting inside the trench." % Game.tn(a.to))
		Game.toast("Your trench is contested")


func withdraw_from_trench(side: int, a: Dictionary, reason: String) -> void:
	if a.returning:
		return
	for id in a.ids:
		var s = Game.by_id(id)
		var lane = a.lanes.get(id)
		if s != null and lane != null:
			var p := assault_soldier_position(a, s)
			lane.targetX = p.x
			lane.y = p.y
	a.engaged = false
	a.returning = true
	var lost: int = a.n - a.ids.size()
	if side == 0:
		Game.msg("The assault is forced out of the %s after %s. The survivors withdraw under fire. %s" % [Game.tn(a.to), reason, assault_why(a)])
		Game.toast("Assault withdrawing after losses")
	else:
		Game.msg("The enemy breaks off the fight in your %s after %s. Their survivors retreat." % [Game.tn(a.to), reason])
		a.repulseCounted = true
		G.sides[0].morale = clampf(G.sides[0].morale + 6, 0, 100)
	G.sides[1 - side].morale = clampf(G.sides[1 - side].morale + 3, 0, 100)
	if side == 0 and lost >= a.n / 2.0:
		for id in a.ids:
			var s = Game.by_id(id)
			if s != null and s.alive:
				s.shaken = 30.0


func _fit_attackers(a: Dictionary) -> Array:
	return a.ids.map(Game.by_id).filter(func(s): return s != null and s.alive and not s.wounded)


func _attack_power(side: int, a: Dictionary, att: Array) -> float:
	return maxf(0.1, sum_w(att) * (0.65 + G.sides[side].morale / 200.0) * (1.0 - a.wirePen))


func _defence_power(def: int, T: Dictionary, defs: Array) -> float:
	return maxf(0.1, sum_w(defs) * (0.65 + G.sides[def].morale / 200.0) * (0.7 + 0.3 * T.cond / 100.0) \
		* (0.6 + 0.4 * T.consol / 100.0) * (1.2 if def == 0 and G.standTo else 1.0))


func trench_fight_step(side: int, a: Dictionary, step: float) -> void:
	if not a.engaged or a.returning:
		return
	var def := 1 - side
	var T: Dictionary = G.trenches[a.to]
	var att := _fit_attackers(a)
	var defs := Game.in_t(a.to, def).filter(func(s): return not s.wounded)
	if att.is_empty():
		withdraw_from_trench(side, a, "the attackers could no longer continue")
		return
	a.engageTime += step
	if defs.is_empty():
		a.resolveClock += step
		if a.resolveClock >= 2.2 and G.assault[side] == a:
			Game.msg("The last fit defenders are down or fleeing. Your men secure the %s." % Game.tn(a.to) if side == 0 else "Your defenders are overcome in the %s; the enemy takes the position." % Game.tn(a.to))
			capture(side, a, att)
		return
	a.resolveClock = 0.0
	var att_power := _attack_power(side, a, att)
	var def_power := _defence_power(def, T, defs)
	a.clash += step
	if a.clash >= 4.2:
		a.clash = 0.0
		var hit_att := def_power / (att_power + def_power)
		var victim: Dictionary = Game.pick(att) if Game.rng.randf() < hit_att else Game.pick(defs)
		var p := Game.pos_of(victim)
		# The blow comes from the nearest man on the other side.
		var foes: Array = defs if victim in att else att
		var nearest: Dictionary = foes[0]
		for f in foes:
			var q := Game.pos_of(f)
			if Vector2(q.x - p.x, q.y - p.y).length() < Vector2(Game.pos_of(nearest).x - p.x, Game.pos_of(nearest).y - p.y).length():
				nearest = f
		strike(nearest, victim)
		casualty(victim, p.x, p.y, "in the trench fighting")
		T.cond = maxf(0.0, T.cond - Game.rnd(0.8, 2.2))
		att = _fit_attackers(a)
		defs = Game.in_t(a.to, def).filter(func(s): return not s.wounded)
		if att.is_empty():
			withdraw_from_trench(side, a, "the attackers could no longer continue")
			return
		if defs.is_empty():
			a.resolveClock = 0.0
			return
		att_power = _attack_power(side, a, att)
		def_power = _defence_power(def, T, defs)
	if a.engageTime >= 14 and defs.size() <= maxi(1, floori(a.contactDefenders * 0.35)) and att_power > def_power * 1.45:
		Game.msg("The remaining defenders break and retreat from the %s under the pressure of your assault." % Game.tn(a.to) if side == 0 else "Your line gives way after sustained close fighting; the defenders fall back.")
		capture(side, a, att)
		return
	if a.engageTime >= 16 and att.size() <= maxi(1, floori(a.contactAttackers * 0.35)) and def_power > att_power * 1.12:
		withdraw_from_trench(side, a, "sustained casualties")
		return
	if a.engageTime >= 70:
		if att_power > def_power * 1.2:
			Game.msg("After a prolonged fight, the enemy defenders abandon the %s." % Game.tn(a.to) if side == 0 else "After a prolonged fight, your exhausted defenders are driven from the %s." % Game.tn(a.to))
			capture(side, a, att)
		else:
			withdraw_from_trench(side, a, "an exhausting, unsuccessful close fight")


func capture(side: int, a: Dictionary, att: Array) -> void:
	var def := 1 - side
	var t: int = a.to
	var T: Dictionary = G.trenches[t]
	for gun in guns(t):
		destroy_gun(t, gun.index, true, "the capture of the emplacement")
	var losers: Array = G.men.filter(func(s): return s.alive and s.side == def and s.t == t and not (s.role in Config.OFF_MAP))
	if side == 0:
		var next := t + 1
		var surrendered := Game.prisoners.surrender(losers, t, att)
		losers = losers.filter(func(s): return not surrendered.has(s))
		for s in losers:
			if next > 5:
				s.alive = false
				continue
			var start := Game.pos_of(s)
			var target = Game.choose_waiting_spot(next, s.fixedSpot.y if s.fixedSpot is Dictionary else start.y, [s.id])
			if target == null:
				target = Game.trench_billet(next, Config.BILLET_ROWS[(s.id + 3) % Config.BILLET_ROWS.size()])
			begin_retreat_walk(s, next, start, target)
	else:
		var back := t - 1
		var cut := back >= 0 and Game.link_state(back) == "cut"
		var left := 0
		for s in losers:
			G.selection.erase(s.id)
			if back < 0:
				s.alive = false
				continue
			if s.wounded and cut:
				left += 1
				Game.prisoners.taken(s, t)
				continue
			if cut and Game.rng.randf() < Prisoners.TAKEN_FIT:
				Game.prisoners.taken(s, t)
				continue
			var start := Game.pos_of(s)
			if cut and Game.rng.randf() < 0.3:
				casualty(s, start.x, start.y, "retreating over open ground")
			if not s.alive or s.role == "down":
				continue
			var target = Game.choose_waiting_spot(back, s.fixedSpot.y if s.fixedSpot is Dictionary else start.y, [s.id])
			if target == null:
				target = Game.trench_billet(back, Config.BILLET_ROWS[(s.id + 3) % Config.BILLET_ROWS.size()])
			begin_retreat_walk(s, back, start, target, not cut)
		if left:
			Game.msg("%d wounded could not be carried back: the route was cut, and the enemy has them." % left)
	if side == 0:
		T.captured = true
	G.F += 1 if side == 0 else -1
	Game.duties.clear_rescues()
	Game.command.record_result("capture" if side == 0 else "lost")
	for s in G.men:
		if s.alive and s.role == "down":
			if side == 0:
				# The ground they lie on is ours now: bearers fetch them from
				# there, from whichever trench is nearer.
				var at := Game.pos_of(s)
				lay_down(s, t if t == 0 or absf(at.x - Config.XS[t]) < absf(at.x - Config.XS[t - 1]) else t - 1, Vector2(at.x, at.y))
			else:
				s.rescuedBy = null
				Game.prisoners.taken(s, t)
	for s in att:
		s.t = t
		s.role = "line"
		if side == 0:
			s.fat = clampf(s.fat + 10, 0, 100)
			if s.xp < 2:
				s.xp += 1
	for id in a.ids:
		var s = Game.by_id(id)
		if s != null and s.alive and s.role == "assault":
			s.t = t
			s.role = "line"
			s.rescuedBy = null
	T.consol = 0.0
	T.supp = 0.0
	T.stranded = false
	T.wire = 0.0
	T.wireSections.fill(0.0)
	T.wireAggregate = 0.0
	T.op = false
	T.rifleStock = floori(T.rifleStock * 0.25)
	G.sides[side].morale = clampf(G.sides[side].morale + 10, 0, 100)
	G.sides[def].morale = clampf(G.sides[def].morale - moral_loss(12, def), 0, 100)
	G.selection = []
	end_assault(side, 600)
	G.sides[0].cool.attack = 600.0
	Game.settle_friendly_billets()
	Game.vision.invalidate(true)
	G.ai.timer = Game.rnd(600, 900)
	if side == 0:
		G.ai.phase = "wait"
	Game.front_changed.emit()
	if side == 0:
		if G.F >= 5:
			Game.finish("Victory. Your survivors hold the final enemy trench.", true)
			return
		var name: String = Config.TN[t]
		Game.msg("%s captured by %d men. It is not secure: dig in, bring ammunition and men forward, crew the gun. A counterattack will come." % [name.left(1).to_upper() + name.substr(1), att.size()])
		Game.toast("Trench captured — consolidate before the counterattack")
	else:
		if G.F < 0:
			Game.finish("The enemy has overrun your supply line. The sector is lost.", false)
			return
		Game.msg("The enemy takes your %s. Your men fall back one line." % Config.TN[t])
		Game.toast("Trench lost")


## Ports rescueWoundedOnRecall(): a returning wave carries in wounded it passes.
func rescue_wounded_on_recall(side: int, a: Dictionary, old_pos: float, new_pos: float) -> void:
	if side != 0 or not a.returning:
		return
	var x0 := assault_x(a, old_pos)
	var x1 := assault_x(a, new_pos)
	var lo := minf(x0, x1) - 18.0
	var hi := maxf(x0, x1) + 18.0
	for w in G.men:
		if not w.alive or not w.wounded or w.get("injury") == null or w.get("rescuedBy") != null or w.side != side:
			continue
		if w.injury.x < lo or w.injury.x > hi:
			continue
		var near := false
		for id in a.ids:
			var s = Game.by_id(id)
			if s != null and absf(w.injury.y - assault_soldier_position(a, s).y) < 46.0:
				near = true
				break
		if not near:
			continue
		var carrier = null
		for id in a.ids:
			var s = Game.by_id(id)
			if s != null and s.alive and not s.wounded and not a.ids.any(func(other): return Game.by_id(other) != null and Game.by_id(other).get("rescuedBy") == s.id):
				carrier = s
				break
		if carrier == null:
			continue
		w.rescuedBy = carrier.id
		w.role = "assault"
		w.t = a.from
		a.slot[w.id] = a.ids.size() % 10
		a.ids.append(w.id)
		a.n += 1
		Game.msg("%s stops to carry wounded %s back to the trench." % [label(carrier), label(w)])


## The per-tick assault update from tick().
func assault_step(dt: float) -> void:
	for side in 2:
		var a = G.assault[side]
		if a == null:
			continue
		if a.ids.is_empty():
			if side == 0:
				Game.msg(("No fit attackers remain in the contested trench." if a.engaged else "No fit attackers remain in the open.") + " " + assault_why(a))
			else:
				Game.msg("The last enemy attacker is brought down inside your trench. The position is secure again." if a.engaged else "The enemy attack is cut down before it reaches your wire.")
				if not a.repulseCounted:
					G.sides[0].morale = clampf(G.sides[0].morale + 6, 0, 100)
			end_assault(side, 10)
			continue
		a.oldPos = a.pos
		a.elapsed += dt
		if not a.engaged:
			# Nobody creeps home from hole to hole.
			var pace: float = pace_of(a).time
			if a.returning:
				pace = minf(pace, 1.0)
			a.pos = clampf(a.pos + (-1.0 if a.returning else 1.0) * dt / (cross_time(a.from, a.to) * pace), 0.0, 1.0)
		rescue_wounded_on_recall(side, a, a.oldPos, a.pos)
		if a.returning and a.pos <= 0:
			send_home(side, a, a.n - a.ids.size())
			Game.msg("The survivors of the assault are back in their trench." if side == 0 else "The enemy survivors disappear back into their own line.")
			end_assault(side, 6)
		elif not a.returning and a.pos >= 1:
			a.pos = 1.0
			begin_trench_fight(side, a)


# ---------- friendly orders (orders.js, scripted-campaign-and-saves.js) ----------

## Why an assault cannot be ordered now, or "" when it can.
func attack_blocker() -> String:
	var men := Game.selected_men()
	var fit := men.filter(func(s): return Duties.on_duty(s) and Game.soldier_morale(s) >= 20)
	if G.F + 1 > 5:
		return "There is no enemy trench left to attack."
	if men.is_empty() or fit.is_empty():
		return "Select fit riflemen in the front line."
	if men.any(func(s): return s.t != G.F or not Duties.on_duty(s)):
		return "Only riflemen in the front line can go over the top."
	if G.attackPending or G.assault[0] != null or G.assault[1] != null:
		return "An assault is already under way."
	if G.sides[0].cool.attack > 0:
		return "The company needs %d more seconds before another assault." % ceili(G.sides[0].cool.attack)
	if G.trenches[G.F].consol < 100:
		return "Consolidate the %s before attacking from it." % Game.tn(G.F)
	return ""


## Ports order('attack'): the whistle, a short wait at the parapet, then the wave goes over.
func order_attack() -> bool:
	var blocker := attack_blocker()
	if blocker != "":
		Game.toast(blocker)
		return false
	if Game.duties.hold_for_sleepers("assault", {}, Game.selected_men()):
		return true
	var fit := Game.selected_men().filter(func(s): return not s.wounded and s.role == "line" and Game.soldier_morale(s) >= 20)
	var ids: Array = fit.map(func(s): return s.id)
	var starts := {}
	for s in fit:
		starts[s.id] = Game.pos_of(s)
		Game.clear_billet_movement(s)
	Game.set_selection([])
	stage_attack(ids, starts)
	Game.msg("Whistle sounded. The assault party forms along the forward parapet; the attack will go over when the runners return.")
	Game.toast("Attack forming at the parapet")
	return true


## The party forms at the ladders: each man walks along the trench to his
## place in the queue on the fire step; the attack goes when the runners return.
func stage_attack(ids: Array, starts: Dictionary) -> void:
	var plan := ladder_plan(G.F, ids, starts)
	var targets := {}
	var durations := {}
	for id in ids:
		var q := ladder_queue_point(G.F, plan[id])
		targets[id] = {"x": q.x, "y": q.y}
		durations[id] = maxf(1.8, Vector2(starts[id].x, starts[id].y).distance_to(q) / 30.0)
	G.attackStage = {"ids": ids.duplicate(), "starts": starts, "origins": starts.duplicate(true), "from": G.F, "age": 0.0,
		"dur": 1.8, "plan": plan, "targets": targets, "durations": durations, "pace": G.get("attackPace", "steady")}
	G.attackPending = true
	G.timeSpeed = 1
	Game.sound_event.emit("whistle", Config.XS[G.F], 0)
	Game.later(Game.rnd(8, 14) + (4.0 if G.F > 0 and isolated(G.F) else 0.0) * 2.0, "assault", {"ids": ids, "from": G.F, "to": G.F + 1})


## Ports the "assault" case of dispatchPending().
func dispatch_assault(data: Dictionary) -> void:
	G.attackPending = false
	var ready: Array = data.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and not s.wounded and Game.soldier_morale(s) >= 20 and s.role in ["line", "assaultAssembly"] and s.t == data.from)
	if G.F != data.from or G.assault[0] != null or G.assault[1] != null or ready.is_empty():
		G.attackStage = null
		Game.msg("The assault order arrives late; no assigned soldier remains ready. The attack is stood down.")
		return
	var stage = G.attackStage
	G.attackStage = null
	launch(0, ready, stage)
	Game.campaign.on_assault_launched()
	Game.msg("One soldier climbs out and advances toward the %s." % Game.tn(data.to) if ready.size() == 1 else "%d men climb out and advance toward the %s." % [ready.size(), Game.tn(data.to)])


func can_recall() -> bool:
	var a = G.assault[0]
	return a != null and not a.returning and a.pos < 0.84


func order_recall() -> void:
	if not can_recall():
		return
	G.assault[0].returning = true
	Game.msg("Recall sounded. The wave turns back toward its own trench.")


func isolated(t: int) -> bool:
	for link in t:
		if Game.link_state(link) == "cut":
			return true
	return false


# ---------- grenades (grenades.js) ----------

func grenade_fit(s: Variant) -> bool:
	return s != null and s.alive and not s.wounded and s.role in ["assault", "line"] and s.grenades > 0 \
		and G.seconds >= s.grenadeReady and Game.soldier_morale(s) >= 20


func grenade_throw(s: Dictionary, x: float, y: float) -> bool:
	var p := Game.pos_of(s)
	if Vector2(x - p.x, y - p.y).length() > GRENADE_RANGE or not s.alive or s.wounded or s.grenades <= 0 or G.seconds < s.grenadeReady:
		return false
	s.grenades -= 1
	s.grenadeReady = G.seconds + 5.0
	s.grenadeThrowUntil = G.seconds + 0.32
	var spread: float = 4.0 + s.fat / 25.0
	G.grenadeShots.append({
		"side": s.side, "throwerId": s.id, "ox": p.x, "oy": p.y,
		"tx": x + Game.rnd(-spread, spread), "ty": clampf(y + Game.rnd(-spread, spread), 0, 520), "at": G.seconds,
	})
	return true


func grenade_safe_target(side: int, x: float, y: float) -> bool:
	for s in G.men:
		if s.alive and not s.wounded and s.side == side and not (s.role in Config.OFF_MAP):
			var p := Game.pos_of(s)
			if Vector2(p.x - x, p.y - y).length() < 31.0:
				return false
	return true


func grenade_auto_step() -> void:
	if not G.assault.any(func(a): return a != null and not a.returning):
		return
	for side in 2:
		if not G.grenadeNextAt[side]:
			G.grenadeNextAt[side] = G.seconds + Game.rnd(1.5, 3)
		if G.seconds < G.grenadeNextAt[side]:
			continue
		var choices := []
		var attack = G.assault[side]
		var defence = G.assault[1 - side]
		# An assault party can bomb a suspected trench before its hidden defenders rise.
		if attack != null and not attack.returning and not attack.engaged and attack.approachGrenades < 2:
			for id in attack.ids:
				var s = Game.by_id(id)
				if not grenade_fit(s):
					continue
				var p := Game.pos_of(s)
				var target := {"x": Game.trench_x_at(attack.to, p.y), "y": p.y}
				var distance := Vector2(target.x - p.x, target.y - p.y).length()
				if distance >= 50 and distance <= GRENADE_RANGE and grenade_safe_target(side, target.x, target.y):
					choices.append({"s": s, "target": target, "attack": attack})
		# Sentries throw at a visible approaching wave, not into their own trench melee.
		if defence != null and not defence.returning:
			for s in Game.in_t(defence.to, side):
				if not grenade_fit(s) or s.role != "line":
					continue
				var p := Game.pos_of(s)
				for id in defence.ids:
					var target = Game.by_id(id)
					if target == null or not target.alive or target.wounded or not Game.vision.can_see(s, target):
						continue
					var q := Game.pos_of(target)
					var distance := Vector2(q.x - p.x, q.y - p.y).length()
					if distance < 33 or distance > GRENADE_RANGE or smoked(p.x, p.y, q.x, q.y) or not grenade_safe_target(side, q.x, q.y):
						continue
					choices.append({"s": s, "target": q})
					break
		if not choices.is_empty():
			var choice: Dictionary = Game.pick(choices)
			if grenade_throw(choice.s, choice.target.x, choice.target.y):
				if choice.has("attack"):
					choice.attack.approachGrenades += 1
				G.grenadeNextAt[side] = G.seconds + Game.rnd(8, 12)
				continue
		G.grenadeNextAt[side] = G.seconds + 1.5


func grenade_blast(shot: Dictionary) -> void:
	var x: float = shot.tx
	var y: float = shot.ty
	Game.artillery.add_crater(x, y, {"grenade": true})
	G.grenadeBursts.append({"x": x, "y": y, "at": G.seconds})
	Game.grenade_burst.emit(x, y)
	Game.sound_event.emit("grenade", x, 0)
	var inside := -1
	for t in 6:
		if absf(x - Game.trench_x_at(t, y)) < 23.0:
			inside = t
			break
	for s in G.men.filter(func(s): return s.alive and not s.wounded and not (s.role in Config.OFF_MAP) and s.role != "hospital"):
		var p := Game.pos_of(s)
		var distance := Vector2(p.x - x, p.y - y).length()
		if distance > GRENADE_BLAST:
			continue
		var shelter_line := -1
		for t in 6:
			if absf(p.x - Game.trench_x_at(t, p.y)) < 23.0:
				shelter_line = t
				break
		var trench_cover := shelter_line >= 0 and inside != shelter_line
		var chance := (0.58 - 0.38 * distance / GRENADE_BLAST) * (0.28 if trench_cover else 1.0)
		s.shaken = maxf(s.shaken, 8.0 if distance < 12 else 4.0)
		s.morale = clampf(Game.soldier_morale(s) - (2 if distance < 12 else 1), 0, 100)
		if Game.rng.randf() < chance:
			casualty(s, p.x, p.y, "in a grenade blast")
	if inside >= 0:
		var T: Dictionary = G.trenches[inside]
		T.cond = maxf(0.0, T.cond - 2.5 * (1.0 - 0.12 * T.upgrade))
		T.supp = maxf(T.supp, 1.5)
	for t in 6:
		if absf(x - wire_x(t)) < 17 and G.trenches[t].wire > 0:
			var cut := cut_wire(t, y, 22)
			if cut > 0 and Game.owner(t) == 0:
				Game.msg("Grenade fragments tear the %s wire near the burst." % Game.tn(t))
		for gun in guns(t):
			var gp := gun_position(t, gun.index)
			var d := Vector2(x - gp.x, y - gp.y).length()
			if d > 19 or gun.mgDestroyed:
				continue
			gun.mgCondition = maxf(0.0, gun.mgCondition - (55.0 if d < 9 else 25.0))
			gun.mgJam = maxf(gun.mgJam, G.seconds + 10.0)
			if gun.mgCondition <= 0:
				destroy_gun(t, gun.index, Game.owner(t) == 0 or (G.assault[0] != null and G.assault[0].engaged and G.assault[0].to == t), "a hand grenade")
			elif Game.owner(t) == 0:
				Game.msg("Grenade fragments jam gun %d in %s for a few seconds." % [gun.index + 1, Game.tn(t)])
	if shot.side == 0:
		Game.msg("The grenade bursts inside a friendly trench. Check your men and the parapet." if inside >= 0 and Game.owner(inside) == 0 else "The grenade bursts. Enemy losses, if any, remain unconfirmed.")
	elif x < 650:
		Game.msg("An enemy grenade bursts near your line.")


func grenade_step(dt: float) -> void:
	for shot in G.grenadeShots:
		if not shot.get("exploded", false) and G.seconds - shot.at >= GRENADE_FUSE:
			shot.exploded = true
			grenade_blast(shot)
	G.grenadeShots = G.grenadeShots.filter(func(shot): return not shot.get("exploded", false))
	G.grenadeBursts = G.grenadeBursts.filter(func(b): return G.seconds - b.at < 1.85)
	G.grenadeTransfer += dt
	if G.grenadeTransfer >= GRENADE_TRANSFER:
		G.grenadeTransfer -= GRENADE_TRANSFER
		for entry in [[0, 1, 0], [5, 4, 4]]:
			var side := 0 if entry[0] == 0 else 1
			if Game.stock_line(entry[0], side) and Game.stock_line(entry[1], side) and Game.link_state(entry[2]) != "cut":
				var n := mini(G.trenches[entry[0]].grenadeStock, 1 if Game.link_state(entry[2]) == "damaged" else 2)
				G.trenches[entry[0]].grenadeStock -= n
				G.trenches[entry[1]].grenadeStock += n
	for s in G.men:
		if not s.alive or s.wounded or s.role != "line" or not Game.stock_line(s.t, s.side) or s.grenades >= GRENADE_CARRY:
			s.grenadeIssue = 0.0
			continue
		var T: Dictionary = G.trenches[s.t]
		if T.grenadeStock <= 0:
			s.grenadeIssue = 0.0
			continue
		s.grenadeIssue += dt
		while s.grenadeIssue >= GRENADE_ISSUE and s.grenades < GRENADE_CARRY and T.grenadeStock > 0:
			s.grenadeIssue -= GRENADE_ISSUE
			s.grenades += 1
			T.grenadeStock -= 1
	grenade_auto_step()


# ---------- enemy (enemy-actions.js) ----------

func ai(step: float) -> void:
	var A: Dictionary = G.ai
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty]
	var ft: int = G.F + 1
	if G.F < 0 or ft > 5:
		return
	Game.artillery.enemy_gas_check(step)
	Game.raids.enemy_raid_check(step)
	A.shuffle -= step
	if A.shuffle <= 0:
		A.shuffle = 45.0
		for t in range(ft, 6):
			var here := Game.in_t(t, 1)
			if gun_crew(t, 0).is_empty() and here.size() > 1:
				for c in here:
					if c.role == "line":
						c.role = "mg"
						c.mgGun = 0
						break
		for t in range(ft, 5):
			var here := Game.in_t(t, 1).filter(func(s): return s.role == "line").size()
			var want: int = level.enemyFrontTarget if t == ft else 3
			var back := Game.in_t(t + 1, 1).filter(func(s): return s.role == "line")
			if here < want and back.size() > (0 if t + 1 == 5 else 1) and Game.link_state(t) != "cut" \
					and not G.moves.any(func(m): return m.side == 1 and m.to == t):
				Game.start_move(back.slice(0, mini(2, want - here)).map(func(s): return s.id), t + 1, t, 1)
	A.reinf -= step
	if A.reinf <= 0:
		A.reinf = Game.rnd(600, 900)
		var e: Dictionary = G.sides[1]
		if e.reserve > 0 and G.men.filter(func(s): return s.alive and s.side == 1).size() < 18:
			var n := mini(3, e.reserve)
			e.reserve -= n
			for i in n:
				Game.mk(1, 5)
	if G.assault[1] != null:
		return
	A.timer -= step * (level.enemyRate if A.phase == "wait" else 1.0)
	var ready := Game.in_t(ft, 1).filter(func(s): return s.role == "line" and not s.wounded)
	if A.phase == "wait" and G.fog > 0.5 and A.timer > 6 and A.timer < 720 * level.enemyRate and ready.size() >= 4 \
			and G.assault[0] == null and not G.attackPending and G.eraid == null:
		A.timer = 6.0
	if A.phase == "wait" and A.timer <= 6:
		if ready.size() < level.enemyMin or G.assault[0] != null or G.attackPending or G.eraid != null:
			A.timer = 180.0
			return
		A.phase = "warned"
		A.timer = (55.0 if G.trenches[G.F].op else 35.0) + Game.buildup.warned_bonus()
		# A ranging shell on the front line is the only warning, unless scouting
		# saw the build-up coming (Buildup).
		Game.artillery.fire_at_trench(G.F)
		Game.buildup.on_warned()
	elif A.phase == "warned" and A.timer <= 0:
		if G.assault[0] != null or G.attackPending:
			A.timer = 90.0
			return
		if ready.size() < level.enemyMin:
			A.phase = "wait"
			A.timer = 240.0
			if Game.raids.current_reports().any(func(q): return q.source != "Sentry inspection"):
				Game.msg("The reported enemy preparations have not resulted in an assault this watch.")
			return
		var n := maxi(level.enemyMin, ceili(ready.size() * level.enemyShare))
		# (The sandbox can name the pace.)
		var pace: String = A.get("pace", "")
		A.erase("pace")
		if pace == "":
			pace = enemy_pace()
		launch(1, ready.slice(0, n).map(func(s): return s.id), null, pace)
		Game.buildup.on_launch()
		Game.msg("The enemy is coming over! " + ENEMY_COMING[pace] % [n, Game.tn(G.F)])
		Game.toast({"rush": "Enemy assault — they are rushing us", "steady": "Enemy assault", "cautious": "Enemy assault — creeping forward"}[pace])


## Whether the enemy really is about to come over within `within` seconds:
## warned, or near the end of its wait with enough men ready to go. A wait
## held over for want of men is no warning (AtmosphereOverlay).
func assault_coming(within: float) -> bool:
	var A: Dictionary = G.ai
	if G.F < 0 or G.F + 1 > 5 or G.assault[1] != null or G.assault[0] != null or G.attackPending:
		return false
	if A.phase == "warned":
		return true
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty]
	if A.phase != "wait" or A.timer <= 0.0 or A.timer / maxf(0.01, float(level.enemyRate)) >= within:
		return false
	var ready := Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line" and not s.wounded)
	return ready.size() >= int(level.enemyMin)


# ---------- simStep (simulation.js) ----------

## Repairs a communication route by amount (mwRepairRoute).
func repair_route(i: int, kind: String, amount: float) -> void:
	var route: Dictionary = G.links[i].routes[kind]
	route.hp = minf(100.0, route.hp + amount)
	G.links[i].hp = maxf(G.links[i].routes.top.hp, G.links[i].routes.bottom.hp)


func sim_step(step: float) -> void:
	var p: Dictionary = G.sides[0]
	var e: Dictionary = G.sides[1]
	var F: int = G.F
	for k in p.cool:
		p.cool[k] = maxf(0.0, p.cool[k] - step)
	for T in G.trenches:
		T.supp = maxf(0.0, T.supp - step)
		T.mgClock = maxf(0.0, T.mgClock - step)
		T.cover = maxf(0.0, T.cover - step)
	# Machine guns: defensive fire on a wave in the open, and covering fire from the attackers' own gun.
	for side in 2:
		var a = G.assault[side]
		if a == null or a.ids.is_empty():
			continue
		var d: int = a.to
		var T: Dictionary = G.trenches[d]
		if gun_active(d) and T.mgClock <= 0 and a.pos > 0.08 and a.pos < 0.97:
			var crew := gun_crew(d)
			var defenders := Game.in_t(d, 1 - side).size()
			var candidates: Array = a.ids.map(Game.by_id).filter(func(s): return s != null and s.alive and open_gun_target(s) and Game.vision.gun_can_see(d, 0, s))
			if not candidates.is_empty():
				var target: Dictionary = Game.pick(candidates)
				var tp := Game.pos_of(target)
				var veteran := 1.15 if crew.any(func(s): return s.xp == 2) else 1.0
				T.mgAmmo = maxi(0, T.mgAmmo - 5)
				Game.vision.gun_fired(d, 0)
				T.mgClock = maxf(4.0, 18.0 / sqrt(maxi(1, defenders) * crew.size())) / veteran / gunner_readiness(d)
				var muzzle := gun_muzzle(d)
				_gun_bullet(1 - side, muzzle, Vector2(tp.x, tp.y), target.id, Game.rng.randf() < _gun_hit_chance(d, 0, muzzle, tp) * cover_factor(target))
		var O: Dictionary = G.trenches[a.from]
		if not a.returning and gun_active(a.from) and O.cover <= 0:
			O.cover = 12.0
			O.mgAmmo = maxi(0, O.mgAmmo - 5)
			Game.vision.gun_fired(a.from, 0)
			T.supp = maxf(T.supp, 1.0)
			_gun_bullet(side, gun_muzzle(a.from), Vector2(Config.XS[d], Game.rnd(120, 400)), 0, false)
		if a.engaged:
			trench_fight_step(side, a, step)
	if G.result != "":
		return
	_rearm_step(step)
	rifle_combat_step(step)
	_supply_flow(step, p, e, F)
	# Soldiers: shock and wounds lying out.
	for s in G.men:
		if not s.alive or s.side != 0:
			continue
		if s.role == "down" and s.get("rescuedBy") == null and s.get("injury") != null:
			s.bleed += step
			if s.bleed >= 420:
				casualty(s, s.injury.x, s.injury.y, "by his wounds, lying out between the lines")
				continue
		if s.shaken > 0:
			s.shaken = maxf(0.0, s.shaken - step * (0.2 if s.t < F else 0.08))
	for s in G.men:
		if not s.alive or s.side != 1 or s.wounded:
			continue
		var front: bool = s.t == G.F + 1 or s.role == "assault"
		if s.role == "assault":
			s.fat += 0.7 * step
		elif front:
			s.fat += 0.045 * step
		else:
			s.fat -= 0.035 * step
		s.fat = clampf(s.fat, 0, 100)
		s.morale = clampf(Game.soldier_morale(s) + (-0.003 if front else 0.004) * step, 0, 100)
	# Consolidation of captured trenches.
	for t in 6:
		var T: Dictionary = G.trenches[t]
		if T.consol >= 100:
			continue
		var o := Game.owner(t)
		var n := Game.in_t(t, o).filter(func(s): return not s.wounded and s.role != "work").size()
		var dig := mini(n, 6) * 0.08 * step
		T.consol = minf(100.0, T.consol + dig)
		var li := t - 1 if o == 0 else t
		if li >= 0 and li < 5 and G.links[li].hp < 100:
			for kind in ["top", "bottom"]:
				repair_route(li, kind, dig)
		if T.consol >= 100:
			T.cond = maxf(T.cond, 55.0)
			if o == 0:
				Game.msg("The %s is consolidated: parapet reversed, route to the rear dug." % Game.tn(t))
	# Enemy engineers work on their own.
	for i in range(F + 1, 5):
		for kind in ["top", "bottom"]:
			repair_route(i, kind, 0.08 * step)
	for t in range(F + 1, 6):
		if G.trenches[t].supp <= 0:
			G.trenches[t].cond = minf(100.0, G.trenches[t].cond + 0.03 * step)
	if F < 5 and F >= 0 and G.trenches[F + 1].supp <= 0:
		G.trenches[F + 1].wire = minf(100.0, G.trenches[F + 1].wire + 0.02 * step)
		sync_wire(F + 1)
	# Isolation and morale recovery.
	if F > 0 and isolated(F):
		G.iso += step
		if not G.isoWarned:
			G.isoWarned = true
			Game.msg("Your %s is cut off from the rear. No ammunition or rations are getting through." % Game.tn(F))
		if G.iso >= 180:
			G.iso = 0.0
			p.morale = clampf(p.morale - moral_loss(1), 0, 100)
	else:
		G.isoWarned = false
	G.regen += step
	if G.regen >= 180:
		G.regen = 0.0
		if p.rations > 0 and p.morale < 75 and G.assault[1] == null:
			p.morale += 1
		if e.morale < 75:
			e.morale += 1
	_enemy_spirit(e)
	ai(step)
	Game.purge_dead()
	if G.result != "" or G.assault.any(func(a): return a != null and a.engaged):
		return
	if p.morale <= 0:
		Game.finish("Morale collapses. Your company will not hold the line any longer.", false)
	elif not G.men.any(func(s): return s.alive and s.side == 0 and not s.wounded) and p.reserve < 6:
		Game.finish("There is no one left fit to hold the line.", false)
	elif not Sandbox.active() and e.morale <= 0:
		Game.finish("The enemy company breaks and abandons its trenches. The sector is yours.", true)
	elif not Sandbox.active() and not G.men.any(func(s): return s.alive and s.side == 1) and e.reserve <= 0:
		Game.finish("The enemy has no one left to hold the line. The sector is yours.", true)


## The enemy's morale as our sentries read it: a word each time it sinks a
## stage, so the captain knows when they are near breaking.
const SPIRIT := [[45.0, "shaken"], [25.0, "wavering"], [10.0, "close to breaking"]]


func enemy_spirit() -> String:
	var word := "steady"
	for stage in SPIRIT:
		if G.sides[1].morale <= stage[0]:
			word = stage[1]
	return word


func _enemy_spirit(e: Dictionary) -> void:
	var stage := SPIRIT.filter(func(x): return e.morale <= x[0]).size()
	if stage > int(G.get("spiritStage", 0)):
		Game.msg(["The enemy is shaken: their fire is ragged and stretchers pass behind the parapet all day.",
			"The enemy is wavering. Shouting is heard in their trench at night, and men have been seen walking to the rear.",
			"The enemy company is close to breaking. One more hard blow and they will abandon the sector."][stage - 1])
	G.spiritStage = stage


## Riflemen at a rear stock refill their pouches, one round every 2 s (supplyReadinessStep).
func _rearm_step(step: float) -> void:
	for x in G.men:
		if not x.alive:
			continue
		if not Game.stock_line(x.t, x.side) or x.wounded or x.role != "line" or x.rounds >= 10 \
				or G.assault.any(func(a): return a != null and a.engaged and a.to == x.t):
			x.reloadProgress = 0.0
			continue
		var T: Dictionary = G.trenches[x.t]
		if T.rifleStock <= 0:
			x.reloadProgress = 0.0
			continue
		x.reloadProgress += step
		while x.reloadProgress >= 2 and x.rounds < 10 and T.rifleStock > 0:
			x.reloadProgress -= 2
			x.rounds += 1
			T.rifleStock -= 1


## Ammunition is carried forward one trench at a time, every 18 s.
func _supply_flow(step: float, p: Dictionary, e: Dictionary, F: int) -> void:
	G.flow += step
	if G.flow < 18:
		return
	G.flow = 0.0
	G.flowN += 1
	var T: Array = G.trenches
	if Game.stock_line(1) and Game.link_state(0) != "cut" and T[0].rifleStock > 0 and T[1].rifleStock < 100 \
			and (Game.link_state(0) == "ok" or G.flowN % 2 == 0):
		var n := mini(5, mini(T[0].rifleStock, 100 - T[1].rifleStock))
		T[0].rifleStock -= n
		T[1].rifleStock += n
	if Game.stock_line(5, 1):
		T[5].rifleStock = mini(100, T[5].rifleStock + 5)
	if Game.stock_line(4, 1) and Game.link_state(4) != "cut" and T[5].rifleStock > 0 and T[4].rifleStock < 100:
		var n := mini(5, mini(T[5].rifleStock, 100 - T[4].rifleStock))
		T[5].rifleStock -= n
		T[4].rifleStock += n
	if F >= 0:
		if T[0].mgAmmo < 120 and p.mgReserve > 0:
			var n := mini(10, mini(120 - T[0].mgAmmo, p.mgReserve))
			T[0].mgAmmo += n
			p.mgReserve -= n
		for t in range(F, 0, -1):
			var st := Game.link_state(t - 1)
			if st != "cut" and T[t].mgAmmo <= 115 and T[t - 1].mgAmmo >= 5 and (st == "ok" or G.flowN % 2 == 0):
				T[t - 1].mgAmmo -= 5
				T[t].mgAmmo += 5
	if F < 5:
		if T[5].mgAmmo < 120 and e.mgReserve > 0:
			var n := mini(10, mini(120 - T[5].mgAmmo, e.mgReserve))
			T[5].mgAmmo += n
			e.mgReserve -= n
		for t in range(F + 1, 5):
			var st := Game.link_state(t)
			if st != "cut" and T[t].mgAmmo <= 115 and T[t + 1].mgAmmo >= 5 and (st == "ok" or G.flowN % 2 == 0):
				T[t + 1].mgAmmo -= 5
				T[t].mgAmmo += 5
