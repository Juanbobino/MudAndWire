class_name OrdersPanel
extends PanelContainer
## The original's single orders panel at the foot of the battlefield
## (selectionOrdersMarkup and battlefieldObjectPanelMarkup in
## selection-orders.js). It shows the selected troops with Move, Assault,
## Rotate and More, or a clicked battlefield object: the field guns, the
## officers' tent or the hospital.

signal journal_requested(page: String)
signal command_requested(page: String)
## Show sight / Hide sight.
signal sight_toggled(shown: bool)
## Send on recon: open the patrol order with this soldier picked.
signal recon_requested(id: int)
signal aim_requested(kind: String)

## The clicked object: "", "cannon", "hq" or "hospital" (G.ui.radial.type).
## The watch-sight overlay is on (G.ui.visionOverlay).
var sight_shown := false
var object := ""
## The open section (G.ui.ordersTab): "move", "assault", "raid", "more", ...
var tab := ""
## The shell being aimed, to mark its button.
var aiming := ""
var remarks: CompanyRemarks

var _title: Label
var _detail: Label
var _state: Label
var _note: PanelContainer
var _note_who: Label
var _note_line: Label
var _nav: HBoxContainer
var _body: VBoxContainer
var _key := ""


func _init(company_remarks: CompanyRemarks) -> void:
	remarks = company_remarks
	custom_minimum_size = Vector2(620, 0)
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	head.add_child(titles)
	_title = UiTheme.text_label("", 15, UiTheme.ORDERS_TEXT, UiTheme.heading_font(), false)
	titles.add_child(_title)
	_detail = UiTheme.text_label("", 11, UiTheme.ORDERS_DETAIL)
	titles.add_child(_detail)
	var close := UiTheme.make_button("Esc", "close", close_panel)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.tooltip_text = "Clear selection and close orders"
	head.add_child(close)
	_state = UiTheme.text_label("", 12, UiTheme.ACCENT)
	box.add_child(_state)
	# The mood note (company-mood-note): who spoke, and the line in quotes.
	_note = PanelContainer.new()
	var note_box := UiTheme.box(UiTheme.NOTE, UiTheme.NOTE_RULE, 0, 13, 9, 0)
	note_box.border_width_left = 2
	_note.add_theme_stylebox_override("panel", note_box)
	box.add_child(_note)
	var note_lines := VBoxContainer.new()
	note_lines.add_theme_constant_override("separation", 3)
	_note.add_child(note_lines)
	_note_who = UiTheme.text_label("", 10, Color("#cfbf99"), UiTheme.label_font())
	note_lines.add_child(_note_who)
	_note_line = UiTheme.text_label("", 16, Color("#eee3c9"), UiTheme.heading_font())
	note_lines.add_child(_note_line)
	_nav = HBoxContainer.new()
	_nav.add_theme_constant_override("separation", 8)
	box.add_child(_nav)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	box.add_child(_body)


## Opens the panel for a battlefield object; the selection is cleared.
func open_object(kind: String) -> void:
	# A gun keeps the selection: the selected riflemen may be its new crew.
	if not Game.G.selection.is_empty() and not kind.begins_with("mg:"):
		Game.set_selection([])
	object = kind
	tab = ""
	_key = ""
	refresh()


## The selection changed: soldiers replace any object, and sections close.
func selection_changed() -> void:
	if not Game.G.selection.is_empty():
		object = ""
	tab = ""
	_key = ""


func close_panel() -> void:
	if aiming != "":
		aim_requested.emit("")
	object = ""
	tab = ""
	if not Game.G.selection.is_empty():
		Game.set_selection([])
	visible = false


func is_open() -> bool:
	return visible


func _toggle(section: String) -> void:
	tab = "" if tab == section else section
	_key = ""
	refresh()


func refresh() -> void:
	var G := Game.G
	if G.is_empty() or G.result != "":
		visible = false
		return
	var men := Game.selected_men()
	visible = object != "" or not men.is_empty()
	if not visible:
		return
	if object != "":
		_refresh_object()
	else:
		_refresh_selection(men)


# ---------- selected troops (selectionOrdersMarkup) ----------

func _trench_of(men: Array) -> int:
	if men.is_empty():
		return -1
	var t: int = men[0].t
	return t if men.all(func(s): return s.t == t) else -1


static func section_nco(t: int) -> Variant:
	if t < 0 or t > Game.G.F:
		return null
	var ncos: Array = Game.in_t(t, 0).filter(func(s): return not s.wounded and s.xp >= 1)
	ncos.sort_custom(func(a, b): return a.xp > b.xp)
	return ncos[0] if not ncos.is_empty() else null


