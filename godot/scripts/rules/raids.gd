class_name Raids
extends RefCounted
## Night raids, the enemy's raids on our wire, the night watch, the captain's
## intelligence and one-man reconnaissance patrols.
## Ports friendly-raids.js and patrol-integration.js (raids), enemyRaidCheck()
## and spotEnemyRaid() of enemy-actions.js, the enemy raids of night-watch.js,
## captain-intelligence.js, recon-reports.js and planned-recon.js.

## RAIDS: the three raid tasks.
const RAIDS := {"scout": "Scout their line", "wire": "Cut their wire", "mg": "Bomb the machine gun",
	"wiring": "Wiring party", "listen": "Listening post", "sap": "Sapping party", "recover": "Stretcher party"}
const RAID_ORDER: Array[String] = ["scout", "wire", "mg"]
## Night work in no man's land: not raids on the enemy, but jobs out in front
## of our own line that can only be done in the dark, and cost men if seen.
## A wiring party mends our entanglement; a listening post lies out and
## listens for digging, assembly and raiders coming over. A sapping party
## pushes a narrow trench out toward their line; a stretcher party brings in
## our wounded and dead lying out in front.
const WORK_ORDER: Array[String] = ["wiring", "listen", "sap", "recover"]
const WORK_NOTES := {
	"wiring": "2–4 men go out to our own wire and hammer in stakes and coils: +60% entanglement. The mallets carry; flares and their guns follow the noise.",
	"listen": "1–2 men crawl out and lie still for 90 s, listening. They may hear the enemy preparing an assault or a raid coming over, or mistake the wind for digging.",
	"sap": "2–4 men dig the sap further out from the front line, about 3% of no man's land a man each night. Parties going out move under cover inside it, and in an assault a file of men goes up it and over from its head, with less open ground to cross. Picks ring on stones; flares find the noise.",
	"recover": "2–4 men go out with stretchers to our men lying in front of the line. Each brings one in: a wounded man to the aid post before he bleeds to death, or a dead man to be buried behind the lines.",
}
## How far out each job goes (share of no man's land), and its exposure
## next to a raid at the enemy wire.
const WORK_REACH := {"wiring": 0.14, "listen": 0.32}
const WORK_EXPOSURE := {"wiring": 0.6, "listen": 0.3, "sap": 0.5, "recover": 0.45}
## The listening post listens every LISTEN_EVERY seconds; now and then it
## brings back digging that is not there.
const LISTEN_EVERY := 15.0
const LISTEN_FALSE := 0.15
const WIRING_GAIN := 60.0
## RAID_TASK_TIMING: seconds of work at the objective, and the grenade's flight and fuse.
const TASK_TIME := {"scout": 20.0, "wire": 42.0, "mg": 12.0, "wiring": 45.0, "listen": 90.0, "sap": 60.0, "recover": 25.0}
## The sap: dug out from our front line (SAP_FROM) in a zigzag at SAP_Y,
## SAP_PER_MAN of no man's land a man each night, until SAP_MAX, short of
## their wire. Men inside it are seen SAP_COVER as easily. In an assault from
## its trench a file of up to SAP_FILE_BASE + SAP_FILE_PER * length men goes up
## it and over from its head.
const SAP_FROM := 2
## Clear of the gun emplacement (Combat.GUN_POSITIONS) and the ladders.
const SAP_Y := 186.0
const SAP_PER_MAN := 0.03
const SAP_MAX := 0.6
const SAP_COVER := 0.2
const SAP_FILE_BASE := 2
const SAP_FILE_PER := 10.0
## Our dead lying out: how many before the sight and the smell wear the men.
const BODIES_WEAR := 2
const GRENADE_FLIGHT := 0.9
const GRENADE_FUSE := 0.7
## The raid crosses 86% of no man's land in 40 s.
const REACH := 0.86
const CROSSING := 40.0
const INTEL_TIME := 900.0
## How long an aerial observer's look keeps the enemy rear clear of fog.
const AERIAL_LOOK := 300.0
## How long a rumour from the enemy rear lingers, and the chance a look
## brings back something that is not there.
## Seconds a rumour lasts: about half a day of game time (1.5 game
## minutes a second), so yesterday's rumours are gone by the next look.
const RUMOUR_LIFE := 480.0
const FALSE_RUMOUR := 0.35
## Reports that tighten artillery scatter (MW_COMBAT.artillery).
const AIRCRAFT_SCATTER := 0.65
const SCOUTED_SCATTER := 0.7
const RECON_RATIONS := 2.0

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.garrisonSeen = null
	G.sap = 0.0
	G.burials = 0
	G.raid = null
	G.eraid = null
	G.raidRecords = []
	G.intel = 0.0
	G.ai.raidCool = 1200.0
	G.nightWatch.records = []
	G.nightWatch.serial = 0
	G.reconPlan = null
	G.reconMission = null
	G.captainKnowledge = fresh_knowledge()


## What is known of an enemy nobody has looked at yet.
static func fresh_knowledge() -> Dictionary:
	return {
		"serial": 0, "reports": [], "notes": [], "forecasts": [], "lastForecastDay": 0,
		"nextObservationAt": 0.0, "nextAircraftAt": 600.0, "shells": [], "lastWire": -1.0, "lastFront": -1,
	}


## Every frame.
func step(dt: float) -> void:
	if G.F < SAP_FROM and G.get("sap", 0.0) > 0.0:
		G.sap = 0.0
		Game.msg("With the front line lost, the sap is lost with it.")
	raid_step(dt)
	enemy_raid_step(dt)
	recon_plan_step()
	recon_return_step()
	intel_step()


static func is_work(obj: String) -> bool:
	return obj in WORK_ORDER


## How far out the party goes, as a share of no man's land.
static func reach(r: Dictionary) -> float:
	match r.obj:
		"sap":
			return maxf(0.04, float(Game.G.get("sap", 0.0)))
		"recover":
			return float(r.get("reach", 0.5))
	return float(WORK_REACH.get(r.obj, REACH))


# ---------- the sap ----------

## The sap's course across no man's land, zigzagging every 28 units once it is
## clear of the ladders and guns on either side.
static func sap_route(row := SAP_Y) -> Array:
	var a := Game.trench_x_at(SAP_FROM, row)
	var b := Game.trench_x_at(SAP_FROM + 1, row)
	var pts: Array = [Vector2(a, row)]
	var x := a + 50.0
	var i := 0
	while x < b - 40.0:
		pts.append(Vector2(x, row + (7.0 if i % 2 == 0 else -7.0)))
		x += 28.0
		i += 1
	pts.append(Vector2(b, row))
	return pts


## The share of the way across that the sap is dug, while it is ours.
func sap_length() -> float:
	return float(G.get("sap", 0.0)) if G.F == SAP_FROM else 0.0


## The sap's course as far as it is dug (share `upto` of the way).
static func sap_points(upto: float, row := SAP_Y, from_far := false) -> Array:
	var route := sap_route(row)
	if from_far:
		route.reverse()
	var a: float = route[0].x
	var way := signf(route[-1].x - a)
	var end_x: float = a + (route[-1].x - a) * upto
	var out: Array = [route[0]]
	for i in range(1, route.size()):
		var q: Vector2 = route[i]
		if (q.x - end_x) * way >= 0.0:
			var p: Vector2 = route[i - 1]
			out.append(p.lerp(q, absf(end_x - p.x) / maxf(0.001, absf(q.x - p.x))))
			break
		out.append(q)
	return out


## Where a man is in the sap, `at` of the way across.
static func sap_point(at: float) -> Vector2:
	var pts := sap_points(maxf(0.001, at))
	return pts[-1]


## How far the sap is dug, to draw: kept while we hold its trench.
func sap_drawn() -> float:
	if G.is_empty() or Game.central_sap_built():
		return 0.0
	return snappedf(float(G.get("sap", 0.0)), 0.01) if G.F >= SAP_FROM else 0.0


## The two ways through to a captured enemy front line, by their rows. They
## keep well away from the connections behind (rows 80 and 470), which the
## enemy could otherwise fire straight down, and they zigzag. The upper one
## takes up our night sap where it was left.
const LINK_ROWS := {"top": SAP_Y, "bottom": 305.0}
## How far the captured line is consolidated when the diggers meet.
const LINK_THROUGH := 30.0
## The digging is drawn in so many stages.
const LINK_STAGES := 8


## How far the ways through to the captured line are dug (0 to 1), from both
## ends at once; 1 is never drawn so, for then they are trenches.
func link_dug() -> float:
	if G.is_empty() or G.F < SAP_FROM + 1 or not G.trenches[SAP_FROM + 1].captured or Game.central_sap_built():
		return 0.0
	return floorf(clampf(G.trenches[SAP_FROM + 1].consol / LINK_THROUGH, 0.0, 1.0) * LINK_STAGES) / LINK_STAGES


## The faces being dug now: {t, pts}, the trench each party comes from and
## the course from it to its face.
func link_faces() -> Array:
	var courses := link_diggings()
	var out: Array = []
	for k in courses.size():
		# Once a party has met the other's work there is no more for it to do.
		if courses[k].size() > 1:
			out.append({"t": SAP_FROM + k % 2, "pts": courses[k]})
	return out


## From a man out in one of the diggings of trench t back to its mouth; empty
## for a man in the trench itself.
func way_out(t: int, start: Vector2) -> Array:
	if absf(start.x - Game.trench_x_at(t, start.y)) < 16.0:
		return []
	for face in link_faces():
		if face.t != t:
			continue
		for i in range(1, face.pts.size()):
			var near := Geometry2D.get_closest_point_to_segment(start, face.pts[i - 1], face.pts[i])
			if near.distance_to(start) < 12.0:
				var back: Array = face.pts.slice(0, i)
				back.reverse()
				return back
	return []


## What is dug of them so far: a course from either end of each.
func link_diggings() -> Array:
	var dug := link_dug()
	if dug <= 0.0:
		return []
	var out: Array = []
	for kind in LINK_ROWS:
		var ours: float = maxf(dug / 2.0, sap_drawn() if kind == "top" else 0.0)
		out.append(sap_points(ours, LINK_ROWS[kind]))
		out.append(sap_points(minf(dug / 2.0, 1.0 - ours), LINK_ROWS[kind], true))
	return out


