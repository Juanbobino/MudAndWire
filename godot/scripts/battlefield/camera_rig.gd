class_name CameraRig
extends Node3D
## Orthographic battlefield camera with the original's two views:
## "top" looks straight down (2D); "angled" uses the 2.5D view's
## 10° turn and 52° elevation. Wheel or pinch zooms toward the pointer;
## middle-drag or right-drag pans.

const YAW := deg_to_rad(-10.0)
const ELEVATION := deg_to_rad(52.0)
const DISTANCE := 80.0
## Map area that should fill the screen, in map units.
const FIELD := Rect2(-150, 0, 1150, 520)
const ZOOM_MIN := 0.35
const ZOOM_MAX := 1.4

## The player has moved or zoomed the view himself.
signal taken

var camera: Camera3D
var view := "angled"
var zoom := 1.0
var focus := Vector3.ZERO
var _panning := false
## The size of the view when it was last set.
var _size := 0.0
## A glide back to the whole field (recenter): from, to, and how far along.
var _glide := {}
## How long the glide back takes, in seconds.
const GLIDE_TIME := 0.45
## The view counts as lost when the middle of the screen is off the field
## by more than this margin (map units).
const LOST_MARGIN := 50.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 400.0
	add_child(camera)
	reset_focus()
	get_viewport().size_changed.connect(_apply)


func reset_focus() -> void:
	var c := FIELD.get_center()
	focus = TrenchTerrain.world(c.x, c.y)
	zoom = 1.0
	_apply()


## Glides back to the whole field at the normal scale.
func recenter() -> void:
	var c := FIELD.get_center()
	taken.emit()
	glide_to(TrenchTerrain.world(c.x, c.y), 1.0)


## Glides to a view in so many seconds.
func glide_to(at: Vector3, scale: float, seconds := GLIDE_TIME) -> void:
	_glide = {"focus0": focus, "zoom0": zoom, "focus1": at, "zoom1": scale, "t": 0.0, "time": seconds}


## Sets the view at once (BattleCamera, frame by frame).
func look(at: Vector3, scale: float) -> void:
	_glide = {}
	focus = at
	zoom = scale
	_apply()


## The map area on the screen at zoom 1.
func map_size() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var tall := _fit_size()
	return Vector2(tall * vp.x / maxf(vp.y, 1.0), tall / (sin(ELEVATION) if view == "angled" else 1.0)) / TrenchTerrain.S


func recentering() -> bool:
	return not _glide.is_empty()


func _process(delta: float) -> void:
	if _glide.is_empty():
		return
	_glide.t = minf(1.0, _glide.t + delta / float(_glide.time))
	var k := smoothstep(0.0, 1.0, float(_glide.t))
	focus = (_glide.focus0 as Vector3).lerp(_glide.focus1, k)
	zoom = lerpf(_glide.zoom0, _glide.zoom1, k)
	_apply()
	if _glide.t >= 1.0:
		_glide = {}


## Whether the player has wandered off the battle: the middle of the screen
## is well beyond the field (the recenter hint shows).
func lost() -> bool:
	if not _glide.is_empty() or camera == null:
		return false
	var vp := get_viewport().get_visible_rect().size
	var centre := screen_to_map(vp / 2.0)
	return not FIELD.grow(LOST_MARGIN).has_point(centre)


func set_view(mode: String) -> void:
	view = mode
	_apply()


## Ortho size that fits the field to the window, scaled by zoom.
func _fit_size() -> float:
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var w := FIELD.size.x * TrenchTerrain.S
	var h := FIELD.size.y * TrenchTerrain.S
	if view == "angled":
		h *= sin(ELEVATION)
	return maxf(h, w / aspect) * 1.04


func _apply(freely := false) -> void:
	if camera == null:
		return
	camera.size = _fit_size() * zoom
	var basis := Basis()
	if view == "angled":
		basis = Basis(Vector3.UP, YAW) * Basis(Vector3.RIGHT, -ELEVATION)
	else:
		basis = Basis(Vector3.RIGHT, -PI / 2.0)
	var at := focus
	# Sliding at one scale, the view moves by whole screen pixels, counted from
	# the middle of the field: the picture is then the same picture, moved, and
	# nothing on it shimmers. While it zooms it moves freely.
	if not freely and is_equal_approx(camera.size, _size):
		var pixel := camera.size / maxf(get_window().size.y, 1.0)
		var c := FIELD.get_center()
		var gone := focus - TrenchTerrain.world(c.x, c.y)
		at += basis.x * (snappedf(gone.dot(basis.x), pixel) - gone.dot(basis.x))
		at += basis.y * (snappedf(gone.dot(basis.y), pixel) - gone.dot(basis.y))
	_size = camera.size
	camera.global_transform = Transform3D(basis, at + basis.z * DISTANCE)


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or event is InputEventMagnifyGesture:
		_glide = {}
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			taken.emit()
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_at(event.position, 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_at(event.position, 1.0 / 0.9)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed
	elif event is InputEventMagnifyGesture:
		# A trackpad pinch, toward the fingers.
		taken.emit()
		zoom_at(event.position, 1.0 / maxf(event.factor, 0.01))
	elif event is InputEventMouseMotion and _panning:
		taken.emit()
		var vp := get_viewport().get_visible_rect().size
		var per_pixel := camera.size / vp.y
		var right := camera.global_transform.basis.x
		var forward := Vector3(camera.global_transform.basis.y.x, 0.0, camera.global_transform.basis.y.z).normalized()
		if view == "top":
			forward = Vector3(0, 0, -1)
		var stretch := 1.0 / sin(ELEVATION) if view == "angled" else 1.0
		focus -= right * event.relative.x * per_pixel
		focus += forward * event.relative.y * per_pixel * stretch
		_apply()


## Zooms by `factor` (below 1 is in) about a screen point: the ground under
## the pointer stays under it, so you zoom in on wherever you point.
func zoom_at(screen: Vector2, factor: float) -> void:
	var before := screen_to_map(screen)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_apply()
	var after := screen_to_map(screen)
	focus += TrenchTerrain.world(before.x - after.x, before.y - after.y)
	_apply(true)


## Where a screen point meets the ground plane (y = 0), in map coordinates.
func screen_to_map(screen: Vector2) -> Vector2:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return TrenchTerrain.map_point(origin)
	var t := -origin.y / dir.y
	return TrenchTerrain.map_point(origin + dir * t)


func map_to_screen(p: Vector2, height := 0.0) -> Vector2:
	return camera.unproject_position(TrenchTerrain.world(p.x, p.y, height))
