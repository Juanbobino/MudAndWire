class_name ArmyPrint
extends RefCounted
## The army's printed matter, for the company journal: the type of a General
## Staff booklet of 1915 (Old Standard, more heavily inked, as cheap presses
## did), rubber stamps, a signature, and slips of paper laid on the page.

const VIOLET := Color("#54407c")
const RED := Color("#96281e")
const PEN := Color("#22253a")

static var _made := {}


## Old Standard with more ink, drawn wider or narrower, and spaced.
static func _type(key: String, base: Font, ink: float, wide := 1.0, spacing := 0) -> Font:
	if not _made.has(key):
		var f := FontVariation.new()
		f.base_font = base
		f.variation_embolden = ink
		f.variation_transform = Transform2D(Vector2(wide, 0), Vector2(0, 1), Vector2.ZERO)
		f.spacing_glyph = spacing
		_made[key] = f
	return _made[key]


## Running text.
static func text() -> Font:
	return _type("text", UiTheme.body(), 0.3)


static func slanted() -> Font:
	return _type("slanted", UiTheme.italic(), 0.3)


## The booklet's title, "TRENCH WARFARE."
static func title() -> Font:
	return _type("title", UiTheme.body(), 0.9, 1.06, 3)


## Its second line, tall and narrow.
static func narrow() -> Font:
	return _type("narrow", UiTheme.body(), 0.8, 0.8, -2)


## The heavy narrow capitals at the head of a form.
static func form() -> Font:
	return _type("form", UiTheme.bold(), 0.3, 0.8, -2)


## Small heavy capitals.
static func caps() -> Font:
	return _type("caps", UiTheme.bold(), 0.2, 1.05, 1)


## A rubber stamp: a few lines in a frame, set down a little crooked, its ink
## uneven.
class Stamp extends Control:
	var lines: Array
	var colour: Color
	var tilt: float
	var type_size: int
	var _box: Vector2

	func _init(said: Array, ink: Color, crooked := -0.04, letters := 13) -> void:
		lines = said
		colour = ink
		tilt = crooked
		type_size = letters
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wide := 0.0
		for l in lines:
			wide = maxf(wide, ArmyPrint.caps().get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, type_size).x)
		_box = Vector2(wide + type_size * 1.3, lines.size() * type_size * 1.3 + type_size * 0.6)
		custom_minimum_size = _box + Vector2(absf(tilt) * _box.y, absf(tilt) * _box.x)

	func _draw() -> void:
		draw_set_transform(size / 2.0, tilt)
		var frame := Rect2(-_box / 2.0, _box)
		draw_rect(frame, Color(colour, 0.75), false, 1.6, true)
		for i in lines.size():
			draw_string(ArmyPrint.caps(), Vector2(frame.position.x, frame.position.y + type_size * (1.3 + i * 1.3)), lines[i],
				HORIZONTAL_ALIGNMENT_CENTER, _box.x, type_size, Color(colour, 0.85))


## A postmark: a ring with a place around it and the date across.
class Postmark extends Control:
	var place: String
	var date: Array
	var colour: Color

	func _init(where: String, when: Array, ink := Color("#2d2a2c")) -> void:
		place = where
		date = when
		colour = Color(ink, 0.65)
		custom_minimum_size = Vector2(78, 78)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var middle := size / 2.0
		draw_arc(middle, 37.0, 0, TAU, 64, colour, 1.6, true)
		draw_arc(middle, 23.0, 0, TAU, 48, Color(colour, 0.4), 1.0, true)
		var f := ArmyPrint.caps()
		var step := 0.262
		for i in place.length():
			var a := (i - (place.length() - 1) / 2.0) * step - 0.2
			draw_set_transform(middle + Vector2(sin(a), -cos(a)) * 26.5, a)
			draw_string(f, Vector2(-5, 0), place[i], HORIZONTAL_ALIGNMENT_CENTER, 10, 10, colour)
		draw_set_transform(middle, -0.2)
		for i in date.size():
			draw_string(f, Vector2(-23, -4 + i * 13), date[i], HORIZONTAL_ALIGNMENT_CENTER, 46, 11, colour)


