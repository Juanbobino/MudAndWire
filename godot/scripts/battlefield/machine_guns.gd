class_name MachineGuns
extends Node3D
## The machine guns in their emplacements (machineGunSvg in the original): the
## water-cooled gun sprite standing upright at each gun position, facing the
## enemy, dimmed while our gun has no crew. Wrecked guns are part of the ground
## picture (MapArt.gun_wrecks).

const S := TrenchTerrain.S
const SHEET := "res://assets/sprites/machine-gun.png"
## The sprite's viewBox in the original (216 201 1344 621), on the sheet drawn at 1/4.
const REGION := Rect2(54.0, 50.25, 336.0, 155.25)
## Drawn 38 map units wide at x -12…26, y -10…7.558 from the gun position.
const WIDTH := 38.0
const LEFT := -12.0
const TOP := -10.0
const HEIGHT := 17.558
## The muzzle end stays on the ground (uprightAt(direction * 26, -6)).
const ANCHOR := Vector2(26.0, -6.0)
## The least the gun is drawn toward the camera, and how far every part of
## it must stand clear of the ground, in world units.
const MIN_PULL := 0.2
const CLEAR := 0.04

var ground: Callable
var _sprites: Dictionary = {}
## Per gun: [view direction, anchor, pull] last worked out.
var _pulls: Dictionary = {}
var _texture: AtlasTexture


func _sprite() -> Sprite3D:
	if _texture == null:
		_texture = AtlasTexture.new()
		_texture.atlas = load(SHEET)
		_texture.region = REGION
	var s := Sprite3D.new()
	s.texture = SoldierView.outlined(_texture, WIDTH / REGION.size.x)
	s.pixel_size = S * WIDTH / REGION.size.x
	# Upright in the east-west plane, so the barrel runs along the line of fire
	# toward the opposite trench; stretched so it stands as tall as a figure.
	s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	s.scale = Vector3(1.0, 1.0 / cos(deg_to_rad(52.0)), 1.0)
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.double_sided = true
	# Depth-tested like the soldiers, so a man in front of the gun is drawn in
	# front of it and one behind is hidden by it.
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	return s


## The end of the barrel in the scene. The drawing hangs from the muzzle
## anchor on the ground, as in the original, with its tripod below the ground
## line. To be depth-tested like the soldiers without the earth cutting into
## it, it is drawn nearer along the line of sight, which leaves it where it was
## on screen: just far enough that the whole lower edge of the picture clears
## the ground in front of it (the parapet and the trench wall), and no further,
## so a man standing in front of the gun still shows in front of it.
func muzzle_world(t: int, index: int, h = null) -> Vector3:
	var p: Dictionary = Game.combat.gun_position(t, index)
	var d: float = p.direction
	var at := Vector2(p.x + d * ANCHOR.x, p.y + ANCHOR.y)
	if h == null:
		h = ground.call(Vector2(p.x, p.y)) if ground.is_valid() else 0.0
	var spot := TrenchTerrain.world(at.x, at.y, h)
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return spot
	var toward := (camera.global_position - spot).normalized()
	var key := "%d:%d" % [t, index]
	var cached: Array = _pulls.get(key, [])
	if cached.is_empty() or not cached[0].is_equal_approx(toward) or not cached[1].is_equal_approx(spot):
		cached = [toward, spot, _pull(spot, toward, p.direction)]
		_pulls[key] = cached
	return spot + toward * cached[2]


## How far to bring the picture forward: every point of it that is drawn
## (sampled over the whole picture) must stand above the
## ground under it, with a little to spare.
func _pull(spot: Vector3, toward: Vector3, d: float) -> float:
	var stretch := 1.0 / cos(deg_to_rad(52.0))
	var need := MIN_PULL
	for i in 9:
		var x := lerpf(LEFT, LEFT + WIDTH, i / 8.0) - ANCHOR.x
		for j in 4:
			var y := lerpf(TOP, TOP + HEIGHT, j / 3.0) - ANCHOR.y
			# The point of the picture, before pulling: across the line of fire
			# by x, down by y (stretched as the picture is).
			var q := spot + Vector3(x * d * S, -y * stretch * S, 0.0)
			# Pulling by k moves q by toward * k; find the least k that lifts
			# it clear of the ground under its new place.
			var k := need
			for step in 24:
				var at := q + toward * k
				var g: float = ground.call(TrenchTerrain.map_point(at)) if ground.is_valid() else 0.0
				if at.y >= g + CLEAR:
					break
				k += 0.06
			need = maxf(need, k)
	return need


func refresh(light: Color) -> void:
	if Game.G.is_empty():
		return
	var seen := {}
	var per_pixel := WIDTH / REGION.size.x
	for t in 6:
		for gun in Game.combat.guns(t):
			if gun.mgDestroyed:
				continue
			var key := "%d:%d" % [t, gun.index]
			seen[key] = true
			var s: Sprite3D = _sprites.get(key)
			if s == null:
				s = _sprite()
				_sprites[key] = s
			var p: Dictionary = Game.combat.gun_position(t, gun.index)
			var d: float = p.direction
			var h: float = ground.call(Vector2(p.x, p.y)) if ground.is_valid() else 0.0
			s.position = muzzle_world(t, gun.index, h)
			# Offset of the sprite's centre from the muzzle anchor, in sprite pixels (y up).
			var centre := Vector2(LEFT + WIDTH / 2.0, TOP + HEIGHT / 2.0) - ANCHOR
			s.offset = Vector2(centre.x * d, -centre.y) / per_pixel
			s.flip_h = d < 0
			var crewed: bool = Game.owner(t) == 1 or not Game.combat.gun_crew(t, gun.index).is_empty()
			s.modulate = Color(light, 1.0 if crewed else 0.78)
	for key in _sprites.keys():
		if not seen.has(key):
			_sprites[key].queue_free()
			_sprites.erase(key)
