class_name Postings
extends RefCounted
## A run: one company, three postings (game mode "run"). It keeps the calendar
## of the turns in the line (Billets), but each turn is spent in another sector,
## chosen from three, and between them the captain chooses what the company
## brings along. The men, their experience, morale and the standing with
## Battalion go from posting to posting; the ground, its works and the enemy
## stay behind. Lose a sector and the run is over.
##
## Every sector sets a task of its own, first among the turn's orders. Done, it
## allows two choices before the next posting instead of one. What was built
## counts too: the front line of the next sector starts stronger for it.

const COUNT := Billets.TURNS

## The sectors: name, map (Config.MAPS), from which posting on (hard), what
## speaks for it and against it, its task and how many, and what it changes:
##   rate      how soon the enemy comes over (times the difficulty's)
##   shelling  the time between his bombardments (times the usual)
##   food      what the wagons bring (times the difficulty's)
##   wet, worn, cut   how our trenches are found
##   built     upgrade level they are found at
##   enemy     men more or fewer in his trenches
##   dug       upgrade levels his front has
##   guns      machine guns in each of his trenches
##   men, rations, ammo, shells   what comes with the sector
const SECTORS := {
	"wood": {"name": "Pigeon Wood", "map": "wood", "hard": 0,
		"good": "Quiet. Trees all round: nobody sees far, and there is cover all the way.", "bad": "The road is bad: wagons bring a fifth less food.",
		"task": "raid", "number": 1, "rate": 0.75, "food": 0.8},
	"marsh": {"name": "The Duckpond", "map": "somme", "hard": 0,
		"good": "The enemy is thin here, and his guns are elsewhere.", "bad": "The trenches stand in water, and it rains more often than not.",
		"task": "drain", "number": 2, "wet": true, "enemy": -4, "shelling": 1.6},
	"avenue": {"name": "Long Acre", "map": "somme", "hard": 0,
		"good": "Well-built trenches, one upgrade up on all three lines.", "bad": "The enemy knows them to the yard and shells them twice as often.",
		"task": "repulse", "number": 1, "built": 1, "shelling": 0.5},
	"spur": {"name": "Windmill Spur", "map": "spur", "hard": 0,
		"good": "You hold the top of a long slope: your men see further, shoot straighter, and he has to climb.", "bad": "The enemy wants it back and attacks more often.",
		"task": "hold", "number": 1, "rate": 1.4},
	"village": {"name": "Saint-Ouen", "map": "village", "hard": 0,
		"good": "A ruined town between the lines: cover on the way over, posts for a marksman, and cellars.", "bad": "The enemy puts marksmen in them too.",
		"task": "repulse", "number": 1},
	"ridge": {"name": "Sally Ridge", "map": "ridge", "hard": 1,
		"good": "Battalion wants it badly: 12 rations, 16 munitions and 6 shells come with you.", "bad": "The enemy holds the top of a long slope, and an attack is a slow climb.",
		"task": "take", "number": 1, "rations": 12, "ammo": 16, "shells": 6},
	"fields": {"name": "Gleaners' Field", "map": "fields", "hard": 1,
		"good": "Standing wheat from wire to wire: it hides your men as they cross.", "bad": "It hides the enemy as well, and he comes over more often.",
		"task": "raid", "number": 1, "rate": 1.25, "ammo": 10},
	"craters": {"name": "Crater Alley", "map": "craters", "hard": 1,
		"good": "Shell holes from wire to wire: cover all the way across.", "bad": "Your trenches are battered and one way to the front is cut.",
		"task": "take", "number": 1, "worn": true, "cut": true},
	"corner": {"name": "Shrapnel Corner", "map": "somme", "hard": 1,
		"good": "Four men and 6 shells are waiting for you.", "bad": "Two machine guns in every enemy trench, and heavy shelling.",
		"task": "gun", "number": 1, "men": 4, "shells": 6, "guns": 2, "shelling": 0.6},
	"slough": {"name": "The Slough", "map": "ridge", "hard": 2,
		"good": "Six men join you, and the enemy above is short of men.", "bad": "All the water runs down to you, and he looks down on it.",
		"task": "hold", "number": 1, "men": 6, "enemy": -3, "wet": true},
	"street": {"name": "Rubble Street", "map": "village", "hard": 2,
		"good": "8 shells and 12 rations, and a ruined street to attack through.", "bad": "Two machine guns in every enemy trench, and his front is a level stronger.",
		"task": "take", "number": 1, "shells": 8, "rations": 12, "guns": 2, "dug": 1},
	"redoubt": {"name": "The Redoubt", "map": "craters", "hard": 2,
		"good": "10 shells, 16 munitions, and shell holes for cover.", "bad": "A fortress: two more upgrades on his front, two guns in every trench.",
		"task": "take", "number": 1, "shells": 10, "ammo": 16, "dug": 2, "guns": 2},
	"burnt": {"name": "Burnt Wood", "map": "wood", "hard": 2,
		"good": "A good road: half as much food again on every wagon, and 10 rations at once.", "bad": "He attacks more often, and his guns do not rest.",
		"task": "repulse", "number": 2, "rate": 1.35, "shelling": 0.6, "food": 1.5, "rations": 10},
}

