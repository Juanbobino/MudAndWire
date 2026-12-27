class_name JournalPanel
extends PaperSheet
## The company journal, laid out as the original's newsprint return
## (companyMarkup in field-book.js, companyOverviewMarkup in company-journal.js):
## the captain's overview with its status cards, the friendly sector returns,
## expected arrivals, company casualties and the folded reports and
## correspondence. The morale and rations guides (journal-guides.js) and the
## scripted tour's dispatches and conversations open on the same paper.
## The battlefield clock is held while it is open.

signal settings_requested
signal tutorial_requested
## The officers' tent ("hq") or the hospital, opened in the orders panel.
signal object_requested(kind: String)
signal command_requested(page: String)
## Select a trench's riflemen and open their orders.
signal sector_requested(t: int)

## The journal's paper (styles/25-journal-newsprint.css).
const J_PAPER := Color("#e4d1a3")
const J_BORDER := Color("#b29a6c")
const J_INK := Color("#30271c")
const J_MUTED := Color("#655239")
const J_RULE := Color("#8a704b")
const J_FAINT := Color(156 / 255.0, 131 / 255.0, 92 / 255.0, 0.44)
const J_LINK := Color("#483620")
const FLAGS := {
	"healthy": [Color("#36592c"), Color("#dce5cb"), "✓"],
	"warning": [Color("#785005"), Color("#f5e4b0"), "△"],
	"urgent": [Color("#8a2d22"), Color("#f3d3c7"), "!"],
}

## "journal", "guides" or "dispatches".
var tab := "journal"
## The captain's reference shown on the guides page: "morale" or "rations".
var guide := "morale"
## The conversation shown on the dispatches page, or "".
var scene_id := ""
var _body: VBoxContainer
var _live: Array = []
var _key := ""
var _clock := 0.0
var _folds := {}
var _close: Button


func _init() -> void:
	super(1160.0, 40.0)
	var b := UiTheme.box(J_PAPER, J_BORDER, 3, 40, 20)
	b.content_margin_bottom = 38
	b.shadow_color = Color(0, 0, 0, 0.5)
	b.shadow_size = 18
	paper.add_theme_stylebox_override("panel", b)
	_body = body
	_body.add_theme_constant_override("separation", 10)
	_close = Button.new()
	_close.text = "Close · Tab"
	UiTheme._states(_close, UiTheme.box(Color("#54432d"), Color("#806b48"), 1, 9, 5), UiTheme.box(Color("#6a5638"), Color("#806b48"), 1, 9, 5), Color("#fff5dd"), 11, UiTheme.label_font())
	_close.pressed.connect(func(): visible = false)
	add_child(_close)


func _ready() -> void:
	visibility_changed.connect(func(): Game.held = visible and not Game.G.is_empty() and Game.G.result == "")


func open(page: String = "") -> void:
	if page in ["", "orders", "reports", "roll", "game", "journal"]:
		page = "journal"
	if page == "dispatches" and (Game.G.is_empty() or Game.G.tour == null):
		page = "journal"
	if page == "dispatches":
		Game.G.tour.briefingUnread = false
	if page != tab:
		scene_id = "" if page != "dispatches" else scene_id
	tab = page
	visible = true
	_key = ""
	_refresh(true)


## Opens one company conversation.
func open_scene(id: String) -> void:
	scene_id = id
	open("dispatches")


func _process(delta: float) -> void:
	if not visible or Game.G.is_empty():
		return
	_place_close()
	_clock -= delta
	if _clock > 0:
		return
	_clock = 0.25
	_refresh()


func _refresh(reset := false) -> void:
	var key: String = tab + "|" + str(call("_key_" + tab))
	if key != _key:
		_key = key
		clear(reset)
		_live.clear()
		call("_build_" + tab)
		for entry in _live:
			entry[0].text = entry[1].call()
		UiTheme.settle(self)
		_place_close()
	for entry in _live:
		entry[0].text = entry[1].call()


func _place_close() -> void:
	_close.position = paper.global_position - global_position + Vector2(paper.size.x - _close.size.x - 40, 21)


# ---------- building blocks on the journal's paper ----------

func _text(text: String, size := 14, colour := J_INK, f: Font = null) -> Label:
	var label := UiTheme.text_label(text, size, colour, f)
	label.add_theme_constant_override("line_spacing", 3)
	return label


func _heading(text: String, parent: Control = null) -> Label:
	var label := _text(text, 22, J_INK, UiTheme.bold())
	(parent if parent != null else _body).add_child(label)
	return label


func _para(text: String, bright := false) -> Label:
	return _text(text, 14, J_INK, UiTheme.bold() if bright else null)


func _muted(text: String, size := 14, italic := false) -> Label:
	return _text(text, size, J_MUTED, UiTheme.italic() if italic else null)


func _small_caps(text: String, size := 11) -> Label:
	var label := _text(text, size, J_MUTED, null)
	var f := FontVariation.new()
	f.base_font = UiTheme.label_font()
	f.spacing_glyph = 2
	label.add_theme_font_override("font", f)
	return label


## A label whose text is recomputed four times a second.
func _live_label(text: Callable, muted := true) -> Label:
	var label := _muted("") if muted else _para("")
	_body.add_child(label)
	_live.append([label, text])
	label.text = text.call()
	return label


## The journal's buttons read as bold underlined links (.overview-actions button).
func _button(text: String, action: Callable, blocker := "", tooltip := "", parent: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = blocker != ""
	b.tooltip_text = blocker if blocker != "" else tooltip
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var clear_box := UiTheme.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 5, 0)
	var hover_box := UiTheme.box(Color(0, 0, 0, 0.05), Color(0, 0, 0, 0), 0, 0, 5, 0)
	UiTheme._states(b, clear_box, hover_box, J_LINK, 13, UiTheme.bold())
	b.add_theme_color_override("font_hover_color", Color("#6b421d"))
	b.pressed.connect(func():
		action.call()
		_key = ""
		_refresh())
	(parent if parent != null else _body).add_child(b)
	return b


func _row(parent: Control = null) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 22)
	row.add_theme_constant_override("v_separation", 2)
	(parent if parent != null else _body).add_child(row)
	return row


func _flag(level: String, label: String) -> PanelContainer:
	var f: Array = FLAGS[level]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(f[1], f[0], 2, 5, 2))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := _text("%s %s" % [f[2], label], 10, f[0], UiTheme.bold())
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(text)
	return p


## Three columns divided by faint rules, as the journal's grids.
func _columns(parent: Control = null) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	(parent if parent != null else _body).add_child(grid)
	return grid