func _refresh_selection(men: Array) -> void:
	var G := Game.G
	var count := men.size()
	var rounds := 0
	var morale := 0.0
	var fatigue := 0.0
	for s in men:
		rounds += s.rounds
		morale += Game.soldier_morale(s)
		fatigue += s.fat
	var t := _trench_of(men)
	_title.text = Game.tn(t).capitalize() if t >= 0 else "Selected soldiers"
	var led := ""
	if t >= 0 and t <= G.F:
		var nco = section_nco(t)
		led = " · Led by %s" % Game.combat.label(nco) if nco != null else " · No NCO here"
	_detail.text = "%d selected · Ammo %d/%d · Morale %d%% · Fatigue %d%%%s" % [
		count, rounds, count * 10, roundi(morale / maxi(1, count)), roundi(fatigue / maxi(1, count)), led]
	var front: bool = t == G.F
	var status := "Front-line rotation underway." if G.get("rotation") != null and front else _attack_state()
	_state.text = status
	_state.visible = status != ""
	_show_note()

	var line: Array = men.filter(func(s): return Duties.on_duty(s))
	var one_line := not line.is_empty() and line.all(func(s): return s.t == line[0].t)
	var move_ready: bool = G.running and one_line
	if status == "" and G.get("reliefOrder") != null:
		_state.text = "Relief waiting. It sets off %s." % Game.duties.relief_when()
		_state.visible = true
	var night := Game.is_night()
	var fc_key := {}
	if tab == "assault" and front and G.F < 5:
		fc_key = Game.combat.forecast(men.filter(func(s): return Duties.on_duty(s) and Game.soldier_morale(s) > 20))
	var key := str(["sel", tab, t, front, night, move_ready, _rotate_key(men, t) if tab == "rotate" else "", G.running, Game.artillery.flare_blocker(),
		G.get("attackPace"), Game.combat.pace_advice().text if tab == "assault" and front and G.F < 5 else "",
		Game.combat.attack_blocker() if front else "", fc_key, _more_key(men, t), Game.move_destinations(),
		men.map(func(s): return [Game.duties.rest_description(s) if Duties.rest_role(s) else "", s.get("sleepOrder")])])
	if key == _key:
		return
	_key = key
	_clear()
	if front and night:
		var flare_why: String = Game.artillery.flare_blocker()
		var flare := _nav_button("Very light", Game.artillery.order_very_light, flare_why != "")
		flare.tooltip_text = flare_why if flare_why != "" else "1 work munition · 45s reload · %s" % UserSettings.key_label("flare")
	_nav_button("Move", func(): _toggle("move"), not move_ready, tab == "move")
	_nav_button("Assault", func(): _toggle("assault"), false, tab == "assault")
	var rotate := _nav_button("Rotate", func(): _toggle("rotate"), false, tab == "rotate")
	rotate.tooltip_text = "Swap tired men with fresh ones from the next trench"
	_nav_button("More", func(): _toggle("more"), false, tab == "more" or tab == "raid" or tab == "work")
	match tab:
		"move":
			_move_section(men, t, move_ready)
		"assault":
			_assault_section(men, t)
		"rotate":
			_rotate_section(men, t)
		"raid":
			_raid_section(men)
		"work":
			_work_section(men)
		"more":
			_more_section(men, t)
	_rest_note(men)


## Ports the rest-order note: who is asleep, and the order waiting for them.
func _rest_note(men: Array) -> void:
	var sleepers := men.filter(func(s): return Duties.rest_role(s))
	var waiting = null
	for s in men:
		if waiting == null:
			waiting = Game.duties.rest_order_of(s)
	if sleepers.is_empty() and waiting == null:
		return
	_body.visible = true
	var lines := sleepers.map(func(s): return "%s: %s" % [Game.combat.label(s), Game.duties.rest_description(s)])
	_para("\n".join(lines) if not lines.is_empty() else "The party is waiting to carry out its order.", true)
	if waiting != null:
		_para("Order queued · it will be checked again when the men are awake.", false, true)
		var id: int = waiting.id
		var row := _row()
		_button("Cancel waiting order", func(): Game.duties.cancel_rest_order(id), false, row)
	else:
		_para("Movement and reassignment requests will wake these men first.", false, true)
		var row := _row()
		_button("Wake selected men", func():
			var n := 0
			for s in Game.selected_men():
				if Game.duties.wake(s, "the captain’s call"):
					n += 1
			if n:
				Game.msg("%d resting %s waking. They will be available after standing up and leaving shelter." % [n, "soldier is" if n == 1 else "soldiers are"]),
			not Game.G.running, row)


func _attack_state() -> String:
	var G := Game.G
	var ours = G.assault[0]
	var theirs = G.assault[1]
	if theirs != null:
		return "The enemy is in the %s: each side runs once half its men are down and it is outnumbered." % Game.tn(theirs.to) if theirs.engaged else "Enemy assault incoming."
	if G.attackPending:
		return "The assault party is forming at the parapet."
	if ours != null:
		if ours.engaged:
			return "Fighting in the %s: each side runs once half its men are down and it is outnumbered." % Game.tn(ours.to)
		return "The assault is falling back." if ours.returning else "Assault %d%% across no man's land." % roundi(ours.pos * 100)
	if G.raid != null:
		return "A raid is underway."
	return ""


