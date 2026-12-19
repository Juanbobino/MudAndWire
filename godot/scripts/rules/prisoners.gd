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
	for s in taken:
		s.alive = false
		s.role = "line"
		G.selection.erase(s.id)
	var c = G.prisonerChoice
	if c == null:
		G.prisonerChoice = {"n": taken.size(), "t": t, "at": G.seconds, "capturers": capturers.map(func(x): return x.id)}
	else:
		c.n += taken.size()
		c.capturers.append_array(capturers.map(func(x): return x.id))
	Game.msg(("One of the defenders throws down his rifle and puts his hands up in the %s. What is to be done with him?" % Game.tn(t)) if taken.size() == 1 \
		else ("%d of the defenders throw down their rifles and put their hands up in the %s. What is to be done with them?" % [taken.size(), Game.tn(t)]))
	return taken


## Every frame: the undecided are sent back; the interrogation reports.
func step() -> void:
	if G.result != "":
		return
	var c = G.prisonerChoice
	if c != null and G.seconds - float(c.at) >= DECIDE:
		send_back()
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
	var q = G.interrogation
	G.interrogation = {"n": int(c.n) + (int(q.n) if q != null else 0), "at": G.seconds + INTERROGATE}
	Game.msg(("The prisoner is marched back down the communication trench under escort. Battalion's intelligence officer will question him." if c.n == 1 \
		else "The %d prisoners are marched back down the communication trench under escort. Battalion's intelligence officer will question them." % c.n))


func execute() -> void:
	var c = G.prisonerChoice
	if c == null:
		return
	G.prisonerChoice = null
	var n := int(c.n)
	G.prisonersShot += n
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
		Game.msg("%s puts his hands up in the %s and is shot where he stands." % [Game.combat.label(s), Game.tn(t)])
		return
	G.menCaptured += 1
	G.fallen.append("%s — taken prisoner when the %s fell" % [Game.combat.label(s), Config.TN[t]])
	G.sides[0].morale = clampf(G.sides[0].morale + TAKEN_MORALE, 0, 100)
	Game.msg("%s is taken prisoner in the %s." % [Game.combat.label(s), Game.tn(t)])