func _cell(grid: GridContainer, top_pad := 17.0) -> VBoxContainer:
	var index := grid.get_child_count()
	var col := index % 3
	var p := PanelContainer.new()
	var b := UiTheme.box(Color(0, 0, 0, 0), J_FAINT, 0, 20, top_pad, 0)
	b.content_margin_bottom = 18
	if col == 0:
		b.content_margin_left = 0
	if col == 2:
		b.content_margin_right = 0
	else:
		b.border_width_right = 1
	if index >= 3:
		b.border_width_top = 1
	p.add_theme_stylebox_override("panel", b)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(1078.0 / 3.0, 0)
	grid.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	return box


## A folding section (details.field-fold).
func _fold(key: String, title: String, note: String, build: Callable) -> void:
	var open: bool = _folds.get(key, false)
	var head := Button.new()
	head.text = ("▾ " if open else "▸ ") + title
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var flat := UiTheme.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 8, 0)
	UiTheme._states(head, flat, UiTheme.box(Color(0, 0, 0, 0.05), Color(0, 0, 0, 0), 0, 3, 8, 0), Color("#4b3822"), 16, UiTheme.bold())
	head.pressed.connect(func():
		_folds[key] = not open
		_key = ""
		_refresh())
	_body.add_child(head)
	var small := _text(note, 12, Color("#715b3d"))
	small.add_theme_constant_override("margin_left", 17)
	_body.add_child(_indent(small, 17))
	if open:
		_body.add_child(rule(1, Color("#b49b75")))
		build.call()
	_body.add_child(rule(1, J_FAINT))


func _indent(c: Control, left: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left)
	m.add_child(c)
	return m


static func _n(value: float) -> String:
	return "%.1f" % value


static func _signed(value: float) -> String:
	return ("−" if value < 0 else "+") + _n(absf(value))


# ---------- figures over time (journalMetrics, recordJournalSnapshot) ----------

static func campaign_minute() -> float:
	return (Game.G.dayCount - 1) * 1440.0 + Game.G.dayMinute


static func metrics() -> Dictionary:
	var G := Game.G
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var side: Dictionary = G.sides[0]
	var held: Array = G.trenches.slice(0, maxi(0, G.F + 1))
	var stock := 0
	var cond := 0.0
	for t in held:
		stock += int(t.get("rifleStock", 0))
		cond += t.cond
	var personal := 0.0
	for s in men:
		personal += Game.soldier_morale(s)
	return {"morale": side.morale, "strength": men.size(), "rations": side.rations, "masks": side.gasMasks,
		"rifleStock": stock, "mgReserve": side.mgReserve, "shells": side.shells, "workAmmo": side.ammo,
		"personalMorale": personal / men.size() if not men.is_empty() else 0.0,
		"trenchCondition": cond / held.size() if not held.is_empty() else 0.0, "front": G.F}


## Keeps an hourly record of the company's figures for a week's comparison.
static func record_snapshot(force := false) -> void:
	var G := Game.G
	if G.is_empty():
		return
	if not G.has("journalHistory"):
		G.journalHistory = []
	var minute := campaign_minute()
	var history: Array = G.journalHistory
	if not history.is_empty() and history[-1].minute > minute:
		history.clear()
	if not force and not history.is_empty() and minute - history[-1].minute < 60:
		return
	history.append({"minute": minute, "values": metrics()})
	while history.size() > 1 and history[1].minute < minute - 8 * 1440:
		history.pop_front()


static func baseline() -> Variant:
	var history: Array = Game.G.get("journalHistory", [])
	var target := campaign_minute() - 7 * 1440
	for i in range(history.size() - 1, -1, -1):
		if history[i].minute <= target:
			return history[i]
	return history[0] if not history.is_empty() else null


static func record_date(minute: float) -> String:
	var day := int(minute / 1440.0) + 1
	var m := int(fmod(minute, 1440.0))
	var parts := Command.date_text(day).split(" ")
	return "%s %s %s %02d:%02d" % [parts[0].substr(0, 3), parts[1], parts[2], m / 60, m % 60]


static func trend(metric: String, value: float, unit := "", same_sectors := false) -> String:
	var b = baseline()
	if b == null or not b.values.has(metric):
		return "Recording history"
	if same_sectors and b.values.front != Game.G.F:
		return "Held sectors changed since comparison"
	var difference: float = value - b.values[metric]
	var rounded := roundf(difference * 10.0) / 10.0
	if absf(difference) < 0.000001:
		return "→ No change"
	var u := " " + unit if unit != "" else ""
	if rounded == 0.0:
		return "%s Less than 0.1%s" % ["↑" if difference > 0 else "↓", u]
	var shown := str(absf(rounded)).trim_suffix(".0")
	return "%s %s%s%s" % ["↑" if rounded > 0 else "↓", "+" if rounded > 0 else "−", shown, u]


static func delivery_description(e: Dictionary) -> String:
	if e.type != "ammunition":
		return "%d soldiers" % int(e.get("count", 0))
	var parts: Array = []
	for pair in [["rations", "rations"], ["ammo", "work munitions"], ["rifleRounds", "rifle rounds"], ["mgReserve", "MG rounds"],
			["grenades", "hand grenades"], ["maskFilters", "percentage points of mask serviceability"]]:
		var q = e.get(pair[0], 0)
		if q != null and q > 0:
			parts.append("%s %s" % [str(q), pair[1]])
	return " · ".join(parts) if not parts.is_empty() else "Supply wagon"


