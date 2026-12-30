class_name Command
extends RefCounted
## The officers' tent: rations and hunger, the campaign calendar and its
## deliveries, support talks with battalion, the company's deployment posture
## and surplus men.
## Ports supplies-and-calendar.js, support-negotiations.js, deployment.js, the
## surplus offer of rotations-and-surplus.js, receiveReinforcements() of
## movement-and-work.js and the ration helpers of configuration.js and
## journal-guides.js.

## MW_SUPPORT.
const SUPPORT := {
	"initialTrust": 55.0, "maxRations": 30, "maxSoldiers": 12,
	"supplyCooldown": 600.0, "reinforceCooldown": 900.0,
	"captureTrust": 6.0, "lostTrust": -6.0, "repulseTrust": 3.0, "deathTrust": -1.0,
}
## DEPLOYMENT_POSTURES: shares for the front, support and reserve lines.
const POSTURES := {
	"protect": {"title": "Protect the front", "percent": [50.0, 30.0, 20.0],
		"trade": "50% front · 30% support · 20% reserves. Stronger forward garrisons, fewer rear reserves."},
	"balanced": {"title": "Balanced defence", "percent": [40.0, 35.0, 25.0],
		"trade": "40% front · 35% support · 25% reserves. A practical spread across the company."},
	"reserves": {"title": "Hold reserves", "percent": [25.0, 30.0, 45.0],
		"trade": "25% front · 30% support · 45% reserves. More depth behind a thinner front."},
	"custom": {"title": "Custom", "percent": [],
		"trade": "Set each trench’s share of company strength; the shares are normalized to 100%."},
}
const POSTURE_ORDER: Array[String] = ["protect", "balanced", "reserves", "custom"]
## The standard stores wagon.
const STORES := {"ammo": 6, "rifleRounds": 120, "mgReserve": 120, "grenades": 12, "maskFilters": 25}
const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const FULL_MONTHS: Array[String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const DAYS: Array[String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTH_LENGTHS: Array[int] = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.calendarEvents = []
	G.supplyRuns = []
	G.hunger = 0.0
	G.foodStage = 0
	G.hungerMorale = 0.0
	G.lowFoodWarned = false
	G.deploymentAuto = false
	G.deploymentStrategy = "balanced"
	G.deploymentTargets = {}
	G.deploymentMessage = ""
	G.deliverySerial = 0
	G.sides[0].cool.supply = 0.0
	G.sides[0].cool.reinforce = 0.0
	G.sides[0].cool.maskService = 0.0
	G.commandSupport = {
		"trust": SUPPORT.initialTrust, "changes": [], "serial": 0, "meeting": null,
		"results": {"captures": 0, "repulses": 0, "deaths": 0, "lost": 0},
	}
	plan_calendar_events()


func difficulty() -> Dictionary:
	return Game.level()


# ---------- the calendar (aiming-and-tour-end.js campaignDate) ----------

## Day 1 of the campaign is Thursday 1 June 1916. 0 = Sunday.
static func weekday(day: int) -> int:
	return posmod(4 + day - 1, 7)


static func month_days(year: int, month: int) -> int:
	if month == 1:
		return 29 if (year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)) else 28
	return MONTH_LENGTHS[month]


## Campaign day (day 1 = 1 June 1916) to {year, month (0-11), day (1-31)}.
static func ymd_from_day(day: int) -> Dictionary:
	var year := 1916
	var month := 5
	var d := day
	while d > month_days(year, month):
		d -= month_days(year, month)
		month += 1
		if month >= 12:
			month = 0
			year += 1
	while d <= 0:
		month -= 1
		if month < 0:
			month = 11
			year -= 1
		d += month_days(year, month)
	return {"year": year, "month": month, "day": d}


## Calendar date {year, month (0-11), day (1-31)} back to campaign day (1 = 1 June 1916).
static func day_from_ymd(year: int, month: int, d: int) -> int:
	var days := 0
	var y := 1916
	var m := 5
	while y < year or (y == year and m < month):
		days += month_days(y, m)
		m += 1
		if m >= 12:
			m = 0
			y += 1
	while y > year or (y == year and m > month):
		m -= 1
		if m < 0:
			m = 11
			y -= 1
		days -= month_days(y, m)
	return days + d


## "Saturday 3 Jun" for a campaign day.
static func date_text(day: int) -> String:
	var ymd := ymd_from_day(day)
	return "%s %d %s" % [DAYS[weekday(day)], ymd.day, MONTHS[ymd.month]]


## Ports hospital mask service (orders.js maskService).
func mask_service_blocker() -> String:
	var s: Dictionary = G.sides[0]
	var rem: float = float(s.cool.get("maskService", 0.0))
	if not G.running:
		return "Resume the battle to issue orders."
	if rem > 0.0:
		return "Next service request in %ds." % ceili(rem)
	if s.gasMasks >= 100.0:
		return "Masks are fully serviced."
	if s.ammo < 2:
		return "Two work munitions are required."
	return ""


func order_mask_service() -> bool:
	if mask_service_blocker() != "":
		return false
	var s: Dictionary = G.sides[0]
	s.ammo -= 2
	s.cool.maskService = 600.0
	Game.msg("The hospital orderly has begun inspecting and servicing the company gas masks.")
	Game.later(90.0, "serviceMasks")
	return true


## Ports planCalendarEvents(): three replacements arrive on the third day of each
## turn in the line, or every Tuesday where there are no turns.
func plan_calendar_events() -> void:
	var to_tuesday := (2 - weekday(G.dayCount) + 7) % 7
	if to_tuesday == 0:
		to_tuesday = 7
	var day: int = G.dayCount + to_tuesday
	if Game.billets.rotates():
		day = Billets.first_day(Billets.turn_of(G.dayCount)) + 2
	if not G.calendarEvents.any(func(e): return e.day == day and e.type == "arrival"):
		G.calendarEvents.append({"day": day, "type": "arrival", "count": 3, "status": "expected"})
	G.calendarEvents.sort_custom(func(a, b): return a.day < b.day)


func delivery_label(e: Dictionary) -> String:
	return "Supply wagon" if e.type == "ammunition" else "Reinforcements"


## Ports supplyContents().
func supply_contents(e: Dictionary) -> String:
	var parts := ["%.1f rations" % e.get("rations", 0.0)]
	if e.get("ammo", 0):
		parts.append("%d work munitions" % e.ammo)
	if e.get("rifleRounds", 0):
		parts.append("%d rifle rounds" % e.rifleRounds)
	if e.get("mgReserve", 0):
		parts.append("%d MG rounds" % e.mgReserve)
	if e.get("grenades", 0):
		parts.append("%d hand grenades" % e.grenades)
	if e.get("maskFilters", 0):
		parts.append("%d mask filters" % e.maskFilters)
	return " · ".join(parts)


## Ports reviewDeliverySchedules() and difficultyInspectRations(): wagons may be
## delayed by the road or arrive short; battalion may rush men to a threatened sector.
func review_delivery_schedules(day: int) -> void:
	var config := difficulty()
	for e in G.calendarEvents:
		if e.status != "expected" or not (e.type in ["arrival", "reinforcements", "ammunition"]):
			continue
		var flooded: bool = G.trenches[0].water >= 65
		if e.type == "ammunition" and e.day == day and not e.get("inspected", false) and config.rationShortfallChance > 0:
			e.inspected = true
			if Game.rng.randf() < config.rationShortfallChance:
				var before: float = e.get("rations", 0.0)
				e.rations = roundf(before * config.rationShortfallShare * 10.0) / 10.0
				var reason: String = Game.pick(["water-damaged ration sacks", "spoiled tins found at the road depot", "a short allocation from battalion stores"])
				e.reason = reason
				Game.msg("Command-tent update: %s. The wagon now carries %.1f rations (%.1f lost from its allocation)." % [reason, e.rations, before - e.rations])
		var chance := 0.38 if flooded else 0.2
		if e.type == "ammunition":
			chance = minf(0.95, chance * config.rationDelayScale)
		if e.day == day and not e.get("disrupted", false) and Game.rng.randf() < chance:
			var delay := 1 + Game.rng.randi_range(0, 1)
			e.day += delay
			e.disrupted = true
			e.reason = "flooding near the supply trench" if flooded else Game.pick(["a damaged supply road", "enemy shellfire along the route", "a break in communications"])
			Game.msg("Command-tent update: %s delayed by %s. Revised expected arrival: %s." % [delivery_label(e), e.reason, date_text(e.day)])
		elif e.type == "reinforcements" and e.day > day + 1 and not e.get("advanced", false) \
				and (G.assault[1] != null or (G.F >= 3 and _alive(1) > _alive(0))) and Game.rng.randf() < 0.25:
			e.day = maxi(day + 1, e.day - 1)
			e.count += 2
			e.advanced = true
			e.reason = "High Command diverted a reserve platoon to the threatened sector"
			Game.msg("Command-tent update: %s. Reinforcements increased to %d; expected %s." % [e.reason, e.count, date_text(e.day)])


func _alive(side: int) -> int:
	return G.men.filter(func(s): return s.alive and s.side == side).size()


## Ports processCalendarEvents(): today's deliveries set off up the rear route.
func process_calendar_events(day: int) -> void:
	for e in G.calendarEvents:
		if e.day != day or e.status != "expected":
			continue
		G.deliverySerial += 1
		e.deliveryId = G.deliverySerial
		e.status = "inTransit"
		var side := "top" if e.day % 2 else "bottom"
		if e.type in ["arrival", "reinforcements"]:
			G.supplyRuns.append({"kind": "men", "count": e.count, "deliveryId": e.deliveryId,
				"progress": 0.0, "duration": 32.0, "path": delivery_path(side)})
			Game.msg("Battalion dispatch is due at dawn: %d replacement soldiers have entered the rear route. They join when the party reaches the trenches." % e.count)
		elif e.type == "ammunition":
			G.supplyRuns.append({"kind": "stores", "deliveryId": e.deliveryId,
				"stores": {"rations": e.get("rations", 0.0), "ammo": e.get("ammo", 0), "rifleRounds": e.get("rifleRounds", 0),
					"mgReserve": e.get("mgReserve", 0), "grenades": e.get("grenades", 0), "maskFilters": e.get("maskFilters", 0)},
				"progress": 0.0, "duration": 36.0, "path": delivery_path(side)})
			Game.msg("High Command supply wagon is due at dawn with %s. The stores party is carrying it through the rear communication trench." % supply_contents(e))


## Ports supplyDeliveryPath(): from the hospital road up a rear trench into the reserve line.
func delivery_path(side: String) -> Array:
	var y := 80.0 if side == "top" else 470.0
	var pts: Array = (Duties.REAR_TOP if side == "top" else Duties.REAR_BOTTOM).duplicate()
	pts.reverse()
	pts += Game.trench_route_points(0, y, 258.0)
	return pts


## Ports advanceSupplyRuns().
func advance_supply_runs(dt: float) -> void:
	for r in G.supplyRuns:
		r.progress = minf(1.0, r.progress + dt / r.duration)
		if r.progress < 1:
			continue
		var e = null
		for x in G.calendarEvents:
			if x.get("deliveryId", -1) == r.deliveryId:
				e = x
		if e != null:
			e.status = "arrived"
		if r.kind == "men":
			var received := receive_reinforcements(r.count)
			Game.msg("Battalion dispatch reaches the trenches: %d replacements report. %d fit into open billets; %d await your decision." % [r.count, received.placed, received.held])
		else:
			var v: Dictionary = r.stores
			var s: Dictionary = G.sides[0]
			ration_change(v.rations, "Supply delivery")
			s.ammo += v.ammo
			G.trenches[0].rifleStock += v.rifleRounds
			G.trenches[0].grenadeStock += v.grenades
			s.mgReserve += v.mgReserve
			s.gasMasks = minf(100.0, s.gasMasks + v.maskFilters)
			var worn: float = s.equipment
			s.equipment = minf(100.0, worn + WAGON_EQUIPMENT)
			Game.msg("The supply party reaches the rear line. Received: %s.%s" % [supply_contents(v),
				" Spare fittings bring the equipment up to %d%%." % roundi(s.equipment) if s.equipment > worn else ""])
	G.supplyRuns = G.supplyRuns.filter(func(r): return r.progress < 1)


## Equipment a stores wagon makes good: it wears 1.5 a day.
const WAGON_EQUIPMENT := 10.0


## Ports receiveReinforcements(): new men take open billets; the rest wait.
func receive_reinforcements(count: int) -> Dictionary:
	Game.settle_friendly_billets()
	var placed := 0
	var held: Array = []
	for i in count:
		var s := Game.mk(0, -1, "reserve")
		s.nextRestAt = G.seconds + 60.0
		if Game.place_in_friendly_trench(s, 0):
			placed += 1
		else:
			held.append(s.id)
	queue_surplus(held)
	return {"placed": placed, "held": held.size()}


## The men walking up the rear route, for the battlefield: key, x, y, flip.
func porters() -> Array:
	var out: Array = []
	for i in G.supplyRuns.size():
		var r: Dictionary = G.supplyRuns[i]
		var n: int = mini(r.get("count", 3), 6) if r.kind == "men" else 3
		var length := Duties.path_length(r.path)
		for j in n:
			var p := clampf(r.progress - j * 14.0 / length, 0.0, 1.0)
			var q := Combat.route_point(r.path, p)
			out.append({"key": "%d:%d" % [r.deliveryId, j], "x": q.x, "y": q.y, "walk": p > 0.0 and p < 1.0,
				"carrying": r.kind == "stores"})
	return out


# ---------- rations (supplies-and-calendar.js) ----------

## Ports rationRate(): rations per simulation second for the company.
func ration_rate() -> float:
	return _alive(0) / 3840.0 * difficulty().rationUse * Game.comforts.use_factor()


func ration_days() -> float:
	var daily := ration_rate() * 960.0
	return G.sides[0].rations / daily if daily > 0 else 99.0


## Ports rationForecast().
func ration_forecast() -> String:
	var daily := ration_rate() * 960.0
	if daily <= 0:
		return "No men drawing rations"
	return "%.1f quiet days at current strength (%.1f rations/day)" % [G.sides[0].rations / daily, daily]


## Ports foodRecovery(): hunger slows rest and healing.
func food_recovery() -> float:
	var h: float = G.get("hunger", 0.0)
	return 0.35 if h >= 480 else (0.5 if h >= 240 else (0.65 if h > 0 else 1.0))


## Ports mwLedgerDay(): today's entry in the daily ration ledger.
func ledger_day() -> Dictionary:
	if not G.has("rationLedger"):
		G.rationLedger = []
	for e in G.rationLedger:
		if e.day == G.dayCount:
			return e
	var entry := {"day": G.dayCount, "opening": G.sides[0].rations, "sources": {}, "closing": G.sides[0].rations}
	G.rationLedger.append(entry)
	return entry


## Ports mwRationChange(): rations never go below zero, and every change is
## entered in the day's ledger under its source.
func ration_change(amount: float, source := "Other recorded stores change") -> float:
	var p: Dictionary = G.sides[0]
	var entry := ledger_day()
	var before: float = p.rations
	p.rations = maxf(0.0, before + amount)
	var actual: float = p.rations - before
	if actual != 0.0:
		entry.sources[source] = entry.sources.get(source, 0.0) + actual
		entry.closing = p.rations
	return actual


## Ports pendingSupplyText(): food on its way, by date.
func pending_supply_text() -> String:
	var lines: Array = []
	for e in G.calendarEvents:
		if e.status == "expected" and e.get("rations", 0.0) > 0 and e.day >= G.dayCount:
			lines.append("%s · %.1f rations%s" % [date_text(e.day), e.rations, " (delayed)" if e.get("delayed", false) else ""])
	return "No food deliveries are expected. Ask battalion from the officers' tent." if lines.is_empty() else " · ".join(lines)


## Ports the ration part of supplyReadinessStep(): meals, hunger and its stages.
func ration_step(step: float) -> void:
	var p: Dictionary = G.sides[0]
	var rate := ration_rate()
	if rate > 0 and p.rations > 0 and p.rations / (rate * 960.0) <= 2:
		if not G.lowFoodWarned:
			G.lowFoodWarned = true
			Game.msg("Food stores are below two quiet days at current strength. Request rations now; a wagon normally takes two days.")
	elif p.rations > 0:
		G.lowFoodWarned = false
	var need := rate * step
	var available := minf(p.rations, need)
	ration_change(-available, "Meals and daily consumption")
	if available < need:
		G.hunger += (1.0 - available / need) * step if need > 0 else 0.0
		var stage := 3 if G.hunger >= 480 else (2 if G.hunger >= 240 else 1)
		if stage > G.foodStage:
			G.foodStage = stage
			Game.msg(["", "Rations exhausted. Rest and hospital recovery are slower; request supplies at the officers' tent.",
				"Continued hunger: fatigue is rising across the company.",
				"Prolonged ration shortage: morale is falling as well as physical readiness."][stage])
		if G.hunger >= 480:
			G.hungerMorale += step
			while G.hungerMorale >= 180:
				G.hungerMorale -= 180
				p.morale = clampf(p.morale - Game.combat.moral_loss(2), 0, 100)
	elif p.rations > 0 and G.hunger > 0:
		G.hunger = maxf(0.0, G.hunger - step * 0.5)
		if G.hunger <= 0:
			G.foodStage = 0
			G.hungerMorale = 0.0
			Game.msg("Regular meals have restored the company's recovery rate.")


# ---------- the day (supplies-and-calendar.js) ----------

## Every frame: deliveries on the road, dawn mist, and stand-to at dawn and dusk.
func step(dt: float) -> void:
	advance_supply_runs(dt)
	mist_step(dt)
	stand_to_step()
	Game.comforts.step()
	Game.prisoners.step(dt)
	Game.sandbox.step(dt)


## Ports the mist part of dawnAndDusk(): before dawn a mist may rise, and it
## burns off by nine.
func mist_step(dt: float) -> void:
	var m: float = G.dayMinute
	var prev: float = G.get("mistMinute", m)
	G.mistMinute = m
	var crossed := func(x: float) -> bool: return prev < x and m >= x
	if crossed.call(270.0):
		G.fogTarget = Game.rnd(0.6, 1.0) if Game.rng.randf() < 0.45 and not Game.is_rain() else 0.0
		if G.fogTarget > 0:
			Game.msg("Mist is rising off the ground before dawn. Visibility will be poor until it burns off, and dawn attacks are likely in weather like this.")
	if crossed.call(540.0):
		if G.fog > 0.2:
			Game.msg("The morning mist burns off.")
		G.fogTarget = 0.0
	var target: float = G.get("fogTarget", 0.0)
	G.fog += (target - G.fog) * minf(1.0, dt * 0.08)
	if G.fog < 0.005 and target <= 0:
		G.fog = 0.0


## Every 0.2 s of simulation.
func sim_step(step: float) -> void:
	ration_step(step)
	deployment_auto_step()
	if G.surplusOffer != null and G.assault[1] == null and G.F >= 0:
		place_surplus()


## Ports the stand-to part of dawnAndDusk().
func stand_to_step() -> void:
	var m: float = G.dayMinute
	var routine := (m >= 300 and m < 390) or (m >= 1080 and m < 1140)
	# A scouted attack: the company stands to before it comes (Buildup).
	var stand: bool = routine or Game.buildup.stand_to()
	if stand and not G.standTo:
		Game.msg(("Stand-to at dawn: every man is on the fire-step with his rifle until full light." if m < 720 \
			else "Stand-to at dusk: every man is on the fire-step until dark.") if routine \
			else "Stand-to on the scouts' warning: every man is on the fire-step, waiting for them.")
	if not stand and G.standTo:
		Game.msg("Stand down. Sentries stay posted and the rest of the company returns to routine.")
	G.standTo = stand


## Ports campaignMorning(): the weekly plan, the morning report, wear on masks
## and kit, and today's deliveries.
func campaign_morning() -> void:
	if Game.campaign.dawn_begin():
		return
	ledger_day()
	Game.comforts.dawn()
	var s: Dictionary = G.sides[0]
	if G.dayCount == Billets.first_day(Billets.turn_of(G.dayCount)) if Game.billets.rotates() else weekday(G.dayCount) == 1:
		Game.settle_friendly_billets()
		plan_calendar_events()
	review_delivery_schedules(G.dayCount)
	var notes: Array = []
	for e in G.calendarEvents:
		if e.status in ["expected", "inTransit"] and e.type in ["arrival", "reinforcements", "ammunition"]:
			notes.append("%s %s" % ["Supply wagon: " + supply_contents(e) if e.type == "ammunition" else "%d reinforcements" % e.count,
				"are on the route" if e.status == "inTransit" else "expected " + date_text(e.day)])
	Game.msg("Morning report: %d men fit or recovering; %d work munitions and %.1f rations on hand (%s); %d artillery shells. %s" % [
		_alive(0), s.ammo, s.rations, ration_forecast(), s.shells,
		"; ".join(notes) if not notes.is_empty() else "No deliveries are currently scheduled."])
	s.gasMasks = maxf(0.0, s.gasMasks - 2)
	G.sides[1].gasMasks = maxf(0.0, G.sides[1].gasMasks - 2)
	s.equipment = maxf(0.0, s.equipment - 1.5)
	Game.msg("Dawn, day %d: %d replacements arrived and %d men were lost. Gas masks %d%% · equipment %d%%." % [
		G.dayCount, G.dayArrivals, G.dayLosses, roundi(s.gasMasks), roundi(s.equipment)])
	G.dayArrivals = 0
	G.dayLosses = 0
	G.dayFront = G.F
	G.ui.dispatch = false
	G.dayEnemyLosses = 0
	G.dayLetters = 0
	process_calendar_events(G.dayCount)
	Game.raids.night_watch_dawn()
	Game.raids.bodies_dawn()
	Game.campaign.dawn_end()


## The evening dispatch: how the day went, read at dusk (EveningDispatch).
## Lines of [heading, text].
func evening_dispatch() -> Array:
	var s: Dictionary = G.sides[0]
	var lines: Array = []
	var front: int = G.get("dayFront", G.F)
	var ground := "The line held where it stood this morning: the %s is still ours." % Game.tn(G.F)
	if G.F > front:
		ground = "Ground gained: the %s was taken today." % Game.tn(G.F)
	elif G.F < front:
		ground = "Ground lost: the enemy took the %s. Our front is now the %s." % [Game.tn(front), Game.tn(G.F)]
	lines.append(["Ground", ground])
	var lost: int = G.dayLosses
	var wounded: int = G.men.filter(func(m): return m.alive and m.side == 0 and m.wounded).size()
	var enemy: int = G.get("dayEnemyLosses", 0)
	lines.append(["Casualties", "%s lost since dawn; %s wounded in the lines or in care. Enemy losses seen: %d." % [
		"No men" if lost == 0 else ("1 man" if lost == 1 else "%d men" % lost),
		"none" if wounded == 0 else str(wounded), enemy]])
	var seen := ""
	if Game.raids.rear_revealed():
		seen = "Fresh reports in hand: the enemy rear can be seen for now."
	else:
		var rumours: Array = G.get("rumours", [])
		var live := rumours.filter(func(r): return G.seconds - float(r.at) < Raids.RUMOUR_LIFE)
		seen = "The enemy rear is in fog; no one has seen behind their front line." if live.is_empty() \
			else "The enemy rear is in fog. %s from the last look, %s old." % [
				"1 rumour stands" if live.size() == 1 else "%d rumours stand" % live.size(), _age_text((G.seconds - float(live[0].at)) * 1.5)]
	lines.append(["Scouting", seen])
	var vets: int = G.men.filter(func(m): return m.alive and m.side == 0 and Combat.veteran(m)).size()
	var letters: int = G.get("dayLetters", 0)
	lines.append(["The men", "Company morale %d. %s%s" % [roundi(s.morale),
		("1 letter written home today. " if letters == 1 else "%d letters written home today. " % letters) if letters > 0 else "",
		("1 veteran in the company." if vets == 1 else "%d veterans in the company." % vets) if vets > 0 else "No veterans yet."]])
	if G.dayCount == Game.billets.relief_day():
		lines.append(["Relief", "The relieving company comes up tonight. %s" % ("Your tour ends with it." if G.dayCount == Billets.tour_end() \
			else "Six days in billets, then another sector. Every two works finished raise the next front line by a level." if Game.postings.on() \
			else "Six days in billets, then back to these trenches. Finish what you can: they will keep it.")])
	if Game.postings.on():
		lines.append(["Your task", "%s. %s." % [Game.postings.task_words()[0], Game.postings.progress()]])
	lines.append(["Stores", "%d rounds of work munitions, %.1f days of rations, %d field-gun shells." % [s.ammo, s.rations, s.shells]])
	return lines


## Game minutes as "40 minutes" or "3 hours".
static func _age_text(minutes: float) -> String:
	if minutes < 90.0:
		return "%d minutes" % maxi(1, roundi(minutes))
	return "%d hours" % roundi(minutes / 60.0)


## Deliveries still to come, soonest first.
func pending_deliveries() -> Array:
	var out: Array = G.calendarEvents.filter(func(e): return e.status in ["expected", "inTransit"] and e.type in ["arrival", "reinforcements", "ammunition"])
	out.sort_custom(func(a, b): return a.day < b.day)
	return out


# ---------- support talks with battalion (support-negotiations.js) ----------

func support() -> Dictionary:
	return G.commandSupport


## Ports mwTrustChange().
func trust_change(amount: float, reason: String) -> void:
	var state := support()
	var before: float = state.trust
	state.trust = clampf(before + amount, 0.0, 100.0)
	if is_equal_approx(state.trust, before):
		return
	state.changes.push_front({"day": G.dayCount, "change": state.trust - before, "reason": reason, "value": state.trust})
	if state.changes.size() > 40:
		state.changes.pop_back()


## Ports the trust hooks on capture(), casualty() and endAssault().
func record_result(kind: String, detail := "") -> void:
	var state := support()
	match kind:
		"capture":
			state.results.captures += 1
			trust_change(SUPPORT.captureTrust, "A trench captured and held")
		"lost":
			state.results.lost += 1
			trust_change(SUPPORT.lostTrust, "A company trench lost")
		"repulse":
			state.results.repulses += 1
			trust_change(SUPPORT.repulseTrust, "Enemy assault repulsed; company line held")
		"death":
			state.results.deaths += 1
			trust_change(SUPPORT.deathTrust, "Confirmed death: " + detail)
	if kind != "death":
		Game.campaign.on_result(kind)


static func trust_label(value: float) -> String:
	return "Confident" if value >= 75 else ("Receptive" if value >= 50 else ("Sceptical" if value >= 30 else "Strained"))


static func terms_text(t: Dictionary) -> String:
	var parts := []
	if t.rations:
		parts.append("%d rations" % t.rations)
	if t.soldiers:
		parts.append("%d soldiers" % t.soldiers)
	if t.stores:
		parts.append("standard stores wagon")
	return " · ".join(parts) if not parts.is_empty() else "No allocation"


## Ports mwSupportFacts(): what battalion knows about the company.
func support_facts() -> Dictionary:
	var state := support()
	var p: Dictionary = G.sides[0]
	var pending: Array = G.calendarEvents.filter(func(e): return e.status == "expected")
	var incoming := 0
	var food := 0.0
	for e in pending:
		if e.type in ["reinforcements", "arrival"]:
			incoming += e.count
		elif e.type == "ammunition":
			food += e.get("rations", 0.0)
	var daily := ration_rate() * 960.0
	var capacity: int = maxi(0, G.F + 1) * Config.CAP
	var men := _alive(0)
	var shortage := maxi(0, capacity - men - incoming)
	var gap := maxf(0.0, daily * 3.0 - p.rations - food)
	var food_limit := mini(SUPPORT.maxRations, maxi(3, roundi(7.0 * difficulty().rationDelivery * (0.55 + state.trust / 100.0) + minf(daily * 2.0, gap * 0.35))))
	var soldier_limit := 0
	if p.morale >= 45:
		soldier_limit = mini(mini(SUPPORT.maxSoldiers, p.reserve), maxi(1, roundi(2.0 + state.trust / 20.0 + minf(4.0, shortage * 0.3))))
	return {"men": men, "capacity": capacity, "incoming": incoming, "food": food, "daily": daily,
		"shortage": shortage, "gap": gap, "foodLimit": food_limit, "soldierLimit": soldier_limit}


static func clean_terms(value: Dictionary) -> Dictionary:
	return {
		"rations": clampi(int(value.get("rations", 0)), 0, SUPPORT.maxRations),
		"soldiers": clampi(int(value.get("soldiers", 0)), 0, SUPPORT.maxSoldiers),
		"stores": bool(value.get("stores", false)),
	}


## Ports mwSupportBlock(): why a request cannot be sent, or "".
func support_block(terms: Dictionary, meeting: Variant) -> String:
	var p: Dictionary = G.sides[0]
	var locks: Dictionary = meeting.locks if meeting != null else {}
	if not terms.rations and not terms.soldiers and not terms.stores:
		return "Choose an amount of food, replacements or a stores wagon."
	if terms.soldiers and p.morale < 45:
		return "Company morale must be at least 45 before command will release replacements."
	if terms.soldiers > p.reserve:
		return "Only %d replacement soldiers remain in the battalion reserve." % p.reserve
	if (terms.rations or terms.stores) and p.cool.supply > 0 and not locks.get("supply", false):
		return "Stores requests reopen in %d simulation seconds." % ceili(p.cool.supply)
	if terms.soldiers and p.cool.reinforce > 0 and not locks.get("reinforce", false):
		return "Replacement requests reopen in %d simulation seconds." % ceili(p.cool.reinforce)
	return ""


## Ports mwSupportOdds(): the chance battalion agrees in full, and the chance it
## walks away from a pressed meeting.
func support_odds(terms: Dictionary, meeting: Dictionary) -> Dictionary:
	var state := support()
	var f := support_facts()
	var food_load: float = terms.rations / float(f.foodLimit)
	var men_load: float = terms.soldiers / float(maxi(1, f.soldierLimit))
	var chance := clampf(0.30 + state.trust * 0.005 + (0.10 if f.gap > 0 and terms.rations else 0.0)
		+ (0.10 if f.shortage > 0 and terms.soldiers else 0.0) - maxf(0.0, food_load - 1.0) * 0.30
		- maxf(0.0, men_load - 1.0) * 0.28 - (0.05 if terms.stores else 0.0) - meeting.round * 0.06, 0.08, 0.95)
	var last = meeting.lastRequest
	var raising: bool = last != null and (terms.rations > last.rations or terms.soldiers > last.soldiers or (terms.stores and not last.stores))
	var withdrawal := 0.0
	if meeting.round >= 5:
		withdrawal = 1.0
	elif meeting.round > 0:
		withdrawal = clampf(0.08 + (meeting.round - 1) * 0.14 + (100.0 - state.trust) * 0.0015 + (0.12 if raising else 0.0), 0.0, 0.9)
	return {"chance": chance, "withdrawal": withdrawal}


## Ports mwSupportNewMeeting().
func new_meeting(kind := "supply") -> Dictionary:
	var state := support()
	state.serial += 1
	state.meeting = {
		"id": state.serial, "phase": "draft", "round": 0, "locks": {},
		"request": {"rations": 0 if kind == "reinforce" else 7, "soldiers": mini(6, G.sides[0].reserve) if kind == "reinforce" else 0,
			"stores": kind != "reinforce"},
		"offer": null, "lastRequest": null, "transcript": [],
		"reply": "State what the company needs. Battalion will consider your record, present strength and outstanding deliveries.",
	}
	return state.meeting


func meeting() -> Dictionary:
	if support().meeting == null:
		return new_meeting()
	return support().meeting


## Ports mwSupportSubmit(): send the request; battalion offers, cuts or refuses.
func submit_request() -> void:
	var n := meeting()
	if not (n.phase in ["draft", "offer"]) or not G.running:
		return
	var terms := clean_terms(n.request)
	var why := support_block(terms, n)
	if why != "":
		Game.toast(why)
		return
	var odds := support_odds(terms, n)
	var p: Dictionary = G.sides[0]
	if terms.rations or terms.stores:
		n.locks.supply = true
		p.cool.supply = maxf(p.cool.supply, SUPPORT.supplyCooldown)
	if terms.soldiers:
		n.locks.reinforce = true
		p.cool.reinforce = maxf(p.cool.reinforce, SUPPORT.reinforceCooldown)
	n.round += 1
	n.lastRequest = terms.duplicate()
	n.transcript.append({"who": "Captain", "text": terms_text(terms)})
	if n.round > 1:
		trust_change(-2, "Pressed battalion for a revised allocation")
	if Game.rng.randf() < odds.withdrawal:
		n.phase = "refused"
		n.offer = null
		n.reply = "Enough, Captain. This conference is closed. The proposed allocation is withdrawn; nothing from this meeting will be dispatched."
		trust_change(-4, "Battalion withdrew support after repeated demands")
		n.transcript.append({"who": "Battalion", "text": n.reply})
		Game.msg("Support talks closed: battalion withdrew its offer after repeated demands.")
		return
	var f := support_facts()
	var offer: Dictionary
	if Game.rng.randf() < odds.chance:
		offer = terms.duplicate()
	else:
		offer = {
			"rations": mini(terms.rations, maxi(1 if terms.rations else 0, floori(f.foodLimit * (0.75 + Game.rng.randf() * 0.25)))),
			"soldiers": mini(terms.soldiers, floori(f.soldierLimit * (0.75 + Game.rng.randf() * 0.25))),
			"stores": false,
		}
		if offer.rations == terms.rations and offer.soldiers == terms.soldiers:
			if offer.rations > 1:
				offer.rations = maxi(1, floori(offer.rations * 0.75))
			elif offer.soldiers > 0:
				offer.soldiers -= 1
	if not offer.rations and not offer.soldiers and not offer.stores:
		n.phase = "refused"
		n.offer = null
		n.reply = "Battalion cannot release an allocation on these terms. No new support will be dispatched from this meeting."
	else:
		n.phase = "offer"
		n.offer = offer
		var full: bool = offer.rations == terms.rations and offer.soldiers == terms.soldiers and offer.stores == terms.stores
		n.reply = "Agreed in principle, Captain. Accept the allocation and the quartermaster will arrange dispatch." if full \
			else "We can authorise %s. %s Accept these terms, or submit a revised demand and risk losing the offer." % [
				terms_text(offer), "Your thin garrison has been taken into account." if f.shortage else "Other companies also need men and stores."]
	n.transcript.append({"who": "Battalion", "text": n.reply})


## Ports mwSupportAccept(): the offer goes on the calendar for two days' time.
func accept_offer() -> void:
	var n := meeting()
	if n.phase != "offer" or n.offer == null or not G.running:
		return
	var terms: Dictionary = n.offer.duplicate()
	var why := support_block(terms, n)
	if why != "":
		Game.toast(why)
		return
	var day: int = G.dayCount + 2
	var p: Dictionary = G.sides[0]
	if terms.soldiers:
		p.reserve -= terms.soldiers
		G.calendarEvents.append({"day": day, "type": "reinforcements", "count": terms.soldiers, "status": "expected",
			"reason": "Negotiated battalion allocation"})
	if terms.rations or terms.stores:
		var event := {"day": day, "type": "ammunition", "rations": float(terms.rations), "status": "expected",
			"reason": "Negotiated battalion allocation"}
		for k in STORES:
			event[k] = STORES[k] if terms.stores else 0
		G.calendarEvents.append(event)
	G.calendarEvents.sort_custom(func(a, b): return a.day < b.day)
	n.phase = "agreed"
	n.reply = "Allocation signed: %s. Expected %s at dawn." % [terms_text(terms), date_text(day)]
	n.transcript.append({"who": "Battalion", "text": n.reply})
	Game.msg("Support allocation agreed: %s, expected %s at dawn." % [terms_text(terms), date_text(day)])


# ---------- deployment (deployment.js) ----------

func deployment_ready(t: int) -> Array:
	return Game.in_t(t, 0).filter(func(s): return s.role == "line" and not s.wounded and s.fat < 70)


## Ports deploymentPopulation(): friendly men in the lines, not away on duty.
func deployment_population() -> int:
	return G.men.filter(func(s): return s.alive and s.side == 0 and s.t >= 0 and s.t <= G.F \
		and not (s.role in ["hospital", "medic", "recon", "raid", "assault", "down"])).size()


func deployment_occupancy(t: int) -> int:
	var n := Game.in_t(t, 0).size()
	for m in G.moves:
		if m.side == 0 and m.to == t and not m.get("done", false):
			n += m.ids.size()
	return n


## Ports deploymentShares(): each line's share, front line last in the array.
func deployment_shares() -> Array:
	var n: int = G.F + 1
	if n <= 1:
		return [100.0]
	var raw: Array
	if G.deploymentStrategy == "custom":
		var custom: Dictionary = G.get("deploymentTargets", {})
		for t in n:
			raw.append(maxf(0.0, float(custom.get(str(t), 0.0))))
		var total := 0.0
		for x in raw:
			total += x
		if total <= 0.0:
			raw.fill(100.0 / n)
			total = 100.0
		return raw.map(func(x): return x * 100.0 / total)
	var base: Array = POSTURES[G.get("deploymentStrategy", "balanced")].percent
	if n <= 3:
		raw = base.slice(0, n)
	else:
		raw = [base[0], base[1]]
		for i in n - 2:
			raw.append(base[2] / (n - 2))
	raw.reverse()
	var sum := 0.0
	for x in raw:
		sum += x
	return raw.map(func(x): return x * 100.0 / sum)


## Ports deploymentTargets(): whole men per line, capped by trench capacity.
func deployment_targets() -> Array:
	var shares := deployment_shares()
	var n := shares.size()
	var total := deployment_population()
	var limit := mini(total, n * Config.CAP)
	var exact: Array = shares.map(func(p): return p * total / 100.0)
	var targets: Array = []
	targets.resize(n)
	targets.fill(0)
	for i in limit:
		var best := -1
		var score := -INF
		for t in n:
			if targets[t] >= Config.CAP:
				continue
			var gap: float = exact[t] - targets[t]
			if gap > score:
				score = gap
				best = t
		if best < 0:
			break
		targets[best] += 1
	return targets


## Ports deploymentTransferProposal(): the next party to move, or why none can.
func deployment_proposal() -> Dictionary:
	if G.F < 0:
		return {}
	var targets := deployment_targets()
	var present: Array = []
	for t in G.F + 1:
		present.append(Game.in_t(t, 0).size())
	var pressure: bool = G.assault[1] != null and G.assault[1].to <= G.F
	if pressure and G.F > 0 and present[G.F] < mini(4, targets[G.F]):
		var from: int = G.F - 1
		var ready := deployment_ready(from)
		var n := mini(mini(2, ready.size()), mini(maxi(0, present[from] - 1), Config.CAP - deployment_occupancy(G.F)))
		if Game.link_state(from) == "cut":
			return {"blocked": "Enemy pressure at the %s, but the communication trench from the %s is cut. Repair it before moving men." % [Game.tn(G.F), Game.tn(from)]}
		if n > 0:
			ready.sort_custom(func(a, b): return a.fat < b.fat)
			return {"from": from, "to": G.F, "destination": G.F, "ids": ready.slice(0, n).map(func(s): return s.id), "urgent": true}
	var blocked := ""
	for dest in range(G.F, -1, -1):
		if present[dest] >= targets[dest]:
			continue
		var donors: Array = range(G.F + 1).filter(func(src): return present[src] > targets[src] and not deployment_ready(src).is_empty())
		donors.sort_custom(func(a, b): return absi(a - dest) < absi(b - dest))
		for src in donors:
			var next: int = src + signi(dest - src)
			var cut := false
			for link in range(mini(src, dest), maxi(src, dest)):
				if Game.link_state(link) == "cut":
					cut = true
			if cut:
				blocked = "The route from the %s to the %s is cut. Repair the communication trench before completing the formation." % [Game.tn(src), Game.tn(dest)]
				continue
			var room := Config.CAP - deployment_occupancy(next)
			if room < 1:
				blocked = "The %s is at capacity (%d men). The formation is waiting for space to clear." % [Game.tn(next), Config.CAP]
				continue
			var ready := deployment_ready(src)
			ready.sort_custom(func(a, b): return a.fat < b.fat)
			var count := mini(mini(2, present[src] - targets[src]), mini(targets[dest] - present[dest], room))
			if count > 0:
				return {"from": src, "to": next, "destination": dest, "ids": ready.slice(0, count).map(func(s): return s.id)}
	return {"blocked": blocked} if blocked != "" else {}


## Ports initializeCustomShares(): Custom starts from where the men are now.
func init_custom_shares() -> void:
	var n: int = G.F + 1
	var total := deployment_population()
	G.deploymentTargets = {}
	if total <= 0:
		for t in n:
			G.deploymentTargets[str(t)] = 100.0 / n
		return
	var used := 0.0
	for t in n:
		var p := roundf(Game.in_t(t, 0).size() * 10000.0 / total) / 100.0
		G.deploymentTargets[str(t)] = p
		used += p
	G.deploymentTargets[str(n - 1)] = float(G.deploymentTargets.get(str(n - 1), 0.0)) + 100.0 - used


## Ports the deploymentTarget action: nudges one trench's custom share.
func adjust_custom_share(t: int, delta: float) -> void:
	if G.deploymentStrategy != "custom":
		return
	var shares := deployment_shares()
	for i in shares.size():
		G.deploymentTargets[str(i)] = shares[i]
	G.deploymentTargets[str(t)] = clampf(float(G.deploymentTargets[str(t)]) + delta, 0.0, 100.0)
	G.deploymentAuto = true
	G.deploymentMessage = ""


## Ports deploymentRecommendation(): what the formation is doing, or why not.
func deployment_advice() -> String:
	if G.deploymentAuto and not G.running:
		return "Formation selected. Resume the battle to begin automatic movement."
	if G.deploymentAuto and G.moves.any(func(m): return m.side == 0):
		return "Automatic redistribution is underway. Parties travel one communication trench at a time."
	if G.deploymentMessage != "" and not G.deploymentAuto:
		return G.deploymentMessage
	var p := deployment_proposal()
	if p.has("ids") and not p.ids.is_empty():
		if not G.deploymentAuto:
			return "%s is below its share. Select a formation to move fit soldiers there." % Game.tn(p.destination).capitalize()
		if p.get("urgent", false):
			return "Enemy pressure at the %s; rested available soldiers are being sent forward." % Game.tn(G.F)
		return "The %s is below its %d%% share. Fit soldiers are moving there automatically." % [Game.tn(p.destination), roundi(deployment_shares()[p.destination])]
	if p.has("blocked"):
		return p.blocked
	if G.deploymentAuto:
		return G.deploymentMessage if G.deploymentMessage != "" else "The selected formation is in place."
	return "Select a formation to automatically move available fit soldiers toward its percentages."


## Picks a posture and starts moving men toward it.
func set_posture(key: String) -> void:
	if not POSTURES.has(key):
		return
	if key == "custom" and G.deploymentStrategy != "custom":
		init_custom_shares()
	G.deploymentStrategy = key
	G.deploymentAuto = true
	G.deploymentMessage = ""
	Game.msg("Company posture: %s. Fit men will move one communication trench at a time." % POSTURES[key].title)


## Ports deploymentAutoStep().
func deployment_auto_step() -> void:
	if not G.deploymentAuto or not G.running or G.rotation != null:
		return
	if G.assault[0] != null or G.assault[1] != null or G.attackPending or G.raid != null:
		G.deploymentAuto = false
		G.deploymentMessage = "Reorganisation stopped because fighting began. Select the formation again when the line is quiet."
		return
	if G.moves.any(func(m): return m.side == 0):
		return
	if deployment_population() > (G.F + 1) * Config.CAP:
		G.deploymentAuto = false
		G.deploymentMessage = "Reorganisation stopped: the company exceeds available trench capacity."
		return
	var p := deployment_proposal()
	if p.has("ids") and not p.ids.is_empty():
		var n := Game.start_move(p.ids, p.from, p.to, 0)
		if n > 0:
			for id in p.ids:
				G.selection.erase(id)
			G.deploymentMessage = "Moving %d fit %s from the %s toward the %s." % [n, "soldier" if n == 1 else "soldiers", Game.tn(p.from), Game.tn(p.destination)]
			Game.msg("Automatic formation order: %d fit %s leave the %s for the %s through the communication trench." % [
				n, "soldier" if n == 1 else "soldiers", Game.tn(p.from), Game.tn(p.to)])
			return
		# Refused, with men still to move: the formation is not in place.
		G.deploymentAuto = false
		G.deploymentMessage = "The %s has no free place for the next party. Select the formation again when men have moved on." % Game.tn(p.to)
		Game.msg("Formation paused: " + G.deploymentMessage)
		return
	if p.has("blocked"):
		G.deploymentAuto = false
		G.deploymentMessage = p.blocked
		Game.msg("Formation paused: " + p.blocked)
		return
	G.deploymentAuto = false
	G.deploymentMessage = "The selected formation is in place."
	Game.msg("Automatic troop redistribution is complete.")


# ---------- surplus men (movement-and-work.js, rotations-and-surplus.js) ----------

## Ports queueSurplus(): men with no billet wait with the officers.
func queue_surplus(ids: Array, reason := "The friendly trenches are at capacity") -> void:
	if ids.is_empty():
		return
	if G.surplusOffer == null:
		G.surplusOffer = {"ids": [], "reason": reason}
	for id in ids:
		if not id in G.surplusOffer.ids:
			G.surplusOffer.ids.append(id)
	G.surplusOffer.reason = reason


## Surplus men still waiting with the officers.
func surplus_men() -> Array:
	if G.surplusOffer == null:
		return []
	return G.surplusOffer.ids.map(Game.by_id).filter(func(s): return s != null and s.alive and s.role == "reserve")


## Billets have opened: waiting men join the lines.
func place_surplus() -> int:
	var placed := 0
	for s in surplus_men():
		if Game.place_in_friendly_trench(s, 0):
			placed += 1
	if G.surplusOffer != null:
		G.surplusOffer.ids = surplus_men().map(func(s): return s.id)
		if G.surplusOffer.ids.is_empty():
			G.surplusOffer = null
	if placed:
		Game.msg("%d waiting %s found open billets in the line." % [placed, "man has" if placed == 1 else "men have"])
	return placed


## Ports the surplusTrade action: the men go to the depot for stores.
## Ports canCommitSurplus(): in the scripted tour, surplus men may be thrown
## into a full assault from a consolidated front line.
func can_commit_surplus() -> bool:
	return G.tour != null and G.running and G.result == "" and G.F >= 0 and G.F < 5 and not G.attackPending \
		and G.assault[0] == null and G.assault[1] == null and G.get("raid") == null and G.trenches[G.F].consol >= 100


func surplus_attack_available() -> bool:
	return G.tour != null and G.F < 5


## Ports the surplusAttack action: every waiting man forms for an assault on
## the next enemy line.
func surplus_attack() -> bool:
	var men := surplus_men()
	if men.is_empty() or not can_commit_surplus():
		return false
	var from: int = G.F
	var ids := []
	var starts := {}
	for s in men:
		starts[s.id] = Game.pos_of(s)
		s.t = from
		s.role = "assaultAssembly"
		s.fixedSpot = null
		s.rearWait = false
		ids.append(s.id)
	G.surplusOffer = null
	Game.set_selection([])
	Game.combat.stage_attack(ids, starts)
	Game.msg("%d surplus men report to the %s and form for an assault on the %s." % [ids.size(), Game.tn(from), Game.tn(from + 1)])
	Game.toast("Reserve assault forming at the parapet")
	return true


func surplus_trade() -> void:
	var men := surplus_men()
	var n := men.size()
	if n == 0:
		G.surplusOffer = null
		return
	for s in men:
		s.alive = false
	Game.purge_dead()
	ration_change(n, "Surplus reinforcement exchange")
	G.sides[0].ammo += n * 2
	G.surplusOffer = null
	Game.msg("The surplus detail returns to the depot. Stores issue %d ration%s and %d munitions in exchange." % [n, "" if n == 1 else "s", n * 2])