## How many men of an assault from trench t can go up the sap: none
## unless it is our sapped front line.
func sap_file(t: int) -> int:
	var length := sap_length()
	if t != SAP_FROM or length < 0.02:
		return 0
	return SAP_FILE_BASE + int(length * SAP_FILE_PER)


# ---------- men lying out in front ----------

func _nml_share(x: float) -> float:
	return (x - Config.XS[G.F]) / (Config.XS[G.F + 1] - Config.XS[G.F])


## Our wounded and dead lying out in no man's land.
func lying_out() -> Dictionary:
	if G.F < 0 or G.F >= 5:
		return {"wounded": [], "dead": []}
	var wounded: Array = G.men.filter(func(x): return x.alive and x.side == 0 and x.role == "down" and x.get("rescuedBy") == null \
		and x.get("injury") != null and not G.rescues.any(func(q): return q.target == x.id))
	var dead: Array = G.dead.filter(func(d): return d.side == 0 and _nml_share(d.x) > 0.06 and _nml_share(d.x) < 0.94)
	return {"wounded": wounded, "dead": dead}


## Every morning: our dead lying out in front wear on the men.
func bodies_dawn() -> void:
	var n: int = lying_out().dead.size()
	if n >= BODIES_WEAR:
		G.sides[0].morale = clampf(G.sides[0].morale - 1, 0, 100)
		Game.msg("%d of our dead still lie out in front of the wire. The men can see them at stand-to." % n)


static func raid_x(r: Dictionary) -> float:
	return Config.XS[r.from] + (Config.XS[r.to] - Config.XS[r.from]) * r.pos


# ---------- our night raids (friendly-raids.js, patrol-integration.js) ----------

## Why the given men cannot raid (or do this night work) now, or "".
func raid_blocker(men: Array, obj := "") -> String:
	var fit: Array = men.filter(func(s): return s.role == "line" and not s.wounded)
	if not G.running or G.result != "":
		return "Resume the line first"
	if G.raid != null:
		return "A raid is already out"
	if G.rotation != null or G.assault.any(func(a): return a != null) or G.attackPending:
		return "Wait until the line is quiet"
	if G.F < 0 or G.F >= 5:
		return "There is no enemy line to raid"
	if not Game.is_night():
		return "Night work goes out after dark" if is_work(obj) else "Raids go out after dark"
	if obj == "wiring" and G.trenches[G.F].wire >= 100:
		return "Our wire is whole"
	if obj == "sap" and G.F != SAP_FROM:
		return "A sap is dug out from our own front line"
	if obj == "sap" and G.get("sap", 0.0) >= SAP_MAX - 0.001:
		return "The sap is as far out as it can go: their wire is close"
	if obj == "recover" and lying_out().wounded.is_empty() and lying_out().dead.is_empty():
		return "None of our men lie out in front of the line"
	var least := 1 if obj == "listen" else 2
	var most := 2 if obj == "listen" else 4
	if fit.size() < least or fit.size() > most or fit.size() != men.size() or fit.any(func(s): return s.t != G.F):
		return "%s needs %d–%d fit men from the forward trench" % ["A raid" if not is_work(obj) else ("A listening post" if obj == "listen" else "A " + RAIDS[obj].to_lower()), least, most]
	return ""


## Ports startRaid(): the selected men slip over the parapet.
func start_raid(obj: String, men: Array) -> bool:
	var why := raid_blocker(men, obj)
	if why != "" or not RAIDS.has(obj):
		Game.toast(why if why != "" else "Choose a raid task")
		return false
	var ids: Array = men.map(func(s): return s.id)
	var slot := {}
	for i in ids.size():
		slot[ids[i]] = i
		var s: Dictionary = men[i]
		Game.clear_billet_movement(s)
		s.role = "raid"
		s.job = null
	G.timeSpeed = 1
	Game.set_selection([])
	G.raid = {
		"ids": ids, "memberIds": ids.duplicate(), "slot": slot, "obj": obj, "from": G.F, "to": G.F + 1,
		"phase": "out", "pos": 0.0, "alert": 0.0, "frozen": false, "held": false, "fast": false,
		"spotted": false, "done": false, "aborted": false, "work": 0.0, "n": ids.size(), "bomb": null,
		"noiseClock": 0.0, "reason": "", "dawnExposed": false, "scoutWarning": null,
		"listenClock": 0.0, "heard": [], "carried": [], "bodies": [], "reach": 0.5,
	}
	if obj == "recover":
		var out := lying_out()
		var far := 0.1
		for w in out.wounded:
			far = maxf(far, _nml_share(w.injury.x))
		for d in out.dead:
			far = maxf(far, _nml_share(d.x))
		G.raid.reach = minf(REACH, far)
		# Each man makes for one of those lying out, the wounded first.
		var goals := {}
		var lying: Array = out.wounded.map(func(w): return [w.injury.x, w.injury.y]) + out.dead.map(func(d): return [d.x, d.y])
		for i in mini(ids.size(), lying.size()):
			goals[ids[i]] = lying[i]
		G.raid.goals = goals
	raid_record(G.raid)
	G.nextFlare = Game.rnd(5, 10)
	if is_work(obj):
		var going := {
			"wiring": "%d men go over the parapet with stakes, mallets and coils of wire for our own entanglement." % ids.size(),
			"listen": "%s crawl%s out into no man's land to lie still and listen." % ["Two men" if ids.size() == 2 else "One man", "" if ids.size() == 2 else "s"],
			"sap": "%d men file up the sap with picks, shovels and empty sandbags to dig it further out." % ids.size(),
			"recover": "%d men climb out with stretchers for our men lying in front of the wire." % ids.size(),
		}
		Game.msg(String(going[obj]) + " Hold Space (or Go to ground) to keep them flat under a flare; Abort brings them in.")
		return true
	Game.msg("%d men slip over the parapet. Objective: %s. Hold Space (or the Stay down button) to keep them flat; release to continue. Abort brings the party home." % [
		ids.size(), RAIDS[obj].to_lower()])
	return true


## Ports raidRecord(): the patrol's entry in the raid book.
func raid_record(r: Dictionary) -> Dictionary:
	if not r.has("uid"):
		G.nightWatch.serial += 1
		r.uid = "raid-%d" % G.nightWatch.serial
	for record in G.raidRecords:
		if record.id == r.uid:
			return record
	var record := {
		"id": r.uid, "task": r.obj, "from": r.from, "to": r.to, "sentDay": G.dayCount,
		"strength": r.n, "participants": r.memberIds.map(func(id): return {"id": id, "name": Game.combat.label(Game.by_id(id))}),
		"status": "Underway", "effects": [], "reports": [], "taskComplete": false, "finished": false,
		"returned": 0, "wounded": 0, "killed": 0, "companyReward": 0,
	}
	G.raidRecords.append(record)
	return record


func set_grounded(on: bool) -> void:
	if G.raid != null:
		G.raid.held = on


func abort_raid() -> void:
	var r = G.raid
	if r == null or r.phase == "back":
		return
	r.aborted = true
	r.phase = "back"
	r.reason = "Aborted by the captain"
	Game.msg("The raid is called off. The party crawls back to the %s." % Game.tn(r.from))


## Ports mwRaidNoiseRisk(): the chance each cut is heard.
func noise_risk() -> float:
	var shelling: bool = G.shells.any(func(s): return not s.get("gas", false) and not s.get("smoke", false)) \
		or not G.blasts.is_empty() or not G.grenadeBursts.is_empty()
	return 0.04 if shelling else (0.08 if Game.is_rain() else 0.13)


## Ports mwRaidBombTarget(): the first serviceable gun of the target trench.
func bomb_target(t: int) -> Dictionary:
	for g in Game.combat.guns(t):
		if not g.mgDestroyed:
			var p := Game.combat.gun_position(t, g.index)
			return {"x": p.x, "y": p.y, "index": g.index}
	var p := Game.combat.gun_position(t, 0)
	return {"x": p.x, "y": p.y, "index": 0}


## Ports mwRaidThrow().
func throw_bomb(r: Dictionary) -> void:
	var target := bomb_target(r.to)
	var origin := Vector2(raid_x(r), target.y)
	for id in r.ids:
		var s = Game.by_id(id)
		if s != null and s.alive:
			var p := Game.pos_of(s)
			origin = Vector2(p.x, p.y)
			break
	r.bomb = {"at": G.seconds, "ox": origin.x, "oy": origin.y, "tx": target.x, "ty": target.y, "index": target.index, "exploded": false}


func bomb_due(r: Dictionary) -> bool:
	return r.bomb != null and not r.bomb.exploded and G.seconds - r.bomb.at >= GRENADE_FLIGHT + GRENADE_FUSE


## Ports mwRaidBombBurst().
func bomb_burst(r: Dictionary) -> void:
	var b: Dictionary = r.bomb
	b.exploded = true
	Game.artillery.add_crater(b.tx, b.ty, {"grenade": true})
	G.grenadeBursts.append({"x": b.tx, "y": b.ty, "at": G.seconds})
	G.smoke.append({"x": b.tx, "y": b.ty, "age": 0.0, "wind": G.wind})
	Game.grenade_burst.emit(b.tx, b.ty)
	Game.sound_event.emit("grenade", b.tx, 0)


## Ports mwRaidNoiseBurst(): the enemy gun sweeps toward a noise in the wire.
func noise_burst(r: Dictionary) -> void:
	var t: int = r.to
	var T: Dictionary = G.trenches[t]
	if not Game.combat.gun_active(t) or T.mgClock > 0:
		return
	var s = Game.by_id(Game.pick(r.ids))
	if s == null:
		return
	var p := Game.pos_of(s)
	T.mgAmmo = maxi(0, T.mgAmmo - 5)
	T.mgClock = 6.0
	var muzzle := Game.combat.gun_muzzle(t)
	for i in 3:
		Game.combat._gun_bullet(1, muzzle, Vector2(p.x, p.y), s.id, Game.rng.randf() < 0.08)