## Ports journalSectorStatus(): one held trench's state and warnings.
static func sector_status(t: int) -> Dictionary:
	var G := Game.G
	var trench: Dictionary = G.trenches[t]
	var men: Array = Game.in_t(t, 0)
	var front: bool = t == G.F
	var riflemen: Array = men.filter(func(s): return not s.wounded and s.role == "line")
	var empty := riflemen.filter(func(s): return s.rounds <= 0).size()
	var low := riflemen.filter(func(s): return s.rounds > 0 and s.rounds <= 2).size()
	var discouraged := riflemen.filter(func(s): return Game.soldier_morale(s) < 20).size()
	var exhausted := men.filter(func(s): return not s.wounded and s.fat >= 70).size()
	var tired := men.filter(func(s): return not s.wounded and s.fat >= 35 and s.fat < 70).size()
	var average := 0.0
	for s in men:
		average += Game.soldier_morale(s)
	average = average / men.size() if not men.is_empty() else 0.0
	var issues: Array = []
	var add := func(level: String, text: String): issues.append({"level": level, "text": text})
	if G.eraid != null and G.eraid.get("spotted", false) and G.eraid.get("to", -1) == t:
		add.call("urgent", "Enemy raiders spotted. Check the front-line garrison and gun ammunition.")
	if G.assault.any(func(a): return a != null and a.engaged and a.to == t):
		add.call("urgent", "Contested · fighting is still underway.")
	if not men.any(func(s): return not s.wounded):
		add.call("urgent" if front else "warning", "No unwounded garrison. Send fit men through an open connection.")
	if front and empty:
		add.call("urgent", "%d riflemen have empty rifles and cannot shoot. Rotate them to a rear ammunition stock." % empty)
	if front and low:
		add.call("warning", "%d riflemen have only 1–2 rounds left. Prepare relief." % low)
	if not front and Game.stock_line(t) and int(trench.get("rifleStock", 0)) <= 0:
		add.call("warning", "Rifle stock is empty. Request ammunition from the officers.")
	if discouraged:
		add.call("urgent" if front else "warning", "%d riflemen are below 20 morale and cannot join an assault. Rear rest restores morale." % discouraged)
	if exhausted:
		add.call("warning", "%d men have fatigue of 70 or higher. Rotate them for rest." % exhausted)
	if tired:
		add.call("warning", "%d men have fatigue of 35–69 and reduced fighting strength. Plan their relief." % tired)
	if trench.cond < 60:
		add.call("urgent" if trench.cond < 30 else "warning", "Parapet %d%% · %s" % [roundi(trench.cond),
			"finish consolidation before repairing." if trench.consol < 100 else "repair this friendly position."])
	if trench.consol < 100:
		add.call("warning", "Consolidation %d%% · another assault must wait until 100%%." % floori(trench.consol))
	var water: float = trench.get("water", 0.0)
	if water >= 30:
		add.call("urgent" if water >= 65 else "warning", "Flooded · movement and rest are slower; flooding damages the parapet." if water >= 65 else "Waterlogged · movement and recovery are slower.")
	if trench.supp > 0:
		add.call("warning", "Suppressed for %ds · the machine gun cannot fire." % ceili(trench.supp))
	var guns: Array = Game.combat.guns(t)
	var crew := 0
	for g in guns:
		crew += Game.combat.gun_crew(t, g.index).size()
	if front and riflemen.is_empty() and men.any(func(s): return not s.wounded):
		add.call("warning", "Rifle relief is travelling. Gun crews and other assigned men currently hold the position." if G.get("rotation") != null else "No available riflemen in the forward garrison. Review assignments or send relief.")
	for g in guns:
		var name := "Machine gun %d" % (g.index + 1)
		var gunners: int = Game.combat.gun_crew(t, g.index).size()
		if g.mgDestroyed:
			add.call("warning", name + " destroyed. Rebuild through trench works.")
			continue
		if not gunners:
			add.call("urgent" if front else "warning", name + " unmanned. Select riflemen and assign a crew.")
		if gunners and g.mgAmmo < 5:
			add.call("urgent" if front else "warning", name + " has fewer than five rounds and cannot fire.")
		if G.seconds < g.get("mgJam", 0.0):
			add.call("urgent", "%s out of action for %ds." % [name, ceili(g.mgJam - G.seconds)])
	if t > 0:
		if Game.combat.isolated(t):
			add.call("urgent", "Rear supply route cut. Ammunition, relief and wounded evacuation are obstructed.")
		elif Game.link_state(t - 1) == "damaged":
			add.call("warning", "Rear connection damaged. Repair it to restore normal travel and supply flow.")
	var exposed: bool = G.gas.any(func(c): return absf(c.x - Config.XS[t]) < 105)
	var masks: float = G.sides[0].gasMasks
	if exposed and masks < 100:
		add.call("urgent", "Gas near this sector with degraded company mask serviceability. Service masks at the hospital.")
	var level := "urgent" if issues.any(func(i): return i.level == "urgent") or masks <= 0 else ("warning" if not issues.is_empty() or masks < 100 else "healthy")
	return {"t": t, "trench": trench, "men": men, "riflemen": riflemen, "front": front, "empty": empty, "low": low,
		"average": average, "crew": crew, "leader": OrdersPanel.section_nco(t), "issues": issues, "level": level, "exposed": exposed}


# ---------- the journal page ----------

func _key_journal() -> String:
	var G := Game.G
	var a = G.get("attention")
	return str([floori(G.seconds), G.dayMinute, _folds, G.feed.size(), G.mail.size(), G.news.size(),
		[a.key, a.cycle] if a != null and Time.get_ticks_msec() < a.until else null])


# ---------- attention (journal-guides.js mwAttention*) ----------

## Ports mwAttentionKind(): which men a warning is about.
static func attention_kind(text: String) -> String:
	var t := text.to_lower()
	if "fatigue of 70" in t or "exhausted" in t:
		return "exhausted"
	if "fatigue of 35" in t or "tired" in t:
		return "tired"
	if "below 20" in t or "worn down" in t:
		return "morale"
	if "empty rifle" in t or ("rifles" in t and "empty" in t):
		return "empty"
	if "1–2 rounds" in t or "running low" in t:
		return "low"
	if "wound" in t or "recover" in t:
		return "wounded"
	return ""


## Ports mwAttentionMen().
static func attention_men(t: int, kind: String) -> Array:
	return Game.G.men.filter(func(s):
		if not s.alive or s.side != 0 or (t >= 0 and s.t != t):
			return false
		match kind:
			"exhausted":
				return not s.wounded and s.fat >= 70
			"tired":
				return not s.wounded and s.fat >= 35 and s.fat < 70
			"morale":
				return Game.soldier_morale(s) < 20
			"empty":
				return not s.wounded and s.role == "line" and s.rounds <= 0
			"low":
				return not s.wounded and s.role == "line" and s.rounds > 0 and s.rounds <= 2
			"wounded":
				return s.wounded
		return false)


## Ports mwFocusAttention(): mark the men; a second click cycles through them.
func focus_attention(t: int, kind: String) -> void:
	var G := Game.G
	var men := attention_men(t, kind)
	if men.is_empty():
		Game.toast("Those men no longer need this attention.")
		return
	var key := "%d:%s" % [t, kind]
	var previous = G.get("attention")
	var cycle := -1
	if previous != null and previous.key == key and Time.get_ticks_msec() < previous.until:
		cycle = (int(previous.cycle) + 1) % men.size()
	G.attention = {"key": key, "kind": kind, "t": t, "ids": men.map(func(s): return s.id), "cycle": cycle,
		"until": Time.get_ticks_msec() + 6500}