## What the company can bring along: name, what it does, and whether it lasts.
const KIT := {
	"draft": ["A draft of men", "Six men join, two of them seasoned.", false],
	"school": ["The bombing school", "Six green men become seasoned, and one seasoned man a veteran.", false],
	"leave": ["Leave", "Company morale +15, and +15 for every man.", false],
	"stores": ["A friend in the stores", "15 rations and 20 munitions.", false],
	"gun": ["A second machine gun", "In the front line of every sector, with a man to fire it.", true],
	"battery": ["A generous battery", "Room for 6 more shells, and 6 more at the start of every posting.", true],
	"pioneers": ["Pioneers", "Trench works take a third less time and munitions.", true],
	"sappers": ["Sappers sent ahead", "You never find a sector battered, cut off or under water.", true],
	"scouts": ["Old patrol hands", "You know the enemy's trenches on the first day of every posting.", true],
	"doctor": ["A good doctor", "The wounded are back in half the time.", true],
}

const TASKS := {
	"raid": ["Carry out a night raid", "Do any raid task on the enemy line and bring the party back."],
	"drain": ["Drain the trenches", "Dig drainage in the front line and in the second line."],
	"repulse": ["Throw the enemy back", "Stop an enemy assault before it takes a trench."],
	"hold": ["Give up nothing", "The front line must still be yours when the relief comes."],
	"take": ["Take the enemy front line", "Assault from your front line and take his."],
	"gun": ["Silence the front machine gun", "Destroy a machine gun in the enemy front line, by shell or by raid, or take the trench."],
}
## Works that count toward the next front line, and how many make a level.
const LASTING_WORKS := ["upgrade", "dugout", "op", "drain", "mgBuild"]
const WORKS_A_LEVEL := 2
## A posting is four days, and its trenches are left behind: works take half the
## time there (all but the repairs, whose time goes into filling shell holes),
## and an upgrade raises a trench by two levels at once.
const WORK_TIME := 0.5
const UPGRADE_LEVELS := 2
const MOST_LEVELS := 2
## What each posting after the first adds to the enemy.
const LATER_MEN := 2
const LATER_RESERVE := 4
const LATER_RATE := 0.1
## What a task done or missed is worth in the final grade.
const TASK_GRADE := 5.0

var G: Dictionary:
	get:
		return Game.G


func on() -> bool:
	return G.get("run") != null


func init_state() -> void:
	G.run = null
	if G.mode != "run":
		return
	G.run = {
		"index": 0, "sector": "", "offers": [], "draw": [], "choice": "", "picked": [], "picks": 1,
		"kit": [], "seen": [], "log": [], "works": 0, "broken": false,
	}
	_offer()
	G.billets = {"spent": [], "report": [], "news": [], "from": G.dayCount, "back": G.dayCount}
	G.running = false


func sector() -> Dictionary:
	return SECTORS.get(G.run.sector, {}) if on() else {}


## One of the sector's changes, or `usual` where there is none.
func value(key: String, usual: Variant) -> Variant:
	return sector().get(key, usual)


## The time between bombardments, against the usual.
func shelling() -> float:
	return float(value("shelling", 1.0))


func has(kit: String) -> bool:
	return on() and kit in G.run.kit