## Ports completeRaid() as patrol-integration.js extends it.
func complete_raid(r: Dictionary) -> void:
	if r.done:
		return
	var T: Dictionary = G.trenches[r.to]
	var record := raid_record(r)
	r.done = true
	r.phase = "back"
	record.taskComplete = true
	match r.obj:
		"scout":
			var n: int = Game.in_t(r.to, 1).size()
			var stock := _enemy_stock()
			var low: int = maxi(0, n - Game.rng.randi_range(1, 3))
			r.garrison = {"t": r.to, "lo": low, "hi": low + 4, "guns": _guns_seen(r.to)}
			record.reports = [
				"Enemy %s: signs suggest %d–%d defenders and %d machine gun%s. This is an estimate, not an occupancy count." % [
					Config.TN[r.to], low, low + 4, r.garrison.guns, "" if r.garrison.guns == 1 else "s"],
				"Supply activity appears %s; full reserves were not seen." % _stock_word(stock),
			]
			var situation: Dictionary = enemy_situation()
			if situation.signs:
				r.scoutWarning = {
					"source": "Night-raid scout", "reliability": "Probable",
					"text": "Assembly was observed beyond the parapet; an assault may be preparing.",
					"timing": "during the next watch" if situation.nearAttack else "within 2–3 days",
					"minDays": 0 if situation.nearAttack else 1, "maxDays": 1 if situation.nearAttack else 3,
					"key": "raid:" + record.id,
				}
				record.reports.append("Probable: %s Estimated timing: %s." % [r.scoutWarning.text, r.scoutWarning.timing])
			else:
				record.reports.append("No clear assembly was observed. This does not rule out an attack.")
			record.effects.append("Observations gathered; intelligence must be brought back by a survivor before it can inform the company.")
		"wire":
			var before: float = T.wire
			T.wire = maxf(0.0, before - 60)
			Game.combat.sync_wire(r.to)
			T.raidWireKnown = true
			record.effects.append("Enemy wire reduced from %d%% to %d%% by the cutting patrol. The obstacle to the next assault is reduced until repaired." % [roundi(before), roundi(T.wire)])
		"mg":
			var index: int = r.bomb.index if r.bomb != null else 0
			Game.combat.destroy_gun(r.to, index, true, "observed night-raid bombing")
			T.raidGunKnown = true
			var crew := Game.combat.gun_crew(r.to, index)
			if not crew.is_empty():
				Game.combat.casualty(crew[0], Game.pos_of(crew[0]).x, Game.pos_of(crew[0]).y, "in the raid")
			record.effects.append("A grenade destroyed the observed machine-gun emplacement. That gun is silent until rebuilt; other enemy guns may remain.")
			r.alert = 100.0
		"wiring":
			var ours: Dictionary = G.trenches[r.from]
			var before: float = ours.wire
			ours.wire = minf(100.0, before + WIRING_GAIN)
			Game.combat.sync_wire(r.from)
			record.effects.append("Our entanglement in front of the %s mended from %d%% to %d%%." % [Game.tn(r.from), roundi(before), roundi(ours.wire)])
		"listen":
			if r.heard.is_empty():
				if Game.rng.randf() < LISTEN_FALSE:
					intelligence({"source": "Listening post", "reliability": "Rumour",
						"text": "Digging and voices were heard opposite. It may be a working party, or the wind in the wire.",
						"timing": "Timing unknown", "minDays": 0, "maxDays": 1, "key": "listen:" + record.id})
					record.reports.append("Digging heard opposite; uncertain.")
				else:
					record.reports.append("Nothing heard but rats, the wind and our own sentries.")
			else:
				record.reports.append_array(r.heard)
			record.effects.append("The listening post has done its watch.")
		"sap":
			var before: float = G.sap
			G.sap = minf(SAP_MAX, before + SAP_PER_MAN * r.ids.size())
			record.effects.append("The sap pushed out from %d%% to %d%% of the way across no man's land." % [roundi(before * 100), roundi(G.sap * 100)])
		"recover":
			var out := lying_out()
			for id in r.ids:
				var carrier = Game.by_id(id)
				if not out.wounded.is_empty():
					var w: Dictionary = _nearest(out.wounded, carrier, func(q): return Vector2(q.injury.x, q.injury.y))
					out.wounded.erase(w)
					w.rescuedBy = carrier.id
					w.injury = null
					r.carried.append(w.id)
				elif not out.dead.is_empty():
					var d: Dictionary = _nearest(out.dead, carrier, func(q): return Vector2(q.x, q.y))
					out.dead.erase(d)
					G.dead.erase(d)
					r.bodies.append(d)
			if r.carried.is_empty() and r.bodies.is_empty():
				record.effects.append("They found no one left to bring in.")
			else:
				record.effects.append("They lift %s." % " and ".join(
					([("%d wounded" % r.carried.size())] if not r.carried.is_empty() else []) + \
					([("%d dead" % r.bodies.size())] if not r.bodies.is_empty() else [])))
	if is_work(r.obj):
		G.sides[0].morale = clampf(G.sides[0].morale + 1, 0, 100)
		Game.msg("%s done: %s Now they must get back in." % [RAIDS[r.obj], " ".join(record.effects)])
		return
	G.sides[0].morale = clampf(G.sides[0].morale + 3, 0, 100)
	record.companyReward = 3
	Game.campaign.on_raid_task()
	Game.msg("Raid task completed: %s. %s The party must still return." % [RAIDS[r.obj], " ".join(record.effects)])


## The listening post listens: an assault being prepared, or raiders coming over.
func listen(r: Dictionary) -> void:
	if G.eraid != null and not G.eraid.spotted:
		r.heard.append("Raiders heard crawling toward our wire; the alarm was raised.")
		spot_enemy_raid(G.eraid)
		Game.msg("The listening post hears men crawling toward our wire and raises the alarm.")
	if Game.buildup.active() and not "assault" in str(r.heard) and Game.rng.randf() < 0.6:
		r.heard.append("Picks, ladders and many voices opposite: an assault being prepared.")
		if Game.buildup.learn("listening"):
			Game.standing.on_observations()


func _enemy_stock() -> float:
	var stock := 0.0
	for t in 6:
		if Game.owner(t) == 1:
			stock += G.trenches[t].rifleStock / 10.0 + G.trenches[t].mgAmmo / 20.0
	return stock


static func _stock_word(stock: float) -> String:
	return "strained" if stock < 25 else ("serviceable" if stock < 55 else "well stocked")


## Ports finishRaid(): survivors return to the line and the record is closed.
func finish_raid(r: Dictionary, reason := "returned") -> void:
	var record := raid_record(r)
	if record.finished:
		return
	var survivors: Array = []
	var wounded := 0
	for p in record.participants:
		var s = Game.by_id(p.id)
		if s != null and s.alive and s.wounded:
			wounded += 1
		elif s != null and s.alive and s.role == "raid":
			survivors.append(s)
	if r.obj == "scout" and r.done:
		if survivors.is_empty():
			record.reports = []
			record.effects = record.effects.filter(func(e): return not e.begins_with("Observations gathered"))
			record.effects.append("No scout survived the withdrawal to deliver the observations.")
		else:
			G.intel = G.seconds + INTEL_TIME
			note_rear()
			if r.get("garrison") != null:
				_keep_garrison(r.garrison, "Scouts")
			if r.scoutWarning != null:
				intelligence(r.scoutWarning)
			Game.buildup.learn("raid")
			Game.standing.on_observations()
			notes("Night-raid scout", record.reports)
			if G.tour != null:
				G.tour.reconReturns.append(G.dayCount)
			record.effects.append("Survivors delivered the observations; recent scouting improves artillery aim for 900 seconds.")
	if r.obj == "recover":
		_bring_in(r, survivors, record)
	var overflow: Array = []
	for s in survivors:
		s.role = "line"
		s.t = clampi(r.from, 0, maxi(0, G.F))
		s.job = null
		s.fat = clampf(s.fat + 20, 0, 100)
		s.idleNext = G.seconds + Game.rnd(12, 30)
		if r.done:
			s.morale = clampf(Game.soldier_morale(s) + 4, 0, 100)
			if s.xp < 2 and Game.rng.randf() < 0.5:
				s.xp += 1
		var preferred: float = s.fixedSpot.y if s.fixedSpot is Dictionary else 258.0
		if G.F >= 0 and not Game.place_in_friendly_trench(s, s.t, preferred):
			s.role = "reserve"
			s.t = -1
			overflow.append(s.id)
	Game.command.queue_surplus(overflow, "The returned raid party needs trench billets")
	record.finished = true
	record.returnDay = G.dayCount
	record.returned = survivors.size()
	record.wounded = wounded
	record.killed = maxi(0, record.strength - survivors.size() - wounded)
	record.spotted = r.spotted
	record.reason = "Spotted during withdrawal; the task effect remains in place" if r.done and r.spotted and reason == "returned" else reason
	record.status = ("Partial success" if survivors.size() < r.n else "Success") if r.done else ("Aborted" if r.aborted else "Failed")
	record.effects.append("Company morale +3 on task completion; returning raiders gain +4 personal morale." if r.done \
		else "No task effect or success reward. Casualty morale penalties still apply.")
	G.raid = null
	Game.campaign.patrol_report(r.done)
	if is_work(r.obj):
		record.effects = record.effects.filter(func(e): return not e.begins_with("Company morale +3"))
		Game.msg("%s back in — %s. %d/%d fit return; %d wounded; %d killed or missing. %s %s" % [
			RAIDS[r.obj], record.status, record.returned, record.strength, record.wounded, record.killed, " ".join(record.reports), " ".join(record.effects)])
		Game.toast("%s: %s" % [RAIDS[r.obj], record.status])
		return
	Game.msg("Raid debrief — %s: %s. %d/%d fit return; %d wounded; %d killed or missing. %s" % [
		record.status, RAIDS[r.obj], record.returned, record.strength, record.wounded, record.killed, " ".join(record.effects)])
	Game.toast("Raid debrief: " + record.status)


