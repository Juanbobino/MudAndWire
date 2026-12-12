class_name CommandPanel
extends PanelContainer
## The officers' tent: stores and deliveries, trench works, the company's
## posture, rotations and wounded, and support talks with battalion.
## Replaces the original's officers' tent pages (orders.js, deployment.js,
## rotations-and-surplus.js, support-negotiations.js, supplies-and-calendar.js)
## and the company journal's intelligence, raid and patrol records
## (captain-intelligence.js, friendly-raids.js, night-watch.js, planned-recon.js).
##
## Buttons are rebuilt only when what they offer changes; figures that tick
## (rations, timers, progress) are refreshed in place, so clicks are never lost.

const TABS: Array[String] = ["stores", "works", "company", "intel", "battalion"]
const TAB_TITLES := {"stores": "Stores", "works": "Works", "company": "Company", "intel": "Intelligence", "battalion": "Battalion"}

## Subclasses (the journal) set their own pages and title in _init().
var tabs: Array[String] = TABS
var tab_titles: Dictionary = TAB_TITLES
var panel_title := "Officers' tent"
var tab := "stores"
var work_trench := 0
var _body: VBoxContainer
var _tab_buttons := {}
var _live: Array = []
var _key := ""
var _clock := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(430, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := UiTheme.heading(panel_title)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.pressed.connect(func(): visible = false)
	head.add_child(close)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	box.add_child(tab_row)
	for key in tabs:
		var b := Button.new()
		b.text = tab_titles[key]
		b.toggle_mode = true
		b.pressed.connect(func(): open(key))
		tab_row.add_child(b)
		_tab_buttons[key] = b
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)


## Shows a page of the tent.
func open(page: String) -> void:
	tab = page
	visible = true
	_key = ""
	_refresh()


func _process(delta: float) -> void:
	if not visible or Game.G.is_empty():
		return
	_clock -= delta
	if _clock > 0:
		return
	_clock = 0.25
	_refresh()


func _refresh() -> void:
	for key in _tab_buttons:
		_tab_buttons[key].set_pressed_no_signal(key == tab)
	work_trench = clampi(work_trench, 0, maxi(0, Game.G.F))
	var key: String = tab + "|" + str(call("_key_" + tab))
	if key != _key:
		_key = key
		for child in _body.get_children():
			child.queue_free()
		_live.clear()
		call("_build_" + tab)
	for entry in _live:
		entry[0].text = entry[1].call()


# ---------- building blocks ----------

func _heading(text: String) -> void:
	var label := UiTheme.heading(text, 12)
	_body.add_child(label)


## A label whose text is recomputed four times a second.
func _live_label(text: Callable, muted := true) -> Label:
	var label := UiTheme.muted("", 13) if muted else Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(390, 0)
	_body.add_child(label)
	_live.append([label, text])
	label.text = text.call()
	return label


func _button(text: String, action: Callable, blocker := "", tooltip := "", parent: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = blocker != ""
	b.tooltip_text = blocker if blocker != "" else tooltip
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		action.call()
		_key = ""
		_refresh())
	(parent if parent != null else _body).add_child(b)
	return b


func _row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	_body.add_child(row)
	return row


static func _line_name(t: int) -> String:
	return Game.tn(t).capitalize()


# ---------- stores ----------

func _key_stores() -> String:
	return ""


