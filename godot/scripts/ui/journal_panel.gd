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

const PAGES: Array[String] = ["orders", "dispatches", "reports", "roll", "guides", "game"]
const PAGE_TITLES := {"orders": "Orders", "dispatches": "Dispatches", "reports": "Reports", "roll": "Field book", "guides": "Guides", "game": "Game"}

## The conversation shown on the dispatches page, or "".
var scene_id := ""
var save_message := ""
## The captain's reference shown on the guides page: "morale" or "rations".
var guide := "morale"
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


# ---------- the captain's reference and the ration ledger (journal-guides.js) ----------

func _key_guides() -> String:
	return "%s|%d|%d" % [guide, floori(Game.G.seconds / 5.0), Game.G.get("rationLedger", []).size()]


func _build_guides() -> void:
	var row := _row()
	var morale := _button("Morale", func(): guide = "morale", "", "Rules and a live breakdown by trench", row)
	var rations := _button("Rations & ledger", func(): guide = "rations", "", "Consumption, deliveries and the daily stores ledger", row)
	morale.toggle_mode = true
	rations.toggle_mode = true
	morale.set_pressed_no_signal(guide == "morale")
	rations.set_pressed_no_signal(guide == "rations")
	if guide == "morale":
		_build_morale_guide()
	else:
		_build_rations_guide()


static func _n(value: float) -> String:
	return "%.1f" % value


static func _signed(value: float) -> String:
	return ("−" if value < 0 else "+") + _n(absf(value))


## Ports mwMoraleGuideMarkup().
func _build_morale_guide() -> void:
	var G := Game.G
	var d := Game.command.difficulty()
	var v := func(n: float) -> String: return _n(n * d.moraleLoss)
	_heading("Morale reference · " + d.label)
	_body.add_child(_para("Company morale controls battalion support and overall fighting strength. Each soldier also has his own morale. Losses below use the current difficulty multiplier ×%s." % str(d.moraleLoss)))
	var rows := [
		["Shell hits", "−%s company points on sound parapets, −%s below 40%% condition, down to the shelling morale floor." % [v.call(2), v.call(4)]],
		["Casualties", "Wounding: −%s company point. Death: −%s; loss of a veteran NCO: −%s. Losing the last section NCO also increases front-line wear." % [v.call(1), v.call(2), v.call(4)]],
		["Gas", "Casualty penalties apply, with another −%s for a gas death." % v.call(2)],
		["Hunger", "Recovery slows at once. After 240 s, fatigue rises; after 480 s, −%s company points per 180 s of continued hunger." % v.call(2)],
		["Rats", "−%s per 480 s of an active infestation. Accepting the losses costs 1 company point; scripted escalation may cost another 2." % v.call(1)],
		["Front-line duty", "−%s personal points per 60 s for a recruit; ×0.65 for experienced men, ×0.4 for veterans. Battle pressure ×1.6; a section NCO reduces the drain." % v.call(1.8)],
		["Rain, mud, fatigue", "Rain and water slow recovery and add fatigue. Fatigue reduces fighting strength; there is no separate rain or fatigue morale charge."],
		["Isolation, lost trench", "Cut-off front: −%s per 180 s. Losing a trench: −%s. A failed attack costs its casualties, with no extra fixed deduction." % [v.call(1), v.call(12)]],
		["Rest and rotation", "Rear and aid-post rest restores up to +3.3 personal points per 60 s, scaled by meals and NCO support. Rotation enables rest; it grants no instant bonus."],
		["Rations and post", "With food, no hunger and no enemy assault: +1 company point per 180 s, up to 75. Post usually brings +1 every third day if the route is open."],
		["Victory and raids", "Capture: +10 company points. Repulse: +6. A successful raid: +3 company points and +4 personal points to the survivors."],
	]
	for r in rows:
		_body.add_child(_para(r[0], true))
		_body.add_child(_para(r[1]))
	_heading("Thresholds")
	_body.add_child(_para("Company morale below 45 blocks reinforcement requests; at 0 the company mutinies. Personal morale below 20 keeps a man out of an assault. Rifle hit chance and fighting strength use ×(0.35 + 0.65 × morale/100). Fatigue 35–69 reduces strength to 85%, and 70+ to 60%; shock multiplies it by 75%."))
	_heading("Live trench breakdown")
	var pressure := 1.6 if G.assault.any(func(a): return a != null) else 1.0
	for t in range(0, maxi(0, G.F) + 1):
		var men: Array = Game.in_t(t, 0)
		var front: bool = t == G.F
		var total := 0.0
		var sum := 0.0
		for s in men:
			sum += Game.soldier_morale(s)
			var nco: Dictionary = Game.duties.nco_effect(s)
			if s.role == "assault" or (s.t == G.F and not s.role in Config.OFF_MAP):
				total -= 0.03 * [1.0, 0.65, 0.4][s.xp] * pressure * nco.drain * d.moraleLoss
			elif s.t < G.F or s.role == "hospital":
				total += 0.055 * Game.command.food_recovery() * (1.0 if s.role == "hospital" else nco.rest)
		var rate := total / men.size() * 60.0 if not men.is_empty() else 0.0
		var exhausted := men.filter(func(s): return not s.wounded and s.fat >= 70).size()
		var notes := "Front duty wears individual morale down; experience and a section NCO reduce the loss." if front \
			else "Rest behind the front restores individual morale; hunger slows it."
		if Game.combat.isolated(t):
			notes += " Rear route cut: isolation threatens company morale."
		if G.trenches[t].water >= 30:
			notes += " Water slows rest and adds fatigue."
		_body.add_child(_para("%s · %s" % [Game.tn(t).capitalize(), "%d%% average" % roundi(sum / men.size()) if not men.is_empty() else "empty"], true))
		_body.add_child(_para("%d men · %d exhausted. %s\nCurrent average rate: %s points per 60 s%s." % [
			men.size(), exhausted, notes, _signed(rate), " · battle pressure ×1.6" if pressure > 1.0 and front else ""]))