## Whoever of `list` lies nearest to a man, `at` giving where each lies.
func _nearest(list: Array, man: Dictionary, at: Callable) -> Dictionary:
	var p := Game.pos_of(man)
	var here := Vector2(p.x, p.y)
	var best: Dictionary = list[0]
	for q in list:
		if here.distance_to(at.call(q)) < here.distance_to(at.call(best)):
			best = q
	return best


## The stretcher party is back: the wounded it carries go to the aid post,
## the dead to be buried. A man whose bearer fell is left where he lay.
func _bring_in(r: Dictionary, survivors: Array, record: Dictionary) -> void:
	var home: int = clampi(r.from, 0, maxi(0, G.F))
	var brought := 0
	for id in r.carried:
		var w = Game.by_id(id)
		if w == null or not w.alive:
			continue
		var bearer = Game.by_id(w.get("rescuedBy", -1)) if w.get("rescuedBy") != null else null
		if bearer == null or not survivors.has(bearer):
			_drop(w, r)
			continue
		var at := Game.pos_of(w)
		Game.combat.lay_down(w, home, Vector2(at.x, at.y))
		Game.duties.queue_hospital_evac(w)
		brought += 1
	r.carried = []
	if brought > 0:
		record.reports.append("%d wounded brought in to the aid post." % brought)
	if r.bodies.is_empty():
		return
	if survivors.is_empty():
		for d in r.bodies:
			d.x = raid_x(r)
			G.dead.append(d)
		r.bodies = []
		return
	var n: int = r.bodies.size()
	G.burials = int(G.get("burials", 0)) + n
	G.sides[0].morale = clampf(G.sides[0].morale + minf(4, n), 0, 100)
	for s in Game.in_t(home, 0):
		s.morale = clampf(Game.soldier_morale(s) + 2, 0, 100)
	record.reports.append("%d dead brought in and buried behind the lines. The padre reads the service; their families will know where they lie." % n)
	r.bodies = []


func _drop(w: Dictionary, r: Dictionary) -> void:
	# Combat.leave_party noted where his bearer was hit.
	if w.injury == null:
		var at := Game.pos_of(w)
		w.injury = {"x": at.x, "y": at.y}
	w.rescuedBy = null


## Ports raidStep() as patrol-integration.js replaces it: holding still lowers
## exposure; flares, movement and noisy wire-cutting raise the enemy's alert.
func raid_step(dt: float) -> void:
	var r = G.raid
	if r == null:
		return
	var record := raid_record(r)
	if bomb_due(r):
		bomb_burst(r)
		complete_raid(r)
	r.ids = r.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and not s.wounded and s.role == "raid")
	for id in r.carried.duplicate():
		var w = Game.by_id(id)
		if w != null and w.alive and w.get("rescuedBy") != null and not r.ids.has(w.rescuedBy):
			_drop(w, r)
			r.carried.erase(id)
			Game.msg("%s is dropped where his bearer fell." % Game.combat.label(w))
	if r.ids.is_empty():
		if r.bomb != null and not r.bomb.exploded:
			return
		finish_raid(r, "No fit raider remains")
		return
	# A listener at his post already lies flat and still: no need to hold
	# him down, and a flare finds him only by chance.
	r.frozen = r.held and not r.fast and not lying_still(r)
	if r.from > G.F or r.to != r.from + 1:
		r.reason = "The front changed during the patrol"
		r.phase = "back"
		r.fast = true
		r.frozen = false
	var lit: bool = r.ids.any(func(id):
		var p := Game.pos_of(Game.by_id(id))
		return Game.flare_light_at(p.x, p.y))
	var gain: float = (0.32 if lit else 0.025) if r.frozen or lying_still(r) \
		else (0.15 * r.ids.size() + (8.0 if lit else 0.0)) * (1.2 if r.phase == "work" and r.obj == "mg" else 1.0)
	# Night work is done nearer our own line, and a listening post lies still.
	gain *= float(WORK_EXPOSURE.get(r.obj, 1.0)) if not lying_still(r) else (1.0 if lit else 0.3)
	# Inside the sap the men are below ground; only its diggers show at its head.
	if in_sap(r) and not (r.obj == "sap" and r.phase == "work"):
		gain *= SAP_COVER
	r.alert = clampf(r.alert + gain * (0.6 if Game.is_rain() else 1.0) * (1.0 - 0.4 * G.fog) \
		* (0.4 if Game.combat.in_smoke(raid_x(r), 250) else 1.0) * dt, 0.0, 100.0)
	if not Game.is_night() and not r.spotted:
		r.alert = 100.0
		r.reason = "Caught by daybreak"
		r.dawnExposed = true
		Game.msg("First light exposes the raiding party. They must run for home; intelligence returns only with survivors.")
	if r.alert >= 100 and not r.spotted:
		r.spotted = true
		r.fast = true
		r.frozen = false
		if is_work(r.obj):
			Game.msg("The %s is seen. Their guns open on it, and the men run for the parapet." % RAIDS[r.obj].to_lower())
			Game.toast(RAIDS[r.obj] + " spotted")
		else:
			Game.msg("The task is complete, but sentries discover the withdrawal. Its battlefield effect remains." if r.done \
				else "Sentries discover the patrol before the task is finished. The men retreat under fire.")
			Game.toast("Raiders spotted")
		var chance: float = 0.45 if r.dawnExposed else (0.2 if r.done else 0.35)
		for id in r.ids.duplicate():
			if Game.rng.randf() < chance:
				var s = Game.by_id(id)
				if s != null:
					var p := Game.pos_of(s)
					Game.combat.casualty(s, p.x, p.y, "caught by first light on patrol" if r.dawnExposed else "when the raid was discovered")
		r.phase = "back"
	r.ids = r.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and not s.wounded and s.role == "raid")
	if r.ids.is_empty():
		finish_raid(r, "The party was lost under fire")
		return
	if r.frozen and not r.fast:
		return
	var speed: float = REACH / CROSSING * (0.8 if Game.is_rain() else 1.0)
	match r.phase:
		"out":
			r.pos = minf(reach(r), r.pos + speed * dt)
			if r.pos >= reach(r):
				r.phase = "work"
				r.noiseClock = 0.0
				var there := {
					"wiring": "The wiring party reaches our wire and sets to work. Keep them down while a flare burns.",
					"listen": "The listening post settles %s and goes still." % ("into the sap head" if in_sap(r) else "into a shell hole"),
					"sap": "The sapping party reaches the sap head and starts to dig. Keep them down while a flare burns.",
					"recover": "The stretcher party reaches the men lying out and starts to lift them.",
				}
				Game.msg(String(there.get(r.obj, "The raiders reach their objective. Work begins; keep them down while a flare burns.")))
		"work":
			r.work += dt
			if r.obj == "listen" and not r.done:
				r.listenClock += dt
				if r.listenClock >= LISTEN_EVERY:
					r.listenClock -= LISTEN_EVERY
					listen(r)
			if r.obj in ["wire", "wiring", "sap"]:
				r.noiseClock += dt
				if r.noiseClock >= 3.5:
					r.noiseClock -= 3.5
					if Game.rng.randf() < noise_risk():
						r.alert = clampf(r.alert + 14, 0, 100)
						Game.msg("A pick rings on a stone at the sap head. Enemy sentries listen toward the noise." if r.obj == "sap" \
							else ("A mallet rings on a stake. Enemy sentries listen toward the noise." if r.obj == "wiring" \
							else "Wire cutters snap against a stake. Enemy sentries listen toward the noise."))
						if Game.rng.randf() < 0.5 and G.flare == null:
							Game.artillery.launch_very_light(false, raid_x(r), 232.0)
						else:
							noise_burst(r)
			if r.work >= TASK_TIME[r.obj] and not r.done:
				if r.obj == "mg":
					if r.bomb == null:
						throw_bomb(r)
						Game.msg("A raider throws a grenade into the machine-gun emplacement.")
				else:
					complete_raid(r)
		"back":
			r.pos = maxf(0.0, r.pos - speed * (3.0 if r.fast else 1.0) * dt)
			if r.pos <= 0:
				finish_raid(r, r.reason if r.reason != "" else "returned")
	if record.finished:
		return


# ---------- enemy raids (enemy-actions.js, night-watch.js) ----------

## Ports enemyRaidCheck(): on quiet nights a few enemy riflemen come for our wire,
## a machine gun or a prisoner.
func enemy_raid_check(step: float) -> void:
	var A: Dictionary = G.ai
	var ft: int = G.F + 1
	A.raidCool -= step * Game.campaign.regional_pressure()
	if G.eraid != null or A.raidCool > 0 or not Game.is_night() or A.phase != "wait" or G.assault.any(func(a): return a != null) \
			or G.attackPending or G.raid != null or G.F < 0 or ft > 5:
		return
	if Game.rng.randf() >= 0.0015 * step * (2.0 if G.fog > 0.3 else 1.0):
		return
	var pool: Array = Game.in_t(ft, 1).filter(func(s): return s.role == "line" and not s.wounded)
	if pool.size() < 4:
		return
	start_enemy_raid(Game.shuffled(pool).slice(0, mini(3, pool.size() - 2)), Game.pick(["wire", "bomb", "snatch"]))
	A.raidCool = Game.rnd(1800, 2700)


func start_enemy_raid(men: Array, obj: String) -> void:
	var slot := {}
	for i in men.size():
		slot[men[i].id] = i
		men[i].role = "raid"
		men[i].job = null
	G.eraid = {
		"ids": men.map(func(s): return s.id), "slot": slot, "obj": obj, "from": G.F + 1, "to": G.F,
		"pos": 0.0, "phase": "out", "work": 0.0, "spotted": false, "done": false, "n": men.size(),
		"bomb": null, "hinted": false, "revealedUntil": 0.0,
	}
	enemy_raid_record(G.eraid)


func enemy_raid_record(r: Dictionary) -> Dictionary:
	if not r.has("uid"):
		G.nightWatch.serial += 1
		r.uid = "enemy-raid-%d" % G.nightWatch.serial
	for record in G.nightWatch.records:
		if record.id == r.uid:
			return record
	var record := {"id": r.uid, "day": G.dayCount, "task": r.obj, "from": r.from, "to": r.to, "strength": r.n,
		"effects": [], "visible": false, "finished": false, "status": "", "morningPending": false}
	G.nightWatch.records.append(record)
	return record