## A warning that names men becomes a link that finds them (mwAttentionText).
func _attention_text(text: String, t: int) -> Control:
	var kind := attention_kind(text)
	if kind == "":
		return _para(text)
	var b := _button(text, func(): focus_attention(t, kind), "", "Find the men concerned; click again to cycle")
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if b.get_parent() != null:
		b.get_parent().remove_child(b)
	return b


## Ports mwAttentionMarkup(): the marked men, Next soldier and Show battlefield.
func _attention_box() -> void:
	var G := Game.G
	var a = G.get("attention")
	if a == null or Time.get_ticks_msec() > a.until:
		return
	var men: Array = a.ids.map(func(id): return Game.by_id(id)).filter(func(s): return s != null and s.alive)
	var chosen = men[a.cycle] if a.cycle >= 0 and a.cycle < men.size() else null
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_body.add_child(box)
	box.add_child(_text(Game.combat.label(chosen) if chosen != null else "%d men marked" % men.size(), 14, J_INK, UiTheme.bold()))
	for s in men:
		var id: int = s.id
		var b := _button(("▸ " if chosen != null and chosen.id == id else "") + "%s · %d%% morale · %d fatigue" % [Game.combat.label(s), roundi(Game.soldier_morale(s)), roundi(s.fat)],
			func():
				a.cycle = a.ids.find(id)
				a.until = Time.get_ticks_msec() + 6500, "", "", box)
	var row := _row(box)
	_button("Next soldier", func(): focus_attention(a.t, a.kind), "", "", row)
	_button("Show battlefield", func():
		a.until = Time.get_ticks_msec() + 6500
		visible = false, "", "", row)
	_body.add_child(rule(1, J_RULE))