func _move_section(men: Array, t: int, ready: bool) -> void:
	var G := Game.G
	if t < 0:
		_para("Select riflemen in one trench first.")
		return
	var destinations: Array = [t - 1, t + 1].filter(func(d): return d >= 0 and d <= G.F)
	if destinations.is_empty():
		_para("No adjacent friendly trench is available.")
		return
	_para("Click an adjacent trench with the right mouse button, or choose a destination below.")
	var row := _row()
	for to in destinations:
		var state := Game.link_state(mini(t, to))
		var room: int = Config.CAP - Game.command.deployment_occupancy(to)
		var why := "Route cut" if state == "cut" else ("Full" if room <= 0 else ("Damaged route" if state == "damaged" else "Route open"))
		_button("%s · %s · %d places" % [Game.tn(to).capitalize(), why, maxi(0, room)], func(): Game.order_move(to), not ready or state == "cut", row)
	var over := _row()
	for to in destinations:
		_button("Over the top to the %s" % Game.tn(to), func(): Game.order_move(to, true), not ready or not (to in Game.over_destinations()), over)
	_para("Over the top is quicker and needs no connection, but the men cross in the open: the enemy front line fires on them by day, or by a flare. Night, smoke, mist or a pinned enemy trench make it safer.")


func _rotate_key(men: Array, t: int) -> Array:
	var out: Array = [Game.G.get("reliefOrder"), Game.duties.relief_when()]
	for c in _rotate_choices(t):
		var plan: Dictionary = Game.duties.rotation_plan(c.from, c.to, men.map(func(s): return s.id))
		out.append([plan.reason, plan.unfit, plan.remaining, plan.pairs.map(func(p): return [p.out.id, p.incoming.id, roundi(p.out.fat), roundi(p.incoming.fat)])])
	return out


## The exchanges open to men of a trench: back to the one behind, or up to the
## one in front.
static func _rotate_choices(t: int) -> Array:
	var out: Array = []
	if t >= 1 and t <= Game.G.F:
		out.append({"from": t, "to": t - 1, "back": true})
	if t >= 0 and t < Game.G.F:
		out.append({"from": t + 1, "to": t, "back": false})
	return out


static func _average_fatigue(men: Array) -> int:
	return roundi(men.reduce(func(sum, s): return sum + s.fat, 0.0) / maxi(1, men.size()))


## Swapping men with the next trench: who goes, who comes, and what stops it.
func _rotate_section(men: Array, t: int) -> void:
	var D := Game.duties
	if Game.G.get("reliefOrder") != null:
		_para("A relief of the %s is waiting. It sets off %s." % [Game.tn(Game.G.reliefOrder.from), D.relief_when()], true)
		_button("Cancel waiting relief", D.cancel_relief, false, _row())
		return
	if t < 0:
		_para("Select men of one trench first: click its flag to take them all.")
		return
	var choices := _rotate_choices(t)
	if choices.is_empty():
		_para("You hold only one trench. There is nobody behind it to change with.")
		return
	if not men.any(func(s): return Duties.on_duty(s)):
		_para("None of these men is free. Machine gunners are relieved at their gun; workers when their job is done.")
		return
	var ids: Array = men.filter(func(s): return Duties.on_duty(s)).map(func(s): return s.id)
	for c in choices:
		var plan: Dictionary = D.rotation_plan(c.from, c.to, ids)
		var other: String = Game.tn(c.to if c.back else c.from)
		var n: int = plan.pairs.size()
		_para(("Send them back to rest in the %s" if c.back else "Send them up to relieve the %s") % other, true)
		if plan.reason != "" and not plan.wait:
			_para(plan.reason)
			continue
		var out: Array = plan.pairs.map(func(p): return p.out)
		var fresh: Array = plan.pairs.map(func(p): return p.incoming)
		if n == 0:
			_para("Nobody can change places yet: %s." % plan.reason)
			_button("Relieve the %s when they arrive" % Game.tn(c.from), func(): D.order_relief(c.from, c.to, ids), false, _row())
			continue
		var text := "%d %s back (fatigue %d%%), %d %s up (fatigue %d%%)." % [n, "man goes" if n == 1 else "men go", _average_fatigue(out),
			n, "man comes" if n == 1 else "men come", _average_fatigue(fresh)]
		if plan.remaining > 0:
			text += " %d more would like relief, but there is nobody fit to replace them%s." % [plan.remaining,
				": " + plan.unfit if plan.unfit != "" else ""]
		_para(text)
		if plan.wait:
			_para("It will wait and start by itself: %s." % plan.reason, false, true)
		elif not Game.G.running:
			_para("It starts when the battle resumes.", false, true)
		_button("Swap %d %s with the %s" % [n, "man" if n == 1 else "men", other], func():
			D.order_relief(c.from, c.to, ids), false, _row())
	_para("Tired men go first. A replacement needs fatigue under 70% and morale of 40 or more; he fills his pouches from the trench stock.", false, true)


func _assault_section(men: Array, t: int) -> void:
	var G := Game.G
	var blocker: String = Game.combat.attack_blocker() if t == G.F else "Select riflemen in the front line."
	if blocker != "":
		_para(blocker)
		return
	var fit: Array = men.filter(func(s): return Duties.on_duty(s) and Game.soldier_morale(s) > 20)
	var fc: Dictionary = Game.combat.forecast(fit)
	_para("Prospects %s · %d riflemen against the %s." % [fc.rating.to_lower(), fit.size(), Game.tn(G.F + 1)], true)
	_para("%s. Men use their carried rounds. The party assembles at the parapet before crossing." % fc.why, false, true)
	_para(fc.fight, true)
	var lie := HighGround.word(G.F, G.F + 1)
	if lie != "":
		_para(lie, true)
	# How the party crosses, and what scouting says for it.
	var advice: Dictionary = Game.combat.pace_advice()
	_para(advice.text, advice.pace != "", advice.pace == "")
	var pace: String = G.get("attackPace", "steady")
	var cross: float = Game.combat.cross_time(G.F, G.F + 1)
	var plan_row := _row()
	for id in Combat.PACE_ORDER:
		var P: Dictionary = Combat.PACES[id]
		var pick := func():
			G.attackPace = id
			_key = ""
		var b := _button("%s%s · %d s" % ["✓ " if pace == id else "", P.name, roundi(cross * P.time)], pick, false, plan_row)
		b.tooltip_text = P.note
	_para(Combat.PACES[pace].note, false, true)
	var order := func():
		if Game.combat.order_attack():
			tab = ""
			_key = ""
	_button("Order assault", order, false, _row())