## Ports enemyRaidVisible(): raiders show under a flare or just after being spotted.
func enemy_raider_visible(s: Dictionary) -> bool:
	var r = G.eraid
	if r == null or not s.id in r.ids:
		return false
	var p := Game.pos_of(s)
	return Game.flare_light_at(p.x, p.y) or (r.spotted and G.seconds < r.revealedUntil)


## Ports spotEnemyRaid() as night-watch.js overrides it: a flare goes up and the
## sentries open fire as the raiders run.
func spot_enemy_raid(r: Dictionary) -> void:
	if r.spotted:
		return
	r.spotted = true
	r.phase = "back"
	G.timeSpeed = 1
	var t: int = r.to
	var T: Dictionary = G.trenches[t]
	var riflemen: Array = Game.in_t(t, 0).filter(func(s): return not s.wounded and s.role == "line" and s.rounds > 0)
	var targets: Array = r.ids.map(Game.by_id).filter(func(s): return s != null and s.alive)
	var gun_targets: Array = targets.filter(func(s): return Game.vision.gun_can_see(t, 0, s))
	var gun_ready: bool = Game.combat.gun_active(t) and T.mgClock <= 0 and not gun_targets.is_empty()
	var response := " Rifles and the machine gun open fire." if not riflemen.is_empty() and gun_ready \
		else (" The machine gun opens fire." if gun_ready else (" Rifles open fire." if not riflemen.is_empty() else " No loaded weapons are ready."))
	Game.msg("Sentries in your %s spot enemy raiders%s.%s" % [Game.tn(t), " slipping away" if r.done else " at the wire", response])
	Game.toast("Enemy raiders spotted")
	if G.flare == null:
		Game.artillery.launch_very_light(true, raid_x(r), Game.rnd(200, 320))
	r.revealedUntil = G.seconds + 2.5
	enemy_raid_record(r).visible = true
	for i in targets.size():
		if i < riflemen.size():
			Game.combat.fire_rifle_round(riflemen[i], targets[i])
	if gun_ready:
		T.mgAmmo -= 5
		Game.vision.gun_fired(t, 0)
		T.mgClock = 4.0
		var target: Dictionary = Game.pick(gun_targets)
		var p := Game.pos_of(target)
		Game.combat._gun_bullet(0, Game.combat.gun_muzzle(t), Vector2(p.x, p.y), target.id, Game.rng.randf() < 0.45 * Game.combat.fog_hit())


## Ports completeEnemyRaid() as patrol-integration.js extends it.
func complete_enemy_raid(r: Dictionary) -> void:
	if r.done:
		return
	if r.obj == "bomb" and r.bomb == null:
		throw_bomb(r)
		return
	if r.obj == "bomb" and not bomb_due(r):
		return
	if r.bomb != null:
		bomb_burst(r)
	var t: int = r.to
	var T: Dictionary = G.trenches[t]
	var record := enemy_raid_record(r)
	var p: Dictionary = G.sides[0]
	r.done = true
	r.phase = "back"
	match r.obj:
		"wire":
			var before: float = T.wire
			T.wire = maxf(0.0, before - 50)
			Game.combat.sync_wire(t)
			record.effects.append("Wire at the %s reduced from %d%% to %d%%." % [Game.tn(t), roundi(before), roundi(T.wire)])
		"bomb":
			T.cond = maxf(0.0, T.cond - 15)
			Game.combat.destroy_gun(t, r.bomb.index, true, "enemy night-raid bombing")
			record.effects.append("Parapet condition reduced by 15. The bomb destroyed a machine-gun emplacement; trench works can rebuild it.")
			var front: Array = Game.in_t(t, 0).filter(func(s): return not s.wounded and s.role == "line")
			if not front.is_empty() and Game.rng.randf() < 0.6:
				var victim: Dictionary = Game.pick(front)
				var pos := Game.pos_of(victim)
				Game.combat.casualty(victim, pos.x, pos.y, "by a bomb thrown by enemy raiders")
		_:
			var victims: Array = Game.in_t(t, 0).filter(func(s): return not s.wounded and s.role == "line")
			if victims.is_empty():
				record.effects.append("The raiders found no available prisoner.")
			else:
				var victim: Dictionary = victims[0]
				var name: String = Game.combat.label(victim)
				record.prisoner = name
				victim.alive = false
				Game.combat.leave_party(victim)
				G.selection.erase(victim.id)
				G.dayLosses += 1
				G.campaignLosses += 1
				G.fallen.append("%s — missing, believed taken prisoner in an enemy raid" % name)
				G.mail.push_front({"day": G.dayCount, "text": "%s is missing, believed taken prisoner. His family must be informed." % name})
				record.effects.append("%s missing, believed taken prisoner. Company strength reduced by one." % name)
	var loss: float = Game.combat.moral_loss(3)
	p.morale = clampf(p.morale - loss, 0, 100)
	record.effects.append("Company morale −%d; casualty penalties apply separately." % roundi(loss))
	if r.spotted:
		record.visible = true
		Game.msg("Enemy night raid: " + " ".join(record.effects))


## Ports endEnemyRaid(): survivors return to their trench; unseen raids are
## reported in the morning.
func end_enemy_raid(r: Dictionary, why: String) -> void:
	var record := enemy_raid_record(r)
	var home: int = G.F + 1
	for id in r.ids:
		var s = Game.by_id(id)
		if s == null or not s.alive:
			continue
		if home > 5:
			s.alive = false
			continue
		s.role = "line"
		s.t = home
		s.job = null
		s.fixedSpot = null
	if r.done and r.ids.any(func(id): return Game.by_id(id) != null and Game.by_id(id).alive):
		# They have seen how our trench is held (Combat.enemy_pace).
		G.ai.sawOurs = G.dayCount
	record.finished = true
	record.spotted = r.spotted
	record.losses = maxi(0, record.strength - r.ids.filter(func(id): return Game.by_id(id) != null and Game.by_id(id).alive).size())
	if r.done:
		record.status = "Task completed under fire" if r.spotted else "Undetected raid"
	else:
		record.status = "Driven off" if r.spotted else ("Withdrew" if why == "abort" else "Repulsed")
	if r.spotted and not r.done:
		G.sides[0].morale = clampf(G.sides[0].morale + 2, 0, 100)
		record.effects.append("Garrison morale +2 for driving the party off.")
	if record.losses and r.spotted:
		record.effects.append("%d enemy raiders were brought down during the withdrawal." % record.losses)
	if record.effects.is_empty():
		record.effects.append("No damage to the company was confirmed.")
	record.visible = record.visible or r.spotted
	record.morningPending = not record.visible
	G.eraid = null
	Game.settle_friendly_billets()
	if record.visible:
		Game.msg("Night-watch report: %s. %s" % [record.status, " ".join(record.effects)])


## Ports enemyRaidStep(): the raiders creep in, work at the wire, and go home;
## sentries, the observation post and flares may catch them.
func enemy_raid_step(dt: float) -> void:
	var r = G.eraid
	if r == null:
		return
	if r.bomb != null and not r.bomb.exploded:
		if bomb_due(r):
			complete_enemy_raid(r)
		elif not r.ids.any(func(id): return Game.by_id(id) != null and Game.by_id(id).alive):
			return
	r.ids = r.ids.filter(func(id):
		var s = Game.by_id(id)
		return s != null and s.alive and s.role == "raid")
	if r.ids.is_empty():
		end_enemy_raid(r, "lost")
		return
	if r.from != G.F + 1 or r.to != G.F:
		end_enemy_raid(r, "abort")
		return
	var T: Dictionary = G.trenches[r.to]
	var dazzled: bool = G.nightWatch.dazzledUntil > G.seconds
	if not r.hinted and r.pos > (0.18 if T.op else 0.55):
		r.hinted = true
		if T.op or Game.rng.randf() < 0.6:
			Game.msg("Observation post: low shapes moving near the wire. A patrol may be approaching." if T.op \
				else "Sentry: noises in the wire. It may be a patrol; nothing is confirmed.")
			Game.toast("Night watch · movement suspected")
	var exposed: bool = r.ids.any(func(id):
		var p := Game.pos_of(Game.by_id(id))
		return Game.flare_light_at(p.x, p.y))
	if not r.spotted:
		if exposed or not Game.is_night():
			spot_enemy_raid(r)
		else:
			var sentries: int = Game.in_t(r.to, 0).filter(func(s): return not s.wounded and s.role in ["line", "mg"]).size()
			var chance: float = 0.0008 * mini(sentries, 8) * (2.0 if T.op else 1.0) * (0.2 if dazzled else 1.0) * (1.0 - 0.5 * G.fog) \
				* (0.7 if Game.is_rain() else 1.0) * (1.6 if r.phase == "work" else 1.0)
			if Game.rng.randf() < chance * dt:
				spot_enemy_raid(r)
	var speed: float = REACH / CROSSING * (0.8 if Game.is_rain() else 1.0)
	match r.phase:
		"out":
			if not exposed:
				r.pos += speed * (1.0 / (1.0 + T.wire / 100.0) if r.pos > 0.6 else 1.0) * dt
			if r.pos >= REACH:
				r.pos = REACH
				r.phase = "work"
		"work":
			if not exposed:
				r.work += dt
			if r.work >= 14:
				complete_enemy_raid(r)
		_:
			r.pos -= speed * (3.0 if r.spotted else 1.0) * dt
			if r.pos <= 0:
				end_enemy_raid(r, "home")


## Ports nightWatchDawn(): raids nobody saw are found in the morning.
func night_watch_dawn() -> void:
	for record in G.nightWatch.records:
		if record.morningPending:
			record.morningPending = false
			record.visible = true
			record.reportDay = G.dayCount
			Game.msg("Morning night-watch report: %s. %s" % [record.status, " ".join(record.effects)])


