class_name CommandPanel
extends Control
## Company Command (commandMenuMarkup in company-journal.js): a full-screen
## window with the command pages listed down the left (trench works R,
## deployment D, calendar C, reconnaissance) and the open page on the right.
## Battalion support talks open on the same window from the officers' tent.
##
## Buttons are rebuilt only when what they offer changes; figures that tick
## (rations, timers, progress) are refreshed in place, so clicks are never lost.

## The sidebar's pages, in the original's order (COMMAND_PAGES).
const TABS: Array[String] = ["works", "company", "stores", "intel"]
## label, note, key, kicker, title
const PAGES := {
	"works": ["Trench works", "Repairs and upgrades", "R", "FIELD ENGINEERS · COMPANY WORK ORDER", "TRENCH WORKS"],
	"company": ["Deployment", "Company formations", "D", "OFFICERS’ TENT · COMPANY POSTURE", "Troop deployment"],
	"stores": ["Calendar", "Deliveries and dates", "C", "CAMPAIGN DATE", ""],
	"intel": ["Reconnaissance", "Patrol orders", "", "PATROL ORDERS", "Reconnaissance"],
	"battalion": ["Battalion support", "Requests to battalion", "", "OFFICERS’ TENT · BATTALION", "Battalion support"],
}
const BG := Color(36 / 255.0, 35 / 255.0, 27 / 255.0, 0.96)
const CONTENT := Color("#24271e")
const CONTENT_BORDER := Color("#7a7151")
const TEXT := Color("#ede5cf")
const SOFT := Color("#ddd5bf")
const DIM := Color("#bcb6a2")
const GOLDEN := Color("#cbb979")
const TITLE := Color("#f0e7d1")
const SECTION := Color("#292b22")
const SECTION_BORDER := Color("#5e5a42")

var tab := "works"
var work_trench := 0
var _body: VBoxContainer
var _scroll: ScrollContainer
var _nav := {}
var _clock_label: Label
var _live: Array = []
var _key := ""
var _clock := 0.0
## The soldier picked on the recon roster (the original's G.ui.reconSoldier).
var recon_soldier := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = BG
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 38)
	margin.add_theme_constant_override("margin_bottom", 38)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	margin.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	_clock_label = _spaced("", 11, Color("#d3bd86"), UiTheme.bold(), 1.5)
	titles.add_child(_clock_label)
	titles.add_child(UiTheme.text_label("Company Command", 40, Color("#f4e8c5"), UiTheme.heading_font()))
	var close := Button.new()
	close.custom_minimum_size = Vector2(159, 36)
	close.size_flags_vertical = Control.SIZE_SHRINK_END
	UiTheme._states(close, UiTheme.box(Color("#393d2b"), Color("#777650"), 3, 10, 8), UiTheme.box(Color("#46492f"), Color("#8e895f"), 3, 10, 8), TEXT, 12, UiTheme.body())
	close.pressed.connect(func(): visible = false)
	head.add_child(close)
	var inside := HBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.anchor_right = 1
	inside.anchor_bottom = 1
	inside.offset_left = 10
	inside.offset_right = -8
	inside.add_theme_constant_override("separation", 8)
	close.add_child(inside)
	var words := UiTheme.text_label("Return to battlefield", 12, TEXT)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	inside.add_child(words)
	inside.add_child(_kbd("Esc"))
	var line := ColorRect.new()
	line.color = Color("#847959")
	line.custom_minimum_size = Vector2(0, 1)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	box.add_child(gap)
	box.add_child(line)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 18)
	box.add_child(gap2)

	var layout := HBoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 18)
	box.add_child(layout)
	var nav := GridContainer.new()
	nav.columns = 2
	nav.custom_minimum_size = Vector2(345, 0)
	nav.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	nav.add_theme_constant_override("h_separation", 9)
	nav.add_theme_constant_override("v_separation", 9)
	layout.add_child(nav)
	for key in TABS:
		nav.add_child(_nav_button(key))
	var content := PanelContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_stylebox_override("panel", UiTheme.box(CONTENT, CONTENT_BORDER, 3, 0, 0))
	layout.add_child(content)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 28)
	_scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	pad.add_child(_body)


