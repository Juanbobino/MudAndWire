class_name SectorSketch
extends Control
## A sector as a trench map would show it, drawn from its map file: our lines
## in blue and the enemy's in red, as the British sheets had them, with the
## wood, the houses, the shell holes, the lie of the land and any standing water.

const OURS := Color("#3d5a78")
const THEIRS := Color("#9a3b2a")
const GROUND := Color("#e6d6aa")
const LINE := Color("#8d7449")
const WATER := Color("#6f8f9c")
## The part of the field shown, in map units.
const FIELD := Rect2(30, 0, 940, 520)
var _shown := FIELD

var _map: FieldMap
var _sector: Dictionary


func _init(sector: Dictionary) -> void:
	_sector = sector
	_map = load(Config.MAPS[sector.map])
	_shown.end.x = _map.lines[5] + 35.0
	custom_minimum_size = Vector2(0, 104)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _at(p: Vector2) -> Vector2:
	return (p - _shown.position) / _shown.size * size


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	var random := RandomNumberGenerator.new()
	random.seed = hash(_sector.name)
	_hills()
	for i in _map.holes_field / 2:
		var p := _at(Vector2(random.randf_range(_map.lines[2] + 40, _map.lines[3] - 40), random.randf_range(20, 500)))
		draw_arc(p, random.randf_range(1.5, 3.0), 0, TAU, 9, Color(LINE, 0.75), 1.0, true)
	for field in _map.wheat:
		for i in int(field.size.x * 520.0 / 900.0):
			var p := _at(Vector2(random.randf_range(field.position.x, field.end.x), random.randf_range(10, 510)))
			draw_line(p, p + Vector2(1, -4), Color("#b08d3e"), 1.0, true)
	for wood in _map.woods:
		var wide := minf(wood.end.x, _map.lines[5] + 25.0) - wood.position.x
		for i in int(wide * 520.0 / 3600.0):
			var p := _at(Vector2(random.randf_range(wood.position.x, wood.position.x + wide), random.randf_range(20, 510)))
			draw_circle(p, 2.6, Color("#6d7548", 0.85))
			draw_line(p, p + Vector2(0, 5), Color("#5c5a32"), 1.0, true)
	for i in _map.trees / 2:
		var p := _at(Vector2(random.randf_range(_map.lines[2] + 60, _map.lines[3] - 60), random.randf_range(20, 500)))
		draw_line(p, p + Vector2(0, -6), Color("#5c5a32"), 1.2, true)
		draw_line(p + Vector2(-2.5, -3.5), p + Vector2(2.5, -5), Color("#5c5a32"), 1.0, true)
	for h in _map.houses:
		if h.y > 0.0 and h.y < 520.0:
			var at := _at(Vector2(h.x, h.y) - Ruins.HALF)
			draw_rect(Rect2(at, _at(Vector2(h.x, h.y) + Ruins.HALF) - at), Color("#4a3a30"))
	for p in _map.remains:
		if p.y > 0.0 and p.y < 520.0:
			draw_rect(Rect2(_at(p) - Vector2(2.5, 1.5), Vector2(5, 3)), Color("#4a3a30"))
	if _sector.get("wet", false):
		for i in 11:
			var p := _at(Vector2(random.randf_range(60, 420), random.randf_range(30, 490)))
			for k in 2:
				draw_line(p + Vector2(k * 2, k * 3), p + Vector2(9 - k * 2, k * 3), WATER, 1.3, true)
	var ways := _map.connections()
	var trenches := _map.trenches()
	for i in ways.size():
		draw_polyline(_way(ways[i]), Color(OURS if i % 2 == 0 else THEIRS, 0.75), 1.0, true)
	for t in trenches.size():
		var front := t == 2 or t == 3
		draw_polyline(_way(trenches[t]), OURS if t < 3 else THEIRS, 2.4 if front else 1.5, true)
	draw_rect(Rect2(Vector2.ZERO, size), LINE, false, 1.0)


func _way(path: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in Config.parse_path(path):
		out.append(_at(p))
	return out


## Short strokes down the slopes, thick where they are steep.
func _hills() -> void:
	if not _map.hilly():
		return
	for x in range(100, int(_map.lines[5]), 17):
		for y in range(20, 510, 40):
			var p := Vector2(x, y + (x % 3) * 9)
			var fall := _map.height_at(p + Vector2(8, 0)) - _map.height_at(p - Vector2(8, 0))
			if absf(fall) > 1.0:
				draw_line(_at(p - Vector2(7, 0)), _at(p + Vector2(7, 0)), Color(LINE, clampf(absf(fall) / 7.0, 0.3, 0.9)), 1.0 + absf(fall) * 0.12, true)
