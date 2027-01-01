class_name CameraRig
extends Node3D
## Orthographic battlefield camera with the original's two views:
## "top" looks straight down (2D); "angled" uses the 2.5D view's
## 10° turn and 52° elevation. The player takes hold of the ground and drags it
## (Battlefield), or steers with the arrow keys; wheel or pinch zooms a little.
## The ground runs on past every side of the picture: the middle of the view
## stays over the field, and the end of the ground is never seen (limits).

const YAW := deg_to_rad(-10.0)
const ELEVATION := deg_to_rad(52.0)
const DISTANCE := 80.0
## Map area that should fill the screen, in map units.
const FIELD := Rect2(-150, 0, 1150, 520)
## Where the middle of the view may go: from the camp to the enemy's last line,
## where that is at 935.
const ROAM := Rect2(-130, 10, 1070, 500)
const ZOOM_MIN := 0.35
const ZOOM_MAX := 1.0
## How fast the arrow keys move the view: screen heights a second.
const STEER := 0.9
## How soon the view comes to rest once the ground is let go, and how soon a
## turn of the wheel has done its work (share a second).
const REST := 6.0
const WHEEL := 14.0

## The player has moved or zoomed the view himself.
signal taken

var camera: Camera3D
var view := "angled"
var zoom := 1.0
var focus := Vector3.ZERO
## Whether the arrow keys move the view now (Main).
var steered: Callable
## The ground is held by the pointer.
var held := false
## How far it was dragged since the last frame, and how fast the view goes on
## (screen pixels a second).
var _dragged := Vector2.ZERO
var _speed := Vector2.ZERO
## What is left of a turn of the wheel, and where the pointer was.
var _wheel := 0.0
var _wheel_at := Vector2.ZERO
## The size of the view when it was last set.
var _size := 0.0
## A glide back to the whole field (recenter): from, to, and how far along.
var _glide := {}
## How long the glide back takes, in seconds.
const GLIDE_TIME := 0.45


func _ready() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 400.0
	add_child(camera)
	reset_focus()
	get_viewport().size_changed.connect(func():
		_keep_in()
		_apply())


func reset_focus() -> void:
	var c := FIELD.get_center()
	focus = TrenchTerrain.level(c.x, c.y)
	zoom = 1.0
	_apply()


## Glides back to the whole field at the normal scale.
func recenter() -> void:
	var c := FIELD.get_center()
	taken.emit()
	_speed = Vector2.ZERO
	_wheel = 0.0
	glide_to(TrenchTerrain.level(c.x, c.y), 1.0)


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
		_move(delta)
		return
	_glide.t = minf(1.0, _glide.t + delta / float(_glide.time))
	var k := smoothstep(0.0, 1.0, float(_glide.t))
	focus = (_glide.focus0 as Vector3).lerp(_glide.focus1, k)
	zoom = lerpf(_glide.zoom0, _glide.zoom1, k)
	_apply()
	if _glide.t >= 1.0:
		_glide = {}


## The player's own moves: the ground dragged and let go, the arrow keys, the
## wheel.
func _move(delta: float) -> void:
	if absf(_wheel) > 0.001:
		var turn := _wheel * (1.0 - exp(-WHEEL * delta))
		_wheel -= turn
		zoom_at(_wheel_at, exp(turn))
	if held:
		_speed = _speed.lerp(_dragged / maxf(delta, 0.001), 0.4)
		_dragged = Vector2.ZERO
		return
	var way := Vector2.ZERO
	if steered.is_valid() and steered.call():
		way = Vector2(int(Input.is_key_pressed(KEY_LEFT)) - int(Input.is_key_pressed(KEY_RIGHT)),
			int(Input.is_key_pressed(KEY_UP)) - int(Input.is_key_pressed(KEY_DOWN)))
	if way != Vector2.ZERO:
		_speed = _speed.lerp(way.normalized() * get_viewport().get_visible_rect().size.y * STEER, 1.0 - exp(-10.0 * delta))
	else:
		_speed *= exp(-REST * delta)
	if _speed.length() > 4.0:
		pan(_speed * delta)
	else:
		_speed = Vector2.ZERO


## Takes hold of the ground, to drag it.
func hold() -> void:
	held = true
	_dragged = Vector2.ZERO
	_speed = Vector2.ZERO
	_glide = {}


## Lets it go: the view runs on a little and comes to rest.
func let_go() -> void:
	held = false


## Drags the held ground by so many screen pixels.
func drag(by: Vector2) -> void:
	_dragged += by
	pan(by)