## A listening post at work: flat in a shell hole, not moving.
static func lying_still(r: Dictionary) -> bool:
	return r.obj == "listen" and r.phase == "work" and not r.done


## Whether the party is still below ground in the sap.
func in_sap(r: Dictionary) -> bool:
	return r.from == SAP_FROM and r.pos <= sap_length() + 0.005


## Where a raider is: abreast in no man's land.
func raid_position(s: Dictionary) -> Dictionary:
	if s.side == 0 and G.raid != null and s.id in G.raid.slot:
		var r: Dictionary = G.raid
		var slot: int = r.slot[s.id]
		var x := raid_x(r)
		var y := 190.0 + slot * 42.0
		var sap := sap_length() if r.from == SAP_FROM else 0.0
		if sap > 0.0 and (r.obj == "sap" or r.pos <= sap + 0.06):
			# In single file along the sap, then out into the open from its head.
			var q := sap_point(minf(r.pos, sap) - slot * 0.018)
			var out := clampf((r.pos - sap) / 0.06, 0.0, 1.0) if r.obj != "sap" else 0.0
			x = lerpf(q.x, x, out)
			y = lerpf(q.y + slot * 3.0, y, out)
		var goal = r.get("goals", {}).get(s.id)
		if goal != null and r.obj == "recover":
			# He leaves the file for the man he is after, and rejoins it.
			var aside := smoothstep(0.55, 1.0, r.pos / maxf(0.01, reach(r)))
			var leaves := Vector2(lerpf(Config.XS[r.from], Config.XS[r.to], reach(r) * 0.55), y)
			if aside > 0.0 and not Game.ruins.houses().is_empty():
				var way := [leaves] + Game.ruins.way(leaves, Vector2(goal[0], goal[1]))
				var q := Combat.route_point(way, aside)
				x = q.x
				y = q.y
			else:
				x = lerpf(x, goal[0], aside)
				y = lerpf(y, goal[1], aside)
		var work := {"wiring": "work/hammer", "sap": "work/dig"}
		return {"x": x, "y": y, "walk": not r.frozen and r.phase != "work",
			"flip": r.phase == "back", "frame": "prone" if r.frozen or lying_still(r) \
				else (String(work.get(r.obj, "ready")) if r.phase == "work" else "")}
	if s.side == 1 and G.eraid != null and s.id in G.eraid.slot:
		var r: Dictionary = G.eraid
		var lit: bool = G.flare != null and G.flare.get("lit", false)
		return {"x": raid_x(r), "y": 170.0 + r.slot[s.id] * 62.0, "walk": r.phase != "work" and not lit,
			"flip": r.phase == "back", "frame": "prone" if lit and r.phase == "out" else ""}
	return {}


# ---------- the captain's intelligence (captain-intelligence.js) ----------

## Ports captainIntelligence(): a report enters the record (once per key).
func intelligence(report: Dictionary) -> Dictionary:
	var k: Dictionary = G.captainKnowledge
	var key = report.get("key")
	if key != null:
		for prior in k.reports:
			if prior.get("key") == key:
				return prior
	k.serial += 1
	var entry := {
		"id": k.serial, "reportedDay": G.dayCount, "source": report.source,
		"reliability": report.get("reliability", "Rumour"), "text": report.text,
		"timing": report.get("timing", "Timing unknown"), "minDays": report.get("minDays", 0),
		"maxDays": report.get("maxDays", 3), "key": key,
	}
	entry.expiresDay = G.dayCount + maxi(1, entry.maxDays) + 1
	k.reports.append(entry)
	if k.reports.size() > 60:
		k.reports = k.reports.slice(k.reports.size() - 60)
	Game.msg("%s · %s: %s Estimated timing: %s." % [entry.source, entry.reliability, entry.text, entry.timing])
	return entry


## Ports captainEnemySituation(): signs of an assault in preparation.
func enemy_situation() -> Dictionary:
	var assembly: bool = G.ai.phase == "warned"
	var near: bool = assembly or G.ai.timer <= 300
	var op = null
	for x in G.get("companyEvents", {}).get("operations", []):
		if x.kind == "enemy" and (x.status == "active" or (x.status == "expected" and x.day >= G.dayCount and x.day <= G.dayCount + 3)):
			op = x
	return {"assembly": assembly, "nearAttack": near, "signs": near or op != null or Game.buildup.active(), "op": op}


## Ports reportCaptainPreparations().
func report_preparations(source: String, reliability := "Probable", key = null, allow_uncertain := false) -> Variant:
	var situation: Dictionary = enemy_situation()
	if not situation.signs and not allow_uncertain:
		return null
	var near: bool = situation.nearAttack
	var level := reliability
	if not situation.signs:
		level = "Rumour"
	elif not (situation.assembly and reliability == "Confirmed"):
		level = "Probable" if reliability == "Confirmed" else reliability
	return intelligence({
		"source": source, "reliability": level,
		"text": "Observed concentrations and transport suggest a larger enemy operation near this sector. Its strength and plans remain uncertain." if situation.op != null \
			else "Assembly and movement have been observed beyond the enemy parapet. An assault may be preparing." if situation.signs \
			else "Heavier shelling may be registration fire. No assembly has been seen; an attack is possible but unconfirmed.",
		"timing": "during the next watch" if near else "within 1–3 days",
		"minDays": 0 if near else 1, "maxDays": 1 if near else 3, "key": key,
	})


## Ports captainNotes().
func notes(source: String, reports: Array) -> void:
	if reports.is_empty():
		return
	var k: Dictionary = G.captainKnowledge
	k.notes.append({"day": G.dayCount, "source": source, "text": " ".join(reports)})
	if k.notes.size() > 30:
		k.notes = k.notes.slice(k.notes.size() - 30)


## Ports captainForecasts(): an uncertain outlook for the next two days. It never
## controls the real weather.
func forecasts() -> Array:
	var k: Dictionary = G.captainKnowledge
	if k.lastForecastDay == G.dayCount:
		return k.forecasts
	k.lastForecastDay = G.dayCount
	k.forecasts = []
	for offset in [1, 2]:
		var day: int = G.dayCount + offset
		var wet_signal := Game.rng.randf() < (0.68 if Game.is_rain() else 0.34)
		if G.get("tour") != null:
			wet_signal = day >= 21 and day <= 27
		var rain := (not wet_signal) if Game.rng.randf() < (0.22 if offset == 1 else 0.42) else wet_signal
		k.forecasts.append({"day": G.dayCount + offset,
			"text": ("Likely " if offset == 1 else "Possible ") + ("rain" if rain else "dry intervals"),
			"confidence": "Short-range estimate; may be wrong" if offset == 1 else "Low confidence; may be wrong"})
	return k.forecasts


## Ports captainIntelStep(): the observation post, wire inspections and aerial observers.
func intel_step() -> void:
	if G.result != "":
		return
	var k: Dictionary = G.captainKnowledge
	forecasts()
	if G.seconds < k.nextObservationAt or G.F < 0:
		return
	k.nextObservationAt = G.seconds + 90.0
	var front: Dictionary = G.trenches[G.F]
	var watch: bool = Game.in_t(G.F, 0).any(func(s): return not s.wounded and s.role in ["line", "mg"])
	if front.op and watch and enemy_situation().signs and Game.rng.randf() < 0.48:
		report_preparations("Observation post", "Confirmed" if G.ai.phase == "warned" else "Probable", "op:%d" % G.dayCount)
	var wire: float = front.wire
	if k.lastWire >= 0 and k.lastFront == G.F and wire < k.lastWire - 1:
		intelligence({"source": "Sentry inspection", "reliability": "Rumour",
			"text": "Fresh gaps were found in the wire. Enemy patrols may have been preparing an approach.",
			"timing": "during an upcoming night watch", "minDays": 0, "maxDays": 2, "key": "wire:%d" % G.dayCount})
	k.lastWire = wire
	k.lastFront = G.F
	if G.seconds >= k.nextAircraftAt:
		k.nextAircraftAt = G.seconds + 600.0 + Game.rng.randf() * 900.0
		if not Game.is_night() and not Game.is_rain() and G.fog < 0.3 and Game.rng.randf() < 0.42:
			G.rearSeenUntil = G.seconds + AERIAL_LOOK
			note_rear()
			note_garrison("Aerial observer", 6)
			if not Game.buildup.learn("aerial") and enemy_situation().signs:
				report_preparations("Friendly aerial observer", "Probable", "aircraft:%d" % G.dayCount)
			Game.campaign.spot_enemy_operations("A friendly aerial observer")


## Ports captainObserveEnemyShell(): repeated shelling may be registration fire.
func observe_enemy_shell(shell: Dictionary) -> void:
	if shell.side != 1 or shell.get("gas", false):
		return
	var k: Dictionary = G.captainKnowledge
	k.shells.append(G.seconds)
	k.shells = k.shells.filter(func(at): return at >= G.seconds - 450)
	if k.shells.size() >= 3 and Game.rng.randf() < 0.55:
		report_preparations("Sentries: heavier shelling", "Rumour", "shelling:%d" % G.dayCount, true)


## The enemy's lines behind their front trench lie in fog (RearFog) until
## fresh scouting lifts it for a while: a scout raid or a night patrol that
## brings its observations home (G.intel), or a friendly aerial observer's
## clear look (G.rearSeenUntil).
func rear_revealed() -> bool:
	return G.intel > G.seconds or float(G.get("rearSeenUntil", -1.0)) > G.seconds