func _spaced(text: String, size: int, colour: Color, f: Font, spacing: float) -> Label:
	var label := UiTheme.text_label(text, size, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = roundi(spacing)
	label.add_theme_font_override("font", v)
	return label


func _kbd(key: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0, 0, 0, 0), Color(165 / 255.0, 154 / 255.0, 112 / 255.0, 0.42), 2, 4, 1))
	var label := UiTheme.text_label(key, 10, Color.WHITE, UiTheme.bold())
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(label)
	return p


func _nav_button(key: String) -> Button:
	var page: Array = PAGES[key]
	var b := Button.new()
	b.custom_minimum_size = Vector2(166, 64)
	b.pressed.connect(func(): open(key))
	var inside := VBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.anchor_right = 1
	inside.anchor_bottom = 1
	inside.offset_left = 11
	inside.offset_top = 12
	inside.offset_right = -8
	inside.add_theme_constant_override("separation", 6)
	b.add_child(inside)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(top)
	var name := UiTheme.text_label(page[0], 13, Color("#f0e5c7"), UiTheme.bold())
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name)
	var note := UiTheme.text_label(page[1], 11, Color("#d0c6a8"))
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(note)
	if page[2] != "":
		bottom.add_child(_kbd(page[2]))
	inside.add_child(bottom)
	_nav[key] = b
	return b


func _style_nav() -> void:
	for key in _nav:
		var current: bool = key == tab
		var normal := UiTheme.box(Color("#51543b") if current else Color("#313326"), Color("#ccb67e") if current else Color("#635d43"), 3, 8, 8)
		if current:
			normal.border_width_left = 3
			normal.border_color = Color("#e1ca92")
		var hover := normal.duplicate()
		hover.bg_color = Color("#51543b") if current else Color("#3b3d2d")
		UiTheme._states(_nav[key], normal, hover, TEXT, 13, UiTheme.bold())


## Shows a page of Company Command.
func open(page: String) -> void:
	if not PAGES.has(page):
		page = "works"
	if page != tab:
		_scroll.scroll_vertical = 0
		if page == "stores" and not Game.G.is_empty():
			Game.G.ui["calendarShift"] = 0
	tab = page
	visible = true
	_key = ""
	_style_nav()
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
	var G := Game.G
	var minute := int(G.dayMinute)
	_clock_label.text = "DAY %d · %02d:%02d · %s" % [G.dayCount, minute / 60, minute % 60, "LINE LIVE" if G.running else "PAUSED"]
	work_trench = clampi(work_trench, 0, maxi(0, G.F))
	var key: String = tab + "|" + str(call("_key_" + tab))
	if key != _key:
		_key = key
		for child in _body.get_children():
			_body.remove_child(child)
			child.queue_free()
		_live.clear()
		_page_heading()
		call("_build_" + tab)
		for entry in _live:
			entry[0].text = entry[1].call()
		UiTheme.settle(self)
	for entry in _live:
		entry[0].text = entry[1].call()


func _page_heading() -> void:
	var page: Array = PAGES[tab]
	_body.add_child(_spaced(page[3], 10, GOLDEN, UiTheme.bold(), 2))
	var title: String = page[4]
	if tab == "stores":
		title = "DAY %d · %s" % [Game.G.dayCount, _long_date(Game.G.dayCount)]
	_body.add_child(UiTheme.text_label(title, 26, TITLE, UiTheme.heading_font()))
	var line := ColorRect.new()
	line.color = Color("#555443")
	line.custom_minimum_size = Vector2(0, 1)
	_body.add_child(line)


