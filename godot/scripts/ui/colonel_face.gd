class_name ColonelFace
extends PanelContainer
## The colonel in the corner of the screen: his face is the captain's standing
## with Battalion, from delighted to furious (Standing.mood). When the standing
## changes his expression melts into the next and the change is written beside
## him. He is drawn no taller than a soldier in the trench.

const SHEET := preload("res://assets/sprites/colonel.png")
const FACE := Vector2(40, 42)
const MELT := 0.5
const NOTE_TIME := 5.0
## The bar and the frame, from delighted to furious.
const TINTS: Array[Color] = [Color("#a9b35c"), Color("#94985a"), Color("#b39a5c"), Color("#b87a48"), Color("#b8452f")]

var mood := -1
var _from := -1
var _melt := 1.0
var _shown := -1.0
var _change := 0.0
var _note_for := 0.0
var _shake := 0.0
var _tour: Variant = null
var _face: Control
var _note: Label
var _frame: StyleBoxFlat


func _ready() -> void:
	_frame = UiTheme.box(Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.82), TINTS[2], 4, 5, 4, 1)
	add_theme_stylebox_override("panel", _frame)
	_face = Control.new()
	_face.custom_minimum_size = FACE + Vector2(0, 6)
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)
	_note = UiTheme.text_label("", 13, UiTheme.TEXT, UiTheme.bold(), false)
	_note.top_level = true
	_note.add_theme_constant_override("outline_size", 5)
	_note.add_theme_color_override("font_outline_color", Color("#17150f"))
	add_child(_note)


func _process(delta: float) -> void:
	if Game.G.is_empty():
		return
	var value: float = Game.standing.value()
	var now: int = Game.standing.mood()
	# A new or loaded game starts with his face as it is, without a change.
	if _shown < 0.0 or not is_same(_tour, Game.G):
		_tour = Game.G
		_shown = value
		mood = now
		_melt = 1.0
		_note_for = 0.0
	if not is_equal_approx(value, _shown):
		_change = value - _shown + (_change if _note_for > 0.0 else 0.0)
		_note_for = NOTE_TIME
		_shown = value
	if now != mood:
		_from = mood
		_melt = 0.0
		if now == Standing.MOODS.size() - 1:
			_shake = 0.6
		mood = now
	_melt = minf(1.0, _melt + delta / MELT)
	_shake = maxf(0.0, _shake - delta)
	_note_for = maxf(0.0, _note_for - delta)
	_note.visible = _note_for > 0.0 and roundi(_change) != 0
	if _note.visible:
		_note.text = "%+d" % roundi(_change)
		_note.add_theme_color_override("font_color", Color("#c3cf7a") if _change > 0.0 else Color("#e2795a"))
		_note.modulate.a = minf(1.0, _note_for)
		_note.global_position = global_position + Vector2(size.x + 7, size.y - 20)
	_frame.border_color = TINTS[mood]
	tooltip_text = "%s. Standing with Battalion: %d of 100.\nMeet orders, throw back attacks and take ground to please him. At 0 you are relieved of command." % [
		Standing.MOODS[mood][1], roundi(value)]
	_face.queue_redraw()


func _draw_face() -> void:
	if mood < 0:
		return
	var at := Vector2(roundf(sin(_shake * 55.0) * 2.0) if _shake > 0.0 else 0.0, 0)
	if _melt < 1.0 and _from >= 0:
		_face.draw_texture_rect_region(SHEET, Rect2(at, FACE), Rect2(Vector2(FACE.x * _from, 0), FACE))
	_face.draw_texture_rect_region(SHEET, Rect2(at, FACE), Rect2(Vector2(FACE.x * mood, 0), FACE), Color(1, 1, 1, _melt))
	var bar := Rect2(0, FACE.y + 3, FACE.x, 3)
	_face.draw_rect(bar, Color("#0e0d0a"))
	_face.draw_rect(Rect2(bar.position, Vector2(roundf(FACE.x * _shown / Standing.MAX), 3)), TINTS[mood])
