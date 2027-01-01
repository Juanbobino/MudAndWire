class_name Campaign
extends RefCounted
## The campaign around the battle: weekly battalion orders, battalion
## dispatches and ordered patrols, the morning post and news, regional
## operations and rats in the stores, the authored scripted tour with its
## company conversations, the service record and saved games.
## Ports scripted-campaign-and-saves.js, company-events.js, the weekly orders
## and dawn post of supplies-and-calendar.js and friendly-raids.js, finishTour()
## of aiming-and-tour-end.js and service-record-and-closing.js.

## The scripted tour's own dates, all of them days in the line (Billets).
const RATS_DAY := 3
const PUSH_DAYS := [11, 12]
const ATTACK_DAYS := [13, 14]
const RAIN_DAYS := [21, 23]
const FLOOD_DAY := 22
const SOMME_DAY := 24
## The one save slot (tests point it elsewhere).
var save_path := "user://mud-and-wire.save"
const SAVE_VERSION := 4

## NEWS: historical items from June 1916, posted at dawn in the scripted tour.
const NEWS := {
	3: "The Grand Fleet has met the German High Seas Fleet off Jutland (31 May to 1 June). Both sides have lost heavily in ships and men.",
	5: "In the east, Russian armies under General Brusilov have opened a great offensive against the Austrians (4 June).",
	7: "Lord Kitchener is dead. HMS Hampshire, carrying him to Russia, struck a mine off Orkney on 5 June.",
	9: "At Verdun the French garrison of Fort Vaux has surrendered (7 June) after a week of fighting inside the fort.",
	24: "The guns have opened along the Somme front. The preliminary bombardment has begun (24 June).",
}

const LETTERS: Array[String] = [
	"a letter from his mother: the hay is in early and his sister has started at the munitions works",
	"a parcel from home: socks, a tin of cocoa and a cake that survived the journey",
	"a letter from his wife, with a pencil drawing from their eldest",
	"a postcard from his brother, still in training at home",
	"a letter from his father, who writes mostly about the allotment",
	"word from home that the baby has been christened and named after him",
	"a letter from his sweetheart, which he reads twice and puts away in his paybook",
	"a newspaper from his home town, three weeks old, which goes round the whole bay",
	"a letter from his old foreman: his place at the mill is being kept for him",
	"a parcel of cigarettes from the chapel at home, shared out along the trench",
]

## TOUR_CHAPTERS: the five operation periods of the scripted tour. Goal checks
## are in goal_met().
const CHAPTERS := [
	{"start": 1, "end": 4, "title": "Relieve into the sector",
		"brief": "The line has just changed hands. Establish the watch, check stores and keep the communication routes open while the company learns its ground.",
		"goals": [["Hold the original front", "Finish Day 4 holding the front line you inherited."],
			["Keep the company steady", "Keep company morale at or above 60 through the review."]]},
	{"start": 11, "end": 12, "title": "The enemy presses the line",
		"brief": "You are back in time for trouble. Enemy activity is rising: expect an attack on either of the next two days. Keep the guns manned, ammunition forward and a reserve ready.",
		"goals": [["Repulse an enemy assault", "Stop an enemy assault before it captures a trench."],
			["Keep the supply route open", "Finish Day 12 holding the original front with no cut route behind it."]]},
	{"start": 13, "end": 14, "title": "Battalion orders an attack",
		"brief": "A friendly offensive is under way nearby. Battalion expects a local assault on both of your last two days before relief. Missing a day counts as a failed operation. Reinforcements are being sent to support the push.",
		"goals": [["Attack on Day 13 and on Day 14", "Launch one assault on each day. Raids and cancelled orders do not count."],
			["Take the next enemy trench", "Capture at least one trench beyond the line held at the start of the offensive."]]},
	{"start": 21, "end": 23, "title": "Hold through the rain",
		"brief": "Three days of heavy rain are forecast. The ground will stay soaked; routes slow, trenches flood and men tire. Protect stores, improve drainage and keep the line supplied.",
		"goals": [["Keep the original front", "Hold the inherited front through Day 23."],
			["Repair the flooded rear connection", "Restore the communication trench damaged by the flood to at least 70% condition by Day 23."]]},
	{"start": 24, "end": 24, "title": "Prepare the handover",
		"brief": "Your last day in this sector: the relief comes up tonight. Keep the front secure, account for the men and leave a ration reserve for the incoming company.",
		"goals": [["Hand over the original front line", "Hold the original front at the end of Day 24."],
			["Retain a ration reserve", "Have at least three company rations at the end of Day 24."]]},
]

