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
## How far the gun is drawn toward the camera, in world units.
const PULL := 0.9

var ground: Callable
var _sprites: Dictionary = {}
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
## line; to be depth-tested like the soldiers without the mud cutting into it,
## it is drawn PULL nearer along the line of sight, which leaves it exactly
## where it was on screen.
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
	return spot + (camera.global_position - spot).normalized() * PULL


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
