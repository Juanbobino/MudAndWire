class_name JournalPanel
extends CommandPanel
## The company journal: battalion and weekly orders, the scripted tour's
## dispatches and company conversations, reports and post, the field book of
## the men, and the saved game. The battlefield clock is held while it is open,
## as it is while the original's dispatches are open.
## Replaces the original's dispatches (scripted-campaign-and-saves.js), weekly
## orders (aiming-and-tour-end.js), company journal and field book
## (company-journal.js, field-book.js) and company-events.js reports.

signal settings_requested
signal tutorial_requested

const PAGES: Array[String] = ["orders", "dispatches", "reports", "roll", "game"]
const PAGE_TITLES := {"orders": "Orders", "dispatches": "Dispatches", "reports": "Reports", "roll": "Field book", "game": "Game"}

## The conversation shown on the dispatches page, or "".
var scene_id := ""
var save_message := ""
var confirm_load := false


func _init() -> void:
	tabs = PAGES
	tab_titles = PAGE_TITLES
	panel_title = "Company journal"
	tab = "orders"


func _ready() -> void:
	super._ready()
	custom_minimum_size = Vector2(470, 0)
	visibility_changed.connect(func(): Game.held = visible and not Game.G.is_empty() and Game.G.result == "")


func open(page: String) -> void:
	_tab_buttons.dispatches.visible = not Game.G.is_empty() and Game.G.tour != null
	if page == "dispatches" and Game.G.tour == null:
		page = "orders"
	if page == "dispatches" and Game.G.tour != null:
		Game.G.tour.briefingUnread = false
	confirm_load = false
	super.open(page)


## Opens one company conversation.
func open_scene(id: String) -> void:
	scene_id = id
	open("dispatches")


# ---------- orders ----------

func _key_orders() -> String:
	var G := Game.G
	var w = G.week
	var parts: Array = [G.hqOrder != null, G.patrolDue != null, Game.campaign.rats_active(), Game.campaign.rat_hunt_blocker()]
	if w != null:
		parts.append(w.startDay)
		parts.append(w.objectives.map(func(o): return o.status))
	for op in G.companyEvents.operations:
		parts.append(op.status)
	return str(parts)


func _build_orders() -> void:
	var G := Game.G
	var C := Game.campaign
	_heading("Battalion dispatch")
	if G.hqOrder != null:
		_body.add_child(_para("Hold the sector and conserve your strength." if G.hqOrder.type == "hold" \
			else "Prepare a patrol and keep the front alert. Battalion will expect a night raid within two days.", true))
		_live_label(func(): return "Acknowledge within %ds, or confidence in the company suffers." % ceili(maxf(0.0, Game.G.hqOrder.deadline - Game.G.seconds)) \
			if Game.G.hqOrder != null else "")
		_button("Acknowledge the order", C.acknowledge_order)
	elif G.patrolDue != null:
		_body.add_child(_para("Battalion expects a night raid, any objective, before dawn on %s." % Command.date_text(G.patrolDue.day + 1), true))
	else:
		_body.add_child(_para("No battalion order is waiting. Dispatches arrive by telephone and runner every twenty to thirty minutes."))
	var w = G.week
	if w != null:
		_heading("Weekly orders · week of %s" % Command.date_text(w.startDay))
		for o in w.objectives:
			var state := "REWARDED" if o.status == "complete" else ("MISSED" if o.status == "failed" else "IN PROGRESS")
			_body.add_child(_para("%s · %s\n%s\nReward: %s" % [o.title, state, o.detail, o.rewardText], o.status == "active"))
			if o.status == "active":
				_live_label(func(): return Game.campaign.objective_progress(o))
		_body.add_child(_para("New orders come every Monday. Unmet orders are reckoned on Sunday night."))
	var ops: Array = G.companyEvents.operations.filter(func(op): return op.status != "expected" or op.day <= G.dayCount + 3)
	if not ops.is_empty():
		_heading("Regional operations")
		for op in ops:
			var what := "Friendly offensive" if op.kind == "friendly" else "Enemy offensive"
			var when: String = "expected %s" % Command.date_text(op.day) if op.status == "expected" \
				else ("active through %s" % Command.date_text(C.deadline(op)) if op.status == "active" else op.status)
			var need := " · assaults launched %d / %d" % [op.attacks, op.requiredAttacks] if op.kind == "friendly" else " · more frequent enemy assaults and patrols"
			_body.add_child(_para("%s · %s%s" % [what, when, need], op.status == "active"))
	if C.rats_active():
		_heading("Rats in the stores")
		_live_label(func():
			if not Game.campaign.rats_active():
				return "The stores are clear."
			var rats: Dictionary = Game.G.companyEvents.rats
			return "%.1f rations spoiled and %d morale lost so far. Food keeps spoiling until the stores are cleared." % [rats.foodLost, roundi(rats.moraleLost)])
		var row := _row()
		_button("Order a rat hunt · 2 munitions · 120 s", C.order_rat_hunt, C.rat_hunt_blocker(), "", row)
		_button("Accept the losses", C.accept_rats, "Already accepted" if G.companyEvents.rats.accepted else "", "Company morale −1 now; losses continue.", row)


