class_name FieldSlip
extends Control
## The slip of paper in the top left corner, torn off a message pad: the date
## and the hour, and a line on the weather and how things stand.

const PAD := Vector2(12, 7)
const INK := Color("#3b2e20")
const ALARM := Color("#8a2d22")
const SIZES := [15, 13]

var date := ""
var word := ""
## Something is afoot: the line is written in red.
var urgent := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh(dispatch: bool) -> void:
	var G := Game.G
	var now := "%s · %s" % [PaperSheet.long_date(G.dayCount), Game.clock_text()]
	var said := standing(dispatch)
	var hot: bool = G.assault[0] != null or G.assault[1] != null or Game.buildup.expected_text() != ""
	if now == date and said == word and hot == urgent:
		return
	date = now
	word = said
	urgent = hot
	size = Vector2(maxf(_wide(0), _wide(1)) + PAD.x * 2.0 + 8.0, 46.0)
	queue_redraw()


## The weather, then what is going on, in plain words.
static func standing(dispatch: bool) -> String:
	var G := Game.G
	var h: float = G.dayMinute / 60.0
	var sky := "Thunder" if Game.is_storm() else ("Heavy rain" if Game.is_rain() else ("Mist on the wire" if G.get("fog", 0.0) > 0.2 \
		else ("Clear night" if h < 4.5 or h >= 21.0 else "Fair")))
	var what := "all quiet"
	if dispatch:
		what = "evening dispatch"
	elif G.assault[0] != null:
		what = "our men are over the top"
	elif G.assault[1] != null:
		what = "they are coming over"
	elif Game.buildup.expected_text() != "":
		what = Game.buildup.expected_text().to_lower()
	elif G.raid != null:
		what = "a party out in front"
	elif G.standTo:
		what = "standing to"
	return "%s, %s%s" % [sky, what, "" if G.running or dispatch else " · clock held"]


func _font(line: int) -> Font:
	return UiTheme.heading_font() if line == 0 else UiTheme.italic()


func _wide(line: int) -> float:
	return _font(line).get_string_size(date if line == 0 else word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[line]).x


func _draw() -> void:
	# Torn along the foot.
	var edge := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0)])
	var n := ceili(size.x / 7.0)
	for i in range(n, -1, -1):
		edge.append(Vector2(size.x * i / n, size.y - (4.0 if i % 2 else 0.0) - 2.0 * absf(sin(i * 12.9898))))
	draw_colored_polygon(Transform2D(0.0, Vector2(2, 3)) * edge, Color(0, 0, 0, 0.35))
	draw_colored_polygon(edge, Color("#ddcda6"))
	draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color("#a88f62"))
	draw_line(Vector2(PAD.x - 4.0, 0), Vector2(PAD.x - 4.0, size.y - 6.0), Color("#b8604a", 0.45))
	draw_string(_font(0), Vector2(PAD.x + 4.0, 19), date, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[0], INK)
	draw_string(_font(1), Vector2(PAD.x + 4.0, 36), word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZES[1], ALARM if urgent else Color("#5c4932"))
