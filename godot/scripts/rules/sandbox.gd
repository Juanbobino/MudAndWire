class_name Sandbox
extends RefCounted
## The sandbox: a game mode for trying every part of the game on command.
## ACTIONS lists the buttons of the sandbox panel (F9), section by section;
## run() does one and says what happened. The toggles keep our men alive,
## hold the enemy back unless told, and stop the game from ending.

const SECTIONS: Array[String] = ["Toggles", "Time", "Weather", "Enemy", "Fighting", "Trenches", "Company", "Night work", "Prisoners", "Campaign"]

## id: [section, label]
const ACTIONS := {
	"dawn": ["Time", "Dawn (05:00)"],
	"noon": ["Time", "Noon"],
	"dusk": ["Time", "Dusk (19:00)"],
	"night": ["Time", "Night (23:00)"],
	"meal": ["Time", "Just before the hot meal"],
	"next_day": ["Time", "Next day"],
	"week": ["Time", "Skip a week"],
	"rain": ["Weather", "Heavy rain"],
	"storm": ["Weather", "Thunderstorm"],
	"fog": ["Weather", "Mist"],
	"clear": ["Weather", "Clear skies"],
	"spotter": ["Weather", "Spotter plane"],
	"dogfight": ["Weather", "Dogfight"],
	"wind": ["Weather", "Turn the wind"],
	"flare": ["Weather", "Fire a Very light"],
	"enemy_flare": ["Weather", "Enemy flare"],
	"assault": ["Enemy", "Assault now"],
	"assault_rush": ["Enemy", "Assault: rush"],
	"assault_steady": ["Enemy", "Assault: steady"],
	"assault_cautious": ["Enemy", "Assault: cautious"],
	"warned": ["Enemy", "Assault with warning"],
	"buildup": ["Enemy", "Start a build-up"],
	"eraid_wire": ["Enemy", "Raid: cut our wire"],
	"eraid_bomb": ["Enemy", "Raid: bomb a gun"],
	"eraid_snatch": ["Enemy", "Raid: snatch a man"],
	"shell": ["Enemy", "Shell our front"],
	"barrage": ["Enemy", "Bombardment"],
	"gas": ["Enemy", "Gas attack"],
	"reinforce": ["Enemy", "Enemy reinforcements"],
	"our_assault": ["Fighting", "Our men go over now"],
	"fight_ours": ["Fighting", "Fight in our trench"],
	"fight_theirs": ["Fighting", "Fight in their trench"],
	"fight_won": ["Fighting", "We win the fight"],
	"fight_lost": ["Fighting", "They win the fight"],
	"gun_ours": ["Fighting", "Blow up our front gun"],
	"gun_theirs": ["Fighting", "Blow up their front gun"],
	"guns_mend": ["Fighting", "Mend every gun"],
	"their_wire": ["Fighting", "Their wire cut down"],
	"break_trench": ["Trenches", "Break our front trench"],
	"cut_links": ["Trenches", "Cut the connections"],
	"mud": ["Trenches", "Water: muddy"],
	"flood": ["Trenches", "Water: flooded"],
	"dry": ["Trenches", "Water: dry"],
	"works_now": ["Trenches", "Finish works now"],
	"works_all": ["Trenches", "Build all works"],
	"dig_in": ["Trenches", "Dig in +25%"],
	"mend_all": ["Trenches", "Repair everything"],
	"morale_up": ["Company", "Morale +15"],
	"morale_down": ["Company", "Morale −15"],
	"half": ["Company", "Half rations"],
	"full": ["Company", "Full rations"],
	"rum": ["Company", "Rum ration"],
	"post": ["Company", "Post arrives"],
	"supplies": ["Company", "Refill stores"],
	"shells": ["Company", "Refill gun shells"],
	"wound_front": ["Company", "Wound a front-line man"],
	"replacements": ["Company", "Replacements arrive"],
	"rats": ["Company", "Rats in the stores"],
	"rat_chase": ["Company", "A man chases a rat"],
	"cards": ["Company", "A game of cards"],
	"mutiny": ["Company", "Mutiny"],
	"desert": ["Company", "A man deserts"],
	"walks_out": ["Company", "A man walks out alone"],
	"tired": ["Company", "Men exhausted"],
	"rested": ["Company", "Men rested"],
	"worn": ["Company", "Masks and kit worn out"],
	"heal": ["Company", "Heal the wounded"],
	"wagon": ["Company", "Supply party arrives"],
	"sap_more": ["Night work", "Sap +10%"],
	"sap_full": ["Night work", "Sap fully dug"],
	"sap_none": ["Night work", "Fill in the sap"],
	"lying_out": ["Night work", "Wounded and dead out in front"],
	"wire_down": ["Night work", "Our wire cut down"],
	"marksman_ours": ["Night work", "Our marksman in a house"],
	"marksman_theirs": ["Night work", "Enemy marksman in a house"],
	"marksman_fires": ["Night work", "Marksmen fire now"],
	"house_hit": ["Night work", "Shell a house"],
	"scouted": ["Night work", "Enemy rear scouted"],
	"surrender": ["Prisoners", "Enemy men surrender"],
	"taken": ["Prisoners", "Our men taken"],
	"no_quarter": ["Prisoners", "No-quarter week"],
	"standing_up": ["Campaign", "Standing +15"],
	"standing_down": ["Campaign", "Standing −15"],
	"trust_up": ["Campaign", "Battalion trust +15"],
	"trust_down": ["Campaign", "Battalion trust −15"],
	"order": ["Campaign", "New Battalion order"],
	"op_friendly": ["Campaign", "Our offensive nearby"],
	"op_enemy": ["Campaign", "Enemy offensive nearby"],
	"dispatch": ["Campaign", "Evening dispatch"],
	"take_trench": ["Campaign", "Take the next enemy trench"],
	"lose_trench": ["Campaign", "Lose our front trench"],
	"rest": ["Campaign", "Six days at rest"],
	"relief": ["Campaign", "End the tour (relief)"],
	"immortal": ["Toggles", "Our men can't be hit"],
	"frozen": ["Toggles", "Enemy holds unless told"],
	"no_end": ["Toggles", "The game can't end"],
}
const TOGGLES: Array[String] = ["immortal", "frozen", "no_end"]

