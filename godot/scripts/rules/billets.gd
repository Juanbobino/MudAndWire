class_name Billets
extends RefCounted
## The company's turns in the line, and the days out of it. A tour is three
## turns of four days in the same trenches with six days behind the line
## between them. Only the days in the line are played; the days out are spent
## on one sheet (RestPaper): three spells of two days, each given to one thing.
## The calendar goes on through them, so whatever has a date keeps it.
##
## The relief comes up in the night after the fourth day, once the line is
## quiet. Another company holds the sector meanwhile: the works are kept but
## wear a little, and the enemy builds too.

const LINE_DAYS := 4
const REST_DAYS := 6
const TURNS := 3
const CYCLE := LINE_DAYS + REST_DAYS
## Two days each.
const SPELLS := 3

## What a spell can be spent on: name, what it does.
const CHOICES := {
	"train": ["Training", "Drill, bombing and musketry. Five green men come back seasoned."],
	"draft": ["New men", "Take in a draft from the base depot. Five replacements join, all of them green."],
	"leave": ["Leave and baths", "Clean shirts, hot food and a few days' leave. Company morale +10, and +8 for every man."],
	"stores": ["Stores", "Carry for the quartermaster. +8 rations, +12 munitions and 3 shells."],
	"works": ["Working parties", "Send men up at night to help the company in your trenches. Nothing wears; sent twice, the front line gains an upgrade."],
}
const ORDER := ["train", "draft", "leave", "stores", "works"]
const TRAINED := 5
const DRAFT := 5

## What six days of another company, weather and shelling take off our trenches.
const WEAR := 12.0
const WIRE_WEAR := 15.0
## The least a connection behind our front is mended to.
const MENDED := 75.0
## The enemy in the same time.
const ENEMY_DRAFT := 6
const ENEMY_GARRISON := 18
const ENEMY_WORK := 40.0

## What a man keeps when he comes back; the rest of him starts afresh.
const KEPT := ["id", "side", "t", "role", "xp", "joinedDay", "name", "morale", "actions", "lastLetter", "tourTrust",
	"mentorId", "mentorSettled", "shotPrisoners", "immortal", "mgGun", "alive"]

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	## Out of the line: {"spent": [choices], "report": lines, "news": texts}, and once
	## the company is back "found": what it takes over.
	G.billets = null
	G.restDays = 0
	## The front as the company found it this turn.
	G.billetsFrom = G.F


# ---------- the calendar ----------

## Whether this battle goes by turns: the sandbox and the training do not.
func rotates() -> bool:
	return G.get("mode", "") != "sandbox" and not G.get("tutorial", false)


## The turn a day belongs to (0–2), with the rest that follows it.
static func turn_of(day: int) -> int:
	return clampi(floori((day - 1) / float(CYCLE)), 0, TURNS - 1)


static func first_day(turn: int) -> int:
	return turn * CYCLE + 1


static func last_day(turn: int) -> int:
	return turn * CYCLE + LINE_DAYS


static func in_line(day: int) -> bool:
	return day >= 1 and day <= last_day(turn_of(day))


## The last day in the line of the whole tour.
static func tour_end() -> int:
	return last_day(TURNS - 1)


## `day`, or if the company is out at rest then, the day it is back; 0 after the tour.
static func played(day: int) -> int:
	if in_line(day):
		return day
	var next := turn_of(day) + 1
	return first_day(next) if next < TURNS else 0


## The last day before the company next leaves the line, or a far one.
func relief_day() -> int:
	return last_day(turn_of(G.dayCount)) if rotates() else 100000


## "day 2 of 4 in the line", or "".
func day_text() -> String:
	if not rotates() or not in_line(G.dayCount):
		return ""
	return "day %d of %d in the line" % [G.dayCount - first_day(turn_of(G.dayCount)) + 1, LINE_DAYS]


## The dates of the calendar page.
func lay_calendar() -> void:
	G.calendarEvents = G.calendarEvents.filter(func(e): return not e.type in ["relief", "intoLine"])
	if not rotates():
		return
	for turn in TURNS:
		G.calendarEvents.append({"day": last_day(turn) + 1, "type": "relief", "status": "expected"})
		if turn > 0:
			G.calendarEvents.append({"day": first_day(turn), "type": "intoLine", "status": "expected"})