static func _long_date(day: int) -> String:
	var parts := Command.date_text(day).split(" ")
	var months := {"May": "May", "Jun": "June", "Jul": "July", "Aug": "August"}
	return "%s, %s %s 1916" % [parts[0], parts[1], months.get(parts[2], parts[2])]


# ---------- building blocks ----------

func _heading(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	_body.add_child(gap)
	_body.add_child(UiTheme.text_label(text, 15, TITLE, UiTheme.bold()))


## A label whose text is recomputed four times a second.
func _live_label(text: Callable, muted := true) -> Label:
	var label := _para("", not muted)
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
	if parent == null:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func():
		action.call()
		_key = ""
		_refresh())
	(parent if parent != null else _body).add_child(b)
	return b


## A choice among several (a trench, a posture): the current one is lit.
func _choice(text: String, on: bool, action: Callable, tooltip: String, parent: Control) -> Button:
	var b := _button(text, action, "", tooltip, parent)
	UiTheme.style(b, "order_on" if on else "order")
	return b


func _row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	_body.add_child(row)
	return row


static func _line_name(t: int) -> String:
	return Game.tn(t)


# ---------- the calendar: weekly orders and the month ----------

func _section(parent: Control = null) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(SECTION, SECTION_BORDER, 6, 12, 12))
	(parent if parent != null else _body).add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	return box


## The week's battalion objectives (weeklyOrdersMarkup).
func _weekly_orders() -> void:
	var G := Game.G
	var w = G.week
	if w == null:
		return
	var monday: int = G.dayCount - (Command.weekday(G.dayCount) + 6) % 7
	var box := _section()
	var head := HBoxContainer.new()
	box.add_child(head)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(left)
	left.add_child(_spaced("BATTALION ORDERS · UNTIL THE RELIEF AFTER" if Game.billets.rotates() else "BATTALION ORDERS · WEEK OF", 10, GOLDEN, UiTheme.bold(), 2))
	left.add_child(UiTheme.text_label(PaperSheet.long_date(Game.billets.relief_day() if Game.billets.rotates() else monday), 15, TITLE, UiTheme.bold()))
	var note := UiTheme.text_label("New orders each time in the line" if Game.billets.rotates() else "New orders every Monday", 10, Color("#d5c58f"))
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for o in w.objectives:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(240, 0)
		p.add_theme_stylebox_override("panel", UiTheme.box(Color("#20221c"), Color("#494b3c"), 5, 9, 9))
		grid.add_child(p)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 6)
		p.add_child(card)
		var top := HBoxContainer.new()
		card.add_child(top)
		var name := UiTheme.text_label(o.title, 12, TITLE, UiTheme.heading_font())
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		var state := "REWARDED" if o.status == "complete" else ("MISSED" if o.status == "failed" else "IN PROGRESS")
		var tag := UiTheme.text_label(state, 9, Color("#e4d69e"), UiTheme.bold())
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(tag)
		card.add_child(UiTheme.text_label(o.detail, 10, DIM))
		card.add_child(UiTheme.text_label(Game.campaign.objective_progress(o), 10, Color("#e4d69e"), UiTheme.bold()))
		var line := ColorRect.new()
		line.color = Color("#3b3d32")
		line.custom_minimum_size = Vector2(0, 1)
		card.add_child(line)
		var reward := HBoxContainer.new()
		card.add_child(reward)
		var small := _spaced("REWARD", 8, DIM, UiTheme.body(), 1)
		small.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward.add_child(small)
		var what := UiTheme.text_label(o.rewardText, 9, Color("#b9d08a"), UiTheme.bold())
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward.add_child(what)