func _build_journal() -> void:
	var G := Game.G
	record_snapshot(G.get("journalHistory", []).is_empty())
	# The heading (.journal-heading).
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 6)
	_body.add_child(heading)
	heading.add_child(rule(1, J_RULE))
	var small := _small_caps("FIELD NOTES · DAY %d" % G.dayCount)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_child(small)
	var title := _text("COMPANY JOURNAL", 54, J_INK, null)
	var tf := FontVariation.new()
	tf.base_font = UiTheme.bold()
	tf.spacing_glyph = 2
	title.add_theme_font_override("font", tf)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_child(title)
	var sub := _muted("%s · Company return" % long_date(G.dayCount), 15, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_child(sub)
	var double := VBoxContainer.new()
	double.add_theme_constant_override("separation", 2)
	double.add_child(rule(1, J_RULE))
	double.add_child(rule(2, J_RULE))
	heading.add_child(double)
	_body.add_child(_spacer(8))
	_overview()
	_casualties()
	_correspondence()


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## Ports companyOverviewMarkup().
func _overview() -> void:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	var m := metrics()
	var men: Array = G.men.filter(func(s): return s.alive and s.side == 0)
	var wounded: Array = men.filter(func(s): return s.wounded)
	var recovering := wounded.filter(func(s): return s.role == "hospital" and s.get("recoverAt") != null).size()
	var returning: int = G.hospitalRuns.filter(func(r): return r.phase == "out").size()
	var sectors: Array = []
	for t in range(0, maxi(0, G.F + 1)):
		sectors.append(sector_status(t))
	var front = sectors[-1] if not sectors.is_empty() else null
	var warnings: Array = []
	for sector in sectors:
		for issue in sector.issues:
			warnings.append({"level": issue.level, "text": issue.text, "sector": sector.t})
	var rate: float = Game.command.ration_rate()
	var food_days: float = side.rations / (rate * 960.0) if rate > 0 else INF
	if side.morale <= 0:
		warnings.append({"level": "urgent", "text": "Company morale has collapsed. The company cannot hold the line."})
	elif side.morale < 45:
		warnings.append({"level": "warning", "text": "Company morale is below 45. Reinforcement requests cannot be approved."})
	if side.rations <= 0:
		warnings.append({"level": "urgent", "text": "Rations exhausted. Recovery is slower; prolonged hunger raises fatigue and damages morale."})
	elif food_days <= 2:
		warnings.append({"level": "warning", "text": "Rations cover two quiet days or less. A supply request normally takes two days."})
	if side.rations > 0 and G.get("hunger", 0.0) > 0:
		warnings.append({"level": "warning", "text": "Food is available again, but hunger effects persist. Food-related recovery is %d%% of normal%s." % [
			roundi(Game.command.food_recovery() * 100), "; fatigue is still rising" if G.hunger >= 240 else ""]})
	if side.gasMasks < 100:
		warnings.append({"level": "urgent" if side.gasMasks <= 0 else "warning", "text": "Gas-mask serviceability is %d%%. Hospital service costs two work munitions and takes 90s." % roundi(side.gasMasks)})
	if not side.shells:
		warnings.append({"level": "warning", "text": "No artillery shells. An automatic shell wagon is due in %ds." % ceili(Game.artillery.SHELL_INTERVAL - G.shellSupply)})
	warnings.sort_custom(func(a, b):
		var ua := 0 if a.level == "urgent" else 1
		var ub := 0 if b.level == "urgent" else 1
		if ua != ub:
			return ua < ub
		return (0 if not a.has("sector") else 1) < (0 if not b.has("sector") else 1))
	var urgent := warnings.filter(func(w): return w.level == "urgent").size()

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	_body.add_child(head)
	head.add_child(_small_caps("CAPTAIN’S RETURN", 10))
	head.add_child(_text("Company Overview", 29, J_INK, UiTheme.bold()))
	var b = baseline()
	head.add_child(_muted("Live figures · %s. Percentage changes are shown in percentage points." % ("changes since " + record_date(b.minute) if b != null else "history begins now"), 14, true))
	if G.standTo or G.get("fog", 0.0) > 0.2:
		_body.add_child(_muted(("Stand-to in effect. Front-line defence improves and fatigue rises faster. " if G.standTo else "") + ("Mist reduces the accuracy of small-arms fire." if G.get("fog", 0.0) > 0.2 else "")))
	_body.add_child(rule(1, J_FAINT))
	if warnings.is_empty():
		var clear := HBoxContainer.new()
		clear.add_theme_constant_override("separation", 6)
		clear.add_child(_flag("healthy", "Ready"))
		var note := _para("No supply or sector warning is currently active.")
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clear.add_child(note)
		_body.add_child(clear)
	else:
		_attention_box()
		_body.add_child(_text("%d urgent · %d warning%s" % [urgent, warnings.size() - urgent, "" if warnings.size() - urgent == 1 else "s"], 12, J_MUTED, UiTheme.bold()))
		for w in warnings.slice(0, 4):
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 6)
			line.add_child(_flag(w.level, "Urgent" if w.level == "urgent" else "Warning"))
			var text := _attention_text(("%s · " % Game.tn(w.sector) if w.has("sector") else "") + w.text, w.get("sector", -1))
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(text)
			_body.add_child(line)
		if warnings.size() > 4:
			_body.add_child(_muted("%d further issues are detailed in the status cards and sector returns below." % (warnings.size() - 4), 13))
	_body.add_child(rule(1, J_RULE))

	# Status cards.
	var grid := _columns()
	var billets := 0
	for sector in sectors:
		var rows := {}
		for spot in Game.reserved_waiting_spots(sector.t):
			if Game.valid_trench_billet(spot, sector.t):
				rows[spot.y] = true
		billets += rows.size()
	var front_rounds := 0
	var front_grenades := 0
	if front != null:
		for s in front.riflemen:
			front_rounds += s.rounds
			front_grenades += int(s.get("grenades", 0))
	var infantry := "urgent" if front != null and front.empty else ("warning" if (front != null and front.low) or m.rifleStock <= 0 else "healthy")
	var poorest = null
	for sector in sectors:
		if poorest == null or sector.trench.cond < poorest.trench.cond:
			poorest = sector
	var cond_level := "warning" if poorest == null else ("urgent" if poorest.trench.cond < 30 else ("warning" if poorest.trench.cond < 60 else "healthy"))
	var pending: Array = G.calendarEvents.filter(func(e): return e.status == "expected" and e.type in ["arrival", "reinforcements", "ammunition"])
	pending.sort_custom(func(a, b): return a.day < b.day)
	var stock_grenades := 0
	var carried_grenades := 0
	var loaded := 0
	var gun_trouble := false
	for sector in sectors:
		stock_grenades += int(sector.trench.get("grenadeStock", 0))
		for g in Game.combat.guns(sector.t):
			loaded += int(g.mgAmmo)
			if not Game.combat.gun_crew(sector.t, g.index).is_empty() and g.mgAmmo < 5:
				gun_trouble = true
	for s in men:
		carried_grenades += int(s.get("grenades", 0))
	_card(grid, "Company morale", "%d%%" % roundi(side.morale), "urgent" if side.morale <= 0 else ("warning" if side.morale < 45 else "healthy"),
		"%s Individual average %d%% · %d below 20 · %d exhausted. At zero company morale, the company mutinies." % [
			"Below 45 · reinforcement requests blocked." if side.morale < 45 else "Reinforcement morale requirement met.", roundi(m.personalMorale),
			men.filter(func(s): return Game.soldier_morale(s) < 20).size(), men.filter(func(s): return not s.wounded and s.fat >= 70).size()],
		trend("morale", side.morale, "percentage points"))
	_card(grid, "Company strength", "%d men" % men.size(), "urgent" if not men.any(func(s): return not s.wounded) else ("warning" if not wounded.is_empty() else "healthy"),
		"%d wounded, including %d recovering in care · %d returning from hospital. %d/%d billets occupied or reserved. %d held for an officers’ decision." % [
			wounded.size(), recovering, returning, billets, sectors.size() * Config.CAP, men.filter(func(s): return s.role == "reserve").size()],
		trend("strength", men.size(), "men"))
	_card(grid, "Infantry ammunition", "Empty front-line rifles" if infantry == "urgent" else ("Low" if infantry == "warning" else "Available"), infantry,
		"%d stored rifle rounds across held trenches. %d/%d carried by front-line riflemen. %d empty · %d low." % [
			m.rifleStock, front_rounds, (front.riflemen.size() if front != null else 0) * 10, front.empty if front != null else 0, front.low if front != null else 0],
		trend("rifleStock", m.rifleStock, "stored rounds"))
	_card(grid, "Hand grenades", "%d in stock" % stock_grenades, "warning" if front != null and not front.riflemen.is_empty() and not front.riflemen.any(func(s): return s.get("grenades", 0) > 0) else "healthy",
		"%d carried across the company · %d with front-line riflemen. A soldier carries at most two and is issued one every nine seconds only while at a safe stock. In attack or defence, fit men throw automatically when they judge their own side clear; a throw can still land short. A cut rear route stops transfer to the second line." % [carried_grenades, front_grenades])
	_card(grid, "Machine-gun ammunition", "%d reserve rounds" % side.mgReserve, "urgent" if gun_trouble else ("warning" if side.mgReserve <= 0 else "healthy"),
		"%d rounds loaded at friendly guns. Five rounds per burst; each gun needs its own ammunition." % loaded, trend("mgReserve", side.mgReserve, "reserve rounds"))
	_card(grid, "Artillery", "%d/%d shells" % [side.shells, side.shellCapacity], "healthy" if side.shells else "warning",
		"%s. Automatic shell wagon in %ds. Work munitions held separately · %d. Equipment %d%% · worn equipment widens shell dispersion; each stores wagon brings spare fittings (+%d%%)." % [
			"Reloading · %ds" % ceili(side.gunReload) if side.gunReload > 0 else "Gun ready", ceili(Game.artillery.SHELL_INTERVAL - G.shellSupply), floori(side.ammo), roundi(side.equipment), roundi(Command.WAGON_EQUIPMENT)],
		trend("shells", side.shells, "shells"))
	_card(grid, "Gas-mask readiness", "%d%% serviceable" % roundi(side.gasMasks), "urgent" if side.gasMasks <= 0 else ("warning" if side.gasMasks < 100 else "healthy"),
		"Shared company issue. Serviceable masks can prevent gas exposure from causing casualties. Hospital inspection restores condition, and supply requests include replacement filters.",
		trend("masks", side.gasMasks, "percentage points"))
	_card(grid, "Rations", "%s quiet days" % _n(food_days) if food_days != INF else "No ration demand", "urgent" if side.rations <= 0 else ("warning" if food_days <= 2 or G.get("hunger", 0.0) > 0 else "healthy"),
		"%s%s rations · %s per quiet day at current strength. Food-related recovery %d%% of normal%s. The campaign clock slows during assaults while food use continues." % [
			"Rations exhausted. " if side.rations <= 0 else "", _n(side.rations), _n(rate * 960.0), roundi(Game.command.food_recovery() * 100),
			" while hunger effects persist" if G.get("hunger", 0.0) > 0 else ""],
		trend("rations", side.rations, "rations"))
	_card(grid, "Trench condition", "No friendly trench" if poorest == null else ("Poor" if cond_level == "urgent" else ("Fair" if cond_level == "warning" else "Sound")), cond_level,
		"Lowest condition · %s %d%%. Average %d%% across held sectors." % [Game.tn(poorest.t), roundi(poorest.trench.cond), roundi(m.trenchCondition)] if poorest != null else "No friendly sector remains.",
		trend("trenchCondition", m.trenchCondition, "average points", true))
	_card(grid, "Pending deliveries", "%d expected" % pending.size(), "warning" if pending.any(func(e): return e.get("reason", "") != "") else "healthy",
		"Next · %s · expected %s." % [delivery_description(pending[0]), Command.date_text(pending[0].day)] if not pending.is_empty() else "No troop or stores delivery is currently scheduled.")

	var actions := _row()
	_button("Officers’ reports and support", func(): _leave_for_object("hq"), "", "", actions)
	_button("Hospital and masks", func(): _leave_for_object("hospital"), "", "", actions)
	_button("Company calendar", func(): _leave_for_command("stores"), "", "", actions)
	var guides := _row()
	_button("Morale guide", func(): _show_guide("morale"), "", "", guides)
	_button("Rations guide & daily ledger", func(): _show_guide("rations"), "", "", guides)
	if G.tour != null:
		_button("Campaign dispatches", func(): open("dispatches"), "", "", guides)

	_body.add_child(_spacer(8))
	_heading("Friendly sector returns")
	var returns := _columns()
	for sector in sectors:
		_sector_return(returns, sector)
	_body.add_child(_spacer(8))
	_heading("Expected arrivals")
	if pending.is_empty():
		_body.add_child(_para("No pending soldier or supply deliveries."))
	for e in pending:
		var line := HBoxContainer.new()
		var what := _text(delivery_description(e), 15, J_INK, UiTheme.bold())
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(what)
		var when := _muted("Expected %s · at dawn%s" % [Command.date_text(e.day), " · " + String(e.reason) if e.get("reason", "") != "" else ""])
		when.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(when)
		_body.add_child(line)
		_body.add_child(rule(1, J_FAINT))


