class_name OrdersPaper
extends PaperSheet
## ORDERS OF THE WEEK, the front page of the soldiers' newspaper, that opens
## each battle and each new week (ordersBriefingOverlay in
## aiming-and-tour-end.js): a masthead, a photograph beside the leading
## article, and the week's orders in columns.

signal acknowledged

const NEWSPRINT := Color("#ddd3b8")
const INK := Color("#2a251e")
const GREY := Color("#5d5445")
const RULE := Color("#4b4437")
const WIDTH := 1000.0
const PAD := 34.0
## The photographs, a week each (tools/make_press_pictures.py), and what is
## written under them.
const PICTURES := [
	["guns", "The company’s howitzers, laid and waiting behind the reserve line."],
	["line", "Our own trenches, seen from the rear on a quiet morning."],
	["field", "The ground between the lines. Nothing has grown here since the spring."],
]
const ORDINALS := ["FIRST ORDER", "SECOND ORDER", "THIRD ORDER", "FOURTH ORDER", "FIFTH ORDER"]


func _init() -> void:
	super(WIDTH, PAD)
	var b := UiTheme.box(NEWSPRINT, Color("#a89a78"), 0, PAD, 12)
	b.content_margin_bottom = 16
	b.shadow_color = Color(0, 0, 0, 0.5)
	b.shadow_size = 18
	paper.add_theme_stylebox_override("panel", b)
	paper.draw.connect(_draw_newsprint)
	body.add_theme_constant_override("separation", 6)


## The sheet has been folded in four, and is cheap paper.
func _draw_newsprint() -> void:
	var size := paper.size
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	for i in 520:
		var at := Vector2(random.randf() * size.x, random.randf() * size.y)
		paper.draw_rect(Rect2(at, Vector2(random.randf_range(1.0, 3.0), 1.0)), Color(0.35, 0.28, 0.16, random.randf_range(0.05, 0.16)))
	for fold in 2:
		var from := Vector2(size.x / 2.0, 0) if fold else Vector2(0, size.y / 2.0)
		var to := from + (Vector2(0, size.y) if fold else Vector2(size.x, 0))
		var over := Vector2(1, 0) if fold else Vector2(0, 1)
		for k in 7:
			paper.draw_line(from + over * k, to + over * k, Color(0.3, 0.24, 0.14, 0.13 * (1.0 - k / 7.0)))
		paper.draw_line(from - over, to - over, Color(1, 1, 1, 0.22))


func open() -> void:
	_build()
	visible = true
	UiTheme.settle(self)


func _build() -> void:
	clear()
	var G := Game.G
	var week: int = Billets.turn_of(G.dayCount) + 1 if Game.billets.rotates() else floori((G.dayCount + 2) / 7.0) + 1
	_masthead(week)
	_line("ORDERS FOR THE LINE" if Game.billets.rotates() else "ORDERS OF THE WEEK", 42, INK, UiTheme.bold(), body)
	_line("Battalion’s instructions for the sector are to be carried out at all costs", 16, GREY, UiTheme.italic(), body)
	body.add_child(rule(1, RULE))
	_lead(week)
	if G.tour != null:
		_tour_orders()
	_weekly_orders()
	_line("Report conditions at the command tent. Delivery dates may change if routes are disrupted.", 13, GREY, UiTheme.italic(), body)
	paper_button("ACKNOWLEDGE ORDERS", _acknowledge)


func _spaced(f: Font, by: int) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = by
	return v


## A centred line of type.
func _line(text: String, size: int, colour: Color, f: Font, parent: Control) -> Label:
	var label := ink(text, size, colour, f)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


## The paper's name between its two boxes, and the line with the date.
func _masthead(week: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	row.add_child(_ear("THE WEATHER", FieldSlip.standing(false).get_slice(",", 0)))
	var name := ink("The Front Line Chronicle", 52, INK, UiTheme.bold())
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	row.add_child(_ear("PRICE", "Free to all ranks"))
	body.add_child(_double())
	var dateline := HBoxContainer.new()
	body.add_child(dateline)
	var small := _spaced(UiTheme.body(), 1)
	for part in [["No. %d" % week, HORIZONTAL_ALIGNMENT_LEFT], ["%s 1916" % long_date(Game.G.dayCount).to_upper(), HORIZONTAL_ALIGNMENT_CENTER], ["FIELD EDITION", HORIZONTAL_ALIGNMENT_RIGHT]]:
		var label := ink(part[0], 13, INK, small)
		label.horizontal_alignment = part[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dateline.add_child(label)
	body.add_child(_double())


## The small box either side of the name.
func _ear(head: String, text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0, 0, 0, 0), RULE, 0, 8, 6))
	p.custom_minimum_size = Vector2(124, 0)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	p.add_child(box)
	_line(head, 10, GREY, _spaced(UiTheme.bold(), 1), box)
	_line(text, 13, INK, UiTheme.body(), box)
	return p


