class_name AtmosphereOverlay
extends Control
## Weather and background life drawn over the visible battlefield, as in the
## original's atmosphere layer (atmosphere-and-audio.js): rain streaks and
## splashes with the overcast light, distant shellbursts on the horizon,
## shells passing overhead, a spotter plane and its shadow. It also schedules
## the ambient sounds. All of this is harmless scenery: it never touches the rules.
## Sizes are in map units, scaled by the camera's zoom.

var rig: CameraRig
## The spotter plane's pixel sheet: two propeller frames and the shadow.
const PLANE_SHEET := "res://assets/sprites/plane.png"
const PLANE_SIZE := Vector2(76, 62)
## Map units to one plane pixel: the spotter reads a few soldiers long.
const PLANE_PIXEL := 1.1

var clock := 0.0
var rain_amount := 0.0
var rain_slant := 0.0
var flashes: Array = []
var shells: Array = []
var planes: Array = []
var thuds: Array = []
var _next_flash := 0.0
var _next_shell := 0.0
var _next_plane := 0.0
## Seconds before an enemy assault when sounds from their rear begin.
const REAR_WARNING := 240.0
var _hate_day := -1
var _next_rear_sound := 0.0
var _next_creak := 0.0
var _next_boot := 0.0
var _next_drop := 0.0
var _bugle_day := 0
var _random := RandomNumberGenerator.new()
var _paint := RandomNumberGenerator.new()
## How much the rain darkens the daylight (rainLightLevels shade), for the battlefield lights.
var rain_shade := 0.0
var _haze: ColorRect
var _streaks: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_haze = ColorRect.new()
	_haze.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_haze.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_haze)
	_streaks = Control.new()
	_streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streaks.draw.connect(_draw_rain)
	add_child(_streaks)
	Game.game_started.connect(reset)
	reset()


## Ports atmosphereState(): a fresh schedule for each battle.
func reset() -> void:
	_random.seed = 0x19160601
	clock = 0.0
	rain_amount = 1.0 if not Game.G.is_empty() and Game.is_rain() else 0.0
	rain_slant = (Game.G.wind if not Game.G.is_empty() else 0) * 0.2
	flashes.clear()
	shells.clear()
	planes.clear()
	thuds.clear()
	_next_flash = 12.0 + _random.randf() * 18.0
	_next_shell = 35.0 + _random.randf() * 35.0
	_next_plane = 120.0 + _random.randf() * 130.0
	_next_creak = 13.0 + _random.randf() * 24.0
	_next_boot = 0.0
	_next_drop = 0.0
	_bugle_day = 0


func _live() -> bool:
	return not Game.G.is_empty() and Game.G.running and Game.G.result == ""


## Screen pixels per map unit at the current zoom.
func _k() -> float:
	if rig == null or rig.camera == null:
		return 1.0
	return (rig.map_to_screen(Vector2(100, 260)) - rig.map_to_screen(Vector2(0, 260))).length() / 100.0


# ---------- schedule (atmosphereStep) ----------