func _build_stores() -> void:
	var C := Game.command
	_heading("Rations")
	_live_label(func(): return "%.1f rations · %s" % [Game.G.sides[0].rations, C.ration_forecast()], false)
	_live_label(func():
		var G := Game.G
		if G.hunger <= 0:
			return "The company is fed. Rest and hospital treatment run at full speed."
		return "Hungry (stage %d): rest and healing at %d%%.%s" % [G.foodStage, roundi(C.food_recovery() * 100),
			" Fatigue rises across the company." if G.hunger >= 240 else ""])
	_heading("Stores")
	_live_label(func():
		var s: Dictionary = Game.G.sides[0]
		return "Work munitions %d · MG reserve %d · artillery shells %d/%d\nGas masks %d%% · equipment %d%% · battalion reserve %d men" % [
			s.ammo, s.mgReserve, s.shells, s.shellCapacity, roundi(s.gasMasks), roundi(s.equipment), s.reserve])
	_live_label(func():
		var parts: Array = []
		for t in [0, 1]:
			if Game.stock_line(t):
				parts.append("%s %d rounds" % [_line_name(t), Game.G.trenches[t].rifleStock])
		return "Rifle stock: " + (" · ".join(parts) if not parts.is_empty() else "no safe stock line held"))
	_heading("Deliveries")
	_live_label(func():
		var lines: Array = []
		for r in Game.G.supplyRuns:
			lines.append("On the rear route: %s · %d%%" % ["%d replacements" % r.count if r.kind == "men" else "stores party", roundi(r.progress * 100)])
		for e in C.pending_deliveries():
			if e.status != "expected":
				continue
			var what: String = "Supply wagon: " + C.supply_contents(e) if e.type == "ammunition" else "%d replacements" % e.count
			lines.append("%s · %s%s" % [Command.date_text(e.day), what, " (%s)" % e.reason if e.has("reason") else ""])
		return "\n".join(lines) if not lines.is_empty() else "No deliveries are scheduled.")
	_live_label(func(): return "Today is %s, day %d. Wagons arrive at dawn; request food, stores and men in the Battalion page." % [
		Command.date_text(Game.G.dayCount), Game.G.dayCount])


# ---------- works ----------

func _key_works() -> String:
	var D := Game.duties
	var parts: Array = [work_trench, Game.G.F]
	for type in Duties.WORK_ORDER:
		parts.append(D.work_block(type, work_trench))
	for i in range(Game.G.F):
		for kind in ["top", "bottom"]:
			parts.append(_route_blocker(i, kind))
	return str(parts)


func _route_blocker(i: int, kind: String) -> String:
	var G := Game.G
	if not G.running:
		return "Game paused"
	if G.links[i].routes[kind].hp >= 100:
		return "Serviceable"
	if G.men.any(func(s): return s.alive and s.role == "work" and s.job != null and s.job.type == "link" and s.job.idx == i and s.job.get("route") == kind):
		return "A party is already at work"
	if not (Game.in_t(i, 0) + Game.in_t(i + 1, 0)).any(func(s): return s.role == "line" and not s.wounded and s.fat < 85):
		return "No fit soldier in either connected trench"
	return ""


func _build_works() -> void:
	var D := Game.duties
	var G := Game.G
	var picker := _row()
	for t in range(G.F + 1):
		var b := _button(_line_name(t), func(): work_trench = t, "", "", picker)
		b.toggle_mode = true
		b.set_pressed_no_signal(t == work_trench)
	_live_label(func():
		var T: Dictionary = Game.G.trenches[work_trench]
		return "Parapet %d%% · level %d · wire %d%% · water %d%%\nDugout %s · drainage %s · observation post %s · machine guns %d" % [
			roundi(T.cond), T.upgrade, roundi(T.wire), roundi(T.water), "yes" if T.dugout else "no",
			"yes" if T.drain else "no", "yes" if T.op else "no", D.gun_count(work_trench)], false)
	_live_label(func():
		var p = Game.G.trenches[work_trench].project
		if p == null:
			return "No works underway here."
		var progress := D.project_progress(work_trench)
		return "Underway: %s · %s" % [Duties.WORKS[p.type].name, "party walking to the site" if progress < 0 else "%d%%" % roundi(progress * 100)])
	_heading("Trench works")
	for type in Duties.WORK_ORDER:
		var W: Dictionary = Duties.WORKS[type]
		var costs := "%d men · %d munitions%s · %ds" % [W.men, W.ammo, " · %d rations" % W.rations if W.rations else "", W.dur]
		_button("%s — %s" % [W.name, costs], func(): D.start_trench_work(type, work_trench),
			D.work_block(type, work_trench), W.note)
	if G.F < 1:
		return
	_heading("Communication trenches")
	for i in range(G.F):
		for kind in ["top", "bottom"]:
			_button("Repair %s route · %s – %s" % [kind, _line_name(i), _line_name(i + 1)],
				func(): D.order_route_repair(i, kind), _route_blocker(i, kind), "Up to three fit men from either bank dig it out.")
	_live_label(func():
		var parts: Array = []
		for i in range(Game.G.F):
			parts.append("%s–%s: top %d%% · bottom %d%%" % [_line_name(i), _line_name(i + 1),
				roundi(Game.G.links[i].routes.top.hp), roundi(Game.G.links[i].routes.bottom.hp)])
		return "\n".join(parts))