func _raid_section(men: Array) -> void:
	_para("Choose a night-raid objective.")
	var why: String = Game.raids.raid_blocker(men)
	var row := _row()
	for obj in Raids.RAID_ORDER:
		var b := _button(Raids.RAIDS[obj], func(): Game.raids.start_raid(obj, Game.selected_men()), why != "", row)
		b.tooltip_text = why if why != "" else "%d s of work at the objective. Hold Space to lie flat under flares." % roundi(Raids.TASK_TIME[obj])


## Night work in front of our own line: a wiring party or a listening post.
func _work_section(men: Array) -> void:
	_para("Choose the night's work. It goes out in front of our own wire; seen under a flare, the men are shot at.")
	var row := _row()
	for obj in Raids.WORK_ORDER:
		var why: String = Game.raids.raid_blocker(men, obj)
		var b := _button(Raids.RAIDS[obj], func(): Game.raids.start_raid(obj, Game.selected_men()), why != "", row)
		b.tooltip_text = why if why != "" else Raids.WORK_NOTES[obj]
	var sap: float = Game.G.get("sap", 0.0)
	var out: Dictionary = Game.raids.lying_out()
	_para("The sap: %s. Lying out in front: %d wounded, %d dead." % [
		"%d%% of the way across no man's land" % roundi(sap * 100) if sap > 0 else "not begun", out.wounded.size(), out.dead.size()], false, true)
	for obj in Raids.WORK_ORDER:
		_para("%s — %s" % [Raids.RAIDS[obj], Raids.WORK_NOTES[obj]], false, true)


func _more_key(men: Array, t: int) -> String:
	var G := Game.G
	var parts: Array = [Game.combat.can_recall(), men.size()]
	if t >= 0 and t <= G.F:
		parts.append(roundi(G.trenches[t].cond))
		parts.append(Game.duties.holes_in(t).size())
	for s in men:
		parts.append(s.role)
	if G.reconPlan != null:
		parts.append(G.reconPlan.soldierId)
	return str(parts)


func _route_sound(i: int) -> bool:
	var routes: Dictionary = Game.G.links[i].routes
	return routes.top.hp >= 100 and routes.bottom.hp >= 100


func _route_hp(i: int) -> int:
	var routes: Dictionary = Game.G.links[i].routes
	return roundi(minf(routes.top.hp, routes.bottom.hp))


## The selection is fit riflemen of one friendly trench.
static func one_line_fit(men: Array) -> bool:
	var line: Array = men.filter(func(s): return Duties.on_duty(s))
	return not line.is_empty() and line.all(func(s): return s.t == line[0].t) and line[0].t <= Game.G.F


func _more_section(men: Array, t: int) -> void:
	var G := Game.G
	var D := Game.duties
	var R := Game.raids
	var row := _row()
	var line: Array = men.filter(func(s): return Duties.on_duty(s))
	var one_line := not line.is_empty() and line.all(func(s): return s.t == line[0].t)
	var front: bool = t == G.F
	if one_line_fit(men) and not Game.gun_crews.unmanned(men[0].t).is_empty():
		_button("Crew machine gun", func(): Game.gun_crews.crew_nearest(Game.selected_men().filter(func(s): return Duties.on_duty(s))), not G.running, row)
	if men.any(func(s): return s.role == "work" or s.role == "mg" or Duties.rest_role(s)):
		_button("Return to firing line", D.order_back_to_line, not G.running, row)
	if one_line:
		var T: Dictionary = G.trenches[t]
		var holes: int = D.holes_in(t).size()
		if T.cond < 100 or holes > 0:
			_button(("Repair trench · %d%% parapet" % roundi(T.cond)) + (" · %d shell hole%s" % [holes, "" if holes == 1 else "s"] if holes > 0 else ""), func(): D.order_selection_work("parapet"), not G.running, row)
		if t > 0 and not _route_sound(t - 1):
			_button("Repair rear connection · %d%% condition" % _route_hp(t - 1), func(): D.order_selection_work("linkRear"), not G.running, row)
		if t < G.F and not _route_sound(t):
			_button("Repair forward connection · %d%% condition" % _route_hp(t), func(): D.order_selection_work("linkFwd"), not G.running, row)
		var why_rest: String = D.rest_danger(line[0])
		var rest := _button("Rest", D.order_rest, why_rest != "", row)
		rest.tooltip_text = "Too dangerous to rest: " + why_rest if why_rest != "" else "Stand the men down to sleep, in the dugout if the trench has one."
		if front:
			var waiting: int = G.men.filter(func(s): return s.alive and s.side == 0 and s.role == "down" and s.get("rescuedBy") == null).size()
			if waiting:
				_button("Stretcher party · %d waiting" % waiting, D.order_stretcher, not G.running, row)
	if Game.combat.can_recall():
		_button("Recall assault", Game.combat.order_recall, not G.running, row)
	if front and Game.is_night() and G.F < 5:
		_button("Night raid", func(): _toggle("raid"), not G.running or R.raid_blocker(men) != "", row)
		_button("Night work", func(): _toggle("work"), not G.running or (R.raid_blocker(men, "wiring") != "" and R.raid_blocker(men, "listen") != ""), row)
	if men.size() == 1:
		var s: Dictionary = men[0]
		if G.reconPlan != null and G.reconPlan.soldierId == s.id:
			_button("Cancel recon", func(): R.cancel_recon(), false, row)
		elif s.role == "line" or Duties.rest_role(s):
			var why: String = R.recon_blocker(s)
			var b := _button("Send on recon", func(): recon_requested.emit(s.id), why != "", row)
			b.tooltip_text = why if why != "" else "A one-man night patrol: leaves after dark with 2 rations, due back at first light (06:00)."
	if t >= 0 and t <= G.F:
		_button("Trench works", func(): command_requested.emit("works"), false, row)
	_button("Company Journal", func(): journal_requested.emit(""), false, row)
	_button("Hide sight" if sight_shown else "Show sight", func():
		sight_shown = not sight_shown
		sight_toggled.emit(sight_shown)
		_key = ""
		refresh(), false, row)
	_para(SightOverlay.summary(), false, true)
	if front and not Game.is_night():
		_para("Night raids become available after dark.", false, true)