## The captain's name, written across the corner of the cover.
class Signature extends Control:
	const STROKES := [
		[[34, 28], [20, 20], [8, 34], [12, 58], [28, 62], [40, 48], [46, 40], [42, 56], [50, 56], [58, 42], [60, 56], [68, 54], [74, 40]],
		[[84, 72], [92, 30], [104, 6], [108, 14], [96, 44], [92, 60], [102, 46], [112, 42], [110, 56], [122, 50], [128, 40], [130, 54], [140, 48], [148, 26], [156, 10], [150, 36], [148, 54], [162, 46], [186, 40]],
		[[18, 82], [70, 72], [130, 68], [184, 62], [150, 74], [118, 80]],
	]

	func _init() -> void:
		custom_minimum_size = Vector2(200, 100)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_set_transform(Vector2(6, 62), -0.3)
		for stroke in STROKES:
			var line := PackedVector2Array()
			for i in stroke.size() - 1:
				var p: Array = []
				for k in range(i - 1, i + 3):
					var at: Array = stroke[clampi(k, 0, stroke.size() - 1)]
					p.append(Vector2(at[0], at[1]))
				for k in 8:
					line.append(p[1].cubic_interpolate(p[2], p[0], p[3], k / 8.0))
			draw_polyline(line, Color(ArmyPrint.PEN, 0.85), 1.7, true)


## The line under an entry on a form.
class Dots extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(0, 3)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := 0.0
		while x < size.x:
			draw_rect(Rect2(x, 1, 1.5, 1.5), Color("#30271c", 0.7))
			x += 4.0


## A slip of paper lying on the page, its lower edge cut unevenly.
static func slip(colour: Color, number: int) -> PanelContainer:
	var p := PanelContainer.new()
	var b := StyleBoxEmpty.new()
	b.set_content_margin_all(16)
	b.content_margin_bottom = 24
	p.add_theme_stylebox_override("panel", b)
	p.draw.connect(func():
		var random := RandomNumberGenerator.new()
		random.seed = number
		var edge := PackedVector2Array([Vector2.ZERO, Vector2(p.size.x, 0)])
		var n := ceili(p.size.x / 16.0)
		for i in range(n, -1, -1):
			edge.append(Vector2(p.size.x * i / n, p.size.y - random.randf_range(0.0, 3.0)))
		for k in 3:
			p.draw_colored_polygon(Transform2D(0.0, Vector2(1 + k, 2 + k)) * edge, Color(0.12, 0.08, 0.03, 0.13))
		p.draw_colored_polygon(edge, colour)
		wear(p, p.size, number, 90, 0)
		p.draw_line(Vector2(0, p.size.y * 0.5), Vector2(p.size.x, p.size.y * 0.5), Color(0.3, 0.22, 0.1, 0.13)))
	return p


## Specks in cheap paper, and the marks of wet hands and mugs.
static func wear(on: CanvasItem, size: Vector2, number: int, specks: int, stains: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = number
	for i in specks:
		on.draw_rect(Rect2(random.randf() * (size.x - 3.0), random.randf() * (size.y - 4.0), random.randf_range(1.0, 3.0), 1.0), Color(0.3, 0.2, 0.08, random.randf_range(0.06, 0.2)))
	for i in stains:
		var at := Vector2(random.randf_range(0.12, 0.88) * size.x, random.randf_range(0.1, 0.9) * size.y)
		var across := random.randf_range(20.0, 46.0)
		var turn := random.randf() * TAU
		for ring in 9:
			var blot := PackedVector2Array()
			for k in 28:
				var a := TAU * k / 28.0
				var r := across * (1.0 - ring * 0.05) * (1.0 + 0.14 * sin(a * 3.0 + turn) + 0.08 * sin(a * 5.0 - turn))
				blot.append((at + Vector2(cos(a) * r, sin(a) * r * 0.6)).clamp(Vector2.ZERO, size - Vector2(0, 4)))
			if not Geometry2D.triangulate_polygon(blot).is_empty():
				on.draw_colored_polygon(blot, Color(0.36, 0.21, 0.08, 0.012))