func _process(delta: float) -> void:
	if Game.G.is_empty():
		return
	var G := Game.G
	var dt := minf(0.08, delta)
	var live := _live()
	var bg: bool = Sound.settings.backgroundEffects
	if live:
		clock += dt
		var target := 1.0 if Game.is_rain() else 0.0
		var fade := dt / (1.5 if target > 0 else 2.4)
		rain_amount = clampf(rain_amount + clampf(target - rain_amount, -fade, fade), 0.0, 1.0)
		rain_slant += (G.wind * 0.2 - rain_slant) * minf(1.0, dt * 1.2)
		var phase := Game.day_phase()
		var busy: bool = G.assault.any(func(a): return a != null) or G.attackPending
		var rain := Game.is_rain()
		# The evening hate: at dusk the guns all along the front open up for a
		# minute or two on the back areas, as both sides did out of habit.
		if G.dayMinute >= 18.0 * 60.0 and G.dayMinute < 18.5 * 60.0 and _hate_day != G.dayCount and bg:
			_hate_day = G.dayCount
			Game.msg("Dusk: the evening hate. Guns all along the front fire on the back areas for a while.")
			for i in 12:
				var side := -1 if _random.randf() < 0.35 else 1
				var at := clock + i * 6.0 + _random.randf() * 4.0
				flashes.append({"at": at, "side": side, "height": 0.04 + _random.randf() * 0.27})
				thuds.append({"at": at + 1.0 + _random.randf() * 1.5, "pan": side * 0.8})
		if phase == "DAWN" and _bugle_day != G.dayCount:
			_bugle_day = G.dayCount
			Sound.ambient("bugle")
		if bg:
			if clock >= _next_flash:
				var side := -1 if _random.randf() < 0.5 else 1
				flashes.append({"at": clock, "side": side, "height": 0.04 + _random.randf() * 0.27})
				thuds.append({"at": clock + 1.1 + _random.randf() * 1.7, "pan": side * 0.8})
				# The midday lull: the guns along the front fall quieter.
				var hour: float = G.dayMinute / 60.0
				var lull := 1.8 if hour >= 11.0 and hour < 15.0 and not busy else 1.0
				_next_flash = clock + ((8.0 if busy else 22.0) + _random.randf() * (13.0 if busy else 35.0)) * lull
			if clock >= _next_shell:
				shells.append({"at": clock, "height": 0.08 + _random.randf() * 0.27, "duration": 1.7})
				Sound.ambient("overhead", 0.35)
				_next_shell = clock + 45.0 + _random.randf() * 65.0
			if clock >= _next_plane:
				if phase != "NIGHT" and not rain and G.fog < 0.2 and planes.is_empty():
					planes.append({"at": clock, "duration": 18.0 + _random.randf() * 7.0,
						"direction": -1 if _random.randf() < 0.5 else 1, "height": 0.12 + _random.randf() * 0.35})
				_next_plane = clock + 130.0 + _random.randf() * 160.0
			for thud in thuds:
				if thud.at <= clock and not thud.get("done", false):
					Sound.ambient("thud", thud.pan)
					thud.done = true
		else:
			flashes.clear()
			shells.clear()
			planes.clear()
			thuds.clear()
		var walking: bool = G.men.any(func(s): return s.alive and s.side == 0 and s.role in ["move", "rotation", "assault", "medic", "rescue"])
		if walking and clock >= _next_boot:
			Sound.ambient("boot", _random.randf() * 0.6 - 0.3)
			_next_boot = clock + 0.7 + _random.randf() * 0.6
		if rain and clock >= _next_drop:
			Sound.ambient("drop", _random.randf() * 1.6 - 0.8)
			_next_drop = clock + 0.18 + _random.randf() * 0.65
		# Before an enemy assault, sounds carry from behind their lines: a
		# whistle, digging, an engine. Heard, not seen, through the fog.
		var coming: bool = G.ai.timer > 0.0 and G.ai.timer < REAR_WARNING and not busy \
			and G.assault[1] == null
		if coming and clock >= _next_rear_sound:
			Sound.ambient(["far_whistle", "far_digging", "far_engine"][_random.randi() % 3], 0.55 + _random.randf() * 0.35)
			_next_rear_sound = clock + 7.0 + _random.randf() * 9.0
		if clock >= _next_creak:
			Sound.ambient("creak", _random.randf() * 1.4 - 0.7)
			_next_creak = clock + 18.0 + _random.randf() * 35.0
	flashes = flashes.filter(func(e): return clock - e.at < 1.3 or e.at > clock)
	shells = shells.filter(func(e): return clock - e.at < e.duration)
	planes = planes.filter(func(e): return clock - e.at < e.duration)
	thuds = thuds.filter(func(e): return not e.get("done", false))
	var plane_progress := -1.0
	if not planes.is_empty():
		plane_progress = (clock - planes[0].at) / planes[0].duration
	Sound.mix(delta, plane_progress if live else -1.0)
	# Rain light (rainLightLevels): overcast by day, little change at night.
	var night := clampf(Game.night_strength() / 0.68, 0.0, 1.0)
	rain_shade = rain_amount * 0.46 * (1.0 - night * 0.72)
	var haze := rain_amount * 0.035 * (1.0 - night * 0.85)
	_haze.color = Color(Color("#afb7b1"), haze)
	_haze.visible = haze > 0.001
	queue_redraw()
	_streaks.queue_redraw()


# ---------- drawing (atmosphereContent, rainPaths) ----------