## TOUR_DIALOGUE: title, speaker's role, what he says, and answers
## (answer, its stated effect, effect id).
const DIALOGUE := {
	"sentry": ["The exhausted sentry", "Sentry", "I watched the same gap till morning, sir. Near the end I could scarcely tell a post from a man.", [["Arrange a shorter watch", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Keep the watch as posted", "Keeps the post, but personal morale falls by 5 and combat contribution is reduced.", "stern"]]],
	"letter": ["A sheet of paper", "Rifleman", "Would there be a sheet going spare, sir? My sister thinks I have forgotten the address.", [["Give him a short writing detail", "Off duty for 100 seconds; then fatigue falls by 10.", "letter"], ["Keep him on his present duty", "No time is spent; the letter waits.", "none"]]],
	"post": ["The delayed post", "Rifleman", "We had the same empty mailbag up yesterday. Has anything been heard from the orderly room?", [["Tell him what the log confirms", "Personal morale +4; combat contribution improves.", "trust"], ["Ask the orderly room to check", "Delayed clerk reply; no stores arrive from this request.", "post"]]],
	"cards": ["The card game", "Section corporal", "There is more argument over a pair of cards than there is over the watch bill.", [["Keep the stakes out of it", "Corporal's personal morale +4; combat contribution improves.", "trust"], ["Leave it with the section", "No time or stores are spent; the dispute remains.", "none"]]],
	"tobacco": ["The spare cigarette", "Rifleman", "I have two left. Would you mind if the man in the next bay had one? He has been making his last go since yesterday.", [["Let him share it with his mate", "Personal morale +4; combat contribution improves.", "trust"], ["Keep him on his present duty", "No time or stores are spent.", "none"]]],
	"keepsake": ["A little keepsake", "Rifleman", "This bit of brass was lying beside the duckboards. I thought it might make a frame for a photograph.", [["Set aside a short personal detail", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Ask him to show his section", "Personal morale +4; combat contribution improves.", "trust"]]],
	"arrival": ["The new arrival", "Replacement rifleman", "I know my number, sir. It is the faces and the turns in the trench that I have yet to learn.", [["Introduce him to a veteran", "If a veteran is free: morale +4 now, then +3 after they settle into the same section.", "mentor"], ["Give him a short rest", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Let his section take him in", "No time is spent; he remains on duty.", "none"]]],
	"missing": ["The missing friend", "Rifleman", "The clerk says missing. I wonder if he means there is another list we have not seen.", [["Share what has actually been confirmed", "Personal morale +4; combat contribution improves.", "trust"], ["Ask for an update from the clerk", "Delayed clerk reply; the register is checked again.", "missing"]]],
	"wounded": ["The wounded man's request", "Wounded rifleman", "If I go down to the dressing station, will you tell the others I did not ask to leave?", [["Reassure him and follow medical advice", "Personal morale +4; recovery continues as usual.", "trust"], ["Send word to his section", "The section is informed; recovery continues as usual.", "trust"]]],
	"bearer": ["The bearer's report", "Stretcher-bearer", "That turn has come down again. A stretcher will never go round it while it is like that.", [["Mark the damage for the working party", "Record the affected route.", "inspect"], ["Wait for a safer interval", "No work is assigned.", "none"]]],
	"boots": ["The damp boots", "Rifleman", "My feet are still wet from yesterday, sir. There is nowhere dry to put the socks.", [["Give him a short rest detail", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Ask the orderly to have a look", "Personal morale +4; trench water is unchanged.", "trust"]]],
	"lice": ["The clothing detail", "Section corporal", "We are picking the seams again. If we had an hour with the spare shirts we might get some sleep.", [["Allow time to sort the clothing", "Company morale +1.", "morale"], ["Leave the watch bill as it stands", "No men are taken off watch.", "none"]]],
	"water": ["The water detail", "Water carrier", "The last bay keeps getting the dregs, sir. I do not think the men in the first bay have noticed.", [["Check the issue with the section", "Carrier's personal morale +4; combat contribution improves.", "trust"], ["Record the complaint for the next issue", "Adds a company record; water is not a tracked resource.", "none"]]],
	"cook": ["The ration cook", "Cook", "There is enough to issue tonight if I am careful. After that, the men will start counting the tins themselves.", [["Check the wagon dates", "Reports the next expected stores delivery; does not change its date.", "food"], ["Explain the shortage to the section", "Cook's personal morale +4; combat contribution improves.", "trust"]]],
	"rats": ["Rats in the stores", "Store orderly", "They have got through the sacks by the low shelf. Some of it can be saved if somebody has time to sort it.", [["Put a man on the stores detail", "One fit rifleman is off duty briefly. Save one ration.", "protect"], ["Discard the damaged food", "Lose up to two rations.", "discard"]]],
	"telephone": ["The damaged telephone line", "Signaller", "There is no answer along the line. The runner can get through, but he will take time.", [["Put a runner on dispatches", "Reduce the added order delay for about four hours.", "runner"], ["Record the damage for repair", "The delay remains until the route recovers.", "inspect"]]],
	"message": ["Two copies of one order", "Runner", "The new slip says one thing and the old one another. I will take back whichever you tell me is current.", [["Confirm the written order", "A short runner detail reduces dispatch delay.", "runner"], ["Keep to the last confirmed order", "No change in dispatch arrangements.", "none"]]],
	"wire": ["A change at the wire", "Patrol rifleman", "There was a different sound across the wire last night. I could not make out what they were doing.", [["Record the observation", "No confirmed enemy movement.", "observe"], ["Leave it unconfirmed", "No change to duty.", "none"]]],
	"volunteer": ["A tired volunteer", "Rifleman", "You asked for names for the patrol, sir. I put mine down. I will manage if you want me.", [["Let him rest and consider another man", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Thank him and hold the list", "No patrol departs; his personal morale rises by 4.", "trust"]]],
	"item": ["An uncertain identification", "Returned patrolman", "This was in the mud near the wire. It might tell battalion something. It does not tell me much.", [["Forward it with the patrol report", "Record it as unconfirmed.", "observe"], ["File it as inconclusive", "No change to intelligence.", "none"]]],
	"mask": ["The respirator check", "Section corporal", "One of the men says the cloth on his helmet has torn. The rest ought to be checked while the line is quiet.", [["Log it for the hospital orderly", "Mask service remains available at the hospital.", "mask"], ["Finish the current duty first", "Condition stays as recorded.", "none"]]],
	"alarm": ["After the alarm", "Rifleman", "I knew the drill until the warning went up. Then I could only think of the man next to me.", [["Ask a comrade to practise with him", "Personal morale +4; combat contribution improves.", "trust"], ["Let the orderly talk with him", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"]]],
	"shaken": ["After the shelling", "Rifleman", "I can hear the next one coming even when there is nothing in the air. I need a little while, sir.", [["Relieve him from watch for now", "Off duty for 100 seconds; then fatigue falls by 10.", "rest"], ["Hear him out and inform the orderly", "Personal morale +4; combat contribution improves.", "trust"]]],
	"officer": ["Advice from the company office", "Second lieutenant", "The men obey quickly enough. I am less sure they understand why I keep altering their duties.", [["Explain the reasons at the next parade", "Company morale +1.", "morale"], ["Ask a corporal to speak with him", "Mentor raises personal morale now and again after they settle into the same section.", "mentor"]]],
	"corporal": ["The repair rota", "Corporal", "The same section has had the shovels three nights running. They have started keeping a count.", [["Review the rota", "Records the working parties; the current job remains unchanged.", "inspect"], ["Explain the current priorities", "Corporal's personal morale +4; combat contribution improves.", "trust"]]],
	"workers": ["The overworked party", "Working party rifleman", "I can finish this stretch, sir. I would rather someone else had the next one.", [["Review the working party after this job", "Existing work continues.", "inspect"], ["Leave the order in place", "Existing work continues.", "none"]]],
	"veteran": ["The quiet opposite", "Veteran rifleman", "Some nights they hammer till dawn. Tonight there is neither hammer nor a voice, and I do not like it.", [["Keep a watch and record it", "No confirmed enemy movement.", "observe"], ["Keep the usual routine", "No change to duty.", "none"]]],
	"recruit": ["Before going over", "New rifleman", "Everyone else seems to know what to do while they are waiting. I cannot even keep my hands still.", [["Explain what is confirmed", "Personal morale +4; combat contribution improves.", "trust"], ["Introduce him to a veteran", "If a veteran is free: personal morale +4 now, then +3 after they settle into the same section.", "mentor"]]],
	"argument": ["An argument over duty", "Section corporal", "One man says the watch was his. The other says he had already been up twice. I can hear them from the next bay.", [["Hear both accounts", "Personal morale +4; combat contribution improves.", "trust"], ["Keep the order in force", "Personal morale −5; his combat contribution is reduced.", "stern"]]],
	"relief": ["Word of relief", "Rifleman", "They say another company is coming up. I have put nothing in my letter yet, in case it is only talk.", [["Share the provisional date", "Personal morale +4; combat contribution improves.", "trust"], ["Prepare quietly for handover", "No men or stores are committed yet.", "none"]]],
	"operation": ["Guns to the south", "Battalion liaison officer", "The batteries have opened elsewhere on the Somme. Battalion asks you to keep this line steady while the roads are busy.", [["Ask about the next stores wagon", "Records support and its expected date.", "operation"], ["Acknowledge the holding order", "Records the dispatch.", "none"]]],
	"night": ["An uncertain night warning", "Sentry", "There was movement beyond the wire. It might have been a working party. I would not swear to it in daylight.", [["Strengthen the watch tonight", "One sentry tires slightly. Reduces disruption if the report proves right.", "watch"], ["Keep the usual watch", "The report remains unconfirmed.", "none"]]],
	"flood": ["Water rising", "Working party corporal", "The low bay is taking water faster than we can bail. The drainage will decide how long we can stand in it.", [["Review drainage work", "Opens trench works after the dispatch.", "drain"], ["Keep the men on their present duties", "Water and mud follow the weather.", "none"]]],
}

## TOUR_STAFF: named staff who speak for the company office.
const STAFF := {
	"officer": "2nd Lt. Arthur Bell", "operation": "Capt. Edwin Holt", "cook": "Pte. George Nash",
	"rats": "Pte. Hugh Webb", "telephone": "L/Cpl. Samuel Price", "message": "Pte. Thomas Field",
	"water": "Pte. Daniel Ward",
}
const ROUTINE: Array[String] = ["letter", "cards", "keepsake", "officer", "lice"]

var G: Dictionary:
	get:
		return Game.G


func scripted() -> bool:
	return G.get("mode", "classic") == "scripted"


func init_state() -> void:
	G.week = null
	G.ordersDone = 0
	G.ordersTotal = 0
	G.nextHQOrder = 720.0
	G.hqPending = false
	G.hqOrder = null
	G.patrolDue = null
	G.news = []
	G.tour = null
	G.endTitle = ""
	G.reliefPending = false
	G.serviceRecord = {
		"startingStrength": _alive(0), "losses": [], "wounds": 0,
		"shells": {"shell": 0, "gas": 0, "smoke": 0}, "positionsTaken": 0, "positionsLost": 0,
	}
	_events_init()
	start_week()
	Game.billets.lay_calendar()
	if scripted():
		tour_begin()


func _alive(side: int) -> int:
	return G.men.filter(func(s): return s.alive and s.side == side).size()


## Every frame.
func step(dt: float) -> void:
	if G.result != "":
		return
	hq_step(dt)
	events_step(dt)
	tour_step()
	if G.reliefPending and Game.billets.quiet():
		if Billets.turn_of(G.dayCount) == Billets.TURNS - 1 and Game.billets.rotates():
			finish_tour()
		else:
			Game.billets.begin()


# ---------- the morning (campaignMorning, dawnPost) ----------

## The start of campaignMorning(). Returns true once the tour is over and relief
## is due, when the rest of the morning is skipped.
func dawn_begin() -> bool:
	var w = G.week
	if w != null:
		for o in w.objectives:
			if o.type == "hold" and G.F >= o.target:
				w.holdDays += 1
	tour_dawn()
	# Every game is a tour: relief comes after four days in the line, and after
	# the last turn the grade.
	if G.dayCount > Game.billets.relief_day():
		if not G.reliefPending:
			Game.msg("The relieving company is on its way up. It takes over as soon as the line is quiet.")
		G.reliefPending = true
		return true
	if Game.billets.rotates():
		if G.dayCount == Billets.first_day(Billets.turn_of(G.dayCount)):
			start_week()
	elif Command.weekday(G.dayCount) == 1:
		close_week()
		start_week()
		G.ui.briefing = true
	return false


## The end of campaignMorning(): post, news and regional reports.
func dawn_end() -> void:
	dawn_post()
	events_dawn()


## Ports dawnPost(): news, a missed patrol order, and letters every third day.
func dawn_post() -> void:
	var s: Dictionary = G.sides[0]
	if scripted() and NEWS.has(G.dayCount):
		G.news.push_front({"day": G.dayCount, "text": NEWS[G.dayCount]})
		Game.msg("News from battalion: " + NEWS[G.dayCount])
	if G.patrolDue != null and G.dayCount > G.patrolDue.day:
		s.morale = clampf(s.morale - 4, 0, 100)
		for e in G.calendarEvents:
			if e.type == "patrolDue" and e.status == "ordered":
				e.status = "missed"
		G.patrolDue = null
		Game.msg("Battalion notes that the raid it ordered was never sent. Confidence in the company has suffered.")
	if G.dayCount % 3 == 0:
		if G.F > 0 and Game.combat.isolated(G.F):
			Game.msg("The post has come up as far as the dump, but the route forward is cut. Nobody gets his letters today.")
			G.mail.push_front({"day": G.dayCount, "text": "Post held at the dump: the route forward was cut."})
		else:
			Game.comforts.post()
		if G.mail.size() > 30:
			G.mail = G.mail.slice(0, 30)


# ---------- weekly battalion orders (supplies-and-calendar.js) ----------

## Ports startCampaignWeek(): three or four orders for the turn in the line (a
## week, where there are no turns), each with a reward.
func start_week() -> void:
	var target: int = G.F + 1 if G.F < 3 else G.F
	var capture: bool = G.F < 3
	var name := Config.TN[clampi(target, 0, 5)]
	var limit := maxi(3, ceili(_alive(0) * 0.15))
	var to_sunday := (8 - Command.weekday(G.dayCount)) % 7
	if to_sunday == 0:
		to_sunday = 7
	var days: int = maxi(1, mini(to_sunday, Game.billets.relief_day() + 1 - G.dayCount))
	if Game.billets.rotates():
		days = Game.billets.relief_day() + 1 - G.dayCount
	G.week = {
		"startDay": G.dayCount, "casualties": 0, "confirmedDeaths": 0, "attacks": 0, "repelled": 0,
		"raids": 0, "holdDays": 0, "closed": false,
		"objectives": [
			{"type": "casualties", "title": "Keep confirmed deaths to %d or fewer" % limit,
				"detail": "Wounded men are excluded; track confirmed deaths in the progress line.", "limit": limit,
				"reward": {"rations": 4, "morale": 3}, "rewardText": "+4 rations · +3 morale", "status": "active"},
			{"type": "repulse", "title": "Repulse an enemy assault",
				"detail": "It counts when the attack breaks off before taking a friendly trench.", "target": 1,
				"reward": {"soldiers": 10}, "rewardText": "+10 soldiers at the supply line", "status": "active"},
			{"type": "capture" if capture else "hold", "target": target, "days": days,
				"title": (("Retake " if G.F < 2 else "Capture ") if capture else "Hold ") + name,
				"detail": "Order an assault from your front line and take the %s." % name if capture else "Keep the %s in your hands until the relief." % name,
				"reward": {"ammo": 8} if capture else {"rations": 5, "morale": 3},
				"rewardText": "+8 munitions" if capture else "+5 rations · +3 morale", "status": "active"},
		],
	}
	var idx := clampi(G.F, 0, 2)
	if G.trenches[idx].upgrade < 3 and Game.rng.randf() < 0.35:
		var W: Dictionary = Game.duties.work("upgrade")
		G.week.objectives.append({"type": "upgrade", "target": idx, "level": G.trenches[idx].upgrade + 1,
			"title": "Reinforce the " + Config.TN[idx],
			"detail": "Complete one trench upgrade on the %s before the relief. Work takes %d seconds and costs %d munitions plus %d rations." % [Config.TN[idx], W.dur, W.ammo, W.rations],
			"reward": {"ammo": 5, "morale": 2}, "rewardText": "+5 munitions · +2 morale", "status": "active"})
	if Game.postings.on() and not Game.postings.sector().is_empty():
		# The sector's task comes first, in place of the order it repeats.
		var task: String = Game.postings.sector().task
		G.week.objectives = [Game.postings.objective()] + G.week.objectives.filter(func(o):
			return not (o.type == "repulse" and task == "repulse") and not o.type in ["capture", "hold"])


## Ports awardWeeklyObjective().
func award(o: Dictionary) -> void:
	if o.status != "active":
		return
	o.status = "complete"
	G.ordersDone += 1
	var s: Dictionary = G.sides[0]
	var r: Dictionary = o.reward
	if r.has("rations"):
		Game.command.ration_change(r.rations, "Reward for an order met")
	if r.has("morale"):
		s.morale = clampf(s.morale + r.morale, 0, 100)
	if r.has("ammo"):
		s.ammo += r.ammo
	if r.has("soldiers"):
		var overflow: Array = []
		for i in r.soldiers:
			var man := Game.mk(0, 0)
			if not Game.place_in_friendly_trench(man, 0):
				man.role = "reserve"
				man.t = -1
				overflow.append(man.id)
		Game.command.queue_surplus(overflow, "The soldiers sent as a reward wait for trench billets")
	Game.msg("Order for the turn met: %s. Reward delivered: %s." % [o.title, o.rewardText])
	Game.standing.change(Standing.WEEKLY_MET, "")


## Ports updateWeeklyObjectives().
func update_week() -> void:
	var w = G.week
	if w == null:
		return
	for o in w.objectives:
		if o.type == "repulse" and w.repelled >= o.target:
			award(o)
		elif o.type == "capture" and G.F >= o.target:
			award(o)
		elif o.type == "upgrade" and G.trenches[o.target].upgrade >= o.level:
			award(o)


## Ports closeCampaignWeek(): the reckoning before the relief.
func close_week() -> void:
	var w = G.week
	if w == null or w.closed:
		return
	w.closed = true
	G.ordersTotal += w.objectives.size()
	for o in w.objectives:
		if o.status != "active":
			continue
		if o.type == "posting" and Game.postings.task_met(true):
			award(o)
		elif o.type == "casualties":
			if w.confirmedDeaths <= o.limit:
				award(o)
			else:
				o.status = "failed"
				Game.msg("Order for the turn missed: %s. Confirmed deaths reached %d." % [o.title, w.confirmedDeaths])
				Game.standing.change(Standing.WEEKLY_MISSED, "Too many men were lost for nothing.")
		elif o.type == "hold":
			if w.holdDays >= o.days:
				award(o)
			else:
				o.status = "failed"
				Game.msg("Order for the turn missed: %s. The position was held %d of %d days." % [o.title, w.holdDays, o.days])
				Game.standing.change(Standing.WEEKLY_MISSED, "The weekly orders were not met.")
		else:
			o.status = "failed"
			Game.msg("Order for the turn missed: %s." % o.title)
			Game.standing.change(Standing.WEEKLY_MISSED, "The weekly orders were not met.")


func objective_progress(o: Dictionary) -> String:
	var w: Dictionary = G.week
	match o.type:
		"posting":
			return Game.postings.progress()
		"casualties":
			return "Confirmed deaths this turn: %d / %d maximum" % [w.confirmedDeaths, o.limit]
		"repulse":
			return "Enemy assaults stopped: %d / %d" % [mini(w.repelled, o.target), o.target]
		"capture":
			return "Assaults launched: %d · our foremost trench: %s" % [w.attacks, Config.TN[maxi(0, G.F)]]
		"hold":
			return "Days held: %d / %d" % [w.holdDays, o.days]
		"upgrade":
			return "Upgrade level %d / %d" % [G.trenches[o.target].upgrade, o.level]
	return ""


# ---------- results reported by the battle ----------

## Called by Command.record_result() for captures, losses, repulses and deaths.
func on_result(kind: String, s: Variant = null, cause := "") -> void:
	var w = G.week
	var tour = G.tour
	var record: Dictionary = G.serviceRecord
	match kind:
		"repulse":
			if w != null:
				w.repelled += 1
			if tour != null and G.dayCount >= PUSH_DAYS[0] and G.dayCount <= PUSH_DAYS[1]:
				tour.enemyRepelled += 1
		"death":
			if w != null:
				w.casualties += 1
				w.confirmedDeaths += 1
			if s != null:
				record_loss(s, cause)
		"capture":
			record.positionsTaken += 1
		"lost":
			record.positionsLost += 1
	Game.standing.on_result(kind)
	update_week()


## Ports mwRecordLoss().
func record_loss(s: Dictionary, cause: String, fate := "dead") -> void:
	var losses: Array = G.serviceRecord.losses
	if losses.any(func(r): return r.id == s.id):
		return
	losses.append({"id": s.id, "name": Game.combat.label(s), "cause": cause, "fate": fate, "day": G.dayCount})


## An assault order actually launched (dispatchPending, deployment.js).
func on_assault_launched() -> void:
	if G.week != null:
		G.week.attacks += 1
	var tour = G.tour
	if tour != null and G.dayCount in ATTACK_DAYS:
		var op = _operation("friendly", "active")
		if op != null and op.scripted and not G.dayCount in tour.offensiveAttackDays:
			tour.offensiveAttackDays.append(G.dayCount)
			tour.offensiveDays = tour.offensiveAttackDays.size()
			op.attacks = tour.offensiveDays
			for e in G.calendarEvents:
				if e.type == "assaultOrder" and e.day == G.dayCount:
					e.status = "Assault launched"
			log_event("Daily assault order", "Day %d: assault launched. Orders met %d/%d." % [G.dayCount, tour.offensiveDays, ATTACK_DAYS.size()])
	else:
		for op in G.companyEvents.operations:
			if op.kind == "friendly" and op.status == "active" and not op.scripted:
				op.attacks += 1
	update_week()


## A raid whose task was done (completeRaid), and its patrol report.
func on_raid_task() -> void:
	if G.week != null:
		G.week.raids += 1
	Game.standing.on_raid()
	update_week()


## Ports patrolReport(): battalion hears how its ordered raid went.
func patrol_report(done: bool) -> void:
	if G.patrolDue == null:
		return
	for e in G.calendarEvents:
		if e.type == "patrolDue" and e.status == "ordered":
			e.status = "done"
	G.patrolDue = null
	if done:
		G.sides[0].morale = clampf(G.sides[0].morale + 4, 0, 100)
		G.sides[0].ammo += 3
		Game.msg("Battalion is pleased with the raid it ordered: a word of commendation, and three extra munitions sent up.")
	else:
		Game.msg("Battalion accepts that the ordered raid was attempted. No more is said.")


# ---------- battalion dispatches (simulation.js, orders.js) ----------

## A dispatch from battalion every 20–30 minutes, carried by telephone and runner.
func hq_step(dt: float) -> void:
	# One binding order at a time (Standing): the next is sent once the last is
	# closed, but none that the relief would overtake.
	if G.dayCount >= Game.billets.relief_day() and G.dayMinute > 720.0:
		return
	if Game.standing.order() == null:
		G.nextHQOrder -= dt
	if G.nextHQOrder <= 0 and not G.hqPending and Game.standing.order() == null:
		G.hqPending = true
		Game.msg("A dispatch from battalion headquarters is on its way by telephone and runner.")
		Game.later(Game.rnd(45, 90) + dispatch_delay(), "headquarters", {"type": Game.standing.pick_type()})
		G.nextHQOrder = Game.rnd(300, 600)
	G.hqOrder = Game.standing.order() if Game.standing.order() != null and Game.standing.order().status == "dispatched" else null


## The dispatch arrives (dispatchPending 'headquarters').
func receive_order(type: String) -> void:
	G.hqPending = false
	if not type in Standing.ORDERS:
		type = Game.standing.pick_type()
	var o: Dictionary = Game.standing.dispatch(type)
	G.hqOrder = o
	Game.msg("Battalion order received: %s, by %s. %s Acknowledge or protest it at the officers' tent." % [o.title, Game.standing.due_text(o), o.detail])
	Game.toast("Battalion order · " + o.title)


## Ports the 'ackHQ' order.
func acknowledge_order() -> void:
	Game.standing.acknowledge()
	G.hqOrder = null


## Ports tourDispatchDelay(): a cut line behind the front slows orders unless a runner is posted.
func dispatch_delay() -> float:
	var tour = G.tour
	if tour == null:
		return 0.0
	var severed: bool = tour.cutLinks.any(func(link): return link < G.F and Game.link_state(link) == "cut")
	if not severed:
		return 0.0
	return 8.0 if tour.runnerUntil > G.seconds else 28.0


# ---------- regional operations and rats (company-events.js) ----------

func _events_init() -> void:
	var ops: Array
	if scripted():
		ops = [
			{"id": "regional-friendly", "kind": "friendly", "day": ATTACK_DAYS[0], "duration": 1, "status": "expected", "attacks": 0, "requiredAttacks": ATTACK_DAYS.size(), "scripted": true},
			{"id": "regional-enemy", "kind": "enemy", "day": PUSH_DAYS[0], "duration": 1, "status": "expected", "attacks": 0, "requiredAttacks": 0, "scripted": true},
		]
	else:
		ops = [
			{"id": "regional-friendly", "kind": "friendly", "day": 11 + Game.rng.randi_range(0, 1), "duration": 4, "status": "expected", "attacks": 0, "requiredAttacks": 1, "scripted": false},
			{"id": "regional-enemy", "kind": "enemy", "day": 21 + Game.rng.randi_range(0, 1), "duration": 3, "status": "expected", "attacks": 0, "requiredAttacks": 0, "scripted": false},
		]
	G.companyEvents = {
		"reports": [], "operations": ops, "rats": null, "lastDawn": 0,
		"nextRatAt": INF if scripted() else G.seconds + 900.0 + Game.rng.randf() * 900.0, "rainWeek": null,
	}
	for op in ops:
		G.calendarEvents.append({"type": "companyOperation", "day": op.day, "status": op.status, "companyOperationId": op.id, "kind": op.kind})


## Whether the company knows of an operation: our own offensives are ordered
## from above, but an enemy offensive stays unknown until a reconnaissance
## patrol or an aerial observer spots its preparations, or until it begins.
func operation_known(op: Dictionary) -> bool:
	return op.kind != "enemy" or op.status != "expected" or op.get("spotted", false)


func operation_of(id: String) -> Variant:
	for op in G.companyEvents.operations:
		if op.id == id:
			return op
	return null


## Patrols and observers who see the enemy's rear may find a coming offensive:
## any enemy operation expected within the next ten days, so the next turn in
## the line, becomes known.
func spot_enemy_operations(source: String) -> void:
	for op in G.companyEvents.operations:
		if op.kind == "enemy" and op.status == "expected" and not op.get("spotted", false) and op.day <= G.dayCount + Billets.CYCLE:
			op.spotted = true
			log_event("Enemy offensive expected", "%s reports troops, guns and stores gathering behind the enemy line. A regional enemy offensive is likely from %s." % [source, Command.date_text(op.day)])


func _operation(kind: String, status: String) -> Variant:
	for op in G.companyEvents.operations:
		if op.kind == kind and op.status == status:
			return op
	return null


## Ports regionalPressure(): an enemy offensive nearby makes the enemy bolder.
func regional_pressure() -> float:
	return 1.6 if _operation("enemy", "active") != null else 1.0


func deadline(op: Dictionary) -> int:
	var last: int = op.day + op.duration
	return op.get("deadlineDay", mini(last, Billets.last_day(Billets.turn_of(op.day))) if Game.billets.rotates() else last)


## Ports companyEventLog().
func log_event(title: String, text: String) -> void:
	var reports: Array = G.companyEvents.reports
	reports.append({"day": G.dayCount, "minute": floori(G.dayMinute), "title": title, "text": text})
	if reports.size() > 100:
		G.companyEvents.reports = reports.slice(reports.size() - 100)
	Game.msg(title + " · " + text)
	if G.tour != null:
		G.tour.reports.append({"day": G.dayCount, "title": title, "text": text})


## Ports startRatInfestation().
func start_rats(source := "Stores inspection") -> bool:
	var s: Dictionary = G.companyEvents
	if s.rats != null and s.rats.active:
		return false
	s.rats = {"active": true, "startedDay": G.dayCount, "source": source, "foodLost": 0.0, "moraleLost": 0.0,
		"moraleClock": 0.0, "accepted": false, "huntEndsAt": 0.0, "responseDueDay": 0, "escalated": false}
	s.nextRatAt = G.seconds + 1800.0 + Game.rng.randf() * 1800.0
	log_event("Rats in the stores", "Gnawed sacks and droppings are spreading through the stores. Food is being spoiled and morale will suffer while it continues. Order a rat hunt for 2 work munitions and 120 seconds, or accept continuing losses.")
	return true


func rats_active() -> bool:
	var rats = G.companyEvents.rats
	return rats != null and rats.active


func rat_hunt_blocker() -> String:
	if not rats_active():
		return "No infestation is reported"
	if G.companyEvents.rats.huntEndsAt > 0:
		return "The rat hunt is under way · %ds" % ceili(maxf(0.0, G.companyEvents.rats.huntEndsAt - G.seconds))
	if G.sides[0].ammo < 2:
		return "The stores detail needs 2 work munitions"
	return ""


## Ports companyEventAct('companyRatHunt').
func order_rat_hunt() -> void:
	if rat_hunt_blocker() != "":
		Game.toast(rat_hunt_blocker())
		return
	G.sides[0].ammo -= 2
	G.companyEvents.rats.huntEndsAt = G.seconds + 120.0
	log_event("Stores detail ordered", "Two work munitions issued for a rat hunt. It takes 120 seconds; some spoilage continues until the stores are cleared.")


## Ports companyEventAct('companyRatAccept').
func accept_rats() -> void:
	if not rats_active() or G.companyEvents.rats.accepted:
		return
	var rats: Dictionary = G.companyEvents.rats
	rats.accepted = true
	G.sides[0].morale = clampf(G.sides[0].morale - 1, 0, 100)
	rats.moraleLost += 1
	log_event("Stores losses accepted", "The captain accepts continued rat spoilage. Company morale −1 now; food and morale losses continue until a hunt is ordered.")


## Ports startCompanyOperation().
func start_operation(op: Dictionary) -> void:
	if op.status != "expected":
		return
	op.status = "active"
	op.deadlineDay = deadline(op)
	if op.kind == "friendly" and op.scripted:
		op.requiredAttacks = ATTACK_DAYS.size()
		G.tour.offensiveStartFront = G.F
		G.tour.offensiveDays = 0
		G.tour.offensiveAttackDays = []
		for d in ATTACK_DAYS:
			_entry(d, "Daily battalion assault order · launch one assault", "Scheduled").type = "assaultOrder"
	if op.kind == "friendly":
		log_event("Regional friendly offensive", "A major friendly offensive has begun nearby. Battalion orders one local assault on Day 13 and one on Day 14. Miss a day and the operation fails; raids and cancelled orders do not count. Six reinforcements are on the way." if op.scripted \
			else "A friendly offensive has begun nearby. Battalion asks for %d local assault%s by %s. Six reinforcements are on the way." % [op.requiredAttacks, "" if op.requiredAttacks == 1 else "s", Command.date_text(op.deadlineDay)])
		var delivery := {"type": "reinforcements", "day": G.dayCount + 1, "count": 6, "status": "expected",
			"companyOperationId": op.id, "reason": "Regional offensive support allocation"}
		G.calendarEvents.append(delivery)
	else:
		log_event("Regional enemy offensive", "Enemy forces are pressing a neighbouring sector. Expect more frequent assaults, patrols and shelling until %s." % Command.date_text(op.deadlineDay))
		Game.raids.intelligence({"source": "Field observers", "reliability": "Confirmed",
			"text": "Enemy concentrations are now engaged in the sector. The duration and scale remain uncertain.",
			"timing": "over the next few days", "minDays": 0, "maxDays": 3, "key": "operation-active:" + op.id})
		for e in G.calendarEvents:
			if e.status == "expected" and e.type in ["ammunition", "reinforcements", "arrival"] and not e.has("regionalDelay"):
				e.day = maxi(G.dayCount + 1, e.day + 1)
				e.regionalDelay = op.id
		G.calendarEvents.append({"type": "reinforcements", "day": G.dayCount + 3, "count": 4, "status": "expected",
			"companyOperationId": op.id, "regionalDelay": op.id, "reason": "Regional reserve, delayed on the approach road"})
		log_event("Battalion reserve", "Deliveries are a day late on the threatened road. Four soldiers are allocated to the sector, expected %s at dawn." % Command.date_text(G.dayCount + 3))
	_sync_operation_entry(op)


## Ports resolveCompanyOperation().
func resolve_operation(op: Dictionary, success: bool) -> void:
	if op.status != "active":
		return
	op.status = "complete" if success else "failed"
	op.resolvedDay = G.dayCount
	if op.kind == "friendly":
		if success:
			G.sides[0].ammo += 6
			Game.command.ration_change(4, "Regional support reward")
			G.sides[0].morale = clampf(G.sides[0].morale + 3, 0, 100)
			log_event("Battalion commendation", "Regional support order met: %d/%d assaults launched. 6 work munitions and 4 rations issued; company morale +3." % [op.attacks, op.requiredAttacks])
		else:
			G.sides[0].morale = clampf(G.sides[0].morale - 4, 0, 100)
			log_event("Battalion reprimand", "Regional support order missed: %d/%d assaults launched by the stated deadline. Company morale −4." % [op.attacks, op.requiredAttacks])
	else:
		log_event("Regional pressure eases", "The nearby enemy offensive has subsided. Patrol and shelling pressure return to their normal level.")
	_sync_operation_entry(op)
	if not scripted():
		var kind := "friendly" if Game.rng.randf() < 0.5 else "enemy"
		var after: int = G.dayCount
		for x in G.companyEvents.operations:
			if x.status in ["active", "expected"]:
				after = maxi(after, x.day + x.duration)
		var day: int = after + 4 + Game.rng.randi_range(0, 6)
		if Game.billets.rotates():
			day = Billets.played(day)
			if day == 0:
				return
		var next := {"id": "regional-%s-%d" % [kind, day], "kind": kind, "day": day, "duration": 4 if kind == "friendly" else 3,
			"status": "expected", "attacks": 0, "requiredAttacks": 1 if kind == "friendly" else 0, "scripted": false}
		G.companyEvents.operations.append(next)
		G.calendarEvents.append({"type": "companyOperation", "day": day, "status": "expected", "companyOperationId": next.id, "kind": kind})


func _sync_operation_entry(op: Dictionary) -> void:
	for e in G.calendarEvents:
		if e.get("companyOperationId") == op.id and e.type == "companyOperation":
			e.status = op.status


## Ports companyEventsStep(): operations, scripted rain and rats.
func events_step(dt: float) -> void:
	var state: Dictionary = G.companyEvents
	for op in state.operations:
		if op.status == "active" and op.kind == "friendly" and not op.scripted and op.attacks >= op.requiredAttacks:
			resolve_operation(op, true)
	if _operation("enemy", "active") != null and G.assault[1] == null and not G.attackPending and G.ai.phase == "wait":
		G.ai.timer = minf(G.ai.timer, 720.0)
	if G.tour != null and G.dayCount >= RAIN_DAYS[0] and G.dayCount <= RAIN_DAYS[1]:
		G.weather = "Heavy rain"
		G.weatherLeft = maxf(G.weatherLeft, 100000.0)
	var rats = state.rats
	if rats != null and rats.active:
		if G.tour != null and rats.responseDueDay > 0 and G.dayCount > rats.responseDueDay and not rats.escalated:
			rats.escalated = true
			var penalty := minf(4.0, G.sides[0].rations)
			Game.command.ration_change(-penalty, "Rat infestation: missed response deadline")
			G.sides[0].morale = clampf(G.sides[0].morale - 2, 0, 100)
			rats.foodLost += penalty
			rats.moraleLost += 2
			log_event("Rat infestation worsens", "The response deadline passed. Another %.1f rations were spoiled and company morale fell by 2. The infestation continues until hunted." % penalty)
		var strength := _alive(0)
		var loss := minf(G.sides[0].rations, dt * 0.0015 * maxf(0.5, strength / 20.0))
		Game.command.ration_change(-loss, "Rat spoilage")
		rats.foodLost += loss
		rats.moraleClock += dt
		while rats.moraleClock >= 480:
			rats.moraleClock -= 480
			var m := Game.combat.moral_loss(1)
			G.sides[0].morale = clampf(G.sides[0].morale - m, 0, 100)
			rats.moraleLost += m
		if rats.huntEndsAt > 0 and G.seconds >= rats.huntEndsAt:
			rats.active = false
			rats.resolvedDay = G.dayCount
			rats.huntEndsAt = 0.0
			if G.tour != null and G.tour.events.has("rats"):
				G.tour.events.rats.status = "closed"
			log_event("Rat hunt completed", "The stores detail clears the infestation and secures the sacks. Spoilage stops. Total loss: %.1f rations and %d morale." % [rats.foodLost, roundi(rats.moraleLost)])
	elif G.seconds >= state.nextRatAt and not G.assault.any(func(a): return a != null) and G.raid == null and not G.attackPending:
		start_rats()


## Ports companyEventsDawn().
func events_dawn() -> void:
	var s: Dictionary = G.companyEvents
	if s.lastDawn == G.dayCount or G.result != "":
		return
	s.lastDawn = G.dayCount
	var daily = null
	for op in s.operations:
		if op.kind == "friendly" and op.scripted and op.status == "active":
			daily = op
	if daily != null and G.dayCount > ATTACK_DAYS[0] and G.dayCount <= ATTACK_DAYS[-1] + 1 and not (G.dayCount - 1) in G.tour.offensiveAttackDays:
		resolve_operation(daily, false)
		for e in G.calendarEvents:
			if e.type == "assaultOrder" and e.status == "Scheduled":
				e.status = "Offensive failed after missed day"
	for op in s.operations.duplicate():
		if op.status == "expected" and G.dayCount >= op.day:
			start_operation(op)
		if op.status == "active" and G.dayCount > deadline(op):
			resolve_operation(op, op.kind == "enemy" or op.attacks >= op.requiredAttacks)
	if G.tour == null:
		if rats_active():
			_rat_morning()
		return
	if G.dayCount == RATS_DAY and not rats_active():
		start_rats("Scheduled campaign stores report")
		s.rats.responseDueDay = RATS_DAY + 1
		_entry_status(RATS_DAY, "Rat infestation", "Reported · respond by Day %d" % (RATS_DAY + 1))
		tour_open_event("rats")
	if G.dayCount == RAIN_DAYS[0]:
		s.rainWeek = {"startDay": RAIN_DAYS[0], "endDay": RAIN_DAYS[1]}
		log_event("Three days of rain", "Battalion weather report: heavy rain is expected to persist through Day 23. Low ground, stores routes and trench drainage are at risk.")
		_entry_status(RAIN_DAYS[0], "Heavy rain", "Rain reported · through Day %d" % RAIN_DAYS[1])
	if G.dayCount == FLOOD_DAY and not G.tour.rainDamageApplied:
		G.tour.rainDamageApplied = true
		var hp: float = G.links[0].routes.bottom.hp
		Game.artillery.damage_route(0, "bottom", maxf(0.0, hp - 25.0))
		log_event("Rear connection flooded", "The bank has slumped into the rear communication trench. The bottom route to the second line is cut. Parties use the top route until a working party repairs the flooded bank.")
		_entry_status(FLOOD_DAY, "Flood damage", "Route cut · repair required")
		for e in G.calendarEvents:
			if e.status == "expected" and e.type in ["arrival", "ammunition", "reinforcements"] and e.day > G.dayCount:
				e.day = maxi(e.day, G.dayCount + 2)
				e.reason = "flood damage cut the rear communication trench"
		log_event("Stores route delayed", "The carrying parties cannot move stores past the flooded connection. Deliveries remain on the calendar with revised dates until the route is restored.")
	if G.dayCount >= RAIN_DAYS[0] and G.dayCount <= RAIN_DAYS[1]:
		G.weather = "Heavy rain"
		G.weatherLeft = maxf(G.weatherLeft, 100000.0)
	if G.dayCount == RAIN_DAYS[1] + 1 and s.rainWeek != null:
		G.weather = "Clear"
		G.weatherLeft = 0.0
		log_event("Rain eases", "The rain has passed. The ground remains waterlogged and trenches will take time to drain.")
	if rats_active():
		_rat_morning()


func _rat_morning() -> void:
	var rats: Dictionary = G.companyEvents.rats
	log_event("Morning stores report", "Rats remain in the stores. %.1f rations have been spoiled and %d morale lost so far.%s" % [
		rats.foodLost, roundi(rats.moraleLost), " The hunt is under way." if rats.huntEndsAt > 0 else " A hunt costs 2 work munitions and takes 120 seconds."])


# ---------- the scripted tour (scripted-campaign-and-saves.js) ----------

func _entry(day: int, title: String, status := "Scheduled") -> Dictionary:
	var e := {"type": "tourEntry", "day": day, "title": title, "status": status}
	G.calendarEvents.append(e)
	return e


func _entry_status(day: int, prefix: String, status: String) -> void:
	for e in G.calendarEvents:
		if e.type == "tourEntry" and e.day == day and String(e.title).begins_with(prefix):
			e.status = status


## Ports tourLog().
func tour_log(title: String, text: String) -> void:
	if G.tour != null:
		G.tour.reports.append({"day": G.dayCount, "title": title, "text": text})
	Game.msg(title + " · " + text)


## Ports tourBegin().
func tour_begin() -> void:
	G.tour = {
		"chapter": 0, "reviews": [], "reports": [], "scenes": [], "seen": {}, "events": {},
		"reconReturns": [], "moraleLow": G.sides[0].morale, "cutLinks": [], "clerkReports": [],
		"runnerUntil": 0.0, "nightWatchUntil": 0.0, "operationUntil": 0.0, "lastSceneDay": 0,
		"divisionConfidence": 0, "briefingUnread": true, "enemyRepelled": 0, "offensiveDays": 0,
		"offensiveAttackDays": [], "offensiveStartFront": G.F, "rainDamageApplied": false,
		"rainRouteRepaired": false, "lastGasDay": -10, "lastPulse": -100.0,
	}
	for i in CHAPTERS.size():
		var c: Dictionary = CHAPTERS[i]
		_entry(c.start, c.title, "Orders").chapter = i
		_entry(c.end, "Review · " + c.title, "Due by end of day").review = i
	_entry(PUSH_DAYS[0], "Enemy pressure period · repeated assaults", "Expected")
	_entry(RATS_DAY, "Rat infestation · stores response due Day %d" % (RATS_DAY + 1), "Expected · timed response")
	_entry(ATTACK_DAYS[0], "Battalion offensive · daily assaults begin", "Expected")
	for d in range(RAIN_DAYS[0], RAIN_DAYS[1] + 1):
		_entry(d, "Heavy rain · Day %d of 3" % (d - RAIN_DAYS[0] + 1), "Forecast")
	_entry(FLOOD_DAY, "Flood damage · rear communication trench inspection", "Expected")
	_entry(RAIN_DAYS[1] + 1, "Heavy rain expected to ease", "Expected")
	_entry(SOMME_DAY, "Somme bombardment reported along the wider front", "Historical event")
	tour_log("Taking over", "Fictional British infantry company, Western Front sector near the Somme, June 1916.")


## Whether a chapter's goal is met now.
func goal_met(index: int, goal: int) -> bool:
	var t: Dictionary = G.tour
	match [index, goal]:
		[0, 0], [3, 0], [4, 0]:
			return G.F >= 2
		[0, 1]:
			return t.moraleLow >= 60
		[1, 0]:
			return t.enemyRepelled >= 1
		[1, 1]:
			return G.F >= 2 and not Game.combat.isolated(2)
		[2, 0]:
			return t.offensiveDays >= ATTACK_DAYS.size()
		[2, 1]:
			return G.F >= t.offensiveStartFront + 1
		[3, 1]:
			return t.rainRouteRepaired
		[4, 1]:
			return G.sides[0].rations >= 3
	return false


## Ports tourGoalProgress().
func goal_progress(index: int, goal: int) -> String:
	var t: Dictionary = G.tour
	match [index, goal]:
		[0, 1]:
			return "Lowest recorded morale %d" % floori(t.moraleLow)
		[1, 0]:
			return "Enemy assaults repulsed during the push: %d / 1" % t.enemyRepelled
		[2, 0]:
			return "Daily assaults launched: %d / %d" % [t.offensiveDays, ATTACK_DAYS.size()]
		[2, 1]:
			return "Front held at trench %d · offensive began at %d" % [maxi(0, G.F), t.offensiveStartFront]
		[3, 1]:
			return "Flooded bottom route: %d%% · %s" % [floori(G.links[0].routes.bottom.hp), "restored" if t.rainRouteRepaired else "70% required"]
		[4, 1]:
			return "%.1f rations on hand" % G.sides[0].rations
	return "Requirement met at present" if goal_met(index, goal) else "Requirement pending"


## Ports tourReview(): the after-action report closing an operation period.
func tour_review(index: int, early := false) -> void:
	var tour: Dictionary = G.tour
	if tour.reviews.any(func(r): return r.index == index):
		return
	var c: Dictionary = CHAPTERS[index]
	var goals: Array = []
	for i in c.goals.size():
		goals.append({"title": c.goals[i][0], "met": goal_met(index, i)})
	var score: int = goals.filter(func(g): return g.met).size()
	var outcome := "Tour ended early" if early else ("Complete" if score == 2 else ("Partial" if score == 1 else "Failed"))
	var follow := "Battalion records the position as it stands."
	if not early:
		tour.divisionConfidence += score - 1
		G.sides[0].morale = clampf(G.sides[0].morale + score - 1, 0, 100)
		var more: bool = index < CHAPTERS.size() - 1
		if more and score == 2:
			var day: int = Billets.played(G.dayCount + 1)
			G.calendarEvents.append({"type": "ammunition", "day": day, "status": "expected", "rations": 4.0, "ammo": 2,
				"rifleRounds": 30, "mgReserve": 20, "grenades": 4, "maskFilters": 10})
			follow = "Battalion allocated a small stores wagon for %s. The delivery follows the usual route and may be delayed." % Command.date_text(day)
		elif more and score == 0:
			follow = "Battalion has withheld the extra stores wagon and asks the company to fit the next orders around its present resources."
	for e in G.calendarEvents:
		if e.get("review", -1) == index:
			e.status = outcome
	tour.reviews.append({"index": index, "day": G.dayCount, "outcome": outcome, "goals": goals, "followUp": follow})
	tour_log("After-action · " + outcome, " ".join(goals.map(func(g): return g.title + (" met." if g.met else " unmet."))) + " " + follow)


## Ports tourDawn(): a new operation period begins after each review.
func tour_dawn() -> void:
	var tour = G.tour
	if tour == null:
		return
	var c: Dictionary = CHAPTERS[tour.chapter]
	if G.dayCount > c.end:
		tour_review(tour.chapter)
		if tour.chapter < CHAPTERS.size() - 1:
			tour.chapter += 1
			var next: Dictionary = CHAPTERS[tour.chapter]
			tour_log(next.title, next.brief)
			tour.briefingUnread = true
			tour.moraleLow = G.sides[0].morale
	for s in G.men:
		if s.role == "tourRest" and s.tourRestUntil <= G.seconds:
			_return_to_duty(s)
	if G.dayCount == SOMME_DAY:
		tour_open_event("operation")


func _return_to_duty(s: Dictionary) -> void:
	s.role = "line"
	s.tourRestUntil = 0.0
	s.fat = maxf(0.0, s.fat - 10)


static func on_duty(s: Variant) -> bool:
	return s != null and s.alive and s.side == 0 and s.role == "line" and not s.wounded


## Ports tourHoldDuty(): a short detail off duty.
func hold_duty(s: Variant, seconds: float) -> String:
	if not on_duty(s):
		return "The soldier is no longer free for a rest detail."
	Game.clear_billet_movement(s)
	s.role = "tourRest"
	s.tourRestUntil = G.seconds + seconds
	s.idle = null
	G.selection.erase(s.id)
	return Game.combat.label(s) + " is off duty briefly and will return to his section after resting."


## Ports tourContext().
func _context() -> Dictionary:
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var front := maxi(0, G.F)
	var damaged := false
	for i in front:
		if G.links[i].hp < 70:
			damaged = true
	var wet: bool = Game.is_rain()
	for t in range(0, front + 1):
		if G.trenches[t].water >= 30:
			wet = true
	return {
		"ready": men.filter(on_duty),
		"vets": men.filter(func(s): return on_duty(s) and s.xp > 0),
		"exhausted": men.filter(func(s): return on_duty(s) and s.fat >= 55),
		"workers": men.filter(func(s): return s.role == "work"),
		"wounded": men.filter(func(s): return s.wounded and s.role == "hospital"),
		"bearers": men.filter(func(s): return s.role == "medic"),
		"recruit": men.filter(func(s): return on_duty(s) and s.xp == 0 and s.joinedDay > 1 and G.dayCount - s.joinedDay <= 3),
		"postHeld": G.mail.any(func(m): return m.day >= G.dayCount - 3 and "Post held" in m.text),
		"damaged": damaged, "wet": wet, "night": Game.is_night(),
	}


## Ports tourOfferDialogue(): a soldier or officer brings something to the captain.
func offer_dialogue() -> void:
	var tour: Dictionary = G.tour
	var day: int = G.dayCount
	if (G.eraid != null and G.eraid.spotted) or G.attackPending or G.assault.any(func(a): return a != null) or G.raid != null:
		return
	if tour.lastSceneDay == day or tour.scenes.any(func(s): return s.status == "unread" and s.day >= day - 1):
		return
	var c := _context()
	var any: Array = c.ready
	var lost_recon: bool = G.fallen.any(func(f): return "night reconnaissance" in f)
	var options := [
		["sentry", c.exhausted.filter(func(s): return s.t == G.F)], ["letter", any], ["post", any if c.postHeld else []],
		["cards", c.vets if c.night else []], ["tobacco", any], ["keepsake", [] if c.wet else any], ["arrival", c.recruit],
		["missing", any if lost_recon else []], ["wounded", c.wounded], ["bearer", c.bearers if c.damaged else []],
		["boots", any.filter(func(s): return G.trenches[s.t].water >= 30) if c.wet else []], ["lice", c.vets if day >= 7 else []],
		["water", true if day >= 5 and G.sides[0].rations < 8 and not c.wet else []], ["cook", true if G.sides[0].rations < 7 else []],
		["message", true if G.hqOrder != null and c.damaged else []],
		["wire", any.filter(func(s): return s.t == G.F) if day >= 6 and G.F >= 0 and G.F < 5 and c.night else []],
		["volunteer", c.exhausted if tour.chapter == 1 and G.reconMission == null else []],
		["item", any if tour.reconReturns.any(func(r): return r >= day - 2) else []],
		["mask", c.vets if G.sides[0].gasMasks < 80 else []], ["alarm", any if tour.lastGasDay >= day - 1 else []],
		["shaken", any.filter(func(s): return s.shaken > 0)], ["officer", true if day >= 3 and day <= 9 else []],
		["corporal", c.vets if not c.workers.is_empty() else []], ["workers", c.workers.filter(func(s): return s.fat >= 40)],
		["veteran", c.vets if c.night and day >= 7 else []], ["recruit", c.recruit if G.attackPending else []],
		["argument", c.vets.filter(func(s): return G.sides[0].morale < 60 or s.get("tourTrust", 0) < 0)],
		["relief", any if day >= 27 else []],
	]
	var candidates: Array = options.filter(func(o): return not tour.seen.has(o[0]) and (o[1] is bool or not o[1].is_empty()))
	if candidates.is_empty():
		return
	var relevant: Array = candidates.filter(func(o): return not o[0] in ROUTINE)
	var chosen: Array = Game.pick(relevant if not relevant.is_empty() and Game.rng.randf() < 0.8 else candidates)
	var speaker = null
	if chosen[1] is Array:
		var who: Array = chosen[1].duplicate()
		who.sort_custom(func(a, b): return a.get("lastTalkDay", 0) < b.get("lastTalkDay", 0))
		speaker = who[0]
		speaker.lastTalkDay = day
	tour.lastSceneDay = day
	add_scene(chosen[0], speaker)
	G.ui.openScene = tour.scenes[-1].id


## Ports tourAddScene().
func add_scene(id: String, speaker: Variant = null, expiry = null) -> Dictionary:
	var d: Array = DIALOGUE[id]
	var scene := {
		"id": id, "speaker": speaker.id if speaker != null else -1,
		"name": Game.combat.label(speaker) if speaker != null else STAFF.get(id, d[1]),
		"role": d[1], "day": G.dayCount, "expiry": expiry, "status": "unread", "choice": "", "result": "",
	}
	G.tour.scenes.append(scene)
	G.tour.seen[id] = true
	Game.msg(d[0] + " · A report is waiting in the campaign dispatches (O).")
	return scene


func unread() -> int:
	return 0 if G.tour == null else G.tour.scenes.filter(func(s): return s.status == "unread").size()


func scene(id: String) -> Variant:
	if G.tour == null:
		return null
	for s in G.tour.scenes:
		if s.id == id:
			return s
	return null


## Ports tourApplyChoice().
func apply_choice(scene: Dictionary, effect: String) -> String:
	var s = Game.by_id(scene.speaker)
	var player: Dictionary = G.sides[0]
	var tour: Dictionary = G.tour
	match effect:
		"rest":
			return hold_duty(s, 100)
		"letter":
			if s == null or not s.alive:
				return "Entered in the company record."
			var duty := hold_duty(s, 100)
			G.mail.push_front({"day": G.dayCount, "text": Game.combat.label(s) + " wrote to his sister during a short writing detail."})
			return duty + " His letter is entered for the next outgoing post."
		"protect", "discard":
			var runner = null
			if effect == "protect":
				for x in Game.in_t(0, 0):
					if on_duty(x) and x.fat < 70:
						runner = x
						break
			var loss := minf(player.rations, 1.0 if runner != null else 2.0)
			Game.command.ration_change(-loss, "Inspected rations discarded")
			return (hold_duty(runner, 100) + " " if runner != null else "") + "%.1f rations discarded after inspection." % loss
		"trust", "stern", "mentor":
			var mentor = null
			if effect == "mentor":
				for v in G.men:
					if (s == null or v.id != s.id) and v.xp > 0 and on_duty(v):
						mentor = v
						break
				if mentor == null:
					return "No experienced rifleman was free. The section will welcome him on its normal duties."
			if s != null and s.alive:
				s.tourTrust = clampi(s.get("tourTrust", 0) + (-1 if effect == "stern" else 1), -3, 3)
				s.morale = clampf(s.morale + (-5 if effect == "stern" else 4), 0, 100)
				if mentor != null:
					s.mentorId = mentor.id
					return "%s has agreed to look in on %s during normal duty. Personal morale +4; this also improves his combat contribution." % [Game.combat.label(mentor), Game.combat.label(s)]
			return "The watch stays as posted. Personal morale −5; his combat contribution is reduced." if effect == "stern" \
				else "The section has heard your answer. Personal morale +4; this also improves his combat contribution."
		"morale":
			player.morale = clampf(player.morale + 1, 0, 100)
			return "Company morale +1."
		"runner":
			tour.runnerUntil = G.seconds + 160.0
			return "A runner is covering dispatches while communications are disrupted."
		"post", "missing":
			tour.clerkReports.append({"at": G.seconds + 110.0 + dispatch_delay(), "subject": effect})
			return "The clerk will reply when he can check the register."
		"food", "operation":
			var next = Game.command.pending_deliveries().filter(func(e): return e.type == "ammunition")
			return "Next stores wagon expected %s." % Command.date_text(next[0].day) if not next.is_empty() \
				else "There is no wagon on the manifest. Requests go through the officers' tent."
		"watch":
			var sentry = s if on_duty(s) and s.t == G.F else null
			if sentry == null:
				for x in Game.in_t(G.F, 0):
					if on_duty(x) and x.fat < 70:
						sentry = x
						break
			if sentry == null:
				return "No fit sentry was available. The ordinary watch remains in place."
			sentry.fat = clampf(sentry.fat + 5, 0, 100)
			tour.nightWatchUntil = tour.events.night.resolveAt + 1
			return Game.combat.label(sentry) + " takes the additional watch. Fatigue +5."
		"inspect":
			return "Reported in the sector log. Repairs still require a working party and available stores."
		"mask":
			return "The orderly records the inspection. Ask the hospital to service the masks."
		"observe":
			return "Logged as an unconfirmed observation."
		"drain":
			return "Drainage can be ordered on the Works page of the officers' tent."
	return "Entered in the company record."


## Ports tourResolveScene().
func resolve_scene(scene: Dictionary, choice: int) -> void:
	if scene.status != "unread":
		return
	var options: Array = DIALOGUE[scene.id][3]
	if choice < 0 or choice >= options.size():
		return
	scene.choice = options[choice][0]
	scene.status = "answered"
	scene.result = apply_choice(scene, options[choice][2])
	tour_log(DIALOGUE[scene.id][0], scene.choice + ". " + scene.result)
	var event = G.tour.events.get(scene.id)
	if event != null and scene.id != "night":
		event.status = "closed"
		for e in G.calendarEvents:
			if e.get("eventId") == scene.id:
				e.status = "Report answered"


## Ports tourOpenEvent(): reports tied to something happening in the sector.
func tour_open_event(id: String, details := {}) -> void:
	var tour = G.tour
	if tour == null or tour.events.has(id) or G.dayCount > Billets.tour_end():
		return
	var event := {"id": id, "day": G.dayCount, "status": "open", "resolveAt": INF}
	event.merge(details, true)
	tour.events[id] = event
	if id != "operation":
		_entry(G.dayCount, DIALOGUE[id][0], "Reported · unconfirmed" if id == "night" else "Reported").eventId = id
	if id == "operation":
		tour.operationUntil = G.seconds + 600.0
		var readiness = null
		for r in tour.reviews:
			if r.index == 3:
				readiness = r
		if readiness != null and readiness.outcome == "Complete" and tour.divisionConfidence >= 0:
			G.calendarEvents.append({"type": "reinforcements", "day": SOMME_DAY, "count": 2, "status": "expected"})
			tour_log("Battalion reserve", "Two replacements are expected this morning through the usual delivery system.")
		else:
			G.calendarEvents.append({"type": "ammunition", "day": SOMME_DAY, "status": "expected", "rations": 4.0, "ammo": 2,
				"rifleRounds": 20, "mgReserve": 0, "grenades": 3, "maskFilters": 10})
			tour_log("Battalion stores", "A small sustainment wagon is expected this morning. Travel on the roads may be delayed.")
	if id == "night":
		event.resolveAt = G.seconds + 85.0
		event.visit = Game.rng.randf() < 0.5
	var speaker = null
	if id == "night" or id == "flood":
		var t: int = G.F if id == "night" else details.trench
		for x in Game.in_t(t, 0):
			if on_duty(x):
				speaker = x
				break
	add_scene(id, speaker, null if is_inf(event.resolveAt) else event.resolveAt)


## Ports tourReportCut(): a cut route behind the front brings the signaller.
func report_cut(link: int) -> void:
	if G.tour == null or link < 0 or link >= G.F or Game.link_state(link) != "cut":
		return
	if not link in G.tour.cutLinks:
		G.tour.cutLinks.append(link)
	tour_open_event("telephone", {"link": link})


## Ports tourStep().
func tour_step() -> void:
	var tour = G.tour
	if tour == null:
		return
	var s: Dictionary = G.sides[0]
	tour.moraleLow = minf(tour.moraleLow, s.morale)
	if G.gas.any(func(c): return c.get("age", 0.0) > 0 and c.x < Config.XS[maxi(0, G.F)] + 55):
		tour.lastGasDay = G.dayCount
	for man in G.men:
		if not man.alive or man.side != 0:
			continue
		if man.role == "tourRest":
			if man.tourRestUntil <= G.seconds:
				_return_to_duty(man)
		elif man.has("mentorId") and not man.get("mentorSettled", false) and on_duty(man):
			var mentor = Game.by_id(man.mentorId)
			if on_duty(mentor) and mentor.t == man.t and man.fat < 45:
				man.mentorSettled = true
				man.tourTrust = clampi(man.get("tourTrust", 0) + 1, -3, 3)
				man.morale = clampf(man.morale + 3, 0, 100)
				tour_log("Section note", "%s has settled into the watch under %s. Personal morale +3; his combat contribution improves." % [Game.combat.label(man), Game.combat.label(mentor)])
	for i in maxi(0, G.F):
		if Game.link_state(i) == "cut":
			report_cut(i)
	tour.cutLinks = tour.cutLinks.filter(func(link): return Game.link_state(link) == "cut")
	if tour.rainDamageApplied and not tour.rainRouteRepaired and G.links[0].routes.bottom.hp >= 70:
		tour.rainRouteRepaired = true
		log_event("Stores route reopened", "The flooded bank is repaired. Carrying parties can use the bottom route again.")
	var replies: Array = tour.clerkReports.filter(func(r): return r.at <= G.seconds)
	if not replies.is_empty():
		tour.clerkReports = tour.clerkReports.filter(func(r): return r.at > G.seconds)
		for reply in replies:
			tour_log("Clerk's reply", "There is still no further confirmed entry in the missing man's register." if reply.subject == "missing" \
				else "The orderly room has checked the post ledger. The next bag is still subject to the route being open.")
	for event in tour.events.values():
		if event.status != "open" or event.resolveAt > G.seconds:
			continue
		event.status = "closed"
		var sc = scene(event.id)
		if sc != null and sc.status == "unread":
			sc.status = "elapsed"
		if event.id == "night":
			if not event.visit or G.F < 0:
				tour_log("Night report", "No patrol was confirmed during the watch.")
			elif tour.nightWatchUntil > G.seconds:
				tour_log("Night report", "The strengthened watch recorded movement. The party withdrew and the trench remained secure.")
			else:
				G.trenches[G.F].cond = maxf(0.0, G.trenches[G.F].cond - 4)
				tour_log("Night report", "A small party was reported and withdrew. The parapet lost 4 condition.")
		for e in G.calendarEvents:
			if e.get("eventId") == event.id:
				e.status = "Reported and resolved"
	if G.seconds < tour.lastPulse + 10.0:
		return
	tour.lastPulse = G.seconds
	if G.assault.any(func(a): return a != null) or G.raid != null:
		return
	if G.dayMinute >= 510 and G.dayMinute <= 1150 and G.dayCount >= 2 and Game.rng.randf() < 0.32:
		offer_dialogue()
	if G.eraid == null and G.dayCount >= 5 and G.dayMinute >= 1190 and G.dayMinute <= 1280 and G.F >= 0 and G.F < 5 \
			and G.ai.phase == "wait" and Game.rng.randf() < 0.12:
		tour_open_event("night")
	if Game.is_rain() and G.dayCount >= 2:
		for t in range(0, G.F + 1):
			if G.trenches[t].water >= 50:
				tour_open_event("flood", {"trench": t})
				break


## Ports finishTour(): the last relief.
func finish_tour() -> void:
	G.reliefPending = false
	if Game.postings.on():
		Game.billets._finish_works()
	close_week()
	if G.result != "":
		return
	Game.postings.close()
	var adv: int = Game.postings.ground()
	var lost: int = G.campaignLosses
	var ground := ("the line advanced by %d trench%s" % [adv, "es" if adv > 1 else ""]) if adv > 0 \
		else ("the line exactly where you found it" if adv == 0 else "%d trench%s lost" % [-adv, "es" if adv < -1 else ""])
	G.endTitle = "RELIEVED"
	var grade: Dictionary = Game.standing.grade()
	var verdict := "Battalion's verdict: %s. %s" % [grade.title, grade.text]
	var close := " Behind you the guns are at work along the whole front. A week later, on the first of July, the men stand outside their billets at half past seven in the morning and hear them stop: the infantry have gone over on the Somme." if scripted() \
		else " The company marches out of its last posting: %d of %d tasks were done." % [Game.postings.tasks_done(), Postings.COUNT] if Game.postings.on() \
		else " The relieving company files in after dark, and yours marches back toward billets, rest and the next tour."
	Game.finish("Relieved after %d days in the line. You hand over the sector with %s. %d men were killed and %d replacements joined; %d of %d orders for the line were met. %s%s" % [
		maxi(1, G.dayCount - 1 - int(G.get("restDays", 0))), ground, lost, G.campaignArrivals, G.ordersDone, G.ordersTotal, verdict, close], grade.passed)


## Ports the tour part of finish(): the last review and the final return.
func on_finish(text: String) -> void:
	G.verdict = Game.standing.final_verdict()
	if G.tour != null:
		tour_review(G.tour.chapter, G.dayCount <= Billets.tour_end())
		tour_log("Final company return", text)


# ---------- the closing report (service-record-and-closing.js) ----------

## Ports mwMemorialRoster(): every recorded loss, dead or missing.
func memorial() -> Array:
	var recorded: Array = G.serviceRecord.losses
	var used := {}
	var rows: Array = []
	for text in G.fallen:
		var parts: PackedStringArray = String(text).split(" — ", true, 1)
		var name := parts[0]
		var cause := parts[1] if parts.size() > 1 else "Lost on service"
		var saved = null
		for r in recorded:
			if not used.has(r.id) and r.name == name:
				saved = r
				used[r.id] = true
				break
		var lower := cause.to_lower()
		var uncertain := "missing" in lower or "prisoner" in lower or "captured" in lower or "left behind" in lower
		rows.append({"name": name, "cause": cause, "fate": saved.fate if saved != null else ("missing" if uncertain else "dead"),
			"day": saved.day if saved != null else 0})
	for r in recorded:
		if not used.has(r.id):
			rows.append(r)
	return rows


## Ports mwClosingFacts().
func closing_facts() -> Dictionary:
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var losses := memorial()
	return {
		"men": men, "losses": losses,
		"dead": losses.filter(func(r): return r.fate == "dead"),
		"missing": losses.filter(func(r): return r.fate != "dead"),
		"wounded": men.filter(func(s): return s.wounded),
		"advance": Game.postings.ground(), "relieved": G.endTitle == "RELIEVED",
		"held": maxi(0, G.F + 1),
	}


## Ports mwClosingArticle(): the field newspaper's account.
func closing_article() -> Dictionary:
	var f := closing_facts()
	var adv: int = f.advance
	var title := ""
	if G.endTitle == "RELIEVED OF COMMAND":
		title = "Company commander removed"
	elif f.relieved:
		title = "The company comes out of the line" if adv > 0 else ("The line holds. The company is relieved." if adv == 0 else "A costly tour comes to an end")
	elif G.won:
		title = "German lines driven back" if G.F >= 5 else "Resistance breaks in the sector"
	else:
		title = "The sector falls after a bitter struggle" if G.F < 0 else "The company can hold no longer"
	var ground := ("The men of the front-line sector pushed the German line back by %d trench position%s from the company's original front." % [adv, "" if adv == 1 else "s"]) if adv > 0 \
		else ("After the long watches, the mud and the fighting, the company's last recorded front stands where it began." if adv == 0 \
		else "The company was forced back by %d trench position%s. Survivors describe a line worn down by the strain of holding it." % [-adv, "" if adv == -1 else "s"])
	if Game.postings.on() and f.relieved:
		ground = "Three sectors in twelve days of trench duty: %s." % ", ".join(G.run.log.map(func(l): return Postings.SECTORS[l.sector].name))
	var ending := "Battalion has replaced the company's captain. The men stay in the line under a new officer; the old one was gone before stand-to." if G.endTitle == "RELIEVED OF COMMAND" \
		else "Relief has reached the sector. The surviving men hand over their positions and leave the trenches behind." if f.relieved \
		else ("Battalion has recorded the operation as a success. The work of carrying in the wounded and accounting for the company remains." if G.won \
		else "The captain's final return records the end of the company's defence. Those still accounted for now wait for news of the men who did not come back.")
	var toll := ("%d %s recorded dead" % [f.dead.size(), "man is" if f.dead.size() == 1 else "men are"]) if not f.dead.is_empty() else "No deaths are recorded"
	if not f.missing.is_empty():
		toll += "; %d more %s missing or unaccounted for" % [f.missing.size(), "is" if f.missing.size() == 1 else "are"]
	var body := "%s\n\n%s\n\n%s. %d %s on the company's books, including %d wounded." % [ground, ending, toll, f.men.size(),
		"man remains" if f.men.size() == 1 else "men remain", f.wounded.size()]
	var taken: int = G.get("prisonersTaken", 0)
	var shot: int = G.get("prisonersShot", 0)
	if taken > 0:
		body += " The company sent %d German prisoner%s back for questioning." % [taken, "" if taken == 1 else "s"]
	if shot > 0:
		body += " It is said in the battalion, though never written down, that %d more did not reach the cages." % shot
	if int(G.get("menCaptured", 0)) > 0:
		body += " %d of the company's own men are prisoners of war." % G.menCaptured
	return {"title": title, "date": Command.date_text(G.dayCount) + " 1916", "body": body, "dispatch": G.result}


## Ports mwClosingStats(): the service record, in labelled groups.
func closing_stats() -> Array:
	var f := closing_facts()
	var p: Dictionary = G.sides[0]
	var record: Dictionary = G.serviceRecord
	var raids: Array = G.raidRecords.filter(func(r): return r.finished)
	var elapsed: float = maxf(0.0, (G.dayCount - 1 - int(G.get("restDays", 0))) * 1440.0 + G.dayMinute - 360.0)
	var days := floori(elapsed / 1440.0)
	var hours := floori(fmod(elapsed, 1440.0) / 60.0)
	var arrived: Array = G.calendarEvents.filter(func(e): return e.type in ["arrival", "reinforcements", "ammunition"] and e.status == "arrived")
	var total_orders: int = G.ordersTotal + (G.week.objectives.size() if G.week != null and not G.week.closed else 0)
	var groups := [
		["Service and ground", [
			["Game mode", Config.GAME_MODES[G.mode].label], ["Difficulty", Config.DIFFICULTY_LEVELS[G.difficulty].label],
			["Time in the line", "%d day%s · %d hour%s" % [days, "" if days == 1 else "s", hours, "" if hours == 1 else "s"]],
			["Final date", Command.date_text(G.dayCount) + " 1916"], ["Trenches held", "%d / 6" % f.held],
			["Net change from original front", "%s%d lines" % ["+" if f.advance > 0 else "", f.advance]],
			["Enemy positions taken at least once", "%d / 3" % range(3, 6).filter(func(t): return G.trenches[t].captured).size()],
			["Trenches taken · lost", "%d · %d" % [record.positionsTaken, record.positionsLost]]]],
		["Company return", [
			["Starting strength", str(record.startingStrength)], ["On the books at the end", str(f.men.size())],
			["Fit · wounded", "%d · %d" % [f.men.size() - f.wounded.size(), f.wounded.size()]],
			["Recorded dead · missing", "%d · %d" % [f.dead.size(), f.missing.size()]],
			["Wounds suffered", str(record.wounds)], ["Replacements joined", str(G.campaignArrivals)],
			["Final company morale", "%d%%" % roundi(p.morale)]]],
		["Operations", [
			["Orders for the turn met", "%d / %d" % [G.ordersDone, total_orders]],
			["Battalion orders met · failed · withdrawn", "%d · %d · %d" % [Game.standing.grade().met, Game.standing.grade().failed, Game.standing.grade().withdrawn]],
			["Final standing with Battalion", "%d / 100" % roundi(Game.standing.value())],
			["Night raids sent · successful", "%d · %d" % [raids.size(), raids.filter(func(r): return r.status in ["Success", "Partial success"]).size()]],
			["Prisoners taken · shot", "%d · %d" % [int(G.get("prisonersTaken", 0)), int(G.get("prisonersShot", 0))]],
			["Our men taken prisoner", str(int(G.get("menCaptured", 0)))],
			["Enemy raids recorded", str(G.nightWatch.records.filter(func(r): return r.visible and r.finished).size())],
			["Shells fired · HE, gas, smoke", "%d, %d, %d" % [record.shells.shell, record.shells.gas, record.shells.smoke]]]],
		["Stores at stand-down", [
			["Rations", "%.1f" % p.rations], ["Work munitions", str(p.ammo)], ["Artillery shells", str(p.shells)],
			["Gas masks · equipment", "%d%% · %d%%" % [roundi(p.gasMasks), roundi(p.equipment)]],
			["Deliveries received", str(arrived.size())]]],
	]
	if Game.postings.on():
		groups.push_front(["The postings", Game.postings.record()])
	if G.tour != null and not G.tour.reviews.is_empty():
		var rows: Array = []
		for r in G.tour.reviews:
			rows.append([CHAPTERS[r.index].title, r.outcome])
		groups.append(["Campaign dispatches", rows])
	return groups


## A shell our field guns fired (service record).
func on_shell_fired(sh: Dictionary) -> void:
	if sh.side != 0:
		return
	var key := "smoke" if sh.get("smoke", false) else ("gas" if sh.get("gas", false) else "shell")
	G.serviceRecord.shells[key] += 1


# ---------- saved games (tourSave, tourLoad) ----------

func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Ports tourSave(): one save slot.
func save_game() -> String:
	if G.is_empty() or not G.started:
		return "There is no battle to save."
	if G.get("tutorial", false):
		# It would take the place of the real battle in the one slot.
		return "The training is not saved."
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return "Could not save: %s." % error_string(FileAccess.get_open_error())
	file.store_var({"version": SAVE_VERSION, "game": G, "sid": Game._sid, "namePool": Game._name_pool})
	file.close()
	return "%s saved on Day %d, %s." % [Config.GAME_MODES[G.mode].label, G.dayCount, Game.clock_text()]


## Reads the save without loading it, or null.
func read_save() -> Variant:
	if not has_save():
		return null
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return null
	var data = file.get_var()
	file.close()
	if not data is Dictionary or data.get("version") != SAVE_VERSION or not data.get("game") is Dictionary:
		return null
	return data


## Ports tourLoad().
func load_game() -> String:
	var data = read_save()
	if data == null:
		return "There is no saved game, or it was made by an older version."
	Game.restore(data.game, data.sid, data.namePool)
	return "Resumed %s on Day %d, %s." % [Config.GAME_MODES[G.mode].label, G.dayCount, Game.clock_text()]
