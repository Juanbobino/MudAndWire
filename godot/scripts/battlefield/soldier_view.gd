class_name SoldierView
extends Node3D
## One soldier on the battlefield: his sprite, ground shadow and selection ring.
## The sprite always faces the camera, like the original's upright figures.

const S := TrenchTerrain.S
## Seconds per walking frame.
const WALK_FRAME := 0.14

static var _frames: Dictionary = {}
static var _shadow_mesh: Mesh
static var _shadow_material: StandardMaterial3D
static var _ring_mesh: Mesh
static var _ring_material: StandardMaterial3D

var soldier_id := 0
var sprite: Sprite3D
var shadow: MeshInstance3D
var ring: MeshInstance3D
var _frame_key := ""
var _flip := false
var _walk_clock := 0.0


## Texture and placement for one sprite frame.
static func frame(key: String) -> Dictionary:
	if _frames.has(key):
		return _frames[key]
	var sheet: String = Config.SOLDIER_SHEETS["gunner" if key.ends_with("gunner") else key.get_slice("-", 0)]
	var vb: Array = Config.FRAME_VIEWBOX[key]
	var m: Array = Config.FRAME_METRICS[key]
	var atlas := AtlasTexture.new()
	atlas.atlas = load(sheet)
	atlas.region = Rect2(vb[0] / Config.SHEET_SCALE, vb[1] / Config.SHEET_SCALE, vb[2] / Config.SHEET_SCALE, vb[3] / Config.SHEET_SCALE)
	var map_per_pixel: float = m[3] / (vb[3] / Config.SHEET_SCALE)
	# Centre of the frame relative to the feet, in sprite pixels (y up).
	var centre := Vector2(m[0] + m[2] * 0.5, -(m[1] + m[3] * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {
		"texture": atlas,
		"pixel_size": S * map_per_pixel,
		"offset": centre / map_per_pixel,
	}
	return _frames[key]


static func _shared_meshes() -> void:
	if _shadow_mesh:
		return
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.01
	disc.radial_segments = 20
	_shadow_mesh = disc
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.albedo_color = Color(0.118, 0.102, 0.082, 0.42)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.74
	torus.rings = 24
	torus.ring_segments = 4
	_ring_mesh = torus
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.albedo_color = Color("#f1d77a")
	_ring_material.no_depth_test = true
	_ring_material.render_priority = 2


func _init(id: int) -> void:
	soldier_id = id
	_shared_meshes()
	shadow = MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.scale = Vector3(0.9, 1.0, 0.45)
	shadow.position = Vector3(0.05, 0.01, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	ring = MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_material
	ring.scale = Vector3(1.0, 0.05, 0.6)
	ring.position.y = 0.03
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	sprite = Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.double_sided = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)


## Updates the sprite from the soldier's state and position.
func refresh(s: Dictionary, pose: Dictionary, delta: float, light: Color) -> void:
	var colour := "blue" if s.side == 0 else "red"
	var key := colour + "-stand"
	# Duties pick a pose: prone sleepers, a man on a stretcher, a digger bent to work.
	var pose_frame: String = pose.get("frame", "")
	if s.role == "mg":
		key = colour + "-gunner"
	elif pose_frame in ["prone", "stretcher"]:
		key = colour + "-" + pose_frame
	elif pose.walk:
		_walk_clock += delta
		key = colour + ("-walk1" if int(_walk_clock / WALK_FRAME) % 2 == 0 else "-walk2")
	elif s.wounded or pose_frame == "injured":
		key = colour + "-injured"
	elif pose_frame == "ready":
		key = colour + "-ready"
	if not pose.walk:
		_walk_clock = 0.0
	# Both sheets face right; the enemy is mirrored, and walkers turn to face their way.
	var flip: bool = (s.side == 1) != bool(pose.flip)
	if key != _frame_key or flip != _flip:
		_frame_key = key
		_flip = flip
		var f := frame(key)
		sprite.texture = f.texture
		sprite.pixel_size = f.pixel_size
		sprite.flip_h = flip
		sprite.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
	sprite.modulate = light
	# An attacker dropping flat in the open for cover sinks low into the grass.
	sprite.position.y = -0.45 if pose.get("cover", false) else 0.0


func set_selected(selected: bool) -> void:
	ring.visible = selected