func _card(grid: GridContainer, title: String, value: String, level: String, detail: String, trend_text := "") -> void:
	var box := _cell(grid)
	var h := _text(title.to_upper(), 12, J_MUTED, null)
	var hf := FontVariation.new()
	hf.base_font = UiTheme.bold()
	hf.spacing_glyph = 1
	h.add_theme_font_override("font", hf)
	box.add_child(h)
	var colour: Color = J_INK if level == "healthy" else (Color("#785005") if level == "warning" else Color("#8a2d22"))
	box.add_child(_text(value, 23, colour, UiTheme.bold()))
	if trend_text != "":
		box.add_child(_text(trend_text, 12, J_MUTED, UiTheme.label_font()))
	box.add_child(_text(detail, 14, J_INK))


func _sector_return(grid: GridContainer, sector: Dictionary) -> void:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	var trench: Dictionary = sector.trench
	var box := _cell(grid)
	box.add_child(_text(Game.tn(sector.t) + (" · FRONT LINE" if sector.front else ""), 18, J_INK, UiTheme.bold()))
	box.add_child(_flag(sector.level, "Attention required" if sector.level == "urgent" else ("Watch" if sector.level == "warning" else "Serviceable")))
	box.add_child(rule(1, J_RULE))
	var rounds := 0
	var grenades := 0
	for s in sector.riflemen:
		rounds += s.rounds
	for s in sector.men:
		grenades += int(s.get("grenades", 0))
	var guns: Array = []
	for g in Game.combat.guns(sector.t):
		guns.append("Gun %d · %d/2 crew · %d rounds · %s" % [g.index + 1, Game.combat.gun_crew(sector.t, g.index).size(), g.mgAmmo,
			"destroyed" if g.mgDestroyed else ("operational" if Game.combat.gun_active(sector.t, g.index) else "not operational")])
	var stock: bool = Game.stock_line(sector.t)
	var rows := [
		["Garrison", "%d/%d present · %d wounded" % [sector.men.size(), Config.CAP, sector.men.filter(func(s): return s.wounded).size()]],
		["Rifles", "%d/%d carried rounds · %d empty · %d low" % [rounds, sector.riflemen.size() * 10, sector.empty, sector.low]],
		["Stocks", "%d rifle rounds · %s" % [int(trench.get("rifleStock", 0)), "rearming available" if stock else "rearming unavailable here"]],
		["Grenades", "%d in stock · %d carried · %s" % [int(trench.get("grenadeStock", 0)), grenades, "issue available" if stock else "no issue at this line"]],
		["Morale", "%s · %d below 20" % ["%d%% average" % roundi(sector.average) if not sector.men.is_empty() else "No garrison", sector.men.filter(func(s): return Game.soldier_morale(s) < 20).size()]],
		["Section NCO", Game.combat.label(sector.leader) + " · supports morale and recovery" if sector.leader != null else "None present"],
		["Fatigue", "%d tired (35–69) · %d exhausted (70+)" % [sector.men.filter(func(s): return not s.wounded and s.fat >= 35 and s.fat < 70).size(), sector.men.filter(func(s): return not s.wounded and s.fat >= 70).size()]],
		["Machine guns", "\n".join(guns)],
		["Position", "%d%% parapet · upgrade %d · %d%% consolidated" % [roundi(trench.cond), int(trench.get("upgrade", 0)), floori(trench.consol)]],
		["Gas masks", "%d%% shared company serviceability" % roundi(side.gasMasks)],
		["Rear route", "Rear entry" if sector.t == 0 else ("Cut" if Game.combat.isolated(sector.t) else ("Damaged" if Game.link_state(sector.t - 1) == "damaged" else "Open"))],
	]
	for r in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var dt := _text(r[0], 12, J_MUTED, UiTheme.bold())
		dt.custom_minimum_size = Vector2(73, 0)
		dt.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(dt)
		var dd := _text(r[1], 14, J_INK)
		dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(dd)
		box.add_child(line)
		box.add_child(rule(1, J_FAINT))
	var p = trench.get("project")
	box.add_child(_text("Work · %s · %ds remaining" % [Duties.WORKS[p.type].name if Duties.WORKS.has(p.type) else p.type, ceili(maxf(0.0, p.get("held", p.endsAt - G.adminSeconds)))] if p != null else "No trench work underway", 13, J_MUTED))
	for issue in sector.issues:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.add_child(_flag(issue.level, "Urgent" if issue.level == "urgent" else "Warning"))
		var text := _attention_text(issue.text, sector.t)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(text)
		box.add_child(line)
	var actions := _row(box)
	var t: int = sector.t
	_button("Sector orders", func():
		visible = false
		sector_requested.emit(t), "", "", actions)
	_button("Trench works", func(): _leave_for_command("works"), "", "", actions)