## The month grid (campaign calendar): full month with previous/next month paging.
func _month() -> void:
	var G := Game.G
	var shift: int = int(G.ui.get("calendarShift", 0))
	var today_ymd := Command.ymd_from_day(G.dayCount)
	var total_m: int = int(today_ymd.year) * 12 + int(today_ymd.month) + shift
	var view_year: int = floori(total_m / 12.0)
	var view_month: int = posmod(total_m, 12)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	_body.add_child(nav)
	var prev_btn := _button("←", func(): G.ui["calendarShift"] = shift - 1, "", "Previous month", nav)
	prev_btn.custom_minimum_size = Vector2(42, 0)
	prev_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var month_label := UiTheme.text_label("%s %d" % [Command.FULL_MONTHS[view_month], view_year], 16, Color("#e0c77d"), UiTheme.bold())
	month_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	month_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(month_label)
	var next_btn := _button("→", func(): G.ui["calendarShift"] = shift + 1, "", "Next month", nav)
	next_btn.custom_minimum_size = Vector2(42, 0)
	next_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_body.add_child(grid)
	for name in ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]:
		var label := _spaced(name, 10, Color("#bcb39b"), UiTheme.bold(), 1)
		label.custom_minimum_size = Vector2(0, 24)
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		grid.add_child(label)
	var forecasts := {}
	for f in Game.raids.forecasts():
		forecasts[f.day] = f
	var first_day := Command.day_from_ymd(view_year, view_month, 1)
	var start: int = first_day - (Command.weekday(first_day) + 6) % 7
	for day in range(start, start + 42):
		var ymd := Command.ymd_from_day(day)
		var in_month: bool = ymd.month == view_month and ymd.year == view_year
		var today: bool = day == G.dayCount
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size = Vector2(0, 98)
		var b := UiTheme.box(Color("#51492d") if today else Color("#303329"), Color("#e1c66f") if today else Color("#45483a"), 4, 8, 8)
		if today:
			b.set_border_width_all(2)
		p.add_theme_stylebox_override("panel", b)
		if not in_month:
			p.modulate = Color(1, 1, 1, 0.45)
		grid.add_child(p)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		p.add_child(cell)
		var top := HBoxContainer.new()
		cell.add_child(top)
		var date := UiTheme.text_label(str(ymd.day), 14, TITLE, UiTheme.bold())
		date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(date)
		if today:
			top.add_child(_spaced("TODAY", 8, Color("#f2d77d"), UiTheme.bold(), 1))
		if day >= 1:
			cell.add_child(_spaced("DAY %d" % day, 9, Color("#b1aa92"), UiTheme.body(), 0))
			if Game.billets.rotates() and not Billets.in_line(day) and day < Billets.tour_end() + 1:
				cell.add_child(UiTheme.text_label("At rest", 9, Color("#c5c9b1"), UiTheme.italic()))
		for e in G.calendarEvents:
			if e.day == day and e.status != "cancelled" and _event_known(e):
				cell.add_child(_event_chip(e))
		if forecasts.has(day):
			var f: Label = UiTheme.text_label("%s · %s" % [forecasts[day].text, forecasts[day].confidence.to_lower()], 8, Color("#c5c9b1"), UiTheme.italic())
			cell.add_child(f)


## An enemy offensive shows on the calendar only once it has been spotted.
func _event_known(e: Dictionary) -> bool:
	if e.type != "companyOperation":
		return true
	var op = Game.campaign.operation_of(e.get("companyOperationId", ""))
	return op == null or Game.campaign.operation_known(op)


func _event_chip(e: Dictionary) -> PanelContainer:
	var text := ""
	var colours := [Color("#425044"), Color("#d6e3bd")]
	match e.type:
		"arrival", "reinforcements":
			text = "Expected: %d soldiers" % int(e.get("count", 0))
		"ammunition":
			text = "Supply wagon"
		"relief":
			text = "Relieved in the night"
		"intoLine":
			text = "Back into the line"
		"patrolDue":
			text = "Patrol report due"
		"orderDue":
			text = "Order due: " + String(e.get("title", ""))
			colours = [Color("#5a3a30"), Color("#f2c2a8")]
		"tourEntry", "assaultOrder":
			text = String(e.get("title", ""))
		"companyOperation":
			text = ("Friendly" if e.get("kind", "") == "friendly" else "Enemy") + " regional offensive"
			colours = [Color("#5c4430"), Color("#f0cb8a")]
		_:
			text = String(e.type).capitalize()
	if e.status == "arrived" or e.status == "complete":
		text += " · done"
	elif e.status == "failed":
		text += " · failed"
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(colours[0], colours[0], 3, 3, 2))
	p.add_child(UiTheme.text_label(text, 8, colours[1]))
	return p