func _double() -> VBoxContainer:
	var d := VBoxContainer.new()
	d.add_theme_constant_override("separation", 2)
	d.add_child(rule(3, INK))
	d.add_child(rule(1, INK))
	return d


## The photograph, and the leading article beside it in two columns.
func _lead(week: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	body.add_child(row)
	var plate := VBoxContainer.new()
	plate.add_theme_constant_override("separation", 4)
	row.add_child(plate)
	var picture: Array = PICTURES[(week - 1) % PICTURES.size()]
	var photo := TextureRect.new()
	photo.texture = load("res://assets/press/%s.png" % picture[0])
	photo.custom_minimum_size = Vector2(352, 176)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(photo)
	var under := ink(picture[1], 12, GREY, UiTheme.italic())
	under.custom_minimum_size = Vector2(352, 0)
	plate.add_child(under)
	var columns := [
		["FROM OUR HEADQUARTERS", "Captain, these orders come from battalion headquarters. You must abide by them at all costs; our victory is on the line. New orders are given out " + ("each time you go into the line."
			if Game.billets.rotates() else "every Monday.")],
		["HOW LOSSES ARE COUNTED", "The casualty ceiling counts confirmed deaths; wounded or missing men do not count. Assault and casualty orders may demand different choices."],
	]
	for i in columns.size():
		row.add_child(_upright())
		var column := _column(row)
		var head := ink(columns[i][0], 13, INK, UiTheme.bold())
		column.add_child(head)
		_set_type(columns[i][1], column)


## A rule standing between two columns.
func _upright() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(RULE, 0.55)
	r.custom_minimum_size = Vector2(1, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 1.0
	parent.add_child(column)
	return column


## Body type, set to the width of its column.
func _set_type(text: String, parent: Control, size := 15) -> Label:
	var label := ink(text, size, INK, UiTheme.body())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_FILL
	label.add_theme_constant_override("line_spacing", 2)
	parent.add_child(label)
	return label


## A headline over a section, between rules.
func _section(text: String, note: String) -> void:
	body.add_child(_double())
	_line(text, 23, INK, UiTheme.bold(), body)
	if note != "":
		_line(note, 14, GREY, UiTheme.italic(), body)
	body.add_child(rule(1, RULE))


func _acknowledge() -> void:
	visible = false
	if Game.G.tour != null:
		Game.G.tour.briefingUnread = false
	acknowledged.emit()


## The scripted tour's operation period (tourOrdersMarkup).
func _tour_orders() -> void:
	var t = Game.G.tour
	var c: Dictionary = Campaign.CHAPTERS[t.chapter]
	var review = null
	for r in t.reviews:
		if r.index == t.chapter:
			review = r
	_section(c.title, "Operation period, days %d–%d · to be done by the end of %s" % [c.start, c.end, long_date(c.end)])
	_set_type(c.brief, body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	for i in c.goals.size():
		if i:
			row.add_child(_upright())
		var progress: String = ("Met at review" if review.goals[i].met else "Unmet at review") if review != null else Game.campaign.goal_progress(t.chapter, i)
		var column := _column(row)
		column.add_child(ink(c.goals[i][0], 17, INK, UiTheme.bold()))
		_set_type(c.goals[i][1], column, 14)
		column.add_child(ink(progress, 13, GREY, UiTheme.italic()))
	_line("Two requirements met gives a complete handover report. One gives a partial report. None gives a failed report." if c.end == 30
		else "Two requirements met earns a dated stores allocation and +1 morale. One met records partial completion. None met withholds the extra allocation and costs 1 morale. Battalion uses your record when assigning support.", 12, GREY, UiTheme.italic(), body)


## The week's battalion objectives (weeklyOrdersMarkup), a column each.
func _weekly_orders() -> void:
	var G := Game.G
	var w = G.week
	if w == null:
		return
	var monday: int = G.dayCount - (Command.weekday(G.dayCount) + 6) % 7
	_section("What Battalion asks before the relief on the night of %s" % long_date(Game.billets.relief_day()) if Game.billets.rotates() \
		else "What Battalion asks in the week of %s" % long_date(monday), "")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	for i in w.objectives.size():
		var o: Dictionary = w.objectives[i]
		if i:
			row.add_child(_upright())
		var column := _column(row)
		column.add_child(ink(ORDINALS[mini(i, ORDINALS.size() - 1)], 11, GREY, _spaced(UiTheme.bold(), 1)))
		column.add_child(ink(o.title, 20, INK, UiTheme.bold()))
		_set_type(o.detail, column)
		var progress := ink(Game.campaign.objective_progress(o), 14, GREY, UiTheme.italic())
		progress.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(progress)
		var done: bool = o.status == "complete"
		if done or o.status == "failed":
			column.add_child(ink("CARRIED OUT" if done else "NOT CARRIED OUT", 14, Color("#3f5a2a") if done else Color("#8a2d22"), UiTheme.heading_font()))
		column.add_child(rule(1, Color(RULE, 0.55)))
		column.add_child(ink("Reward: %s" % o.rewardText, 14, INK, UiTheme.bold()))