func _leave_for_object(kind: String) -> void:
	visible = false
	object_requested.emit(kind)


func _leave_for_command(page: String) -> void:
	visible = false
	command_requested.emit(page)


func _show_guide(page: String) -> void:
	guide = page
	open("guides")


## The casualty register (field-book.js).
func _casualties() -> void:
	var G := Game.G
	_body.add_child(_spacer(8))
	_heading("Company casualties")
	var roster: Array = Game.campaign.memorial()
	var dead: Array = roster.filter(func(x): return x.fate == "dead")
	var missing: Array = roster.filter(func(x): return x.fate != "dead")
	var wounded: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.wounded)
	var grid := _columns()
	var col := _cell(grid, 16)
	col.add_child(_text("Wounded · %d" % wounded.size(), 16, J_INK, UiTheme.bold()))
	if wounded.is_empty():
		col.add_child(_muted("None reported"))
	for s in wounded:
		col.add_child(_muted("✚ %s — %s" % [Game.combat.label(s), "at the hospital" if s.role == "hospital" else ("lying out in no man’s land" if s.role == "down" else ("serious wound" if s.get("severe", false) else "light wound"))]))
	col = _cell(grid, 16)
	col.add_child(_text("Confirmed dead · %d" % dead.size(), 16, J_INK, UiTheme.bold()))
	if dead.is_empty():
		col.add_child(_muted("None reported"))
	for i in range(dead.size() - 1, -1, -1):
		col.add_child(_muted("† %s — %s" % [dead[i].name, dead[i].cause]))
	col = _cell(grid, 16)
	col.add_child(_text("Missing or captured · %d" % missing.size(), 16, J_INK, UiTheme.bold()))
	if missing.is_empty():
		col.add_child(_muted("No men currently unaccounted for"))
	for i in range(missing.size() - 1, -1, -1):
		col.add_child(_muted("? %s — %s" % [missing[i].name, missing[i].cause]))


## Reports & correspondence: the folded records at the foot of the journal.
func _correspondence() -> void:
	var G := Game.G
	_body.add_child(_spacer(8))
	_heading("Reports & correspondence")
	_fold("patrols", "Patrols & night watch", "Returned observations; no hidden garrison counts", _patrol_records)
	_fold("battalion", "Battalion & stores reports", "Orders, infestations and revised schedules", _battalion_records)
	_fold("news", "News from other fronts", "%d recorded entries" % G.news.size(), func():
		if G.news.is_empty():
			_body.add_child(_para("No entry received."))
		for n in G.news:
			_body.add_child(_para(long_date(n.day).substr(long_date(n.day).find(" ") + 1), true))
			_body.add_child(_para(n.text)))
	_fold("post", "Letters & company post", "%d entries" % G.mail.size(), func():
		if G.mail.is_empty():
			_body.add_child(_para("No entry received."))
		for m in G.mail:
			_body.add_child(_para("Day %d" % m.day, true))
			_body.add_child(_para(m.text)))
	_fold("log", "Sector log", "Latest %d reports" % G.feed.size(), func():
		for entry in G.feed:
			var minute := int(entry.minute)
			_body.add_child(_para("%02d:%02d · %s" % [minute / 60, minute % 60, entry.text])))
	_fold("roll", "Field book", "Every man of the company, line by line", _roll)
	_fold("ledger", "Daily ration ledger", "Received, consumed and spent", _ledger)


func _patrol_records() -> void:
	var G := Game.G
	_body.add_child(_para("Night watch", true))
	var watch: Array = G.nightWatch.records.filter(func(r): return r.visible and r.finished).slice(-5)
	watch.reverse()
	if watch.is_empty():
		_body.add_child(_para("No enemy raids reported. An observation post and alert sentries spot raiders sooner."))
	for r in watch:
		_body.add_child(_para("Enemy raid · day %d · %s\n%s" % [r.day, r.status, " ".join(r.effects)]))
	_body.add_child(_para("Raid book", true))
	var raids: Array = G.raidRecords.slice(-5)
	raids.reverse()
	if raids.is_empty():
		_body.add_child(_para("No raids sent. At night, select 2–4 fit riflemen in the front line to raid the enemy trench."))
	for r in raids:
		var head := "%s · %s · day %d" % [r.status, Raids.RAIDS[r.task], r.sentDay]
		if r.finished:
			head += " · %d/%d returned, %d wounded, %d killed or missing" % [r.returned, r.strength, r.wounded, r.killed]
		_body.add_child(_para(head + "\n" + " ".join(r.effects + (r.reports if r.finished and r.returned > 0 else []))))
	_body.add_child(_para("Reported intelligence", true))
	var reports: Array = G.captainKnowledge.reports.slice(-8)
	reports.reverse()
	if reports.is_empty():
		_body.add_child(_para("No enemy preparations have been reported."))
	for q in reports:
		var stale: bool = G.dayCount > q.expiresDay
		_body.add_child(_para("%s · %s · day %d\n%s\nEstimated timing: %s" % [("Outdated · " if stale else "") + q.reliability, q.source, q.reportedDay, q.text,
			"original window has passed; obtain a fresh report." if stale else q.timing]))
	var notes: Array = G.captainKnowledge.notes.slice(-6)
	notes.reverse()
	for n in notes:
		_body.add_child(_para("%s · day %d — %s" % [n.source, n.day, n.text]))