# ---------- the choices ----------

## Three sectors not seen yet, most of them as hard as this posting is late.
func _offer() -> void:
	var run: Dictionary = G.run
	var fresh: Array = SECTORS.keys().filter(func(id): return not id in run.seen)
	var hard: Array = Game.shuffled(fresh.filter(func(id): return SECTORS[id].hard == run.index))
	var milder: Array = Game.shuffled(fresh.filter(func(id): return SECTORS[id].hard < run.index))
	var offers: Array = hard.slice(0, 3 if milder.is_empty() else 2)
	offers.append_array(milder.slice(0, 3 - offers.size()))
	run.offers = Game.shuffled(offers)
	run.draw = Game.shuffled(KIT.keys().filter(func(id): return not id in run.kit)).slice(0, 2 + run.picks)
	run.choice = ""
	run.picked = []


func choose(id: String) -> void:
	if on() and Game.billets.resting() and id in [""] + G.run.offers:
		G.run.choice = id


## Takes something along, or leaves it after all.
func pick(id: String) -> void:
	if not on() or not id in G.run.draw:
		return
	if id in G.run.picked:
		G.run.picked.erase(id)
	elif G.run.picked.size() < G.run.picks:
		G.run.picked.append(id)


func ready() -> bool:
	return on() and G.run.choice != "" and G.run.picked.size() == G.run.picks


# ---------- into a sector ----------

func march_up() -> bool:
	if not ready() or not Game.billets.resting() or G.billets.has("found"):
		return false
	var run: Dictionary = G.run
	var first: bool = run.log.is_empty()
	run.sector = run.choice
	run.seen.append(run.sector)
	for id in run.picked:
		if KIT[id][2]:
			run.kit.append(id)
	var S := sector()
	_reckon_level()
	Game.billets._clear_field()
	_lay_ground(S)
	_lay_enemy(S)
	var day: int = G.billets.back
	G.restDays = int(G.get("restDays", 0)) + day - G.dayCount
	G.dayCount = day
	G.dayMinute = 360.0
	G.mistMinute = 360.0
	_bring_company(S, run.picked, first)
	run.works = 0
	run.broken = false
	if first:
		G.serviceRecord.startingStrength = _ours().size()
		Game.campaign.start_week()
	else:
		for e in G.calendarEvents:
			if e.status == "expected" and e.type in ["arrival", "reinforcements", "ammunition"] and e.day < day:
				e.day = day
		Game.command.campaign_morning()
	Game.settle_friendly_billets()
	if has("scouts"):
		G.intel = G.seconds + 720.0
	G.billets.found = _found(S)
	Game.vision.reset()
	Game.game_started.emit()
	Game.selection_changed.emit()
	Game.front_changed.emit()
	return true


func _ours() -> Array:
	return G.men.filter(func(s): return s.alive and s.side == 0)


## The difficulty as this sector and this posting have it (Game.level).
func _reckon_level() -> void:
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty].duplicate()
	level.enemyRate *= float(value("rate", 1.0)) * (1.0 + LATER_RATE * G.run.index)
	level.rationDelivery *= float(value("food", 1.0))
	G.run.level = level


## The ground, the trenches as they are found, and nothing of the last sector.
func _lay_ground(S: Dictionary) -> void:
	Game.use_map(S.map)
	G.map = Config.map.id
	G.F = 2
	G.billetsFrom = 2
	G.trenches = Game.fresh_trenches()
	G.links = Game.fresh_links()
	G.craters = []
	G.standTo = false
	G.sap = 0.0
	G.burials = 0
	G.mud = 0.0
	G.noQuarterUntil = -1
	G.deploymentAuto = false
	G.deploymentTargets = {}
	G.patrolDue = null
	G.nightWatch.nextFlareAt = 0.0
	G.nightWatch.dazzledUntil = 0.0
	G.captainKnowledge = Raids.fresh_knowledge()
	G.captainKnowledge.nextAircraftAt = G.seconds + 600.0
	G.wind = -1 if Game.rng.randf() < 0.5 else 1
	G.nextEvent = Game.rnd(60, 150) if S.get("wet", false) else Game.rnd(180, 300)
	G.nextShell *= shelling()
	Game.landscape.init_state()
	var guns: int = maxi(int(Combat.ENEMY_GUN_COUNTS.get(G.difficulty, 1)), int(S.get("guns", 1)))
	Game.combat.fit_trenches(guns)
	for T in G.trenches:
		T.project = null
	var level: int = int(S.get("built", 0))
	for t in 3:
		G.trenches[t].upgrade = level
	G.trenches[2].upgrade = mini(3, level + levels_earned())
	if has("sappers"):
		return
	if S.get("worn", false):
		for t in 3:
			G.trenches[t].cond = 60.0
		G.trenches[2].wire = 40.0
		Game.combat.sync_wire(2)
	if S.get("wet", false):
		for t in 3:
			G.trenches[t].water = 60.0
	if S.get("cut", false):
		G.links[1].routes.top.hp = 0.0
		G.links[1].hp = G.links[1].routes.bottom.hp


