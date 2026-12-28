class_name FirstDayTour
extends PanelContainer
## A short tour on a player's first day in the line: six plain notes at
## the top of the screen, each with Next and Skip, shown once per player
## (UserSettings.toured).

const NOTES := [
	["Your sector", "Your three trenches are on the left. The enemy holds the three on the right; everything behind their front line lies in fog."],
	["Looking about", "Drag the ground with the mouse to move along the line, or use the arrow keys. The wheel looks a little closer. Escape opens the menu, with the settings and the way out."],
	["Your men", "Click a soldier, or hold Shift and drag a box round several. Right-click a trench to send them there along the communication trenches."],
	["Orders", "Click the tents, the field guns, a dugout or a machine gun to open its orders. Whatever you have open is outlined in yellow."],
	["Seeing into the fog", "A scout raid at night, a patrol, or a friendly spotter plane lifts the fog for a while. What they saw stays behind as rumours once it closes."],
	["Going over", "Select front-line riflemen and order an assault: a rush, a steady advance or a cautious one. Scout first, for a rush only pays against a thinly held trench. Tab opens the Company Journal; a dispatch sums up each day at dusk."],
]

var _step := 0
var _title: Label
var _text: Label
var _count: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.box(Color("#22251df2"), Color("#8e895f"), 6, 16.0, 12.0))
	custom_minimum_size = Vector2(520, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	_title = UiTheme.text_label("", 16, UiTheme.HEADING, UiTheme.heading_font(), false)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_count = UiTheme.text_label("", 12, UiTheme.MUTED, null, false)
	top.add_child(_count)
	_text = UiTheme.text_label("", 14, UiTheme.TEXT)
	_text.custom_minimum_size = Vector2(488, 0)
	column.add_child(_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	row.add_child(UiTheme.make_button("Skip", "order", finish))
	row.add_child(UiTheme.make_button("Next", "order", _next))
	visible = false


func begin() -> void:
	_step = 0
	_show()
	visible = true


func _show() -> void:
	_title.text = NOTES[_step][0]
	_text.text = NOTES[_step][1]
	_count.text = "%d / %d" % [_step + 1, NOTES.size()]


func _next() -> void:
	_step += 1
	if _step >= NOTES.size():
		finish()
	else:
		_show()


func finish() -> void:
	visible = false
	UserSettings.toured = true
	UserSettings.save()