# ---------- company ----------

func _key_company() -> String:
	var G := Game.G
	var D := Game.duties
	var parts: Array = [G.F, G.deploymentStrategy, G.deploymentAuto, Game.command.surplus_men().size()]
	for t in range(G.F):
		var plan := D.rotation_plan(t + 1, t)
		parts.append("%d:%s" % [plan.pairs.size(), plan.reason])
	return str(parts)


func _build_company() -> void:
	var C := Game.command
	var D := Game.duties
	var G := Game.G
	_heading("Posture")
	var row := _row()
	for key in Command.POSTURE_ORDER:
		var b := _button(Command.POSTURES[key].title, func(): C.set_posture(key), "", Command.POSTURES[key].trade, row)
		b.toggle_mode = true
		b.set_pressed_no_signal(key == G.deploymentStrategy)
	_live_label(func():
		var targets := C.deployment_targets()
		var lines: Array = []
		for t in range(Game.G.F, -1, -1):
			var men := Game.in_t(t, 0)
			lines.append("%s · %d/%d men (aim %d) · %d resting · %d at work · %d exhausted" % [
				_line_name(t), men.size(), Config.CAP, targets[t],
				men.filter(func(s): return Duties.rest_role(s)).size(),
				men.filter(func(s): return s.role == "work").size(),
				men.filter(func(s): return s.role == "line" and s.fat >= 70).size()])
		var note: String = Game.G.deploymentMessage
		if Game.G.deploymentAuto:
			note = "Moving fit men toward the %s posture." % Command.POSTURES[Game.G.deploymentStrategy].title.to_lower()
		return "\n".join(lines) + ("\n" + note if note != "" else ""))
	if G.F >= 1:
		_heading("Rotation")
		for t in range(G.F):
			var plan := D.rotation_plan(t + 1, t)
			_button("Relieve the %s from the %s · %d %s" % [Game.tn(t + 1), Game.tn(t), plan.pairs.size(), "pair" if plan.pairs.size() == 1 else "pairs"],
				func(): D.start_rotation(t + 1, t), plan.reason,
				"Tired men walk back; fresh men with 10 rounds, 40 morale and fatigue under 70 take their billets.")
	_heading("Wounded")
	_live_label(func():
		var lines: Array = []
		for r in Game.G.hospitalRuns:
			var s = Game.by_id(r.patient)
			if s == null:
				continue
			var state := ""
			if r.waiting != "":
				state = r.waiting
			elif r.phase == "in":
				state = "%s to the aid post · %d%%" % ["walking" if r.walking else "on a stretcher", roundi(r.progress * 100)]
			elif r.phase == "care":
				state = "in treatment · %ds" % ceili(maxf(0.0, s.recoverAt - Game.G.adminSeconds))
			else:
				state = "returning to the %s · %d%%" % [Game.tn(r.from), roundi(r.progress * 100)]
			lines.append("%s — %s" % [Game.combat.label(s), state])
		var out: int = G.men.filter(func(s): return s.alive and s.side == 0 and s.role == "down").size()
		if out:
			lines.append("%d lying out in no man's land: select men in the front line and send a stretcher party." % out)
		return "\n".join(lines) if not lines.is_empty() else "No wounded on the way to or from the aid post.")
	var waiting := C.surplus_men().size()
	if waiting:
		_heading("Waiting for billets")
		_live_label(func(): return "%d men wait with the officers: the trenches are full. They join as soon as billets open." % C.surplus_men().size())
		_button("Send them to the depot · +%d rations, +%d munitions" % [waiting, waiting * 2], C.surplus_trade)