# ---------- stores ----------

func _key_stores() -> String:
	var G := Game.G
	return str([int(G.ui.get("calendarShift", 0)), G.dayCount, G.calendarEvents.size(),
		G.week.objectives.map(func(o): return [o.status, Game.campaign.objective_progress(o)]) if G.week != null else []])


func _build_stores() -> void:
	var C := Game.command
	_weekly_orders()
	_month()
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
	_live_label(func(): return "Today is %s, day %d. Wagons arrive at dawn; request food, stores and men through Support at the officers' tent." % [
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
	_body.add_child(_para("Pick one of your trenches. Work takes time, spends stores, and takes the working party out of the firing line.", true))
	var picker := _row()
	for t in range(G.F + 1):
		_choice(_line_name(t), t == work_trench, func(): work_trench = t, "", picker)
	_live_label(func():
		var T: Dictionary = Game.G.trenches[work_trench]
		return "Parapet %d%% · shell holes %d · level %d · wire %d%% · water %d%%\nDugout %s · drainage %s · observation post %s · machine guns %d" % [
			roundi(T.cond), D.holes_in(work_trench).size(), T.upgrade, roundi(T.wire), roundi(T.water), "yes" if T.dugout else "no",
			"yes" if T.drain else "no", "yes" if T.op else "no", D.gun_count(work_trench)], false)
	_live_label(func():
		var p = Game.G.trenches[work_trench].project
		if p == null:
			return "No works underway here."
		var progress := D.project_progress(work_trench)
		return "Underway: %s · %s" % [Duties.WORKS[p.type].name, "broken off at %d%% while the men defend" % roundi(progress * 100) if p.has("held") else "party walking to the site" if progress < 0 else "%d%%" % roundi(progress * 100)])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	for type in Duties.WORK_ORDER:
		var W: Dictionary = Game.duties.work(type)
		var card := _section(grid)
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.get_parent().custom_minimum_size = Vector2(300, 0)
		card.add_child(UiTheme.text_label(W.name, 15, TITLE, UiTheme.bold()))
		card.add_child(UiTheme.text_label(W.note, 11, DIM))
		card.add_child(UiTheme.text_label("%d fit soldiers · %ds · %d work munitions%s" % [W.men, W.dur, W.ammo, " · %.1f rations" % W.rations if W.rations else ""], 11, Color("#d5c58f"), UiTheme.italic()))
		var block := D.work_block(type, work_trench)
		var order := _button(block if block != "" else "Order work", func(): D.start_trench_work(type, work_trench), block, "", card)
		order.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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
	var C := Game.command
	var parts: Array = [G.F, G.deploymentStrategy, G.deploymentAuto, C.surplus_men().size(), C.deployment_targets(),
		C.deployment_shares().map(func(x): return roundi(x)), C.deployment_advice()]
	for t in G.F + 1:
		parts.append(_deployment_line_text(t))
	for t in range(G.F):
		var plan := D.rotation_plan(t + 1, t)
		parts.append("%d:%s" % [plan.pairs.size(), plan.reason])
	return str(parts)


func _build_company() -> void:
	var C := Game.command
	var D := Game.duties
	var G := Game.G
	var total := C.deployment_population()
	_body.add_child(_big_para("Selecting a formation automatically issues the moves needed to approach its percentages of the %d soldiers currently in friendly trenches. Sleeping riflemen wake before joining the formation. Only available fit soldiers move; they travel one communication trench at a time. No formation is universally correct." % total))
	_heading("Formation")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_body.add_child(grid)
	for key in Command.POSTURE_ORDER:
		_posture_card(key, grid)
	_heading("Trenches")
	var targets := C.deployment_targets()
	var shares := C.deployment_shares()
	for t in range(G.F, -1, -1):
		_deployment_line(t, shares[t], targets[t])
	var over: int = total - (G.F + 1) * Config.CAP
	if over > 0:
		_body.add_child(_big_para("Company strength exceeds total trench capacity by %d." % over))
	var advice := _section()
	advice.add_child(UiTheme.text_label("Automatic deployment" if G.deploymentAuto else "Deployment status", 16, TITLE, UiTheme.bold()))
	advice.add_child(_big_para(C.deployment_advice(), true))
	_body.add_child(_para("Shares are percentages of deployed company strength. Wounded, exhausted and assigned soldiers count toward the total but are not moved."))
	if G.F >= 1:
		_heading("Rotation")
		for t in range(G.F):
			var plan := D.rotation_plan(t + 1, t)
			_button("Relieve the %s from the %s · %d %s" % [Game.tn(t + 1), Game.tn(t), plan.pairs.size(), "pair" if plan.pairs.size() == 1 else "pairs"],
				func(): D.order_relief(t + 1, t), "" if plan.wait else plan.reason,
				"Tired men walk back; fresh men with morale of 40 and fatigue under 70 take their places." + (" It will wait: %s." % plan.reason if plan.wait else ""))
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
			elif r.phase == "fetch":
				state = "a stretcher bearer is on his way to him"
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
		if C.surplus_attack_available():
			_button("Launch a full assault on the %s with all %d" % [Game.tn(G.F + 1), waiting], C.surplus_attack,
				"" if C.can_commit_surplus() else "Available when the line is live, consolidated, and no other attack is underway.",
				"Commit every waiting man. The order forms at your forward trench.")


# ---------- intelligence ----------

func _big_para(text: String, bright := false) -> Label:
	var label := UiTheme.text_label(text, 16, SOFT if bright else DIM)
	label.add_theme_constant_override("line_spacing", 4)
	return label


## A formation as a card: its name and what it trades away.
func _posture_card(key: String, parent: Control) -> void:
	var G := Game.G
	var on: bool = key == G.deploymentStrategy
	var card := Button.new()
	card.custom_minimum_size = Vector2(300, 92)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style(card, "order_on" if on else "order")
	card.pressed.connect(func():
		Game.command.set_posture(key)
		_key = ""
		_refresh())
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	var title := UiTheme.text_label(("✓ " if on else "") + Command.POSTURES[key].title, 17, TITLE, UiTheme.bold())
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)
	var trade := UiTheme.text_label(Command.POSTURES[key].trade, 14, SOFT)
	trade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(trade)
	parent.add_child(card)


func _deployment_line_text(t: int) -> String:
	var C := Game.command
	var men := Game.in_t(t, 0)
	var total := C.deployment_population()
	var present := men.size()
	var route: String = "front line" if t == Game.G.F else "route to the %s %s" % [Game.tn(t + 1), Game.link_state(t)]
	return "Present %d (%d%%) · %d fit available · %d wounded · %d exhausted · %d assigned · %d resting · %d/%d capacity · %s" % [
		present, roundi(present * 100.0 / total) if total > 0 else 0, C.deployment_ready(t).size(),
		men.filter(func(s): return s.wounded).size(),
		men.filter(func(s): return s.role == "line" and not s.wounded and s.fat >= 70).size(),
		men.filter(func(s): return s.role in ["mg", "work"]).size(),
		men.filter(func(s): return Duties.rest_role(s)).size(),
		present, Config.CAP, route]


## One trench: who is there, and its share and target in men.
func _deployment_line(t: int, share: float, target: int) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(SECTION, SECTION_BORDER, 6, 14, 10))
	_body.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	p.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(UiTheme.text_label(Game.tn(t).capitalize(), 17, TITLE, UiTheme.bold()))
	left.add_child(UiTheme.text_label(_deployment_line_text(t), 14, SOFT))
	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	var custom: bool = Game.G.deploymentStrategy == "custom"
	if custom:
		var less := Button.new()
		less.text = "−"
		less.tooltip_text = "Reduce the %s share by five points" % Game.tn(t)
		less.custom_minimum_size = Vector2(38, 38)
		less.pressed.connect(func():
			Game.command.adjust_custom_share(t, -5.0)
			_key = ""
			_refresh())
		right.add_child(less)
	var figure := VBoxContainer.new()
	figure.custom_minimum_size = Vector2(96, 0)
	figure.alignment = BoxContainer.ALIGNMENT_CENTER
	var pct := UiTheme.text_label("%d%%" % roundi(share), 22, GOLDEN, UiTheme.heading_font(), false)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	figure.add_child(pct)
	var aim := UiTheme.text_label("target %d %s" % [target, "man" if target == 1 else "men"], 13, DIM, null, false)
	aim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	figure.add_child(aim)
	right.add_child(figure)
	if custom:
		var more := Button.new()
		more.text = "+"
		more.tooltip_text = "Increase the %s share by five points" % Game.tn(t)
		more.custom_minimum_size = Vector2(38, 38)
		more.pressed.connect(func():
			Game.command.adjust_custom_share(t, 5.0)
			_key = ""
			_refresh())
		right.add_child(more)