# ---------- battlefield objects (battlefieldObjectPanelMarkup) ----------

func _refresh_object() -> void:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	_note.visible = false
	_state.visible = false
	var key := ""
	match object:
		"cannon":
			_title.text = "Field artillery"
			_detail.text = "%d/%d shells · %s · Shell wagon %ds" % [side.shells, side.shellCapacity,
				"Reloading %ds" % ceili(side.gunReload) if side.gunReload > 0 else "Gun ready", ceili(Game.artillery.SHELL_INTERVAL - G.shellSupply)]
			key = str(["cannon", tab, aiming, Game.artillery.gun_blocker()])
		"hq":
			var incoming := Game.command.pending_deliveries()
			_title.text = "Officers’ tent"
			_detail.text = "%d expected deliver%s · %s" % [incoming.size(), "y" if incoming.size() == 1 else "ies",
				"Battalion order awaiting acknowledgement" if G.hqOrder != null else "Company reports and support"]
			var bo = Game.standing.order()
			key = str(["hq", tab, G.hqOrder != null, incoming.size(), G.running, G.reconPlan != null, roundi(Game.standing.value()), Game.comforts.scale(), roundi(G.sides[0].rations),
				[bo.status, bo.protested, bo.title, Game.standing.left_text(bo)] if bo != null else null])
		"hospital":
			var wounded: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.wounded)
			var in_care: int = wounded.filter(func(s): return s.role == "hospital").size()
			var carried: int = G.hospitalRuns.filter(func(r): return r.phase == "in").size()
			_title.text = "Field hospital"
			_detail.text = "%d wounded · %d assigned to hospital · %d incoming stretcher parties" % [wounded.size(), in_care, carried]
			key = str(["hospital", tab, wounded.map(func(s): return [s.id, s.role]), roundi(side.gasMasks),
				ceili(float(side.cool.get("maskService", 0.0))), side.ammo >= 2, G.running])
		_:
			if object.begins_with("stock:"):
				var t := int(object.get_slice(":", 1))
				var st := _stock(t)
				_title.text = "Ammunition · " + Game.tn(t).capitalize()
				_detail.text = "%d rounds · %d hand grenades in this stock" % [st.stored + st.carried + st.belts, st.grenades]
				key = str(["stock", t, st])
			if object.begins_with("mg:"):
				var t := int(object.get_slice(":", 1))
				var index := int(object.get_slice(":", 2))
				var gun = Game.combat.gun_state(t, index)
				if gun == null or t > G.F:
					close_panel()
					return
				var crew := Game.gun_crew(t, index)
				_title.text = "Machine gun %d · %s" % [index + 1, Game.tn(t).capitalize()]
				_detail.text = "DESTROYED · rebuild required" if gun.mgDestroyed else "%d/2 crew · %d/%d rounds · condition %d%% · %s" % [
					crew.size(), int(gun.mgAmmo), int(gun.get("mgCapacity", 120)), roundi(gun.get("mgCondition", 100.0)),
					"Out of action" if G.seconds < gun.get("mgJam", 0.0) else ("%ds reload" % ceili(gun.mgClock) if gun.get("mgClock", 0.0) > 0 else "Ready")]
				var relief = Game.gun_crews.relief_at(t, index)
				key = str(["mg", t, index, gun.mgDestroyed, crew.map(func(s): return [s.id, roundi(s.fat), roundi(Game.soldier_morale(s))]),
					G.running, G.selection, relief != null and relief.blocked, relief != null and relief.returning, relief != null])
			if object.begins_with("house:"):
				var i := int(object.get_slice(":", 1))
				var U := Game.ruins
				var house: Dictionary = U.houses()[i]
				if not Ruins.standing(house) or not U.between(i):
					close_panel()
					return
				var ours = U.ours()
				var here: bool = ours != null and ours.house == i
				_title.text = "Ruined " + String(Ruins.NAMES[house.kind])
				_detail.text = "%s · %s" % ["Its walls stand" if Ruins.state(house) == 0 else "Half fallen in",
					"an enemy marksman is in it" if U.known_enemy(i) != null else ({"in": "our man is in it", "out": "our men are on their way", "back": "our men are coming in"}[ours.phase] if here else "nobody seen in it")]
				key = str(["house", i, Ruins.state(house), here and ours.phase, U.known_enemy(i) != null, U.blocker(i), U.blocker(i, 2), G.selection])
			if object.begins_with("dugout:"):
				var t := int(object.get_slice(":", 1))
				_title.text = "Dugout · %s" % Game.tn(t).capitalize()
				_detail.text = "Low roof, damp boards and shared sleeping space."
				key = str(["dugout", t, _dugout_sleepers(t).map(func(s): return [s.id, Game.duties.rest_description(s), roundi(s.fat)]), G.running])
	if key == _key:
		return
	_key = key
	_clear()
	match object:
		"cannon":
			_cannon()
		"hq":
			_hq()
		"hospital":
			_hospital()
		_:
			if object.begins_with("mg:"):
				_gun_panel(int(object.get_slice(":", 1)), int(object.get_slice(":", 2)))
			elif object.begins_with("house:"):
				_house(int(object.get_slice(":", 1)))
			elif object.begins_with("dugout:"):
				_dugout(int(object.get_slice(":", 1)))
			elif object.begins_with("stock:"):
				_stock_panel(int(object.get_slice(":", 1)))