# ---------- intelligence ----------

func _key_intel() -> String:
	var G := Game.G
	var k: Dictionary = G.captainKnowledge
	return "%d|%d|%d|%d|%d|%d|%s|%s" % [G.dayCount, k.reports.size(), k.notes.size(), G.raidRecords.size(),
		G.raidRecords.filter(func(r): return r.finished).size(),
		G.nightWatch.records.filter(func(r): return r.visible).size(), G.reconPlan != null, G.reconMission != null]


func _build_intel() -> void:
	var G := Game.G
	var R := Game.raids
	_heading("Reconnaissance")
	_live_label(func():
		var p = Game.G.reconPlan
		var m = Game.G.reconMission
		if m != null:
			return "%s is out on patrol, due back %s at first light (06:00)." % [m.soldierName, Command.date_text(m.returnDay)]
		if p != null:
			return "%s is detailed for tonight's patrol. %s" % [p.soldierName, p.status]
		var aim := "Artillery aim is improved by fresh scouting for %ds." % ceili(Game.G.intel - Game.G.seconds) if Game.G.intel > Game.G.seconds else ""
		return "No patrol assigned. Select one fit soldier and choose Send on recon; he leaves after dark with 2 rations. " + aim)
	if G.reconPlan != null:
		_button("Cancel the patrol", func(): R.cancel_recon())
	else:
		var scout = R.best_scout()
		_button("Send %s on recon" % (Game.combat.label(scout) if scout != null else "a fit soldier"), func(): R.plan_recon(R.best_scout()),
			R.recon_blocker(scout), "The freshest fit rifleman goes out tonight; reports are estimates and he may not return.")
	_heading("Reported intelligence")
	_body.add_child(_para("Reports describe what was observed. They do not reveal exact enemy schedules or guarantee an attack."))
	var reports: Array = G.captainKnowledge.reports.slice(-8)
	reports.reverse()
	if reports.is_empty():
		_body.add_child(_para("No enemy preparations have been reported."))
	for q in reports:
		var stale: bool = G.dayCount > q.expiresDay
		_body.add_child(_para("%s · %s · day %d\n%s\nEstimated timing: %s" % [
			("Outdated · " if stale else "") + q.reliability, q.source, q.reportedDay, q.text,
			"original window has passed; obtain a fresh report." if stale else q.timing], not stale))
	_heading("Weather outlook")
	_body.add_child(_para("\n".join(R.forecasts().map(func(f): return "%s · %s (%s)" % [Command.date_text(f.day), f.text, f.confidence.to_lower()]))))
	_heading("Raid book")
	var raids: Array = G.raidRecords.slice(-5)
	raids.reverse()
	if raids.is_empty():
		_body.add_child(_para("No raids sent. At night, select 2–4 fit riflemen in the front line to raid the enemy trench."))
	for r in raids:
		var head := "%s · %s · day %d" % [r.status, Raids.RAIDS[r.task], r.sentDay]
		if r.finished:
			head += " · %d/%d returned, %d wounded, %d killed or missing" % [r.returned, r.strength, r.wounded, r.killed]
		_body.add_child(_para(head + "\n" + " ".join(r.effects + (r.reports if r.finished and r.returned > 0 else [])), true))
	_heading("Night watch")
	var watch: Array = G.nightWatch.records.filter(func(r): return r.visible and r.finished).slice(-5)
	watch.reverse()
	if watch.is_empty():
		_body.add_child(_para("No enemy raids reported. An observation post and alert sentries spot raiders sooner."))
	for r in watch:
		_body.add_child(_para("Enemy raid · day %d · %s\n%s" % [r.day, r.status, " ".join(r.effects)], true))
	var notes: Array = G.captainKnowledge.notes.slice(-6)
	if not notes.is_empty():
		_heading("Patrol notes")
		notes.reverse()
		for n in notes:
			_body.add_child(_para("%s · day %d — %s" % [n.source, n.day, n.text]))