## Ports mwRationsGuideMarkup() and mwRationLedgerMarkup().
func _build_rations_guide() -> void:
	var G := Game.G
	var C := Game.command
	var d := C.difficulty()
	_heading("Rations reference · " + d.label)
	_body.add_child(_para("On hand: %s · %s." % [_n(G.sides[0].rations), C.ration_forecast()], true))
	_body.add_child(_para("Every living soldier, including the wounded and men away on duties, draws one ration per four men per quiet day, scaled by the difficulty ×%s. Company total: %s per quiet day. Fighting slows the calendar while meals continue." % [str(d.rationUse), _n(C.ration_rate() * 960.0)]))
	_body.add_child(_para("A requested wagon normally arrives at dawn two days after approval. %s scales battalion's usual ration allowance by ×%s; signed allocations are not scaled again. Events can delay or reduce a delivery. Rewards and reserve exchanges can also add food." % [d.label, str(d.rationDelivery)]))
	_body.add_child(_para("Rats eat stores until hunted; damp stores and some conversations spoil food. Trench works and reconnaissance cost exactly what they show before you confirm."))
	_body.add_child(_para("At zero rations, recovery falls to 65%%. After 240 s of hunger it falls to 50%% and fatigue rises; after 480 s it falls to 35%% and company morale loses %s points per 180 s. Once meals resume, hunger clears at half speed." % _n(2.0 * d.moraleLoss)))
	_heading("Expected food deliveries")
	_body.add_child(_para(C.pending_supply_text()))
	_heading("Daily ration ledger")
	C.ledger_day()
	_body.add_child(_para("Changes are measured from stores actually received or spent, to one decimal."))
	var days: Array = G.rationLedger.slice(-8)
	days.reverse()
	for day in days:
		var lines: Array = ["Opening %s · Closing %s" % [_n(day.opening), _n(day.closing)]]
		var rounded_sources := 0.0
		for source in day.sources:
			var amount: float = day.sources[source]
			rounded_sources += roundf(amount * 10.0) / 10.0
			lines.append("%s  %s" % [source, _signed(amount)])
		var total: float = day.closing - day.opening
		var rounding := roundf((roundf(total * 10.0) / 10.0 - rounded_sources) * 10.0) / 10.0
		if rounding != 0.0:
			lines.append("Display rounding  %s" % _signed(rounding))
		lines.append("Total change  %s" % _signed(total))
		_body.add_child(_para("Day %d · %s" % [day.day, Command.date_text(day.day)], true))
		_body.add_child(_para("\n".join(lines)))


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