func _lay_enemy(S: Dictionary) -> void:
	for s in G.men:
		if s.side == 1 or not s.alive:
			Game._by_id.erase(s.id)
	G.men = G.men.filter(func(s): return s.side == 0 and s.alive)
	G.sides[1] = Game.fresh_enemy_side()
	G.sides[1].reserve += LATER_RESERVE * int(G.run.index)
	Game.raise_enemy()
	var change: int = int(S.get("enemy", 0)) + LATER_MEN * int(G.run.index)
	for i in maxi(0, change):
		Game.mk(1, 4 + i % 2)
	for i in maxi(0, -change):
		var spare: Array = G.men.filter(func(s): return s.side == 1 and s.role == "line" and s.t == 5 - i % 2)
		if not spare.is_empty():
			Game._by_id.erase(spare[0].id)
			G.men.erase(spare[0])
	G.trenches[3].upgrade = mini(3, int(S.get("dug", 0)) + int(G.run.index))
	for s in G.men:
		if s.side == 1:
			s.grenades = 1 if s.role == "line" and s.t == 3 else 0


## The company in its new trenches, with what it was given and what it chose.
func _bring_company(S: Dictionary, picked: Array, first: bool) -> void:
	var side: Dictionary = G.sides[0]
	for i in int(S.get("men", 0)):
		Game.mk(0, 0)
	if "draft" in picked:
		for i in 6:
			Game.mk(0, 0, "line", 1 if i < 2 else 0)
	var men := _ours()
	for s in men:
		Game.billets._refresh(s)
		s.role = "line"
		s.mgGun = 0
		if not first:
			s.morale = clampf(maxf(float(s.morale), 50.0) + 6.0, 0.0, 100.0)
		s.lastLetter = G.dayCount
	if "school" in picked:
		for s in men.filter(func(x): return x.xp == 1).slice(0, 1):
			s.xp = 2
		for s in men.filter(func(x): return x.xp == 0).slice(0, 6):
			s.xp = 1
	if not first:
		side.morale = clampf(maxf(side.morale, 50.0) + 8.0, 0.0, 100.0)
	if "leave" in picked:
		side.morale = clampf(side.morale + 15.0, 0.0, 100.0)
		for s in men:
			s.morale = clampf(s.morale + 15.0, 0.0, 100.0)
	# The stores of the sector: never less than a company starts with.
	side.rations = maxf(side.rations, float(Config.DIFFICULTY_LEVELS[G.difficulty].startingRations)) + float(S.get("rations", 0))
	side.ammo = maxi(side.ammo, 30) + int(S.get("ammo", 0))
	if "stores" in picked:
		side.rations += 15.0
		side.ammo += 20
	side.mgReserve = maxi(side.mgReserve, 120)
	side.gasMasks = maxf(side.gasMasks, 90.0)
	side.equipment = maxf(side.equipment, 90.0)
	side.gunReload = 0.0
	side.shellCapacity = 18 if has("battery") else 12
	side.shells = mini(side.shellCapacity, maxi(side.shells, 6) + int(S.get("shells", 0)) + (6 if has("battery") else 0))
	# The front first: a man in turn for each line, as far as they hold them.
	var room := [Config.CAP, Config.CAP, Config.CAP]
	var turn := 0
	for s in Game.shuffled(men):
		s.t = 0
		for i in 3:
			var t: int = [2, 1, 0][(turn + i) % 3]
			if room[t] > 0:
				s.t = t
				room[t] -= 1
				break
		turn += 1
	if has("gun"):
		var gun := Combat.fresh_gun()
		gun.mgAmmo = gun.mgCapacity
		G.trenches[2].extraGuns.append(gun)
	Game.billets._crew_guns()
	if has("gun"):
		for s in Game.in_t(2, 0):
			if s.role == "line":
				s.role = "mg"
				s.mgGun = 1
				break
	for s in men:
		s.grenades = 1 if s.role == "line" and s.t == 2 else 0