func _para(text: String, bright := false) -> Label:
	var label := Label.new() if bright else UiTheme.muted("", 13)
	if bright:
		label.add_theme_font_size_override("font_size", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(390, 0)
	label.text = text
	return label


# ---------- battalion ----------

func _key_battalion() -> String:
	var n := Game.command.meeting()
	var why := Game.command.support_block(Command.clean_terms(n.request), n)
	return "%d|%s|%s|%s" % [n.id, n.phase, n.round, why]


func _build_battalion() -> void:
	var C := Game.command
	var n := C.meeting()
	_live_label(func():
		var state := C.support()
		var f := C.support_facts()
		return "Battalion trust %d · %s\nThey see %d men for %d billets, %d replacements expected, %.1f rations/day; they could spare about %d rations and %d soldiers." % [
			roundi(state.trust), Command.trust_label(state.trust), f.men, f.capacity, f.incoming, f.daily, f.foodLimit, f.soldierLimit], false)
	_heading("Request")
	var editable: bool = n.phase in ["draft", "offer"]
	var grid := GridContainer.new()
	grid.columns = 2
	_body.add_child(grid)
	for field in [["rations", "Rations", Command.SUPPORT.maxRations], ["soldiers", "Replacement soldiers", Command.SUPPORT.maxSoldiers]]:
		var name := UiTheme.muted(field[1])
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.custom_minimum_size = Vector2(190, 0)
		grid.add_child(name)
		var spin := SpinBox.new()
		spin.custom_minimum_size = Vector2(110, 0)
		spin.max_value = field[2]
		spin.value = n.request[field[0]]
		spin.editable = editable
		var key: String = field[0]
		spin.value_changed.connect(func(v): n.request[key] = int(v))
		grid.add_child(spin)
	var stores := CheckBox.new()
	stores.text = "Standard stores wagon\n(munitions, rounds, grenades, mask filters)"
	stores.button_pressed = n.request.stores
	stores.disabled = not editable
	stores.toggled.connect(func(on): n.request.stores = on)
	_body.add_child(stores)
	var row := _row()
	if editable:
		var why := C.support_block(Command.clean_terms(n.request), n)
		_button("Send request" if n.round == 0 else "Press for more", C.submit_request, why,
			"Each round of pressing costs trust and risks losing the offer.", row)
	if n.phase == "offer":
		_button("Accept: " + Command.terms_text(n.offer), C.accept_offer, "", "Scheduled for dawn two days from now.", row)
	if n.phase in ["agreed", "refused"]:
		_button("Open a new meeting", func(): C.new_meeting(), "", "", row)
	_live_label(func():
		var lines: Array = []
		for entry in n.transcript.slice(maxi(0, n.transcript.size() - 4)):
			lines.append("%s: %s" % [entry.who, entry.text])
		if lines.is_empty():
			lines.append(n.reply)
		var cool: Dictionary = Game.G.sides[0].cool
		if cool.supply > 0 or cool.reinforce > 0:
			lines.append("Stores requests reopen in %ds · replacements in %ds." % [ceili(cool.supply), ceili(cool.reinforce)])
		return "\n".join(lines))
	_heading("Record")
	_live_label(func():
		var lines: Array = []
		for c in C.support().changes.slice(0, 4):
			lines.append("Day %d · %+d · %s" % [c.day, roundi(c.change), c.reason])
		return "\n".join(lines) if not lines.is_empty() else "Captures and repulsed assaults raise battalion's trust; losses lower it.")
