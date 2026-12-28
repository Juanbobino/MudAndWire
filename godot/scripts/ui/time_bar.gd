class_name TimeBar
extends PanelContainer
## The clock's controls, top right, as on a film player: hold, run, and run
## fast. Resting the pointer on the last lets a slider down under it that sets
## how fast; the wheel does the same. Fighting always goes at its own pace.

const INK := Color("#d9cfae")
const FAINT := Color("#8d8871")
const LIT := Color("#f0d083")
const CELL := Vector2(34, 26)
const SLOWEST := 2
const FASTEST := 8
## The slider's box and its track, from its top.
const DROP := Vector2(34, 128)
const TRACK := Vector2(30, 112)
## Seconds the slider stays once the pointer has left it.
const STAY := 0.35

var hold: Control
var run: Control
var fast: Control
var slider: Control
## How fast "fast" is.
var pace := 4
var _dragging := false
var _left := 0.0
var _down := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.box(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.85), UiTheme.CHIP_BORDER, 5, 4, 3))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	add_child(row)
	hold = _cell(row, _draw_hold, func(): Game.G.running = false)
	run = _cell(row, _draw_run, func(): _go(1))
	fast = _cell(row, _draw_fast, func(): _go(pace))
	fast.gui_input.connect(_wheel)
	slider = Control.new()
	slider.top_level = true
	slider.size = DROP
	slider.visible = false
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.draw.connect(_draw_slider)
	slider.gui_input.connect(_slide)
	add_child(slider)


func _cell(row: Control, paint: Callable, action: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = CELL
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.draw.connect(paint.bind(c))
	c.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			action.call()
			c.accept_event())
	c.mouse_entered.connect(c.queue_redraw)
	c.mouse_exited.connect(c.queue_redraw)
	row.add_child(c)
	return c


## Fighting holds the clock at its own pace.
static func locked() -> bool:
	var G := Game.G
	return G.assault[0] != null or G.assault[1] != null or G.raid != null or G.attackPending


func _go(speed: int) -> void:
	Game.G.running = true
	Game.set_pace(1 if locked() else speed)


## Runs fast, or at the usual pace again (the watch key).
func toggle_fast() -> void:
	_go(1 if Game.G.timeSpeed > 1 and Game.G.running else pace)


func _set_pace(to: int) -> void:
	pace = clampi(to, SLOWEST, FASTEST)
	_go(pace)


func _wheel(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:
			_set_pace(pace + (1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1))
		(slider if slider.get_global_rect().has_point(get_global_mouse_position()) else fast).accept_event()


func _slide(e: InputEvent) -> void:
	_wheel(e)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
	if _dragging and (e is InputEventMouseMotion or e is InputEventMouseButton):
		_set_pace(roundi(remap(e.position.y, TRACK.y, TRACK.x, SLOWEST, FASTEST)))
		slider.accept_event()


func refresh(delta: float) -> void:
	var G := Game.G
	if G.timeSpeed > 1:
		pace = clampi(G.timeSpeed, SLOWEST, FASTEST)
	var shut := locked()
	fast.tooltip_text = "Fighting goes at its own pace" if shut else ""
	hold.tooltip_text = "Pause · " + UserSettings.key_label("pause")
	run.tooltip_text = "Run · " + UserSettings.key_label("pause")
	var at := get_global_mouse_position()
	var over := is_visible_in_tree() and not shut and (_dragging or fast.get_global_rect().has_point(at) \
		or (slider.visible and slider.get_global_rect().grow(6).has_point(at)))
	_left = STAY if over else maxf(0.0, _left - delta)
	_down = move_toward(_down, 1.0 if _left > 0.0 and not shut else 0.0, delta / 0.14)
	slider.visible = _down > 0.0 and is_visible_in_tree()
	slider.modulate.a = _down
	slider.global_position = Vector2(fast.global_position.x, global_position.y + size.y + 2.0 - 8.0 * (1.0 - _down))
	for c in [hold, run, fast, slider]:
		c.queue_redraw()


func _tone(c: Control, on: bool) -> Color:
	if on:
		return LIT
	return INK if c.get_global_rect().has_point(c.get_global_mouse_position()) else FAINT


func _draw_hold(c: Control) -> void:
	var tone := _tone(c, not Game.G.is_empty() and not Game.G.running)
	c.draw_rect(Rect2(11, 7, 4, 12), tone)
	c.draw_rect(Rect2(19, 7, 4, 12), tone)


static func _arrow(c: Control, x: float, tone: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([Vector2(x, 6), Vector2(x + 10, 13), Vector2(x, 20)]), tone)


func _draw_run(c: Control) -> void:
	_arrow(c, 13, _tone(c, not Game.G.is_empty() and Game.G.running and (Game.G.timeSpeed == 1 or locked())))


func _draw_fast(c: Control) -> void:
	if Game.G.is_empty():
		return
	var shut := locked()
	var tone := _tone(c, Game.G.running and Game.G.timeSpeed > 1 and not shut)
	if shut:
		tone.a = 0.35
	_arrow(c, 7, tone)
	_arrow(c, 17, tone)


func _draw_slider() -> void:
	slider.draw_style_box(UiTheme.box(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.94), UiTheme.CHIP_BORDER, 5, 0, 0), Rect2(Vector2.ZERO, DROP))
	var f := UiTheme.bold()
	slider.draw_string(f, Vector2(0, 18), "×%d" % pace, HORIZONTAL_ALIGNMENT_CENTER, DROP.x, 14, LIT)
	var x := DROP.x / 2.0
	var y := remap(pace, SLOWEST, FASTEST, TRACK.y, TRACK.x)
	slider.draw_rect(Rect2(x - 1.5, TRACK.x, 3, TRACK.y - TRACK.x), Color("#4c4a3b"))
	slider.draw_rect(Rect2(x - 1.5, y, 3, TRACK.y - y), LIT)
	slider.draw_circle(Vector2(x, y), 6.0, LIT, true, -1.0, true)
