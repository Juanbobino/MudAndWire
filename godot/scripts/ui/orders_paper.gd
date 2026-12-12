class_name OrdersPaper
extends PaperSheet
## ORDERS OF THE WEEK, the field dispatch that opens each battle and each new
## week (ordersBriefingOverlay in aiming-and-tour-end.js).

signal acknowledged


func _init() -> void:
	super(760.0, 36.0)


func open() -> void:
	_build()
	visible = true


func _build() -> void:
	clear()
	var G := Game.G
	kicker("BRITISH EXPEDITIONARY FORCE · FIELD DISPATCH")
	title("Orders of the week")
	heading("Sector instructions · %s" % long_date(G.dayCount))
	para("Captain, these orders come from battalion headquarters. You must abide by them at all costs; our victory is on the line. The weekly casualty ceiling counts confirmed deaths; wounded or missing men do not count. Assault and casualty orders may demand different choices. The casualty ceiling counts confirmed deaths; wounded men do not count. Assault orders and casualty limits may demand different choices.")
	if G.tour != null:
		_tour_orders()
	_weekly_orders()
	para("Report conditions at the command tent. Delivery dates may change if routes are disrupted.")
	paper_button("ACKNOWLEDGE ORDERS", _acknowledge)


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
	var box := inset(UiTheme.PAPER_SECTION, UiTheme.PAPER_SECTION_BORDER)
	kicker("OPERATION PERIOD · DAYS %d–%d" % [c.start, c.end], box)
	heading(c.title, box)
	para(c.brief, box, 12)
	para("Deadline · End of Day %d, %s." % [c.end, long_date(c.end)], box, 12)
	for i in c.goals.size():
		var goal := inset(UiTheme.PAPER_CARD, UiTheme.PAPER_CARD_BORDER, 5, 9, box)
		heading(c.goals[i][0], goal, 12)
		para(c.goals[i][1], goal, 11, Color("#493a2c"))
		var progress: String = ("Met at review" if review.goals[i].met else "Unmet at review") if review != null else Game.campaign.goal_progress(t.chapter, i)
		para(progress, goal, 10, Color("#493a2c"))
	para("Two requirements met gives a complete handover report. One gives a partial report. None gives a failed report." if c.end == 30
		else "Two requirements met earns a dated stores allocation and +1 morale. One met records partial completion. None met withholds the extra allocation and costs 1 morale. Battalion uses your record when assigning support.", box, 11)


## The week's battalion objectives (weeklyOrdersMarkup).
func _weekly_orders() -> void:
	var G := Game.G
	var w = G.week
	if w == null:
		return
	var monday: int = G.dayCount - (Command.weekday(G.dayCount) + 6) % 7
	var box := inset(UiTheme.PAPER_SECTION, UiTheme.PAPER_SECTION_BORDER)
	var head := HBoxContainer.new()
	box.add_child(head)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(left)
	kicker("BATTALION ORDERS · WEEK OF", left)
	heading(long_date(monday), left)
	var note := ink("New orders every Monday", 10, UiTheme.PAPER_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for o in w.objectives:
		var card := inset(UiTheme.PAPER_CARD, UiTheme.PAPER_CARD_BORDER, 5, 9, grid)
		card.custom_minimum_size = Vector2(196, 0)
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		card.add_child(top)
		var name := ink(o.title, 11, Color("#302317"), UiTheme.heading_font())
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name)
		var state := "REWARDED" if o.status == "complete" else ("MISSED" if o.status == "failed" else "IN PROGRESS")
		var tag := ink(state, 9, Color("#51402b"))
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(tag)
		para(o.detail, card, 10, Color("#493a2c"))
		para(Game.campaign.objective_progress(o), card, 10, Color("#493a2c"))
		card.add_child(rule(1, Color("#3b3d32")))
		var reward := HBoxContainer.new()
		card.add_child(reward)
		var small := ink("REWARD", 8, UiTheme.PAPER_MUTED)
		small.autowrap_mode = TextServer.AUTOWRAP_OFF
		small.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward.add_child(small)
		var what := ink(o.rewardText, 9, Color("#43542c"))
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward.add_child(what)