## How the sector is found: [heading, text].
func _found(S: Dictionary) -> Array:
	var ours := "Parapet and wire are sound."
	var bad: Array = []
	if not has("sappers"):
		if S.get("worn", false):
			bad.append("the parapets are battered and the wire is thin")
		if S.get("wet", false):
			bad.append("the men stand in water")
		if S.get("cut", false):
			bad.append("one way to the front is cut")
	if not bad.is_empty():
		ours = " and ".join(bad)
		ours = ours[0].to_upper() + ours.substr(1) + "."
	if G.trenches[2].upgrade > 0:
		ours += " The front line stands at upgrade level %d." % G.trenches[2].upgrade
	var theirs := "%s He has %s in each trench%s." % [S.bad if S.map == "ridge" else (load(Config.MAPS[S.map]) as FieldMap).detail,
		"one machine gun" if Game.combat.guns(3).size() == 1 else "%d machine guns" % Game.combat.guns(3).size(),
		" and a front trench at upgrade level %d" % G.trenches[3].upgrade if G.trenches[3].upgrade > 0 else ""]
	var task := task_words()
	return [
		["Your trenches", ours], ["Across the way", theirs],
		["The company", "%d men, morale %d, %d rations, %d munitions and %d shells." % [_ours().size(), roundi(G.sides[0].morale), roundi(G.sides[0].rations), G.sides[0].ammo, G.sides[0].shells]],
		["Your task", "%s. %s" % [task[0], task[1]]],
	]


# ---------- the task ----------

func task_words(id := "") -> Array:
	var S: Dictionary = SECTORS[id if id != "" else G.run.sector]
	var words: Array = TASKS[S.task].duplicate()
	if S.task == "repulse" and S.number > 1:
		words = ["Throw the enemy back twice", "Stop two enemy assaults before they take a trench."]
	return words


## The task as the first of the turn's orders (Campaign.start_week).
func objective() -> Dictionary:
	var words := task_words()
	return {"type": "posting", "title": words[0], "detail": words[1], "reward": {}, "status": "active",
		"rewardText": "counts in the final grade" if G.run.index == COUNT - 1 else "two choices, not one, before the next posting"}


func task_met(at_relief := false) -> bool:
	var S := sector()
	if S.is_empty():
		return false
	if G.run.broken:
		return true
	match S.task:
		"raid":
			return G.week.raids >= S.number
		"repulse":
			return G.week.repelled >= S.number
		"drain":
			return G.trenches[1].drain and G.trenches[2].drain
		"take":
			return G.F >= 3
		"gun":
			return G.F >= 3 or Game.combat.guns(3).any(func(g): return g.mgDestroyed)
		"hold":
			return at_relief and G.F >= 2
	return false


func progress() -> String:
	var S := sector()
	match S.get("task", ""):
		"raid":
			return "Raids carried out: %d / %d" % [mini(G.week.raids, S.number), S.number]
		"repulse":
			return "Enemy assaults stopped: %d / %d" % [mini(G.week.repelled, S.number), S.number]
		"drain":
			return "Lines drained: %d / 2" % [1, 2].filter(func(t): return G.trenches[t].drain).size()
		"take":
			return "Assaults launched: %d · our foremost trench: %s" % [G.week.attacks, Config.TN[maxi(0, G.F)]]
		"gun":
			return "The gun is silenced" if task_met() else "The gun is still firing"
		"hold":
			return "The front line is yours" if G.F >= 2 else "The front line is lost: take it back"
	return ""


func _objective() -> Variant:
	if on() and G.week != null:
		for o in G.week.objectives:
			if o.type == "posting":
				return o
	return null