# ---------- out of the line ----------

func resting() -> bool:
	return G.get("billets") != null


## Whether the companies can change over now. A patrol is waited for until mid-morning.
func quiet() -> bool:
	return not G.attackPending and G.assault[0] == null and G.assault[1] == null and G.raid == null and G.eraid == null \
		and G.get("prisonerChoice") == null and G.ai.phase != "warned" \
		and (G.reconMission == null or G.dayMinute > 600.0)


## The relieving company files in: the turn is reckoned up and the battle stops.
func begin() -> void:
	G.reliefPending = false
	var C := Game.campaign
	if Game.postings.on():
		_finish_works()
	C.close_week()
	for op in G.companyEvents.operations.duplicate():
		if op.status == "active":
			C.resolve_operation(op, op.kind == "enemy" or op.attacks >= op.requiredAttacks)
	var o = Game.standing.order()
	if o != null:
		Game.standing._close(o, "withdrawn")
	if G.result != "":
		# The reckoning cost the captain his command.
		return
	Game.postings.close()
	Game.set_selection([])
	G.billets = {"spent": [], "report": _report(), "news": _news(), "from": G.dayCount, "back": back_day()}
	G.running = false
	G.ui.dispatch = false
	G.ui.briefing = false
	Game.msg("The relieving company files in after dark. Yours marches back to billets for %d days." % REST_DAYS)


func back_day() -> int:
	return first_day(turn_of(G.dayCount) + 1) if rotates() else G.dayCount + REST_DAYS


func _ours() -> Array:
	return G.men.filter(func(s): return s.alive and s.side == 0)


## How the turn went: [heading, text].
func _report() -> Array:
	if Game.postings.on():
		return Game.postings.report()
	var w: Dictionary = G.week
	var met: int = w.objectives.filter(func(o): return o.status == "complete").size()
	var men := _ours()
	var hurt: int = men.filter(func(s): return s.wounded).size()
	return [
		["The line", "The line stands where you found it." if G.F == G.billetsFrom else ("You leave it further forward than you found it: the %s is ours." % Game.tn(G.F) \
			if G.F > G.billetsFrom else "Ground was lost. The front is now the %s." % Game.tn(G.F))],
		["The company", "%d men march out, %s wounded. %s this turn." % [men.size(), "none" if hurt == 0 else str(hurt),
			"No one was killed" if w.confirmedDeaths == 0 else ("1 man was killed" if w.confirmedDeaths == 1 else "%d men were killed" % w.confirmedDeaths)]],
		["Battalion", "%d of %d orders for the turn were met. %s." % [met, w.objectives.size(), Standing.MOODS[Game.standing.mood()][1]]],
	]


## The news of the days out, which would otherwise go unread.
func _news() -> Array:
	var out: Array = []
	if Game.campaign.scripted():
		for day in range(G.dayCount, back_day()):
			if Campaign.NEWS.has(day):
				G.news.push_front({"day": day, "text": Campaign.NEWS[day]})
				out.append(Campaign.NEWS[day])
	return out


func spells_left() -> int:
	return SPELLS - G.billets.spent.size() if resting() else 0


func spend(choice: String) -> void:
	if spells_left() > 0 and CHOICES.has(choice):
		G.billets.spent.append(choice)


func start_over() -> void:
	if resting():
		G.billets.spent = []