## Moves the ground on the screen by so many pixels, as far as it goes.
func pan(by: Vector2) -> void:
	taken.emit()
	var per_pixel := camera.size / get_viewport().get_visible_rect().size.y
	var basis := camera.global_transform.basis
	var forward := Vector3(basis.y.x, 0.0, basis.y.z).normalized() if view == "angled" else Vector3(0, 0, -1)
	focus -= basis.x * by.x * per_pixel
	focus += forward * by.y * per_pixel * (1.0 / sin(ELEVATION) if view == "angled" else 1.0)
	_keep_in()
	_apply()


## Where the middle of the view may be at this zoom: over the field, and far
## enough in for the ground to fill the picture to its corners.
func limits() -> Rect2:
	var half := map_size() * zoom / 2.0
	var turn := absf(YAW) if view == "angled" else 0.0
	var reach := Vector2(half.x * cos(turn) + half.y * sin(turn), half.x * sin(turn) + half.y * cos(turn))
	var room := TrenchTerrain.REGION.grow(-TrenchTerrain.STEP)
	# High ground stands higher on the screen than its place on the plane.
	var roam := ROAM.grow_side(SIDE_RIGHT, Config.XS[5] - 935.0).grow_side(SIDE_TOP, Config.map.top() / sin(ELEVATION)).grow_side(SIDE_BOTTOM, -Config.map.bottom() / sin(ELEVATION))
	var from := roam.position.max(room.position + reach)
	var to := roam.end.min(room.end - reach)
	# A window too wide or tall for that: the middle of what there is.
	for axis in 2:
		if from[axis] > to[axis]:
			from[axis] = clampf((from[axis] + to[axis]) / 2.0, roam.position[axis], roam.end[axis])
			to[axis] = from[axis]
	return Rect2(from, to - from)


func _keep_in() -> void:
	var r := limits()
	var at := TrenchTerrain.map_point(focus)
	focus = TrenchTerrain.level(clampf(at.x, r.position.x, r.end.x), clampf(at.y, r.position.y, r.end.y), focus.y)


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
		var gone := focus - TrenchTerrain.level(c.x, c.y)
		at += basis.x * (snappedf(gone.dot(basis.x), pixel) - gone.dot(basis.x))
		at += basis.y * (snappedf(gone.dot(basis.y), pixel) - gone.dot(basis.y))
	_size = camera.size
	camera.global_transform = Transform3D(basis, at + basis.z * DISTANCE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			_glide = {}
			taken.emit()
			_wheel_at = event.position
			_wheel = clampf(_wheel + (-0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.1), -0.5, 0.5)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				hold()
			else:
				let_go()
	elif event is InputEventMagnifyGesture:
		# A trackpad pinch, toward the fingers.
		_glide = {}
		taken.emit()
		zoom_at(event.position, 1.0 / maxf(event.factor, 0.01))
	elif event is InputEventPanGesture:
		# Two fingers on a trackpad push the ground.
		_glide = {}
		pan(-event.delta * 12.0)
	elif event is InputEventMouseMotion and held and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		drag(event.relative)


## Zooms by `factor` (below 1 is in) about a screen point: the ground under
## the pointer stays under it, so you zoom in on wherever you point.
func zoom_at(screen: Vector2, factor: float) -> void:
	var before := _on_plane(screen)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_apply()
	var after := _on_plane(screen)
	focus += TrenchTerrain.level(before.x - after.x, before.y - after.y)
	_keep_in()
	_apply(true)


## The spot of the field under a screen point, in map coordinates.
func screen_to_map(screen: Vector2) -> Vector2:
	var p := _on_plane(screen)
	if TrenchTerrain.hills.is_empty() or view == "top":
		return p
	# Nearer along the line of sight by as much as the land there rises.
	var out := camera.global_transform.basis.z
	var at := p
	for i in 6:
		at = p + Vector2(out.x, out.z) / out.y * TrenchTerrain.hill_at(at) * TrenchTerrain.LIFT / TrenchTerrain.S
	return at


## Where a screen point meets the level plane the camera moves on.
func _on_plane(screen: Vector2) -> Vector2:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return TrenchTerrain.map_point(origin)
	var t := -origin.y / dir.y
	return TrenchTerrain.map_point(origin + dir * t)


func map_to_screen(p: Vector2, height := 0.0) -> Vector2:
	return camera.unproject_position(TrenchTerrain.world(p.x, p.y, height))