## Every frame.
func step() -> void:
	var o = _objective()
	if o != null and o.status == "active" and task_met():
		Game.campaign.award(o)
		Game.toast("The task is done")


# ---------- what the battle reports ----------

## A trench work as it is done in a run.
func quick_work(type: String, W: Dictionary) -> void:
	if type != "repair":
		W.dur = roundi(W.dur * WORK_TIME)
	if type == "upgrade":
		W.note = "Raises the trench two levels at once, up to level 3. Each level cuts shell damage by 12%."


## Levels one upgrade gives a trench.
func upgrade_levels() -> int:
	return UPGRADE_LEVELS if on() else 1


## A work finished in one of our trenches (Duties.complete_work).
func on_work(type: String) -> void:
	if on() and type in LASTING_WORKS:
		G.run.works += 1


func levels_earned() -> int:
	return mini(MOST_LEVELS, floori(G.run.works / float(WORKS_A_LEVEL)))


## The enemy here is beaten altogether (Game.finish): the posting is over
## early, and the run goes on. False if this ends the game after all.
func breaks_through(text: String, won: bool) -> bool:
	if not on() or not won or G.endTitle == "RELIEVED":
		return false
	if not G.run.broken:
		G.run.broken = true
		Game.msg(text + " The company is relieved early.")
		Game.toast("The sector is yours")
		G.reliefPending = true
	G.ai.phase = "wait"
	G.ai.timer = 100000.0
	return true


# ---------- out of a sector ----------

## The posting is over: it goes on the record, and the next is offered.
## Called once the turn's orders are closed.
func close() -> void:
	if not on() or G.run.sector == "":
		return
	var run: Dictionary = G.run
	var o = _objective()
	var met: bool = o != null and o.status == "complete"
	run.log.append({"sector": run.sector, "met": met, "dead": G.week.confirmedDeaths, "ground": G.F - 2, "broken": run.broken})
	if run.index < COUNT - 1:
		run.index += 1
		run.picks = 2 if met else 1
		_offer()


## How the posting went, for the sheet: [heading, text].
func report() -> Array:
	var last: Dictionary = G.run.log[-1]
	var dead: int = last.dead
	var levels := levels_earned()
	return [
		[SECTORS[last.sector].name, "%s%s: %s. %s" % ["The enemy broke and ran. " if last.broken else "", "Task done" if last.met else "Task not done",
			task_words(last.sector)[0].to_lower(),
			"Battalion lets you take two things along." if last.met else "Battalion lets you take one thing along."]],
		["The company", "%d men march out. %s %s." % [_ours().size(),
			"No one was killed." if dead == 0 else ("1 man was killed." if dead == 1 else "%d men were killed." % dead),
			Standing.MOODS[Game.standing.mood()][1]]],
		["Works", "%s finished. %s" % ["None" if G.run.works == 0 else str(G.run.works), "Your tools go ahead of you: the next front line starts %d level%s higher." % [levels, "" if levels == 1 else "s"] if levels > 0 \
			else "Every %d that are finished raise the next front line by a level." % WORKS_A_LEVEL]],
	]


## Trenches gained over the whole run (or in the battle, where there is none).
func ground() -> int:
	if not on():
		return G.F - 2
	var sum := 0
	for l in G.run.log:
		sum += int(l.ground)
	return sum if G.run.log.size() > _playing() else sum + G.F - 2


## Which posting is being played, from 0.
func _playing() -> int:
	return maxi(0, G.run.seen.size() - 1)


func tasks_done() -> int:
	return G.run.log.filter(func(l): return l.met).size() if on() else 0


## What the tasks are worth in the grade.
func grade_points() -> float:
	return TASK_GRADE * (2 * tasks_done() - G.run.log.size()) if on() else 0.0


## The postings for the service record.
func record() -> Array:
	var rows: Array = []
	for l in G.run.log:
		rows.append([SECTORS[l.sector].name, "%s · %d dead · %s" % ["Task done" if l.met else "Task missed", l.dead,
			"line held" if l.ground == 0 else "%+d trench%s" % [l.ground, "" if absi(l.ground) == 1 else "es"]]])
	if G.run.log.size() <= _playing() and G.run.sector != "":
		rows.append([sector().name, "The run ended here"])
	return rows