func _draw() -> void:
	if Game.G.is_empty() or not Sound.settings.backgroundEffects:
		return
	var k := _k()
	var size := get_viewport_rect().size
	var night := clampf(Game.night_strength() / 0.68, 0.0, 1.0)
	for flash in flashes:
		var age: float = clock - flash.at
		if age < 0.0:
			continue
		var fade := maxf(0.0, 1.0 - age / 1.3)
		var x: float = 8.0 * k if flash.side < 0 else size.x - 8.0 * k
		var y: float = size.y * flash.height
		var at := Transform2D(0.0, Vector2(k, k), 0.0, Vector2(x, y))
		draw_set_transform_matrix(at)
		draw_colored_polygon(_points([-5, 8, -14, -3, -6, 0, -3, -14, 2, -4, 11, -10, 7, 0, 18, 6, 8, 8]), Color(Color("#d88739"), fade))
		draw_colored_polygon(_points([-3, 7, -7, -2, 0, 1, 3, -8, 6, 5]), Color(Color("#ffe2a0"), fade))
		_ellipse(Vector2(0, -4), 14.0 + age * 19.0, 7.0 + age * 12.0, Color(Color("#665440"), 0.45 * fade))
		draw_set_transform_matrix(Transform2D.IDENTITY)
		if age < 0.24:
			var w := 80.0 * k
			draw_rect(Rect2(0.0 if flash.side < 0 else size.x - w, 0, w, size.y), Color(Color("#ffe2a0"), (1.0 - age / 0.24) * (0.018 + night * 0.045)))
	for shell in shells:
		var p := minf(1.0, (clock - shell.at) / shell.duration)
		var sx := size.x + 35.0 * k
		var tx := -35.0 * k
		var x := sx + (tx - sx) * p
		var y: float = size.y * shell.height - sin(p * PI) * 45.0 * k
		draw_line(Vector2(x + 18.0 * k, y + 2.0 * k), Vector2(x, y), Color(Color("#b7a078"), 0.36), maxf(1.0, 0.8 * k))
	for plane in planes:
		var p := minf(1.0, (clock - plane.at) / plane.duration)
		var d: float = plane.direction
		var sx := -35.0 * k if d > 0 else size.x + 35.0 * k
		var tx := size.x + 35.0 * k if d > 0 else -35.0 * k
		var pos := Vector2(sx + (tx - sx) * p, size.y * plane.height)
		pos.y += sin(clock * 1.3 + plane.height * 20.0) * 2.0 * k
		# The pixel biplane as the camera sees it, from above and to the south
		# (tools/make_plane_sprite.py), its propeller
		# turning, and its shadow on the mud below and behind it.
		var scale := PLANE_PIXEL * k
		var light_tint := Color(1, 1, 1).darkened(night * 0.45 + rain_shade * 0.5)
		var flip := Vector2(d * scale, scale)
		var frame := int(clock * 18.0) % 2
		draw_set_transform_matrix(Transform2D(0.0, flip, 0.0, pos + Vector2(30.0, 62.0) * k))
		draw_texture_rect_region(_plane_sheet(), Rect2(-PLANE_SIZE / 2.0, PLANE_SIZE), Rect2(Vector2(PLANE_SIZE.x * 2.0, 0.0), PLANE_SIZE), Color(1, 1, 1, 0.8))
		draw_set_transform_matrix(Transform2D(0.0, flip, 0.0, pos))
		draw_texture_rect_region(_plane_sheet(), Rect2(-PLANE_SIZE / 2.0, PLANE_SIZE), Rect2(Vector2(PLANE_SIZE.x * frame, 0.0), PLANE_SIZE), light_tint)
		draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_rain() -> void:
	if rain_amount < 0.001:
		return
	var k := _k()
	var size := get_viewport_rect().size
	_paint.seed = 0x7261696e
	var w := size.x / k
	var h := size.y / k
	var count := clampi(roundi(w * h / 3000.0), 150, 340)
	var height := h + 40.0
	var width := w + 80.0
	var widths := [0.65, 0.8, 0.95]
	var alphas := [0.12, 0.21, 0.3]
	var colour := Color("#c9d2d0")
	for i in count:
		var depth := i % 3
		var speed := 185.0 + depth * 65.0 + _paint.randf() * 50.0
		var length := 3.5 + depth * 1.8 + _paint.randf() * 3.0
		var travel := _paint.randf() * height + clock * speed
		var y := -20.0 + fmod(travel, height)
		var x := -40.0 + fposmod(_paint.randf() * width + rain_slant * travel, width)
		var a := Vector2(x, y) * k
		var b := Vector2(x + rain_slant * length, y + length) * k
		_streaks.draw_line(a, b, Color(colour, minf(1.0, alphas[depth] * 2.2) * rain_amount), maxf(1.0, widths[depth] * k * 1.2))
	for i in 24:
		var x := _paint.randf() * w
		var y := _paint.randf() * h
		var phase := fmod(clock * 0.9 + _paint.randf() * 3.0, 1.0)
		if phase > 0.22:
			continue
		var radius := 0.8 + phase * 5.0
		var pts := PackedVector2Array([Vector2(x - radius, y) * k, Vector2(x, y - 0.6) * k, Vector2(x + radius, y) * k])
		_streaks.draw_polyline(pts, Color(colour, 0.45 * rain_amount), maxf(1.0, 0.9 * k))


static var _plane_texture: Texture2D


static func _plane_sheet() -> Texture2D:
	if _plane_texture == null:
		_plane_texture = load(PLANE_SHEET)
	return _plane_texture


func _points(values: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, values.size(), 2):
		out.append(Vector2(values[i], values[i + 1]))
	return out


func _ellipse(centre: Vector2, rx: float, ry: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(centre + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, colour)
