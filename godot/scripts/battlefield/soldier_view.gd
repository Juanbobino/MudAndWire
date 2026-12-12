class_name SoldierView
extends Node3D
## One soldier on the battlefield: his sprite, ground shadow and selection ring,
## and the cigarette and smoke of a man having a smoke in a quiet trench.
## The sprite always faces the camera, like the original's upright figures.

const S := TrenchTerrain.S
## Seconds per walking frame.
const WALK_FRAME := 0.14
## The smoke cue (activitySvg): puffs rise from the cigarette in five steps over
## 2.8 s, staggered. Positions in map units from the soldier's centre, up negative.
const PUFFS := [[6.0, -15.0, 2.2, 0.0], [9.0, -20.0, 2.8, 0.8], [12.0, -26.0, 3.2, 1.6]]
const PUFF_CYCLE := 2.8

static var _frames: Dictionary = {}
static var _outlined: Dictionary = {}
## The selection glow by colour mode (--mw-select).
const SELECT_COLOURS := {"off": Color("#f1d77a"), "deuteranopia": Color("#f2edb6"), "protanopia": Color("#f2edb6"), "tritanopia": Color("#f7e3bd")}
## Texels added round each frame for the outline and glow.
const PAD := 6
const INK := Color("#171914")
static var _shadow_mesh: Mesh
static var _shadow_material: StandardMaterial3D
static var _ring_mesh: Mesh
static var _ring_material: StandardMaterial3D
static var _dot: Texture2D

var soldier_id := 0
var sprite: Sprite3D
var shadow: MeshInstance3D
var ring: MeshInstance3D
var _frame_key := ""
var _flip := false
var _walk_clock := 0.0
var _smoke: Node3D
var _selected := false
var _shown_selected := false
## The selected soldier's rounds and morale, under his feet (troopSvg).
var _status: Label3D
var _smoke_clock := 0.0


## Texture and placement for one sprite frame.
static func frame(key: String) -> Dictionary:
	if _frames.has(key):
		return _frames[key]
	var sheet_key := "gunner" if key.ends_with("gunner") else ("march" if key.contains("march") else key.get_slice("-", 0))
	var sheet: String = Config.SOLDIER_SHEETS[sheet_key]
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


## A frame with the original's battle-outline (a dark ink edge about .8 map
## units wide) and, when `glow` is set, the selection glow round it
## (drop-shadow(0 0 1px var(--mw-select))). Padded so nothing is clipped.
static func outlined(texture: Texture2D, map_per_texel: float, glow: Color = Color(0, 0, 0, 0)) -> Texture2D:
	var key := "%d/%s" % [texture.get_instance_id(), glow.to_html()]
	if _outlined.has(key):
		return _outlined[key]
	var source := texture.get_image()
	if source.is_compressed():
		source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	var w := source.get_width()
	var h := source.get_height()
	var out := Image.create(w + PAD * 2, h + PAD * 2, false, Image.FORMAT_RGBA8)
	var ink_r := maxf(1.0, 0.8 / map_per_texel)
	var glow_r := ink_r + 1.6 / map_per_texel
	var reach := mini(PAD, ceili(glow_r))
	var solid := PackedByteArray()
	solid.resize(w * h)
	for y in h:
		for x in w:
			solid[y * w + x] = 1 if source.get_pixel(x, y).a > 0.5 else 0
	# Distance to the figure, stamped out from its edge pixels only.
	var W := w + PAD * 2
	var H := h + PAD * 2
	var dist := PackedFloat32Array()
	dist.resize(W * H)
	dist.fill(99.0)
	var stamp: Array = []
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d := sqrt(dx * dx + dy * dy)
			if d <= glow_r:
				stamp.append(Vector3(dx, dy, d))
	for y in h:
		for x in w:
			if solid[y * w + x] == 0:
				continue
			var edge := x == 0 or y == 0 or x == w - 1 or y == h - 1 \
				or solid[y * w + x - 1] == 0 or solid[y * w + x + 1] == 0 or solid[(y - 1) * w + x] == 0 or solid[(y + 1) * w + x] == 0
			if not edge:
				continue
			for o in stamp:
				var k := (y + PAD + int(o.y)) * W + x + PAD + int(o.x)
				if o.z < dist[k]:
					dist[k] = o.z
	for y in H:
		for x in W:
			var best := dist[y * W + x]
			var c := Color(0, 0, 0, 0)
			if best <= ink_r:
				c = INK
			elif glow.a > 0.0 and best <= glow_r:
				c = Color(glow, glow.a * (1.0 - (best - ink_r) / (glow_r - ink_r)))
			var sx := x - PAD
			var sy := y - PAD
			if sx >= 0 and sy >= 0 and sx < w and sy < h:
				var p := source.get_pixel(sx, sy)
				if p.a > 0.0:
					c = c.blend(p)
			out.set_pixel(x, y, c)
	var result := ImageTexture.create_from_image(out)
	_outlined[key] = result
	return result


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
	_shadow_material.no_depth_test = true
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
	# The original draws its figures over the ground picture, so trench walls
	# never cut them; they are sorted back to front among themselves.
	sprite.no_depth_test = true
	sprite.render_priority = 1
	sprite.shaded = false
	sprite.double_sided = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)