## What the last look into the enemy rear made out, kept as rumours that
## stand in the fog once it closes again (RearFog): guns and gatherings of
## men, placed roughly, and now and then something that is not there. Each
## fades over RUMOUR_LIFE seconds, and a fresh look replaces them all.
func note_rear() -> void:
	var rumours: Array = []
	var first := fogged_from()
	for t in range(first, Config.XS.size()):
		if Game.owner(t) != 1:
			continue
		for gun in Game.combat.guns(t):
			if gun.mgDestroyed:
				continue
			var at := Game.combat.gun_position(t, gun.index)
			rumours.append({"kind": "MG?", "x": at.x + Game.rnd(-8, 8), "y": at.y + Game.rnd(-22, 22), "at": G.seconds})
		var men: Array = G.men.filter(func(m): return m.alive and m.side == 1 and m.t == t)
		if men.size() >= 3:
			var y := 0.0
			for m in men:
				y += float(Game.pos_of(m).y)
			y /= men.size()
			rumours.append({"kind": "MEN? (%d)" % (roundi(men.size() / 5.0) * 5 if men.size() >= 5 else men.size()),
				"x": Game.trench_x_at(t, y) + Game.rnd(-10, 10), "y": y + Game.rnd(-40, 40), "at": G.seconds})
	if first < Config.XS.size() and Game.rng.randf() < FALSE_RUMOUR:
		var t := Game.rng.randi_range(first, Config.XS.size() - 1)
		var y := Game.rnd(90, 430)
		rumours.append({"kind": "MG?", "x": Game.trench_x_at(t, y), "y": y, "at": G.seconds})
	G.rumours = rumours


func _guns_seen(t: int) -> int:
	return Game.combat.guns(t).filter(func(g): return not g.mgDestroyed).size()


## A look at the trench opposite, kept for the captain planning an assault:
## how many men hold it, within `spread` (the truth is not in its middle).
func note_garrison(source: String, spread: int) -> void:
	var t: int = G.F + 1
	if t > 5:
		return
	var low: int = maxi(0, Game.in_t(t, 1).size() - Game.rng.randi_range(1, spread - 1))
	_keep_garrison({"t": t, "lo": low, "hi": low + spread, "guns": _guns_seen(t)}, source)


func _keep_garrison(seen: Dictionary, source: String) -> void:
	var kept := seen.duplicate()
	kept.source = source
	kept.day = G.dayCount
	G.garrisonSeen = kept


## The first enemy trench hidden in fog: everything beyond their front line,
## wherever that now is.
func fogged_from() -> int:
	return G.F + 2


func current_reports() -> Array:
	return G.captainKnowledge.reports.filter(func(q): return G.dayCount <= q.expiresDay)


## The scatter factor from fresh reports (mwArtilleryScatter): aerial
## observation and recent scouting both tighten our fire.
func scatter_factor() -> float:
	var factor := 1.0
	var reports: Array = current_reports()
	if reports.any(func(q): return "aerial" in q.source.to_lower()):
		factor *= AIRCRAFT_SCATTER
	var scouted: bool = G.intel > G.seconds or reports.any(func(q):
		var src: String = q.source.to_lower()
		return "scout" in src or "recon" in src or "aerial" in src or "raid" in src)
	if not scouted:
		scouted = G.raidRecords.any(func(q): return q.task == "scout" and q.taskComplete and q.finished and q.returned > 0 \
			and G.dayCount - q.get("returnDay", q.sentDay) <= 3)
	if scouted:
		factor *= SCOUTED_SCATTER
	return factor


# ---------- reconnaissance (recon-reports.js, planned-recon.js) ----------

## Ports mwReconFit(): a relief must also carry full rounds and morale 40.
func recon_fit(s: Variant, relief := false) -> bool:
	return s != null and s.alive and s.side == 0 and not s.wounded and (s.role == "line" or Duties.rest_role(s)) \
		and s.get("sleepOrder") == null and s.fat < 70 and Game.soldier_morale(s) >= (40 if relief else 20) \
		and (not relief or s.rounds == 10)


## The patrol's night watch: after 19:00 or before 05:00.
func night_watch_ready() -> bool:
	var m: float = G.dayMinute
	return Game.is_night() and (m >= 1140 or m < 300)


## The day the patrol is planned to leave (mwReconWatch).
func watch_day() -> int:
	return G.dayCount


## The day the patrol would be back at first light.
func recon_due_day() -> int:
	return G.dayCount + (1 if G.dayMinute >= 360 else 0)


## Ports mwReconBusy().
func recon_busy() -> bool:
	return G.attackPending or G.assault.any(func(a): return a != null) or G.raid != null \
		or (G.eraid != null and G.eraid.spotted)


## Every man who could be ordered out (the setup roster).
func recon_candidates() -> Array:
	return G.men.filter(func(s): return recon_fit(s) and s.t >= 0 and s.t <= G.F)


## The freshest fit man for a patrol, keeping the front line manned.
func best_scout() -> Variant:
	var men: Array = recon_candidates()
	men.sort_custom(func(a, b):
		var front_a: bool = a.t == G.F
		var front_b: bool = b.t == G.F
		if front_a != front_b:
			return front_b
		return a.fat < b.fat)
	return men[0] if not men.is_empty() else null


## Ports mwReconCover(): a fit support rifleman takes a front-line scout's place.
func recon_cover(s: Variant) -> Variant:
	if s == null or s.t != G.F:
		return null
	var t: int = s.t - 1
	if t < 0 or Game.link_state(t) == "cut":
		return null
	var p = G.reconPlan
	if p != null and p.get("prepCoverId") != null:
		var chosen = Game.by_id(p.prepCoverId)
		if chosen != null and chosen.t == t and recon_fit(chosen, true):
			return chosen
	var men: Array = Game.in_t(t, 0).filter(func(x): return recon_fit(x, true))
	men.sort_custom(func(a, b): return a.fat < b.fat if a.fat != b.fat else Game.soldier_morale(a) > Game.soldier_morale(b))
	return men[0] if not men.is_empty() else null


func recon_blocker(s: Variant) -> String:
	if not G.running or G.result != "":
		return "Resume the line first"
	if G.reconPlan != null or G.reconMission != null:
		return "A patrol is already assigned"
	if not recon_fit(s):
		return "Needs a fit soldier (fatigue under 70, morale at least 20)"
	if G.sides[0].rations < RECON_RATIONS:
		return "Requires 2 rations for provisions"
	return ""


func _recon_status(p: Dictionary, text: String, report := false) -> void:
	if p.status == text:
		return
	p.status = text
	if report:
		Game.msg("Reconnaissance update: " + text)


## Ports the reconConfirm order: the scout stays on duty until the night watch.
func plan_recon(s: Variant) -> bool:
	var why := recon_blocker(s)
	if why != "":
		Game.toast(why)
		return false
	G.reconPlanSerial = int(G.get("reconPlanSerial", 0)) + 1
	G.reconPlan = {"id": G.reconPlanSerial, "soldierId": s.id, "soldierName": Game.combat.label(s), "day": G.dayCount,
		"status": "Assigned for the night watch. Normal duties continue until departure.",
		"covered": false, "reliefStarted": false, "attackHeld": false, "coverId": null, "coverName": "", "front": -1, "support": -1}
	Game.msg("Night patrol assigned: %s for %s. %sHe remains with the company until night; attacks postpone the patrol." % [
		Game.combat.label(s), Command.date_text(watch_day()), "A support rifleman must reach his front-line billet before departure. " if s.t == G.F else ""])
	recon_plan_step()
	return true


func _clear_recon_duty() -> void:
	for s in G.men:
		s.erase("reconDuty")


## Ports mwReconReturnRelief(): an unfinished recon relief walks back.
func _return_recon_relief() -> void:
	var r = G.rotation
	if r == null or r.get("reconPlanId") == null:
		return
	for trip in r.trips:
		if trip.returning:
			continue
		var progress := clampf(trip.age / trip.duration, 0.0, 1.0)
		var walked := Duties.route_prefix(trip.route.pts, trip.route.total * progress)
		walked.reverse()
		if walked.is_empty():
			walked = [Combat.route_point(trip.route.pts, progress)]
		trip.route = {"pts": walked, "total": Duties.path_length(walked)}
		trip.duration = maxf(0.2, trip.route.total / 24.0 * (1.5 if Game.is_rain() else 1.0))
		trip.age = 0.0
		trip.returning = true
		trip.to = trip.from
		trip.target = trip.home.duplicate()
		var s = Game.by_id(trip.id)
		if s != null and s.role == "rotation":
			s.moveTarget = trip.home.duplicate()
	r.interrupted = true


func cancel_recon(reason := "Cancelled by the captain") -> void:
	if G.reconPlan == null:
		return
	_return_recon_relief()
	_clear_recon_duty()
	G.reconPlan = null
	Game.msg("Reconnaissance cancelled: %s. No patrol provisions were spent." % reason)


## Ports mwReconHoldForAttack(): fighting postpones the patrol and its relief.
func hold_recon_for_attack() -> void:
	var p = G.reconPlan
	if p == null or p.attackHeld:
		return
	p.attackHeld = true
	if G.rotation != null and G.rotation.get("reconPlanId") == p.id:
		p.reliefStarted = false
		p.covered = false
	p.erase("prepCoverId")
	_return_recon_relief()
	_clear_recon_duty()
	_recon_status(p, "Patrol postponed by fighting. The assigned soldier stays with the company; any relief party is walking back to its original billets.", true)


## Ports mwReconStartRelief(): scout and cover exchange billets through the
## communication trench before the scout may leave.
func _start_recon_relief(p: Dictionary, scout: Dictionary, cover: Dictionary) -> bool:
	if G.rotation != null or G.moves.any(func(m): return m.side == 0) or not G.get("gunReliefs", []).is_empty():
		return false
	var front = Game.ensure_waiting_spot(scout)
	var support = Game.ensure_waiting_spot(cover)
	if front == null or support == null:
		return false
	var trips: Array = []
	for leg in [[scout, support.duplicate()], [cover, front.duplicate()]]:
		var s: Dictionary = leg[0]
		var target: Dictionary = leg[1]
		var at := Game.pos_of(s)
		var route := Game.make_move_route(Vector2(at.x, at.y), Vector2(target.x, target.y), s.t, int(target.t), true)
		if route.is_empty() or route.get("blocked", false):
			return false
		var water: float = maxf(G.trenches[s.t].water, G.trenches[target.t].water)
		var weather: float = (1.5 if Game.is_rain() else 1.0) * (1.0 + 0.6 * water / 100.0)
		trips.append({"id": s.id, "from": s.t, "to": int(target.t), "home": s.fixedSpot.duplicate() if s.fixedSpot is Dictionary else target.duplicate(),
			"target": target, "route": route, "age": 0.0, "returning": false,
			"duration": maxf(16.0, route.total / 24.0 * route.get("penalty", 1.0) * weather)})
	for trip in trips:
		var s = Game.by_id(trip.id)
		Game.clear_billet_movement(s)
		s.moveTarget = trip.target.duplicate()
		s.role = "rotation"
		s.reconDuty = p.id
		G.selection.erase(s.id)
	p.coverId = cover.id
	p.coverName = Game.combat.label(cover)
	p.front = scout.t
	p.support = cover.t
	p.reliefStarted = true
	G.rotation = {"trips": trips, "from": scout.t, "to": cover.t, "relieved": 1, "remaining": Game.in_t(scout.t, 0).size(),
		"interrupted": false, "reconPlanId": p.id}
	G.deploymentAuto = false
	_recon_status(p, "%s is relieving %s in the %s. Both men walk through the communication trench; the scout cannot depart until the relief arrives." % [
		p.coverName, p.soldierName, Game.tn(p.front)], true)
	return true