func _key_intel() -> String:
	var G := Game.G
	var k: Dictionary = G.captainKnowledge
	return "%d|%d|%d|%d|%d|%d|%s|%s" % [G.dayCount, k.reports.size(), k.notes.size(), G.raidRecords.size(),
		G.raidRecords.filter(func(r): return r.finished).size(),
		G.nightWatch.records.filter(func(r): return r.visible).size(), G.reconPlan != null, G.reconMission != null] + str([recon_soldier, G.running, Game.raids.recon_candidates().map(func(s): return [s.id, s.t, Duties.rest_role(s)]),
		G.reconPlan.status if G.reconPlan != null else "", G.dayMinute >= 1140 or G.dayMinute < 300])


func _build_intel() -> void:
	var G := Game.G
	var R := Game.raids
	_body.add_child(_para("Choose one fit rifleman to cross no man's land after dark. He reports at first light; the reports are estimates and he may not return."))
	_heading("Tonight's patrol")
	_live_label(func():
		var p = Game.G.reconPlan
		var m = Game.G.reconMission
		if m != null:
			return "%s is out on patrol, due back %s at first light (06:00)." % [m.soldierName, Command.date_text(m.returnDay)]
		if p != null:
			return "%s is detailed for tonight's patrol. %s" % [p.soldierName, p.status]
		var aim := "Artillery aim is improved by fresh scouting for %ds." % ceili(Game.G.intel - Game.G.seconds) if Game.G.intel > Game.G.seconds else ""
		return ("No patrol assigned. " + aim).strip_edges())
	if G.reconPlan != null:
		_recon_plan_card()
	elif G.reconMission == null:
		_recon_setup()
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