# ---------- dispatches (the scripted tour) ----------

func _key_dispatches() -> String:
	var t = Game.G.tour
	if t == null:
		return "none"
	return "%s|%d|%d|%d|%s|%d" % [scene_id, t.chapter, t.scenes.size(), t.reports.size(), t.scenes.map(func(s): return s.status), t.reviews.size()]


func _build_dispatches() -> void:
	var G := Game.G
	var C := Game.campaign
	var t = G.tour
	if t == null:
		return
	var sc = C.scene(scene_id) if scene_id != "" else null
	if sc != null:
		_build_scene(sc)
		return
	scene_id = ""
	var c: Dictionary = Campaign.CHAPTERS[t.chapter]
	var review = null
	for r in t.reviews:
		if r.index == t.chapter:
			review = r
	_heading("Operation period · days %d–%d" % [c.start, c.end])
	_body.add_child(_para(c.title, true))
	_body.add_child(_para(c.brief + "\nDeadline: end of Day %d, %s." % [c.end, Command.date_text(c.end)]))
	for i in c.goals.size():
		_body.add_child(_para("%s — %s" % c.goals[i], true))
		if review != null:
			_body.add_child(_para("Met at review" if review.goals[i].met else "Unmet at review"))
		else:
			_live_label(func(): return Game.campaign.goal_progress(Game.G.tour.chapter, i))
	_body.add_child(_para("Two requirements met gives a complete handover report." if c.end == 30 \
		else "Two requirements met earns a dated stores allocation and +1 morale. One met records partial completion. None met withholds the extra allocation."))
	_heading("Company conversations")
	if t.scenes.is_empty():
		_body.add_child(_para("No conversations yet. Soldiers and officers bring matters to you during the day."))
	var scenes: Array = t.scenes.duplicate()
	scenes.reverse()
	for s in scenes:
		var d: Array = Campaign.DIALOGUE[s.id]
		_button("%s · %s · %s · %s" % [d[0], Command.date_text(s.day), s.name, s.status], func(): scene_id = s.id)
	_heading("Orders and after-action log")
	var reports: Array = t.reports.slice(-14)
	reports.reverse()
	for r in reports:
		_body.add_child(_para("%s · %s\n%s" % [r.title, Command.date_text(r.day), r.text]))


func _build_scene(sc: Dictionary) -> void:
	var d: Array = Campaign.DIALOGUE[sc.id]
	_heading(d[0])
	_body.add_child(_para("%s%s" % [Command.date_text(sc.day), " · response needed this watch" if sc.expiry != null and sc.status == "unread" else ""]))
	_body.add_child(_para("%s · %s" % [sc.name, sc.role], true))
	var speech := _para("“%s”" % d[2], true)
	speech.add_theme_color_override("font_color", UiTheme.ACCENT)
	_body.add_child(speech)
	if sc.status == "unread":
		for i in d[3].size():
			var option: Array = d[3][i]
			_button("%s\n%s" % [option[0], option[1]], func(): Game.campaign.resolve_scene(Game.campaign.scene(sc.id), i))
	elif sc.choice != "":
		_body.add_child(_para(sc.choice, true))
		_body.add_child(_para(sc.result))
	else:
		_body.add_child(_para("This report has elapsed."))
	_button("Read later" if sc.status == "unread" else "Back to dispatches", func(): scene_id = "")


# ---------- reports, post and news ----------