var G: Dictionary:
	get:
		return Game.G


static func active() -> bool:
	return not Game.G.is_empty() and Game.G.get("mode", "") == "sandbox"


func init_state() -> void:
	G.sandbox = {"immortal": false, "frozen": true, "no_end": true, "endingAllowed": false, "blockedAt": -1000.0}


func flag(key: String) -> bool:
	return active() and bool(G.get("sandbox", {}).get(key, false))


## Every tick: with the enemy held, his clocks never run out by themselves.
func step(_dt: float) -> void:
	if not flag("frozen"):
		return
	var A: Dictionary = G.ai
	if A.get("sandboxGo", false):
		# An assault ordered from the panel goes ahead; the hold returns after.
		if G.assault[1] != null or (A.phase == "wait" and A.timer > 30.0):
			A.sandboxGo = false
	elif A.phase == "wait":
		A.timer = maxf(A.timer, 600.0)
	A.raidCool = maxf(float(A.get("raidCool", 0.0)), 600.0)
	A.gasCool = maxf(float(A.get("gasCool", 0.0)), 600.0)
	G.nextShell = maxf(G.nextShell, 600.0)


## Whether a finish is stopped: only a lost game, and not the relief button's.
func blocks_finish(won: bool) -> bool:
	if not flag("no_end") or won or G.sandbox.endingAllowed:
		return false
	if G.seconds - float(G.sandbox.blockedAt) > 30.0:
		G.sandbox.blockedAt = G.seconds
		Game.toast("Sandbox · the game would have ended here")
	return true


func run(id: String) -> String:
	if not active():
		return ""
	var said := _run(id)
	if said != "":
		Game.msg("Sandbox: " + said)
	return said


func _front_men(fit := true) -> Array:
	return Game.in_t(G.F, 0).filter(func(s): return s.role == "line" and (not fit or not s.wounded))


func _enemy_line() -> Array:
	return Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line" and not s.wounded) if G.F < 5 else []


## The enemy front topped up to at least n fit men, so the enemy buttons
## always have someone to send.
func _top_up(n: int) -> void:
	if G.F >= 5:
		return
	for i in maxi(0, n - _enemy_line().size()):
		Game.mk(1, G.F + 1)