## Two-column preview rows of the recon order (recon-preview).
func _preview(rows: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	for r in rows:
		var k := _para(r[0], true)
		k.custom_minimum_size = Vector2(150, 0)
		k.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		grid.add_child(k)
		var v := _para(r[1])
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(v)
	_body.add_child(grid)


## Ports reconSetupOverlay(): pick the soldier, read the order, confirm it.
func _recon_setup() -> void:
	var G := Game.G
	var R := Game.raids
	_heading("Assign reconnaissance")
	_body.add_child(_para("Write the order at any hour. The soldier stays on duty until the night watch; attacks postpone departure."))
	var men: Array = R.recon_candidates()
	var scout = Game.by_id(recon_soldier) if recon_soldier else null
	if scout == null or not R.recon_fit(scout):
		scout = R.best_scout()
		recon_soldier = scout.id if scout != null else 0
	var roster := HFlowContainer.new()
	roster.add_theme_constant_override("h_separation", 6)
	roster.add_theme_constant_override("v_separation", 6)
	_body.add_child(roster)
	for s in men:
		var id: int = s.id
		var b := _button("%s · %s%s" % [Game.combat.label(s), Game.tn(s.t), " · " + Game.duties.rest_description(s) if Duties.rest_role(s) else ""],
			func():
				recon_soldier = id
				_key = ""
				_refresh(), "", "", roster)
		if scout != null and id == scout.id:
			b.add_theme_color_override("font_color", Color("#f2e3b3"))
			b.text = "● " + b.text
	var ready: bool = R.night_watch_ready()
	var cover = R.recon_cover(scout)
	_preview([
		["Assigned", Game.combat.label(scout) if scout != null else "Select a soldier"],
		["Planned departure", "%s · %s" % [Command.date_text(R.watch_day()), "this night watch" if ready else "after 19:00"]],
		["Expected return", "%s · first light, 06:00, subject to departure" % Command.date_text(R.recon_due_day())],
		["Cost", "Two rations on departure · no ammunition"],
		["Relief", ("%s from the %s walks forward; the scout exchanges billets before leaving." % [Game.combat.label(cover), Game.tn(cover.t)] \
			if cover != null else "No fit relief ready. The patrol will wait for cover and a usable route.") \
			if scout != null and scout.t == G.F else "Scout is behind the front; no front-line relief required."],
	])
	_body.add_child(_para("A fit rear rifleman can fill the freed support billet after departure. All relief uses the communication trenches, including damaged-route travel delays. No one is moved during daylight for this order."))
	_body.add_child(_para("10% complete intelligence · 30% one report missing · 40% two reports missing · 20% killed or captured. Reports remain uncertain.", true))
	var why: String = R.recon_blocker(scout) if scout != null else "Select a fit soldier"
	_button(why if why != "" else "Assign night patrol", func(): R.plan_recon(Game.by_id(recon_soldier)), why)


## Ports mwReconPlanMarkup(): the patrol that is ordered and waiting.
func _recon_plan_card() -> void:
	var G := Game.G
	var R := Game.raids
	var p: Dictionary = G.reconPlan
	var scout = Game.by_id(p.soldierId)
	var cover = Game.by_id(p.coverId) if p.get("coverId") != null else R.recon_cover(scout)
	_heading("Reconnaissance assigned")
	_body.add_child(_para("%s remains with the company until departure." % p.soldierName, true))
	_preview([
		["Departure", "%s · %s" % [Command.date_text(R.watch_day()), "night watch, once preparations are complete" if R.night_watch_ready() else "after 19:00"]],
		["Expected return", "%s · first light, 06:00, if dispatched this watch" % Command.date_text(R.recon_due_day())],
		["Provisions", "2 rations issued only on actual departure"],
		["Front-line cover", p.coverName + " is in position" if p.covered else ("%s from the %s" % [Game.combat.label(cover), Game.tn(cover.t)] if cover != null \
			else ("Waiting for an available support rifleman" if scout != null and scout.t == G.F else "Not required; scout is behind the front"))],
	])
	_body.add_child(_para(p.status, true))
	_body.add_child(_para("Attacks take priority. If relief cannot arrive by a usable route, the scout stays with the company. A rear rifleman fills the freed support billet after departure when available; the last rear watchman is retained."))
	_button("Cancel planned patrol", func(): R.cancel_recon())


func _para(text: String, bright := false) -> Label:
	var label := UiTheme.text_label(text, 14, SOFT if bright else DIM)
	label.add_theme_constant_override("line_spacing", 3)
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
		var name := _para(field[1])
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