func _stock(t: int) -> Dictionary:
	var T: Dictionary = Game.G.trenches[t]
	var men := Game.in_t(t, 0)
	var carried := 0
	var carried_grenades := 0
	for s in men:
		carried += int(s.rounds)
		carried_grenades += int(s.get("grenades", 0))
	return {"stored": int(T.get("rifleStock", 0)), "carried": carried, "belts": int(T.get("mgAmmo", 0)),
		"grenades": int(T.get("grenadeStock", 0)), "carried_grenades": carried_grenades}


## A trench's ammunition stock, from its crates (the original's "stock" panel).
func _stock_panel(t: int) -> void:
	var st := _stock(t)
	_para("%d stored rifle rounds · %d carried rifle rounds · %d machine-gun rounds" % [st.stored, st.carried, st.belts], true)
	_para("%d stored hand grenades · %d carried grenades" % [st.grenades, st.carried_grenades], true)
	_para("Both crates share this stock. Riflemen at a safe stock receive one rifle round every two seconds and one grenade every nine seconds, up to two grenades. Men must be ordered back; no one moves for stores automatically.", false, true)
	_button("Company Journal", func(): journal_requested.emit(""), false, _row())


## One of our machine guns (the original's mg panel): man or stand down its
## crew, relieve tired gunners, or send for a rebuild.
func _gun_panel(t: int, index: int) -> void:
	var G := Game.G
	var GC := Game.gun_crews
	var gun = Game.combat.gun_state(t, index)
	var crew := Game.gun_crew(t, index)
	var relief = GC.relief_at(t, index)
	var waiting: bool = relief != null
	var row := _row()
	if gun.mgDestroyed:
		_button("Rebuild in Trench works", func(): command_requested.emit("works"), false, row)
	elif not crew.is_empty():
		_button("Unman machine gun", func(): GC.unman(t, index), not G.running or waiting, row)
	else:
		var fit := Game.selected_men().filter(func(s): return s.t == t and s.role == "line" and not s.wounded)
		var man := _button("Man machine gun", func(): GC.assign(t, index, Game.selected_men()), not G.running or waiting or fit.is_empty(), row)
		man.tooltip_text = "Assign the selected fit riflemen to man this gun." if not fit.is_empty() else "Select fit riflemen in this trench, then choose Man machine gun."
	var why: String = GC.rotate_blocker(t, index)
	if not gun.mgDestroyed:
		var rotate := _button("Rotate crew", func(): GC.rotate(t, index), not G.running or why != "" or waiting, row)
		rotate.tooltip_text = why
	if crew.is_empty() and not gun.mgDestroyed:
		_para("Select fit riflemen from this trench to assign a crew.")
	for s in crew:
		_para("%s: fatigue %d%% · morale %d%%" % [Game.combat.label(s), roundi(s.fat), roundi(Game.soldier_morale(s))], true)
	if relief != null:
		_para("Crew relief halted at a cut connection. Repair the route the party is using to resume." if relief.blocked else (
			"The exchange was interrupted; both soldiers are walking back to their starting places." if relief.returning else
			"Crew relief and the old gunner are walking to exchange billets."))
	elif not gun.mgDestroyed:
		_para(why if why != "" else "Fresh relief is available. Rotation exchanges the crew and sends tired gunners to rest.")
	_para("This gun fires automatically at visible threats when crewed, loaded and ready. Each burst uses five rounds. Fatigue and morale affect the crew’s reload speed. Guns cannot hit soldiers protected inside a trench.", false, true)