## A small round texture for the smoke puffs and the cigarette's glow.
static func _dot_texture() -> Texture2D:
	if _dot == null:
		var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(4, 4))
				image.set_pixel(x, y, Color(1, 1, 1, 1.0 if d <= 3.6 else 0.0))
		_dot = ImageTexture.create_from_image(image)
	return _dot


static func _cue_sprite(colour: Color, size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = _dot_texture()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.double_sided = true
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.pixel_size = S * size / 8.0
	s.no_depth_test = true
	s.render_priority = 1
	s.modulate = colour
	s.set_meta("colour", colour)
	return s


func _build_smoke() -> void:
	_smoke = Node3D.new()
	add_child(_smoke)
	_smoke.add_child(_cue_sprite(Color("#d8c9a0"), 2.0))
	_smoke.add_child(_cue_sprite(Color("#e78b45"), 1.6))
	for p in PUFFS:
		_smoke.add_child(_cue_sprite(Color("#e1ded5"), p[2] * 2.0))


## Places the cigarette and puffs; offsets are in each sprite's own pixels.
func _update_smoke(on: bool, flip: bool, delta: float, light: Color) -> void:
	if not on:
		if _smoke != null:
			_smoke.visible = false
		return
	if _smoke == null:
		_build_smoke()
	_smoke.visible = true
	_smoke_clock += delta
	var dir := -1.0 if flip else 1.0
	var lift: float = Config.FEET_OFFSET + sprite.position.y / S
	var parts := _smoke.get_children()
	var places := [[2.0, -10.5], [4.5, -11.2]]
	for i in 2:
		var s: Sprite3D = parts[i]
		var scale := s.pixel_size / S
		s.offset = Vector2(places[i][0] * dir, lift - places[i][1]) / scale
		s.modulate = s.get_meta("colour") * light
	for i in PUFFS.size():
		var s: Sprite3D = parts[i + 2]
		var p: Array = PUFFS[i]
		var phase := floorf(fmod(_smoke_clock + p[3], PUFF_CYCLE) / PUFF_CYCLE * 5.0) / 5.0
		var scale := s.pixel_size / S
		s.offset = Vector2((p[0] + phase * 2.0) * dir, lift - p[1] + phase * 6.0) / scale
		var colour: Color = s.get_meta("colour") * light
		colour.a = 0.68 * (1.0 - phase)
		s.modulate = colour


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
		# Out of battle the men march with the rifle sloped on the shoulder.
		var gait := "-march" if marching(s) else "-walk"
		key = colour + gait + ("1" if int(_walk_clock / WALK_FRAME) % 2 == 0 else "2")
	elif s.wounded or pose_frame == "injured":
		key = colour + "-injured"
	elif pose_frame == "ready":
		key = colour + "-ready"
	if not pose.walk:
		_walk_clock = 0.0
	# Both sheets face right; the enemy is mirrored, and walkers turn to face their way.
	var flip: bool = (s.side == 1) != bool(pose.flip)
	if key != _frame_key or flip != _flip or _selected != _shown_selected:
		_frame_key = key
		_flip = flip
		_shown_selected = _selected
		var f := frame(key)
		var glow: Color = SELECT_COLOURS.get(UserSettings.colour_mode, SELECT_COLOURS.off) if _selected else Color(0, 0, 0, 0)
		sprite.texture = outlined(f.texture, f.pixel_size / S, glow)
		sprite.pixel_size = f.pixel_size
		sprite.flip_h = flip
		sprite.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
	sprite.modulate = light
	# An attacker dropping flat in the open for cover sinks low into the grass.
	sprite.position.y = -0.45 if pose.get("cover", false) else 0.0
	_update_status(s)
	var idle = Game.life.visible_idle(s) if s.side == 0 and s.alive and s.role == "line" else null
	_update_smoke(idle != null and idle.kind == "smoke" and not pose.walk, flip, delta, light)


## Walking out of battle: no assault, raid or attack forming, and the man is
## not one of the wave, a raider, a straggler falling back or a casualty.
static func marching(s: Dictionary) -> bool:
	var G := Game.G
	if G.assault[0] != null or G.assault[1] != null or G.attackPending or G.raid != null or G.eraid != null:
		return false
	return not s.get("wounded", false) and not (s.role in ["assault", "assaultAssembly", "retreat", "raid"])


## The original hides the ring and outlines the figure in the selection colour.
func set_selected(selected: bool) -> void:
	_selected = selected
	ring.visible = false
	if _status != null:
		_status.visible = selected


func _update_status(s: Dictionary) -> void:
	if not _selected or s.side != 0:
		if _status != null:
			_status.visible = false
		return
	if _status == null:
		_status = Label3D.new()
		_status.font_size = 40
		_status.pixel_size = 0.01
		_status.outline_size = 10
		_status.modulate = Color("#f1e3b9")
		_status.outline_modulate = Color("#24241d")
		_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status.no_depth_test = true
		_status.render_priority = 2
		_status.outline_render_priority = 1
		# Eleven map units below the feet (y 28 from the centre).
		_status.offset = Vector2(0, -11.0 * S / _status.pixel_size)
		add_child(_status)
	_status.visible = true
	_status.text = "MG crew" if s.role == "mg" else "%d/10 · %d%% morale" % [s.rounds, roundi(Game.soldier_morale(s))]
