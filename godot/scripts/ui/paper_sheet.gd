class_name PaperSheet
extends Control
## A full-screen sheet of aged paper over the darkened battlefield, as the
## original's dispatches (.orders-paper-screen, .orders-paper): typewritten
## ink, a ruled title and scrolling when the page is taller than the window.

const MONTH_NAMES := {"Jan": "January", "Feb": "February", "Mar": "March", "Apr": "April", "May": "May", "Jun": "June",
	"Jul": "July", "Aug": "August", "Sep": "September", "Oct": "October", "Nov": "November", "Dec": "December"}

var paper: PanelContainer
var body: VBoxContainer
var _scroll: ScrollContainer


func _init(width := 760.0, pad := 36.0) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var centre := MarginContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("margin_top", 16)
	centre.add_theme_constant_override("margin_bottom", 16)
	_scroll.add_child(centre)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	centre.add_child(row)
	paper = PanelContainer.new()
	paper.custom_minimum_size = Vector2(width, 0)
	paper.add_theme_stylebox_override("panel", UiTheme.paper_box(pad))
	row.add_child(paper)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	paper.add_child(body)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(23 / 255.0, 23 / 255.0, 19 / 255.0, 0.8))


## "Thursday 1 June" for a campaign day (day 1 is Thursday 1 June 1916; the
## days before it fall in May).
static func long_date(day: int) -> String:
	if day >= 1:
		var parts := Command.date_text(day).split(" ")
		parts[2] = MONTH_NAMES.get(parts[2], parts[2])
		return " ".join(parts)
	return "%s %d May" % [Command.DAYS[posmod(3 + day, 7)], 31 + day]


func clear(reset_scroll := true) -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if reset_scroll:
		_scroll.scroll_vertical = 0


func ink(text: String, size := 14, colour := UiTheme.PAPER_INK, f: Font = null) -> Label:
	var label := UiTheme.text_label(text, size, colour, f if f != null else UiTheme.heading_font())
	return label


## The small spaced line above a title.
func kicker(text: String, parent: Control = null) -> Label:
	var label := ink(text, 10)
	var f := FontVariation.new()
	f.base_font = UiTheme.heading_font()
	f.spacing_glyph = 2
	label.add_theme_font_override("font", f)
	(parent if parent != null else body).add_child(label)
	return label


## The big centred title with a rule beneath (h2).
func title(text: String, size := 34) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	body.add_child(box)
	var label := ink(text.to_upper(), size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	box.add_child(rule(2, UiTheme.PAPER_RULE))


func rule(height := 1, colour := UiTheme.PAPER_RULE) -> ColorRect:
	var r := ColorRect.new()
	r.color = colour
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func heading(text: String, parent: Control = null, size := 16) -> Label:
	var label := ink(text, size)
	(parent if parent != null else body).add_child(label)
	return label


func para(text: String, parent: Control = null, size := 14, colour := UiTheme.PAPER_INK) -> Label:
	var label := ink(text, size, colour)
	label.add_theme_constant_override("line_spacing", 4)
	(parent if parent != null else body).add_child(label)
	return label


## A bordered inset on the paper (weekly orders, an objective card).
func inset(fill: Color, border: Color, radius := 6, pad := 12.0, parent: Control = null) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(fill, border, radius, pad, pad))
	(parent if parent != null else body).add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	return box


## The heavy dark button at the foot of a dispatch.
func paper_button(text: String, action: Callable, parent: Control = null) -> Button:
	var b := UiTheme.make_button(text, "paper", action)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(parent if parent != null else body).add_child(b)
	return b