func _battalion_records() -> void:
	var G := Game.G
	var C := Game.campaign
	var reports: Array = G.companyEvents.reports.slice(-12)
	reports.reverse()
	if reports.is_empty():
		_body.add_child(_para("Nothing reported yet."))
	for r in reports:
		_body.add_child(_para("%s · %s %02d:%02d" % [r.title, Command.date_text(r.day), r.minute / 60, r.minute % 60], true))
		_body.add_child(_para(r.text))
	var ops: Array = G.companyEvents.operations.filter(func(op): return C.operation_known(op) and (op.status != "expected" or op.day <= G.dayCount + 3))
	for op in ops:
		var what := "Friendly offensive" if op.kind == "friendly" else "Enemy offensive"
		var when: String = "expected %s" % Command.date_text(op.day) if op.status == "expected" \
			else ("active through %s" % Command.date_text(C.deadline(op)) if op.status == "active" else op.status)
		var need := " · assaults launched %d / %d" % [op.attacks, op.requiredAttacks] if op.kind == "friendly" else " · more frequent enemy assaults and patrols"
		_body.add_child(_para("%s · %s%s" % [what, when, need], op.status == "active"))
	if C.rats_active():
		var rats: Dictionary = G.companyEvents.rats
		_body.add_child(_para("Rats in the stores", true))
		_body.add_child(_para("%.1f rations spoiled and %d morale lost so far. Food keeps spoiling until the stores are cleared." % [rats.foodLost, roundi(rats.moraleLost)]))
		var row := _row()
		_button("Order a rat hunt · 2 munitions · 120 s", C.order_rat_hunt, C.rat_hunt_blocker(), "", row)
		_button("Accept the losses", C.accept_rats, "Already accepted" if rats.accepted else "", "Company morale −1 now; losses continue.", row)


func _roll() -> void:
	var G := Game.G
	for t in range(maxi(0, G.F), -1, -1):
		var men: Array = Game.in_t(t, 0)
		if men.is_empty():
			continue
		_body.add_child(_para("%s · %d men" % [Game.tn(t).capitalize(), men.size()], true))
		for s in men:
			_body.add_child(_para(_man_line(s)))
	var away: Array = G.men.filter(func(s): return s.alive and s.side == 0 and s.t < 0)
	if not away.is_empty():
		_body.add_child(_para("Away from the line · %d men" % away.size(), true))
		for s in away:
			_body.add_child(_para(_man_line(s)))


static func _man_line(s: Dictionary) -> String:
	var note: String = s.role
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
	var line := "%s %s · %s · morale %d · fatigue %d · %d/10 rounds" % [Config.RANK[s.xp], s.name, note,
		roundi(Game.soldier_morale(s)), roundi(s.fat), s.rounds]
	if s.has("letter"):
		line += " · has " + s.letter
	return line


func _ledger() -> void:
	var G := Game.G
	Game.command.ledger_day()
	var days: Array = G.rationLedger.slice(-8)
	days.reverse()
	for day in days:
		_body.add_child(_para("Day %d · %s" % [day.day, Command.date_text(day.day)], true))
		_ledger_rows(day)


func _ledger_rows(day: Dictionary) -> void:
	var rows: Array = [["Opening", _n(day.opening)]]
	var rounded_sources := 0.0
	for source in day.sources:
		var amount: float = day.sources[source]
		rounded_sources += roundf(amount * 10.0) / 10.0
		rows.append([source, _signed(amount)])
	var total: float = day.closing - day.opening
	var rounding := roundf((roundf(total * 10.0) / 10.0 - rounded_sources) * 10.0) / 10.0
	if rounding != 0.0:
		rows.append(["Display rounding", _signed(rounding)])
	rows.append(["Total change", _signed(total)])
	rows.append(["Closing", _n(day.closing)])
	for r in rows:
		var line := HBoxContainer.new()
		var name := _para(r[0], r[0] == "Total change")
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name)
		var value := _text(r[1], 14, J_INK, UiTheme.label_font())
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(value)
		_body.add_child(line)


# ---------- the guides (journal-guides.js) ----------

func _key_guides() -> String:
	return "%s|%d|%d" % [guide, floori(Game.G.seconds / 5.0), Game.G.get("rationLedger", []).size()]


func _build_guides() -> void:
	var row := _row()
	_button("← Company Journal", func(): open("journal"), "", "", row)
	_button(("● " if guide == "morale" else "") + "Morale", func(): guide = "morale", "", "Rules and a live breakdown by trench", row)
	_button(("● " if guide == "rations" else "") + "Rations & ledger", func(): guide = "rations", "", "Consumption, deliveries and the daily stores ledger", row)
	_body.add_child(rule(1, J_RULE))
	if guide == "morale":
		_build_morale_guide()
	else:
		_build_rations_guide()


# ---------- the scripted tour's dispatches ----------

func _key_dispatches() -> String:
	var t = Game.G.tour
	if t == null:
		return ""
	return str([scene_id, t.chapter, t.scenes.map(func(s): return s.status), t.reports.size(), floori(Game.G.seconds)])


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
		["The fight for a trench", "Men pair off with the bayonet; spare men double up on an opponent. A side runs once half the men it began with are down and it is outnumbered. Strength in each fight comes from morale, fatigue and experience; a defender gains from an undamaged, finished trench and from standing to, and uncut wire weakens the attacker by up to 30%."],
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


## One answer to a conversation: a bordered paper card, its effect beneath.
func _scene_choice(title: String, effect: String, action: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 62)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := UiTheme.box(Color(1, 1, 1, 0.16), J_RULE, 1, 14, 10, 2)
	var hover := UiTheme.box(Color(1, 1, 1, 0.32), J_INK, 1, 14, 10, 2)
	for state in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, normal)
	for state in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, hover)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14
	box.offset_top = 9
	box.offset_right = -14
	box.add_theme_constant_override("separation", 3)
	var head := _text(title, 15, J_INK, UiTheme.bold())
	var foot := _text(effect, 13, J_MUTED, UiTheme.italic())
	for l in [head, foot]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	b.add_child(box)
	b.pressed.connect(func():
		action.call()
		_key = ""
		_refresh())
	_body.add_child(b)


func _build_scene(sc: Dictionary) -> void:
	var d: Array = Campaign.DIALOGUE[sc.id]
	_heading(d[0])
	_body.add_child(_para("%s%s" % [Command.date_text(sc.day), " · response needed this watch" if sc.expiry != null and sc.status == "unread" else ""]))
	_body.add_child(_para("%s · %s" % [sc.name, sc.role], true))
	var speech := _text("“%s”" % d[2], 16, J_INK, UiTheme.italic())
	_body.add_child(speech)
	if sc.status == "unread":
		for i in d[3].size():
			var option: Array = d[3][i]
			_scene_choice(option[0], option[1], func(): Game.campaign.resolve_scene(Game.campaign.scene(sc.id), i))
	elif sc.choice != "":
		_body.add_child(_para(sc.choice, true))
		_body.add_child(_para(sc.result))
	else:
		_body.add_child(_para("This report has elapsed."))
	_button("Read later" if sc.status == "unread" else "Back to dispatches", func(): scene_id = "")