## The days are over: everything they brought, and the sector as it is found.
func march_back() -> bool:
	if not resting() or G.billets.has("found") or spells_left() > 0:
		return false
	var spent: Array = G.billets.spent
	_finish_works()
	_clear_field()
	for s in G.men:
		if s.alive:
			_refresh(s)
	var day: int = G.billets.back
	G.restDays = int(G.get("restDays", 0)) + day - G.dayCount
	G.dayCount = day
	G.dayMinute = 360.0
	G.mistMinute = 360.0
	var found := _our_trenches(spent.count("works"))
	found.append(_enemy_trenches())
	found.append(["The company", _company(spent)])
	_crew_guns()
	Game.settle_friendly_billets()
	# What was on the road while the company was out is waiting for it.
	for e in G.calendarEvents:
		if e.status == "expected" and e.type in ["arrival", "reinforcements", "ammunition"] and e.day < day:
			e.day = day
	Game.command.campaign_morning()
	Game.vision.reset()
	Game.selection_changed.emit()
	Game.front_changed.emit()
	Game.craters_changed.emit()
	G.billets.found = found
	return true


## Back in the line: the battle goes on.
func take_over() -> void:
	if not resting() or not G.billets.has("found"):
		return
	G.billets = null
	G.billetsFrom = G.F
	G.ui.briefing = true
	G.running = true
	Game.msg("The company takes over %s." % Game.postings.sector().name if Game.postings.on() else "The company is back in the line, in the trenches it left.")


## The company in the line finishes the work in hand.
func _finish_works() -> void:
	for t in G.trenches.size():
		if G.trenches[t].project == null:
			continue
		if Game.owner(t) == 0:
			Game.duties.complete_work(t)
		G.trenches[t].project = null


## Nothing that was under way six days ago still is.
func _clear_field() -> void:
	Game.ruins.clear()
	for key in ["moves", "retreats", "gas", "shells", "bullets", "blasts", "impacts", "smoke", "dead", "rescues", "hospitalRuns",
			"supplyRuns", "restOrders", "gunReliefs", "enemyMarches", "grenadeShots", "grenadeBursts", "rumours", "selection"]:
		G[key] = []
	for key in ["raid", "eraid", "flare", "attackStage", "rotation", "reliefOrder", "reconPlan", "reconMission", "garrisonSeen",
			"prisonerChoice", "prisonerMarch", "interrogation", "buildup", "surplusOffer", "fightReport", "lastArtilleryTarget", "hit", "hqOrder"]:
		G[key] = null
	for e in G.calendarEvents:
		if e.status == "inTransit":
			e.status = "expected"
	for p in G.pending:
		if p.kind == "serviceMasks":
			G.sides[0].gasMasks = minf(100.0, G.sides[0].gasMasks + 35.0)
	G.pending = []
	G.assault = [null, null]
	G.attackPending = false
	G.hqPending = false
	G.nextHQOrder = Game.rnd(240.0, 480.0)
	G.intel = 0.0
	G.rearSeenUntil = -1.0
	G.weather = "Clear"
	G.weatherLeft = 0.0
	G.storm = false
	G.fog = 0.0
	G.fogTarget = 0.0
	G.hunger = 0.0
	G.foodStage = 0
	G.hungerMorale = 0.0
	G.nextShell = Game.rnd(300.0, 540.0)
	G.ai.phase = "wait"
	G.ai.timer = Game.rnd(480.0, 780.0)
	G.ai.erase("sawOurs")


## A man rested, healed and washed, wherever he was.
func _refresh(s: Dictionary) -> void:
	var gunner: bool = s.role == "mg" and Game.owner(s.t) == s.side
	for key in s.keys():
		if not key in KEPT:
			s.erase(key)
	if not gunner:
		s.role = "line"
		s.mgGun = 0
	s.t = clampi(s.t, 0, maxi(0, G.F)) if s.side == 0 else clampi(s.t, mini(5, G.F + 1), 5)
	s.merge(Game.fresh_man(s.id, s.side, s.t, s.role, s.xp))
	if s.t == (G.F if s.side == 0 else G.F + 1) and s.role == "line":
		s.grenades = 1