func _key_reports() -> String:
	var G := Game.G
	return "%d|%d|%d" % [G.companyEvents.reports.size(), G.news.size(), G.mail.size()]


func _build_reports() -> void:
	var G := Game.G
	_heading("Company reports")
	var reports: Array = G.companyEvents.reports.slice(-12)
	reports.reverse()
	if reports.is_empty():
		_body.add_child(_para("Nothing reported yet."))
	for r in reports:
		_body.add_child(_para("%s · %s %02d:%02d\n%s" % [r.title, Command.date_text(r.day), r.minute / 60, r.minute % 60, r.text]))
	if not G.news.is_empty():
		_heading("News from home and abroad")
		for n in G.news.slice(0, 6):
			_body.add_child(_para("%s · %s" % [Command.date_text(n.day), n.text]))
	_heading("Post")
	if G.mail.is_empty():
		_body.add_child(_para("No post yet. Letters come up with the rations every third day."))
	for m in G.mail.slice(0, 10):
		_body.add_child(_para("Day %d · %s" % [m.day, m.text]))


# ---------- the field book (field-book.js) ----------

func _key_roll() -> String:
	return str(floori(Game.G.seconds / 5.0)) + "|" + str(Game.G.men.size())


func _build_roll() -> void:
	var G := Game.G
	for t in range(maxi(0, G.F), -1, -1):
		var men: Array = Game.in_t(t, 0)
		if men.is_empty():
			continue
		_heading("%s · %d men" % [Game.tn(t).capitalize(), men.size()])
		for s in men:
			_body.add_child(_para(_man_line(s)))
	var away: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.t < 0)
	if not away.is_empty():
		_heading("Away from the line · %d men" % away.size())
		for s in away:
			_body.add_child(_para(_man_line(s)))
	_body.add_child(_para("Morale, fatigue and rounds are refreshed every few seconds."))


static func _man_line(s: Dictionary) -> String:
	var note := ""
	match s.role:
		"mg":
			note = "machine gun"
		"work":
			note = "working party"
		"sleep", "waking", "restTravel":
			note = "resting"
		"hospital":
			note = "at the aid post"
		"medic":
			note = "stretcher bearer"
		"recon":
			note = "on reconnaissance"
		"raid":
			note = "on a raid"
		"tourRest":
			note = "short detail off duty"
		"reserve":
			note = "waiting for a billet"
		"line":
			note = "wounded" if s.wounded else "rifleman"
		_:
			note = s.role
	var line := "%s %s · %s · morale %d · fatigue %d · %d/10 rounds" % [Config.RANK[s.xp], s.name, note,
		roundi(Game.soldier_morale(s)), roundi(s.fat), s.rounds]
	if s.has("letter"):
		line += "\n    Has " + s.letter + "."
	return line


# ---------- the game: save, load, settings ----------

func _key_game() -> String:
	return "%s|%s|%s" % [save_message, confirm_load, Game.campaign.has_save()]


func _build_game() -> void:
	var G := Game.G
	_heading("%s · %s" % [Config.GAME_MODES[G.mode].label, Config.DIFFICULTY_LEVELS[G.difficulty].label])
	_live_label(func(): return "Day %d · %s · %s. The battlefield clock is held while the journal is open." % [
		Game.G.dayCount, Command.date_text(Game.G.dayCount), Game.clock_text()])
	_heading("Saved game")
	_body.add_child(_para("One save slot on this computer. Saving keeps the whole battle: the men, the trenches, stores, orders and records."))
	var row := _row()
	_button("Save the game", func(): save_message = Game.campaign.save_game(), "Nothing to save after the battle has ended" if G.result != "" else "", "", row)
	if Game.campaign.has_save():
		_button("Load the saved game", func(): confirm_load = true, "", "", row)
	if confirm_load:
		_body.add_child(_para("Loading replaces the current battle with the saved position.", true))
		var confirm := _row()
		_button("Load save", func():
			confirm_load = false
			save_message = Game.campaign.load_game(), "", "", confirm)
		_button("Cancel", func(): confirm_load = false, "", "", confirm)
	if save_message != "":
		_body.add_child(_para(save_message, true))
	_heading("Options")
	var options := _row()
	_button("Settings", func(): settings_requested.emit(), "", "Sound, colours and keys", options)
	_button("Field training", func(): tutorial_requested.emit(), "", "Start the guided practice battle", options)