## Ports mwReconPlanStep(): waits for a quiet night watch, has a front-line
## scout relieved by a support rifleman, then the scout leaves.
func recon_plan_step() -> void:
	var p = G.reconPlan
	if p == null or not G.running or G.result != "":
		return
	var scout = Game.by_id(p.soldierId)
	if scout == null or not scout.alive or scout.wounded or scout.side != 0:
		cancel_recon("The assigned scout is no longer fit for patrol")
		return
	if recon_busy():
		hold_recon_for_attack()
		return
	if p.attackHeld:
		p.attackHeld = false
		_recon_status(p, "Fighting has ended. Departure waits for a quiet night watch and completed relief.", true)
	if not night_watch_ready():
		_clear_recon_duty()
		if G.rotation == null or G.rotation.get("reconPlanId") == null:
			_recon_status(p, "Assigned for tonight. The soldier remains on normal duties until the night watch (19:00).")
		return
	if G.rotation != null:
		if G.rotation.get("reconPlanId") != p.id:
			_recon_status(p, "Waiting for the current relief to finish.")
		return
	if p.reliefStarted:
		var cover = Game.by_id(p.coverId) if p.coverId != null else null
		p.reliefStarted = false
		if scout.t == p.support and cover != null and cover.alive and not cover.wounded and cover.t == p.front and cover.role == "line" and p.front <= G.F:
			p.covered = true
			_recon_status(p, "%s has reached the front-line billet. The scout is ready in the %s." % [p.coverName, Game.tn(scout.t)], true)
		else:
			p.covered = false
			_recon_status(p, "The relief did not complete. Patrol remains with the company.", true)
	if not recon_fit(scout) or scout.role != "line" and not Duties.rest_role(scout):
		_recon_status(p, "Waiting: the assigned scout must be fit and free from other duties.")
		return
	if G.moves.any(func(m): return m.side == 0) or not G.get("gunReliefs", []).is_empty():
		_recon_status(p, "Waiting for other trench journeys to finish.")
		return
	if G.sides[0].rations < RECON_RATIONS:
		_recon_status(p, "Patrol held: retain two rations for provisions. Nothing has been spent.")
		return
	if p.covered and p.front == G.F:
		var cover = Game.by_id(p.coverId)
		if cover == null or cover.t != p.front or not recon_fit(cover, true):
			_recon_status(p, "Patrol held: %s is no longer available to hold the front-line position. Restore the relief, or cancel and reassign the patrol." % p.coverName)
			return
		if Duties.rest_role(cover):
			cover.reconDuty = p.id
			Game.duties.wake(cover, "taking watch for the night patrol")
			_recon_status(p, "Waiting for %s to wake and take watch before the scout leaves." % p.coverName)
			return
	if scout.t == G.F:
		var cover = recon_cover(scout)
		if cover == null:
			_recon_status(p, "Patrol held: both routes from the support line are cut. Repair a route before relief can reach the front." \
				if Game.link_state(maxi(0, G.F - 1)) == "cut" else \
				"Patrol held: a fit support rifleman with 10 rounds, morale at least 40 and fatigue below 70 is needed to cover the front.")
			return
		p.prepCoverId = cover.id
		scout.reconDuty = p.id
		cover.reconDuty = p.id
		if Duties.rest_role(scout) or Duties.rest_role(cover):
			var names: Array = []
			for x in [scout, cover]:
				if Duties.rest_role(x):
					names.append(Game.combat.label(x))
					Game.duties.wake(x, "the night patrol relief")
			_recon_status(p, "Waking %s for the relief." % " and ".join(names))
			return
		_start_recon_relief(p, scout, cover)
		return
	if Duties.rest_role(scout):
		scout.reconDuty = p.id
		Game.duties.wake(scout, "the night patrol order")
		_recon_status(p, "The scout is waking and leaving shelter before departure.")
		return
	dispatch_recon(scout)


## Ports mwReconDispatchPlan(): out over the parapet until first light.
func dispatch_recon(scout: Dictionary) -> void:
	var due_day: int = G.dayCount + (1 if G.dayMinute >= 360 else 0)
	G.reconMission = {
		"soldierId": scout.id, "soldierName": Game.combat.label(scout), "sentDay": G.dayCount,
		"home": scout.t, "homeY": scout.fixedSpot.y if scout.fixedSpot is Dictionary else 258.0,
		"returnDay": due_day, "returnAt": due_day * 1440 + 360,
	}
	Game.clear_billet_movement(scout)
	scout.fixedSpot = null
	scout.role = "recon"
	scout.job = null
	scout.t = -1
	G.selection.erase(scout.id)
	Game.command.ration_change(-RECON_RATIONS, "Reconnaissance provisions")
	var p = G.reconPlan
	_clear_recon_duty()
	var backfill := ""
	var home: int = G.reconMission.home
	if p != null and p.covered and home > 0 and Game.link_state(home - 1) != "cut":
		var rear := Game.in_t(home - 1, 0)
		var fit: Array = rear.filter(func(x): return recon_fit(x, true)) if rear.size() > 1 else []
		fit.sort_custom(func(a, b): return a.fat < b.fat)
		if not fit.is_empty():
			var man: Dictionary = fit[0]
			if Game.start_move([man.id], home - 1, home, 0) > 0:
				backfill = " %s is walking from the %s to fill the vacated support billet." % [Game.combat.label(man), Game.tn(home - 1)]
	G.reconPlan = null
	Game.msg("Night reconnaissance dispatched: %s leaves on patrol. %sExpected %s at 06:00. Two rations issued.%s" % [
		Game.combat.label(scout), "%s holds his front-line position. " % p.coverName if p != null and p.covered else "", Command.date_text(due_day), backfill])


func recon_return_step() -> void:
	var m = G.reconMission
	if m != null and G.dayCount * 1440 + G.dayMinute >= m.returnAt:
		resolve_recon()


## Ports resolveRecon() as recon-reports.js overrides it: 10% full report, 30%
## one part missing, 40% two missing, 20% the scout is lost.
func resolve_recon(roll := -1.0) -> void:
	var m: Dictionary = G.reconMission
	var scout = Game.by_id(m.soldierId)
	if roll < 0:
		roll = Game.rng.randf()
	G.reconMission = null
	if roll >= 0.8:
		if scout != null:
			scout.alive = false
			scout.role = "line"
			Game.purge_dead()
		G.dayLosses += 1
		G.campaignLosses += 1
		G.fallen.append(m.soldierName + " — missing on night reconnaissance, presumed killed or captured")
		Game.msg("First-light patrol report: %s has not returned. No observations were delivered." % m.soldierName)
		return
	var missing := 0 if roll < 0.1 else (1 if roll < 0.4 else 2)
	var excluded: Array = Game.shuffled(["troops", "supplies", "attack"]).slice(0, missing)
	var reports: Array = []
	if not "troops" in excluded:
		var n: int = G.men.filter(func(s): return s.alive and s.side == 1).size()
		reports.append("Enemy strength: signs suggest roughly %d–%d men, not an exact count." % [maxi(1, floori(n * 0.75)), ceili(n * 1.25)])
	if not "supplies" in excluded:
		reports.append("Enemy supplies appear %s from observed transport." % _stock_word(_enemy_stock()))
	if not "attack" in excluded:
		Game.campaign.spot_enemy_operations("The night reconnaissance patrol")
		if Game.buildup.learn("patrol"):
			var b: Dictionary = G.buildup
			reports.append("Attack preparations: the enemy is gathering about %d men to come over between %s and %s%s." % [
				b.men, Buildup.clock(b.from), Buildup.clock(b.to), ", with gas" if b.gas else ""])
		else:
			var intel = report_preparations("Night reconnaissance patrol", "Probable", "night-recon:%d:%d" % [G.dayCount, m.soldierId])
			reports.append("Attack preparations: %s %s · %s." % [intel.text, intel.reliability, intel.timing] if intel != null \
				else "No clear assembly observed. An attack remains possible.")
	if not "troops" in excluded:
		note_garrison("Night patrol", 4)
		var e = Game.combat.scouted_garrison()
		if e != null:
			reports.append("Their front trench: %d–%d men, %d machine gun%s seen." % [e.lo, e.hi, e.guns, "" if e.guns == 1 else "s"])
	notes("Night reconnaissance · " + m.soldierName, reports)
	Game.standing.on_observations()
	if G.tour != null:
		G.tour.reconReturns.append(G.dayCount)
	G.intel = G.seconds + INTEL_TIME
	note_rear()
	if scout != null and scout.alive:
		scout.role = "line"
		scout.t = clampi(m.home, 0, maxi(0, G.F))
		scout.job = null
		scout.fat = clampf(scout.fat + 15, 0, 100)
		if not Game.place_in_friendly_trench(scout, scout.t, m.homeY):
			scout.role = "reserve"
			scout.t = -1
			Game.command.queue_surplus([scout.id], "The returning patrol needs an open billet")
	Game.msg("First-light patrol report from %s: %s %d report%s missing." % [m.soldierName, " ".join(reports), missing, "" if missing == 1 else "s"])
