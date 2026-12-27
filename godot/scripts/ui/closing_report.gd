class_name ClosingReport
extends PanelContainer
## The end of a command in three pages: the field newspaper's dispatch, the
## roll of those who did not come home, and the service record.
## Ports mwClosingMarkup() and its pages (service-record-and-closing.js).

signal new_battle_requested

const PAGES: Array[String] = ["article", "memorial", "record"]
const TITLES := {"article": "01 The dispatch", "memorial": "02 Remembrance", "record": "03 Service record"}

var page := "article"
var training := false
var _nav := {}
var _scroll: ScrollContainer
var _body: VBoxContainer
var _back: Button
var _next: Button


func _ready() -> void:
	custom_minimum_size = Vector2(640, 0)
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	box.add_child(nav)
	for key in PAGES:
		var b := Button.new()
		b.text = TITLES[key]
		b.toggle_mode = true
		b.pressed.connect(func(): show_page(key))
		nav.add_child(b)
		_nav[key] = b
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 470)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	var foot := HBoxContainer.new()
	box.add_child(foot)
	_back = Button.new()
	_back.pressed.connect(func(): show_page(PAGES[maxi(0, PAGES.find(page) - 1)]))
	foot.add_child(_back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	_next = Button.new()
	_next.pressed.connect(func():
		if page == "record" or training:
			new_battle_requested.emit()
		else:
			show_page(PAGES[PAGES.find(page) + 1]))
	foot.add_child(_next)


func open(is_training := false) -> void:
	training = is_training
	visible = true
	show_page("article")


func show_page(key: String) -> void:
	page = key
	for k in _nav:
		_nav[k].set_pressed_no_signal(k == page)
		_nav[k].visible = not training
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	if training:
		_heading("The practice battle has ended", 22)
		_text("You can begin a regular campaign with fresh soldiers and stores. The training exercise does not carry over.")
		_back.visible = false
		_next.text = "New battle"
		return
	call("_build_" + page)
	UiTheme.settle(self)
	_back.visible = page != "article"
	_back.text = "← " + ("Dispatch" if page == "memorial" else "Remembrance")
	_next.text = "Remember the men →" if page == "article" else ("View service record →" if page == "memorial" else "New battle")


func _heading(text: String, size := 14) -> Label:
	var label := UiTheme.heading(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(600, 0)
	_body.add_child(label)
	return label


func _text(text: String, muted := false) -> Label:
	var label := UiTheme.muted(text, 13) if muted else Label.new()
	if not muted:
		label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(600, 0)
	_body.add_child(label)
	return label


func _build_article() -> void:
	var a := Game.campaign.closing_article()
	_verdict()
	_text("FIELD EDITION · BRITISH EXPEDITIONARY FORCE · THE FRONT LINE CHRONICLE · %s" % a.date, true)
	_heading(a.title, 24)
	_text("A captain's final return from the front-line sector · Day %d" % Game.G.dayCount, true)
	_text(a.body)
	var quote := _text("“There will be an empty place at stand-to. There will be a name we still turn to call.” — from the captain's closing notes")
	quote.add_theme_color_override("font_color", UiTheme.ACCENT)
	_heading("Captain's final dispatch", 13)
	_text(a.dispatch)
	_text("Fictional field newspaper · compiled from this game's company records.", true)


## Battalion's grade, and what went into it, beside the toll it cost.
func _verdict() -> void:
	var v: Dictionary = Game.G.get("verdict", Game.standing.final_verdict())
	_text("BATTALION'S VERDICT", true)
	var title := _heading(String(v.title), 22)
	title.add_theme_color_override("font_color", Color("#e8c77a") if v.passed else Color("#e09a7c"))
	_text(String(v.text))
	if not v.lines.is_empty():
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 16)
		_body.add_child(grid)
		for row in v.lines:
			var label := UiTheme.muted(row[0], 13)
			label.custom_minimum_size = Vector2(320, 0)
			grid.add_child(label)
			var value := Label.new()
			value.text = str(row[1])
			grid.add_child(value)
	var f := Game.campaign.closing_facts()
	_text("Whatever the grade, %d of the company did not come home." % (f.dead.size() + f.missing.size()) if f.dead.size() + f.missing.size() > 0 \
		else "Whatever the grade, every man of the company is accounted for.", true)


func _build_memorial() -> void:
	var f := Game.campaign.closing_facts()
	_text("THE COMPANY ROLL", true)
	_heading("Those who did not come home", 22)
	_text("They shared the same mud, the same waiting, the same hope of another morning. These are the men whose loss was entered in your company's journal.", true)
	_heading("%d recorded dead · %d missing or unaccounted for" % [f.dead.size(), f.missing.size()], 13)
	if f.dead.is_empty():
		_text("No deaths have been confirmed. The men listed below remain unaccounted for." if not f.missing.is_empty() \
			else "Every life is still accounted for. No deaths were recorded under your command.")
	else:
		_heading("In remembrance", 13)
		for r in f.dead:
			_text("%s — %s%s" % [r.name, r.cause, " · Day %d" % r.day if r.day else ""])
	if not f.missing.is_empty():
		_heading("Still awaited", 13)
		_text("Missing, captured, or left behind. Their fate has not been confirmed.", true)
		for r in f.missing:
			_text("%s — %s%s" % [r.name, r.cause, " · Day %d" % r.day if r.day else ""])
	_text("Their names remain in the book.", true)


func _build_record() -> void:
	_text("BATTALION ARCHIVE · FINAL COMPANY RETURN", true)
	_heading("The service record", 22)
	_text("Final stocks and surviving personnel at stand-down. Exact enemy losses were not established.", true)
	for group in Game.campaign.closing_stats():
		_heading(group[0], 13)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 16)
		_body.add_child(grid)
		for row in group[1]:
			var label := UiTheme.muted(row[0], 13)
			label.custom_minimum_size = Vector2(320, 0)
			grid.add_child(label)
			var value := Label.new()
			value.text = str(row[1])
			grid.add_child(value)