## The same for our own front line.
func _top_up_ours(n: int) -> void:
	for i in maxi(0, n - _front_men().size()):
		Game.mk(0, G.F)
	Game.settle_friendly_billets()


## A wave sent over at once, by us (0) or by them (1), and if `there` already
## in the other's trench and fighting. Says what happened, or why not.
func _wave(side: int, there: bool) -> String:
	if G.F >= 5 or G.F < 0:
		return "there is no enemy trench in front of us."
	if G.assault[0] != null or G.assault[1] != null or G.attackPending:
		return "an assault is already under way."
	_top_up(5)
	_top_up_ours(6)
	var men: Array = (_front_men() if side == 0 else _enemy_line()).slice(0, 6 if side == 0 else 5)
	if side == 0:
		Game.set_selection([])
	Game.combat.launch(side, men.map(func(s): return s.id))
	if there:
		G.assault[side].pos = 1.0
		Game.combat.begin_trench_fight(side, G.assault[side])
	return ""


## Ends the fight for a trench: we win it, or they do.
func _end_fight(we_win: bool) -> String:
	var a = Game.fight.going_on()
	if a == null:
		return "there is no trench fight going on. Start one first."
	if we_win == (int(a.side) == 0):
		if a.side == 0 and int(a.to) >= 5 or a.side == 1 and int(a.to) < 1:
			return "that would be the end of the game."
		Game.combat.trench_won(a.side, a)
	else:
		Game.combat.withdraw_from_trench(a.side, a)
	return "we win the fight." if we_win else "the enemy wins the fight."


## An enemy shell that lands just where it is sent.
func _shell_at(at: Vector2, trench := -1) -> void:
	var sh := Game.artillery._enemy_shell(at.x, at.y)
	sh.tx = at.x
	sh.ty = at.y
	Game.artillery.classify(sh)
	if trench >= 0:
		# A row where a connection runs along the trench counts as the trench.
		sh.kind = "trench"
		sh.idx = trench
	Game.artillery.fire(sh)


func _water(level: float) -> void:
	for t in Config.XS.size():
		G.trenches[t].water = level


## Men with nothing to do in a quiet trench, nearest the front last.
func _quiet_men() -> Array:
	return G.men.filter(func(s): return s.alive and s.side == 0 and not s.wounded and s.role == "line" and s.t <= G.F and not Game.life.danger(s))


func _set_hour(h: float) -> String:
	G.dayMinute = h * 60.0
	return "the clock is set to %s." % Game.clock_text()


func _next_day() -> void:
	G.dayMinute = 1439.9
	Game.tick(0.2)
	G.ui.briefing = false
	G.dayMinute = maxf(G.dayMinute, 6.0 * 60.0)