func _dugout_sleepers(t: int) -> Array:
	return Game.in_t(t, 0).filter(func(s): return s.get("rest") != null and s.rest.get("shelter", false))


## A ruined house between the lines (Ruins).
func _house(i: int) -> void:
	var U := Game.ruins
	var ours = U.ours()
	var row := _row()
	if ours != null and ours.house == i:
		_button("Call him in", U.recall, ours.phase == "back", row)
		if ours.phase == "in":
			_para("%s fires on their front line by day, and on anyone who comes over. The more he fires, the likelier they are to find him and shell the house." % Game.combat.label(Game.by_id(ours.ids[0])))
	else:
		var why: String = U.blocker(i)
		var one := _button("Send a marksman", func(): U.send(i), why != "", row)
		one.tooltip_text = why if why != "" else "The best shot of the front line goes, and stays until tomorrow night."
		var why_two: String = U.blocker(i, 2)
		var two := _button("Clear the house · 2 men", func(): U.send(i, true), why_two != "", row)
		two.tooltip_text = why_two if why_two != "" else "Two men go over with bombs, drive out whoever is in it and come back."
		if why != "":
			_para(why + ".")
	_para("Its walls hide men, and it is the best cover on the way across. Two or three shells bring it down.", false, true)


## The resting roster of a trench's dugout (mwDugoutPanel).
func _dugout(t: int) -> void:
	_para("Deeper rest reduces fatigue faster. Shelling, gas and alerts can still wake the men. Waking takes six seconds, followed by the walk back into the trench.")
	var men := _dugout_sleepers(t)
	if men.is_empty():
		_para("No soldiers are resting here. Off-duty riflemen use this shelter during lulls.")
		return
	for s in men:
		var id: int = s.id
		_button("%s · %s · fatigue %d%%" % [Game.combat.label(s), Game.duties.rest_description(s), roundi(s.fat)],
			func(): Game.set_selection([id]), false, _row())
	_button("Wake resting party", func():
		for s in _dugout_sleepers(t):
			Game.duties.wake(s, "an order")
		_key = "", not Game.G.running, _row())


func _cannon() -> void:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	var unavailable: bool = Game.artillery.gun_blocker() != ""
	_nav_button("Shell", func(): aim_requested.emit("he"), unavailable, aiming == "he")
	_nav_button("Gas", func(): aim_requested.emit("gas"), unavailable, aiming == "gas")
	_nav_button("Smoke", func(): aim_requested.emit("smoke"), unavailable, aiming == "smoke")
	_nav_button("Bombard", func(): aim_requested.emit("barrage"), Game.artillery.barrage_blocker() != "", aiming == "barrage")
	_nav_button("More", func(): _toggle("more"), false, tab == "more")
	if tab == "more":
		_para("Each shot uses one artillery shell. Shells arrive automatically, one every %ds, up to %d." % [roundi(Game.artillery.SHELL_INTERVAL), side.shellCapacity])
		_para("Choose a shell type, then click a target on the battlefield. Gas follows the wind shown by the flags. Smoke screens sight lines. Enemy casualties inside concealed trenches remain uncertain.")
		_button("Company Journal", func(): journal_requested.emit(""), false, _row())
	else:
		_para("Choose a shell type, then click its target. One shell per shot. Check the flags before firing gas. Bombard fires up to %d shells along the line either side of the mark (at least %d in hand); the gun then needs %ds." % [
			Artillery.BARRAGE_MAX, Artillery.BARRAGE_MIN, roundi(Artillery.BARRAGE_RELOAD)])


func _hq() -> void:
	var G := Game.G
	_nav_button("Support", func(): command_requested.emit("battalion"))
	_nav_button("Reports", func(): _toggle("reports"), false, tab == "reports")
	_nav_button("Recon away" if G.reconPlan != null else "Recon", func(): command_requested.emit("intel"))
	_nav_button("More", func(): _toggle("more"), false, tab == "more")
	if tab == "reports":
		var C := Game.comforts
		_para("Rations · %s · %.0f in store, %.1f days at this scale. %s" % [Comforts.SCALES[C.scale()].label, G.sides[0].rations,
			Game.command.ration_days(), Comforts.SCALES[C.scale()].note])
		var scale_row := _row()
		for key in Comforts.SCALE_ORDER:
			_button(("✓ " if C.scale() == key else "") + Comforts.SCALES[key].label, func(): C.set_scale(key), false, scale_row)
		var S := Game.standing
		_para("Standing with Battalion: %d / 100. At 0 you are relieved of command." % roundi(S.value()))
		var o = S.order()
		if o != null:
			_para("Battalion order · %s · due %s (%s left)" % [o.title, S.due_text(o), S.left_text(o)], true)
			_para("%s Met: standing +%d, %s. Failed: standing %d, rations cut%s." % [o.detail, roundi(o.gain), o.rewardText,
				roundi(o.loss), ", and the attack is ordered again" if o.type == "capture" and not o.renewed else ""])
			var row := _row()
			if o.status == "dispatched":
				_button("Acknowledge the order", Game.campaign.acknowledge_order, not G.running, row)
			if not o.protested:
				_button("Protest the order", func(): S.protest(), not G.running, row)
			else:
				_para("You have already protested this order.")
		else:
			_para("No battalion order in hand. The next dispatch will come up by runner.")
		for entry in G.feed:
			if String(entry.text).contains("Morning report:"):
				_para(entry.text)
				break
		var incoming := Game.command.pending_deliveries()
		if incoming.is_empty():
			_para("No support delivery is currently expected.")
		for e in incoming:
			var item: String = Game.command.supply_contents(e) if e.type == "ammunition" else "%d soldiers" % e.count
			_para("• %s · expected %s%s" % [item, Command.date_text(e.day), " · " + String(e.reason) if e.get("reason", "") != "" else ""])
		_rats()
		_hq_links()
	elif tab == "more":
		var row := _row()
		_button("Troop deployment", func(): command_requested.emit("company"), false, row)
		_button("Company Journal", func(): journal_requested.emit(""), false, row)
		_hq_links(row)
	else:
		_para("A new battalion order is waiting in Reports." if G.hqOrder != null else "Open Reports for morning updates and expected deliveries. Support submits requests to battalion.")


