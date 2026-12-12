class_name OptionCard
extends PanelContainer
## A choice button with a bold title and a smaller description beneath, like
## the original's setup buttons (.game-setup fieldset button).

signal pressed

var selected := false:
	set(value):
		selected = value
		_restyle()
var _hover := false


func _init(title: String, detail := "") -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var head := UiTheme.text_label(title, 14, UiTheme.TEXT, UiTheme.bold())
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	if detail != "":
		var small := UiTheme.text_label(detail, 12, UiTheme.SOFT)
		small.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(small)
	mouse_entered.connect(func():
		_hover = true
		_restyle())
	mouse_exited.connect(func():
		_hover = false
		_restyle())
	_restyle()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()


func _restyle() -> void:
	var fill := UiTheme.OPTION_ON if selected else (UiTheme.OPTION.lightened(0.08) if _hover else UiTheme.OPTION)
	var b := UiTheme.box(fill, UiTheme.GOLD if selected else UiTheme.OPTION_BORDER, 4, 10, 10)
	if selected:
		b.border_width_left = 4
	add_theme_stylebox_override("panel", b)