func _run(id: String) -> String:
	match id:
		"dawn": return _set_hour(5.0)
		"noon": return _set_hour(12.0)
		"dusk": return _set_hour(19.0)
		"night": return _set_hour(23.0)
		"meal": return _set_hour(17.9)
		"next_day":
			_next_day()
			return "a new day: Day %d." % G.dayCount
		"week":
			for i in 7:
				if G.result != "":
					break
				_next_day()
			return "a week passes: Day %d." % G.dayCount
		"rain", "storm":
			G.weather = "Heavy rain"
			G.weatherLeft = 600.0
			G.storm = id == "storm"
			return "the rain sets in." if id == "rain" else "a thunderstorm breaks."
		"fog":
			G.fogTarget = 0.9
			G.fog = maxf(G.fog, 0.6)
			return "mist comes down over the lines."
		"clear":
			G.weather = "Clear"
			G.weatherLeft = 0.0
			G.storm = false
			G.fogTarget = 0.0
			G.fog = 0.0
			return "the sky clears."
		"spotter", "dogfight":
			if Game.is_night() or Game.is_rain() or G.fog >= 0.2:
				return "nothing flies at night, in rain or in mist. Try noon and clear skies."
			Game.sky_requested.emit(id)
			return "a spotter plane comes over." if id == "spotter" else "planes fight high over the lines."
		"wind":
			G.wind *= -1
			return "the wind now blows %s." % ("toward the enemy" if G.wind == 1 else "toward our trenches")
		"flare":
			if not Game.artillery.order_very_light():
				return "no Very light: %s" % Game.artillery.flare_blocker()
			return "a Very light goes up."
		"enemy_flare":
			Game.artillery.launch_very_light(false, Config.XS[mini(5, G.F + 1)] - 40.0, 250.0)
			return "the enemy sends up a flare."
		"assault":
			return _enemy_assault(0.5)
		"assault_rush", "assault_steady", "assault_cautious":
			return _enemy_assault(0.5, id.trim_prefix("assault_"))
		"warned":
			return _enemy_assault(-1.0)
		"buildup":
			G.ai.phase = "wait"
			G.ai.timer = 6.0 + 300.0 * float(Config.DIFFICULTY_LEVELS[G.difficulty].enemyRate)
			Game.buildup.begin()
			return "the enemy begins to get ready for an assault in about 5 minutes. Scout to see the signs." \
				if not flag("frozen") else "the enemy begins a build-up. With the enemy held, it waits until you turn the hold off."
		"eraid_wire", "eraid_bomb", "eraid_snatch":
			if G.eraid != null:
				return "an enemy raid is already out."
			_top_up(5)
			var pool := _enemy_line()
			if pool.size() < 2:
				return "there is no enemy trench in front of us."
			Game.raids.start_enemy_raid(pool.slice(0, mini(3, pool.size() - 1)), id.trim_prefix("eraid_"))
			return "an enemy raid creeps out: %s." % {"eraid_wire": "for our wire", "eraid_bomb": "for a machine gun", "eraid_snatch": "for a prisoner"}[id]
		"marksman_ours", "marksman_theirs":
			var side := 0 if id == "marksman_ours" else 1
			return Game.ruins.put_in(side)
		"marksman_fires":
			if not G.posts.any(func(p): return p.phase == "in"):
				return "no marksman is in a house."
			for p in G.posts:
				p.clock = 0.0
			return "they fire" + (" once it is light." if Game.is_night() else ".")
		"house_hit":
			for i in Game.ruins.houses().size():
				var h: Dictionary = Game.ruins.houses()[i]
				if Ruins.standing(h) and Game.ruins.between(i):
					Game.artillery.impact({"x": h.x, "y": h.y, "tx": h.x, "ty": h.y, "side": 0, "kind": "ground", "idx": G.F})
					return "a shell hits the ruined %s." % Ruins.NAMES[h.kind]
			return "no house stands between the lines. Start a sandbox game on The village."
		"shell":
			Game.artillery.fire_at_trench(G.F)
			return "a shell comes over onto our front line."
		"barrage":
			for i in 6:
				Game.later(i * 1.5, "sandboxShell", {})
			return "the enemy guns open up."
		"gas":
			var y := Game.rnd(150, 370)
			Game.artillery.fire(Game.artillery._enemy_shell(Config.XS[G.F] + Game.rnd(15, 45), y, {"y": y, "kind": "ground", "idx": G.F, "gas": true}))
			return "gas shells land on our front line. Masks are %d%% serviceable." % roundi(G.sides[0].gasMasks)
		"reinforce":
			for i in 4:
				Game.mk(1, mini(5, G.F + 1))
			return "four enemy soldiers join their front line."
		"our_assault", "fight_ours", "fight_theirs":
			var no := _wave(1 if id == "fight_ours" else 0, id != "our_assault")
			if no != "":
				return no
			return {"our_assault": "our men go over the top.", "fight_ours": "the enemy is in our front trench.", "fight_theirs": "our men are in the enemy front trench."}[id]
		"fight_won", "fight_lost":
			return _end_fight(id == "fight_won")
		"gun_ours", "gun_theirs":
			var t: int = G.F + (0 if id == "gun_ours" else 1)
			if t > 5:
				return "there is no enemy trench in front of us."
			for gun in Game.combat.guns(t):
				if not gun.mgDestroyed:
					Game.combat.destroy_gun(t, gun.index)
					Game.combat.gun_state(t, gun.index).mgObserved = true
					return "the machine gun is blown apart."
			return "no gun is left standing there. Mend the guns first."
		"guns_mend":
			for t in Config.XS.size():
				for gun in Game.combat.guns(t):
					var g: Dictionary = Game.combat.gun_state(t, gun.index)
					g.mgDestroyed = false
					g.mgObserved = false
					g.mgCondition = 100.0
					g.mgJam = 0.0
					g.mgAmmo = g.mgCapacity
			return "every machine gun stands again, loaded. One that lost its crew needs new men (select them, then More)."
		"their_wire":
			if G.F >= 5:
				return "there is no enemy trench in front of us."
			G.trenches[G.F + 1].wire = 0.0
			Game.combat.sync_wire(G.F + 1)
			return "the enemy's wire is gone."
		"break_trench":
			for y in [Game.rnd(130, 220), Game.rnd(290, 390)]:
				_shell_at(Vector2(Game.trench_x_at(G.F, y), y), G.F)
			return "two shells come down in our front trench. Repair it from Trench works (R)."
		"cut_links":
			if G.F < 1:
				return "no connection trench is left behind us."
			for kind in ["top", "bottom"]:
				_shell_at(Combat.route_point(Game.connection_travel_points(G.F - 1, G.F, kind), 0.5))
				Game.artillery.damage_route(G.F - 1, kind, 100.0)
			return "both ways back from the front line are cut."
		"mud", "flood", "dry":
			_water({"mud": 45.0, "flood": 90.0, "dry": 0.0}[id])
			return {"mud": "the trenches are muddy.", "flood": "the trenches flood.", "dry": "the trenches are dry."}[id]
		"works_now":
			var n := 0
			for t in range(0, G.F + 1):
				var p = G.trenches[t].get("project")
				if p != null and not p.has("held") and G.adminSeconds >= p.arrivesAt:
					p.endsAt = G.adminSeconds
					n += 1
			Game.duties.process_trench_projects()
			return "%d works finished." % n if n > 0 else "no working party is at work. Order works (R) and let the men get there first."
		"works_all":
			for t in range(0, G.F + 1):
				var T: Dictionary = G.trenches[t]
				T.dugout = true
				T.drain = true
				T.upgrade = 3
			G.trenches[G.F].op = true
			return "our trenches have dugouts, drains, an observation post and their strongest walls."
		"dig_in":
			var T: Dictionary = G.trenches[G.F]
			if T.consol >= 100.0:
				return "our front trench is dug in. Take an enemy trench first."
			T.consol = minf(100.0, T.consol + 25.0)
			return "the captured trench is dug in to %d%%." % roundi(T.consol)
		"mend_all":
			for t in range(0, G.F + 1):
				G.trenches[t].cond = 100.0
			for i in G.F:
				if i == 2 and not Game.central_sap_built():
					continue
				for kind in ["top", "bottom"]:
					G.links[i].routes[kind].hp = 100.0
					G.links[i].routes[kind].dug = true
				G.links[i].hp = 100.0
			Game.duties.remove_holes(func(c): return not c.get("old", false))
			if G.F < 5:
				G.trenches[G.F].wire = 100.0
				Game.combat.sync_wire(G.F)
			return "our trenches, connections and wire are whole again, and the new shell holes filled."
		"morale_up", "morale_down":
			var d := 15.0 if id == "morale_up" else -15.0
			G.sides[0].morale = clampf(G.sides[0].morale + d, 0, 100)
			for s in G.men:
				if s.alive and s.side == 0:
					s.morale = clampf(Game.soldier_morale(s) + d, 0, 100)
			return "company morale is now %d." % roundi(G.sides[0].morale)
		"half", "full", "rum":
			Game.comforts.set_scale(id)
			return "rations set to %s. It takes effect at dawn." % id
		"post":
			Game.comforts.post()
			return "the post comes up the line."
		"supplies":
			var p: Dictionary = G.sides[0]
			p.rations = maxf(p.rations, 30.0)
			p.ammo = maxf(p.ammo, 60.0)
			p.gasMasks = 100.0
			p.equipment = 100.0
			return "stores refilled."
		"shells":
			G.sides[0].shells = G.sides[0].shellCapacity
			G.sides[0].gunReload = 0.0
			return "the guns have their shells."
		"wound_front":
			var men := _front_men()
			if men.is_empty():
				return "no fit man in the front line."
			var s: Dictionary = men[0]
			var p := Game.pos_of(s)
			var keep: bool = flag("immortal")
			G.sandbox.immortal = false
			Game.combat.wound(s, p.x, p.y, "by a sniper")
			G.sandbox.immortal = keep
			return "%s is wounded." % Game.combat.label(s)
		"replacements":
			for i in 4:
				Game.mk(0, 0)
			return "four replacements arrive in the reserve line."
		"rats":
			Game.campaign.start_rats("Sandbox")
			return "rats get into the stores."
		"rat_chase":
			for s in Game.shuffled(_quiet_men()):
				if s.get("idle") == null and Game.life.begin_chase(s):
					return "%s goes after a rat in the %s." % [Game.combat.label(s), Game.tn(s.t)]
			return "nobody is free to chase a rat: the men must be off duty, in a quiet trench."
		"cards":
			var men := _quiet_men().filter(func(s): return s.get("idle") == null and s.t < G.F)
			for s in men:
				for m in men:
					if m.id != s.id and m.t == s.t and absf(Game.pos_of(m).y - Game.pos_of(s).y) < 40.0:
						Game.life.begin_cards(s, m)
						return "two men sit down to cards in the %s." % Game.tn(s.t)
			return "no two men are free side by side in a rear trench."
		"mutiny":
			var men := _front_men()
			if men.size() < 2:
				return "too few men in the front line."
			Game.mutiny._mutiny(G.F, men.slice(0, 4))
			return "men of the front line mutiny."
		"desert", "walks_out":
			var men := _front_men()
			if men.is_empty() or G.F >= 5:
				return "no fit man in the front line."
			if id == "desert":
				Game.mutiny.desert(men[0])
				return "a man slips away to the rear."
			Game.mutiny.over_the_top(men[0])
			return "a man climbs out alone toward the enemy wire."
		"tired", "rested":
			for s in G.men:
				if s.alive and s.side == 0:
					s.fat = 90.0 if id == "tired" else 0.0
			return "the men are worn out." if id == "tired" else "the men are rested."
		"worn":
			G.sides[0].gasMasks = 20.0
			G.sides[0].equipment = 25.0
			return "gas masks are down to 20% and equipment to 25%."
		"heal":
			var n := 0
			for s in G.men:
				if s.alive and s.side == 0 and s.wounded and s.role == "line":
					s.wounded = false
					s.severe = false
					s.heal = 0.0
					s.injury = null
					n += 1
				elif s.alive and s.side == 0 and s.role == "hospital":
					s.recoverAt = 0.0
					n += 1
			return "%d wounded are well again; those in hospital walk back." % n if n > 0 else "nobody is lying wounded in the trenches or in hospital."
		"wagon":
			G.calendarEvents.append({"type": "ammunition", "day": G.dayCount, "status": "expected", "rations": 12.0, "ammo": 20,
				"rifleRounds": 60, "mgReserve": 60, "grenades": 8, "maskFilters": 20})
			Game.command.process_calendar_events(G.dayCount)
			return "a supply party sets out up the rear trench."
		"sap_more", "sap_full", "sap_none":
			if G.F != Raids.SAP_FROM:
				return "the sap can only be dug from the original front line."
			G.sap = clampf(G.sap + 0.1, 0.0, Raids.SAP_MAX) if id == "sap_more" else (Raids.SAP_MAX if id == "sap_full" else 0.0)
			return "the sap is dug %d%% of the way across." % roundi(G.sap * 100.0)
		"lying_out":
			if G.F < 0 or G.F >= 5:
				return "there is no no man's land in front of us."
			var men := _front_men()
			var nml := Config.XS[G.F + 1] - Config.XS[G.F]
			if not men.is_empty():
				var w: Dictionary = men[0]
				w.wounded = true
				w.role = "down"
				w.injury = {"x": Config.XS[G.F] + nml * 0.35, "y": 230.0}
			for i in 2:
				G.dead.append({"x": Config.XS[G.F] + nml * (0.45 + i * 0.12), "y": 290.0 + i * 30.0, "side": 0, "witnessed": true, "id": -100 - i, "at": G.seconds})
			return "a wounded man and two dead lie out in front. Send a stretcher party at night."
		"wire_down":
			G.trenches[G.F].wire = 20.0
			Game.combat.sync_wire(G.F)
			return "our wire is cut to 20%. Send a wiring party at night."
		"scouted":
			G.intel = G.seconds + Raids.INTEL_TIME
			Game.raids.note_rear()
			Game.raids.note_garrison("Scouts", 4)
			return "the enemy is scouted: the fog over their rear lifts for a while, and the Assault panel shows how strongly their front trench is held."
		"surrender":
			var pool := _enemy_line()
			if pool.is_empty():
				return "no enemy in the next trench to surrender."
			G.prisonerChoice = null
			var spots: Array = []
			var n := mini(3, pool.size())
			for s in pool.slice(0, n):
				var p := Game.pos_of(s)
				spots.append({"x": float(p.x), "y": float(p.y)})
				s.alive = false
			G.prisonerChoice = {"n": n, "t": G.F + 1, "at": G.seconds, "capturers": [], "spots": spots}
			return "%d enemy soldiers put their hands up. Send them back or shoot them." % n
		"taken":
			var men := _front_men()
			if men.size() < 3:
				return "too few men in the front line."
			for s in men.slice(0, 2):
				Game.prisoners.taken(s, G.F)
			return "two of our men are taken prisoner and marched away."
		"no_quarter":
			G.noQuarterUntil = G.dayCount + Prisoners.NO_QUARTER_DAYS
			return "no quarter for a week: our men who surrender will be shot."
		"standing_up", "standing_down":
			Game.standing.change(15.0 if id == "standing_up" else -15.0, "Sandbox")
			return "Battalion standing is now %d." % roundi(G.standing)
		"trust_up", "trust_down":
			Game.command.trust_change(15.0 if id == "trust_up" else -15.0, "Sandbox")
			return "Battalion's trust in you is now %d." % roundi(Game.command.support().trust)
		"op_friendly", "op_enemy":
			var kind := id.trim_prefix("op_")
			for op in G.companyEvents.operations:
				if op.kind == kind and op.status == "active":
					return "that offensive is already going on."
			for op in G.companyEvents.operations:
				if op.kind == kind and op.status == "expected":
					op.day = G.dayCount
					Game.campaign.start_operation(op)
					return "a friendly offensive begins nearby: Battalion asks for an assault." if kind == "friendly" else "the enemy attacks the sector next to ours. Expect more trouble here."
			return "none is due. Skip a week and try again."
		"dispatch":
			G.ui.dispatch = true
			return "the evening dispatch is read."
		"order":
			Game.campaign.receive_order(Game.standing.pick_type())
			return "a Battalion order arrives."
		"take_trench":
			if G.F >= 4:
				return "there is no further enemy trench to take."
			var men := _front_men().slice(0, 4)
			if men.is_empty():
				return "no fit men in our front line to take it."
			var name: String = Config.TN[G.F + 1]
			Game.combat.capture(0, {"to": G.F + 1, "ids": []}, men)
			return "four men take the %s. Its garrison surrenders or falls back." % name
		"lose_trench":
			if G.F < 1:
				return "we have no trench to fall back from."
			Game.combat.capture(1, {"to": G.F, "ids": []}, [])
			return "the enemy takes our front trench; the garrison falls back."
		"rest":
			if not Game.billets.quiet():
				return "the line is not quiet enough for a relief."
			Game.billets.begin()
			return "the company goes out to rest."
		"relief":
			G.sandbox.endingAllowed = true
			Game.campaign.finish_tour()
			return "the tour ends."
		"immortal", "frozen", "no_end":
			G.sandbox[id] = not bool(G.sandbox[id])
			return "%s: %s." % [ACTIONS[id][1], "on" if G.sandbox[id] else "off"]
	return ""


## An enemy assault: straight over (warning seconds >= 0), or with the usual
## ranging shell first (warning < 0).
func _enemy_assault(warning: float, pace := "") -> String:
	if G.assault[1] != null:
		return "an enemy assault is already under way."
	if G.F >= 5:
		return "there is no enemy trench in front of us."
	_top_up(int(Config.DIFFICULTY_LEVELS[G.difficulty].enemyMin) + 3)
	if warning >= 0.0:
		G.ai.phase = "warned"
		G.ai.timer = warning
	else:
		G.ai.phase = "wait"
		G.ai.timer = 6.0
	G.ai.sandboxGo = true
	G.ai.pace = pace
	return "the enemy comes over." if warning >= 0.0 else "a ranging shell lands: the enemy will come over in about a minute."