## Rats in the stores (company-events.js): hunt them or accept the losses.
func _rats() -> void:
	var C := Game.campaign
	if not C.rats_active():
		return
	var rats: Dictionary = Game.G.companyEvents.rats
	_para("Rats in the stores · %.1f rations spoiled and %d morale lost so far." % [rats.foodLost, roundi(rats.moraleLost)], true)
	var row := _row()
	var hunt := _button("Order a rat hunt · 2 munitions · 120 s", C.order_rat_hunt, C.rat_hunt_blocker() != "", row)
	hunt.tooltip_text = C.rat_hunt_blocker()
	var accept := _button("Accept the losses", C.accept_rats, rats.accepted, row)
	accept.tooltip_text = "Already accepted" if rats.accepted else "Company morale −1 now; losses continue."


func _hq_links(row: Container = null) -> void:
	if row == null:
		row = _row()
	_button("Company calendar", func(): command_requested.emit("stores"), false, row)
	if Game.G.tour != null:
		_button("Campaign dispatches", func(): journal_requested.emit("dispatches"), false, row)


func _hospital() -> void:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	_nav_button("Recovery", func(): _toggle(""), false, tab == "")
	_nav_button("Gas masks", func(): _toggle("masks"), false, tab == "masks")
	_nav_button("Journal", func(): journal_requested.emit(""))
	if tab == "masks":
		var rem: float = float(side.cool.get("maskService", 0.0))
		var unavailable: bool = not G.running or rem > 0.0 or side.gasMasks >= 100.0 or side.ammo < 2
		_para("Gas masks are %d%% serviceable. Servicing costs two work munitions and takes 90 simulation seconds." % roundi(side.gasMasks))
		var status_note := "Next service request in %ds." % ceili(rem) if rem > 0.0 \
			else ("Masks are fully serviced." if side.gasMasks >= 100.0 \
			else ("Two work munitions are required." if side.ammo < 2 \
			else "Replacement filters can also arrive with an officers’ supply request."))
		_para(status_note)
		var order := func():
			if Game.command.order_mask_service():
				close_panel()
		_button("Order mask service", order, unavailable, _row())
		return
	_rats()
	var wounded: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.wounded)
	if wounded.is_empty():
		_para("No wounded men are awaiting treatment.")
	for s in wounded:
		var note := "Awaiting a stretcher party on the battlefield" if s.role == "down" else ("Awaiting admission" if s.role == "hospital" else ("Making his own way back" if s.role == "retreat" else "Awaiting evacuation"))
		if s.get("evacWaiting", "") != "":
			note = s.evacWaiting
		if s.get("recoverAt") != null and s.role == "hospital":
			note = "Recovering · %ds remaining at current recovery rate" % ceili(maxf(0.0, s.recoverAt - G.adminSeconds))
		var r := UiTheme.rich("[b]%s[/b] · %s" % [Game.combat.label(s), note], 12, UiTheme.ORDERS_TEXT)
		_body.add_child(r)
	_para("Select front-line riflemen and open More to send a stretcher party for men lying out.", false, true)


# ---------- helpers ----------

func _show_note() -> void:
	var text := remarks.text() if remarks != null else ""
	_note.visible = text != ""
	if text != "":
		var parts := text.split("\n", true, 1)
		_note_who.text = parts[0]
		_note_line.text = parts[1] if parts.size() > 1 else ""


func _clear() -> void:
	for child in _nav.get_children() + _body.get_children():
		child.queue_free()
		child.get_parent().remove_child(child)
	_body.visible = tab != "" or object != ""


func _nav_button(text: String, action: Callable, disabled := false, active := false) -> Button:
	var b := UiTheme.make_button(text, "order_on" if active else "order", action)
	b.disabled = disabled
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nav.add_child(b)
	return b


func _row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	_body.add_child(row)
	return row


func _button(text: String, action: Callable, disabled: bool, row: Container) -> Button:
	var b := UiTheme.make_button(text, "order", action)
	b.disabled = disabled
	row.add_child(b)
	return b


func _para(text: String, strong := false, note := false) -> void:
	var label := UiTheme.text_label(text, 11 if note else 12, UiTheme.ORDERS_DETAIL if note else UiTheme.ORDERS_TEXT, UiTheme.bold() if strong else null)
	_body.add_child(label)