func _our_trenches(parties: int) -> Array:
	var worn := parties == 0
	for t in range(0, G.F + 1):
		var T: Dictionary = G.trenches[t]
		T.supp = 0.0
		T.consol = 100.0
		T.water = 0.0 if not worn or T.drain else minf(T.water, 25.0)
		if worn:
			T.cond = maxf(minf(T.cond, 45.0), T.cond - WEAR)
			T.wire = maxf(minf(T.wire, 30.0), T.wire - WIRE_WEAR)
		else:
			T.cond = 100.0
			if t == G.F:
				T.wire = 100.0
		Game.combat.sync_wire(t)
	for i in maxi(0, G.F):
		if G.links[i].dug:
			for kind in ["top", "bottom"]:
				Game.combat.repair_route(i, kind, maxf(0.0, MENDED - G.links[i].routes[kind].hp))
	var front: Dictionary = G.trenches[maxi(0, G.F)]
	var raised: bool = parties >= 2 and front.upgrade < 3
	if raised:
		front.upgrade += 1
	var text := "Your working parties kept it up: parapet and wire are sound." if not worn \
		else "The other company held it, and no more. Parapet at %d%%, wire at %d%%." % [roundi(front.cond), roundi(front.wire)]
	text += " The front line now stands at upgrade level %d." % front.upgrade if raised else " Every upgrade you built is still there."
	return [["Your trenches", text]]


func _enemy_trenches() -> Array:
	var e: Dictionary = G.sides[1]
	e.reserve += ENEMY_DRAFT
	e.morale = maxf(e.morale, minf(75.0, e.morale + 12.0))
	var raised := false
	for t in range(G.F + 1, 6):
		var T: Dictionary = G.trenches[t]
		T.supp = 0.0
		T.consol = 100.0
		T.water = 0.0
		T.cond = minf(100.0, T.cond + ENEMY_WORK)
		if t == G.F + 1:
			T.wire = minf(100.0, T.wire + ENEMY_WORK)
			if T.upgrade < 3:
				T.upgrade += 1
				raised = true
		Game.combat.sync_wire(t)
	while G.F < 5 and e.reserve > 0 and G.men.filter(func(s): return s.alive and s.side == 1).size() < ENEMY_GARRISON:
		var fewest: int = G.F + 1
		for t in range(G.F + 2, 6):
			if Game.in_t(t, 1).size() < Game.in_t(fewest, 1).size():
				fewest = t
		Game.mk(1, fewest)
		e.reserve -= 1
	return ["The enemy", "He has not been idle: fresh men, new wire%s. What you knew of his line is out of date." % (" and a stronger front trench" if raised else "")]


## What the spells brought the men; returns it in words.
func _company(spent: Array) -> String:
	var side: Dictionary = G.sides[0]
	side.morale = clampf(maxf(side.morale, 50.0) + 8.0, 0.0, 100.0)
	for s in _ours():
		s.morale = clampf(maxf(float(s.morale), 50.0) + 6.0, 0.0, 100.0)
		s.lastLetter = G.dayCount
	var said: Array = ["Rested, and the wounded have mended."]
	for i in spent.count("train"):
		var green := _ours().filter(func(s): return s.xp == 0).slice(0, TRAINED)
		for s in green:
			s.xp = 1
		said.append("%d green men are seasoned now." % green.size() if not green.is_empty() else "Nobody was left to train.")
	for i in spent.count("draft"):
		Game.command.receive_reinforcements(DRAFT)
	if spent.has("draft"):
		said.append("%d new men have joined." % (DRAFT * spent.count("draft")))
	for i in spent.count("leave"):
		side.morale = clampf(side.morale + 10.0, 0.0, 100.0)
		for s in _ours():
			s.morale = clampf(s.morale + 8.0, 0.0, 100.0)
	if spent.has("leave"):
		said.append("Leave has done them good: company morale is %d." % roundi(side.morale))
	for i in spent.count("stores"):
		Game.command.ration_change(8.0, "Carried up from billets")
		side.ammo += 12
		side.shells = mini(side.shellCapacity, side.shells + 3)
	if spent.has("stores"):
		said.append("The stores you carried came up with you.")
	return " ".join(said)


## A gun whose gunner was wounded or killed gets another.
func _crew_guns() -> void:
	for t in range(0, G.F + 1):
		if G.trenches[t].mgDestroyed or not Game.crew_all(t).is_empty():
			continue
		for s in Game.in_t(t, 0):
			if s.role == "line":
				s.role = "mg"
				s.mgGun = 0
				break
