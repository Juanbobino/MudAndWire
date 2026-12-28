class_name MachineGuns
extends Node3D
## The machine guns in their emplacements (machineGunSvg in the original): the
## water-cooled gun sprite standing upright at each gun position, facing the
## enemy, dimmed while our gun has no crew. A destroyed gun lies there as a
## wreck until it is rebuilt, on scorched ground (GroundPieces).

const S := TrenchTerrain.S
const SHEET := "res://assets/sprites/machine-gun.png"
## The gun knocked out (tools/make_gun_wreck_sprite.py), at the same scale.
const WRECK := preload("res://assets/sprites/machine-gun-wreck.png")
## `by` for a wreck, beside -1 (nobody at the grips) and the two sides.
const WRECKED := -2
## The sprite's viewBox in the original (216 201 1344 621), on the sheet drawn at 1/4.
const REGION := Rect2(54.0, 50.25, 336.0, 155.25)
## Drawn 38 map units wide at x -12…26, y -10…7.558 from the gun position.
const WIDTH := 38.0
const LEFT := -12.0
const TOP := -10.0
const HEIGHT := 17.558
## The muzzle end stays on the ground (uprightAt(direction * 26, -6)).
const ANCHOR := Vector2(26.0, -6.0)
## The tripod's feet, in the picture's coordinates (the middle of its legs,
## at the bottom edge).
const FEET := Vector2(6.0, TOP + HEIGHT)
## The middle of its two wooden grips, in the same coordinates.
const GRIPS := Vector2(-5.1, -5.5)
## How far out from the trench line the tripod stands (map units): the
## picture's reach from grips to tripod plus the gunner's own reach.
const STAND_OUT := 24.0
## How much higher than his feet (relief units) the gun must stand for the
## gunner's hands to fall on its grips.
const HANDS_ABOVE := 12.5
## Map units down the line that look the same as one relief unit of height
## from the camera (LIFT / S × cot 52°).
const SCREEN_TRADE := 1.624 * 0.7813
const NUDGE := 0.06
## How far the chosen gun's glow reaches beyond its outline, in picture texels.
const GLOW_TEXELS := 12
## The picture has several texels to a screen pixel, at any zoom. Read one at a
## time, others come up with every step of a zoom and the gun glitters; so each
## screen pixel takes the mean of all the texels under it, and no more than
## those, which keeps the dark outline (the smaller copies are from _steady).
const SHADER := "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_prepass_alpha;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}
void fragment() {
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 whole = vec2(textureSize(sheet, 0));
	float wide = max(length(dx * whole), length(dy * whole));
	float lod = max(0.0, log2(max(wide, 1e-5)) - 1.0);
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 at = UV + (float(i % 2) - 0.5) * 0.5 * dx + (float(i / 2) - 0.5) * 0.5 * dy;
		vec4 c = textureLod(sheet, at, lod);
		sum += vec4(c.rgb * c.a, c.a) * 0.25;
	}
	ALBEDO = sum.rgb / max(sum.a, 1e-4) * COLOR.rgb;
	ALPHA = sum.a * COLOR.a;
}
"
static var _shader: Shader

## The gun blown apart. It comes to bits that turn over in the air and come
## down as the wreck has them: each [its part of the gun's picture, its middle
## where it lands, degrees turned by then, height squashed to, how high it is
## thrown, seconds in the air]. Gun and wreck are drawn in the same frame, so
## both are in the picture's own texels, y down.
const PIECES := [
	[Rect2(76, 66, 188, 89), Vector2(178, 132), 0.0, 0.5, 22.0, 0.45],
	[Rect2(0, 66, 76, 90), Vector2(44, 126), -450.0, 1.0, 90.0, 0.7],
	[Rect2(36, 0, 123, 66), Vector2(104, 54), -342.0, 1.0, 150.0, 0.85],
	[Rect2(159, 0, 177, 66), Vector2(222, 100), 380.0, 1.0, 210.0, 1.0],
]
## When the last piece is down and the wreck lies there.
const BLAST_TIME := 1.0

var ground: Callable
var effects: CombatEffects
## The blasts under way, "T:I" to {node, parts, age}; and the guns last seen
## whole, so only one lost before our eyes goes up.
var _blasts := {}
var _whole := {}
static var _piece_art: Array[Texture2D] = []
var _sprites: Dictionary = {}
var _texture: AtlasTexture


func _sprite() -> Sprite3D:
	if _texture == null:
		_texture = AtlasTexture.new()
		_texture.atlas = load(SHEET)
		_texture.region = REGION
	var s := Sprite3D.new()
	_show(s, SoldierView.outlined(_texture, WIDTH / REGION.size.x))
	s.pixel_size = S * WIDTH / REGION.size.x
	# Upright in the east-west plane, so the barrel runs along the line of fire
	# toward the opposite trench; stretched so it stands as tall as a figure.
	s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	s.scale = Vector3(1.0, 1.0 / cos(deg_to_rad(52.0)), 1.0)
	s.shaded = false
	s.double_sided = true
	# Depth-tested like the soldiers, so a man in front of the gun is drawn in
	# front of it and one behind is hidden by it.
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(s)
	return s


## Where the gun's tripod stands, on the map. The gunner keeps his place on
## the trench floor (Game.machine_gun_crew_spot) and the gun stands on the
## open ground just beyond the parapet, where its grips meet his hands: out
## by the reach of the picture from grips to tripod, and as far down the
## line as the camera's 52 degrees need for the gun standing higher than him
## to be drawn at his hands (the view is orthographic, so this holds at every
## zoom). The sandbags and the trodden pad are laid round this point.
static func stand_point(t: int, index: int) -> Vector2:
	var y := operator_y(index)
	if TrenchTerrain.heights.is_empty():
		return TrenchTerrain.across(t, y + 16.0, STAND_OUT).p if t >= 0 else Vector2.ZERO
	var under := TrenchTerrain.relief_at(TrenchTerrain.across(t, y, 0.0).p)
	var dy := 16.0
	var p := Vector2.ZERO
	for i in 3:
		p = TrenchTerrain.across(t, y + dy, STAND_OUT).p
		dy = SCREEN_TRADE * (TrenchTerrain.relief_at(p) - under - HANDS_ABOVE)
	return p


## The row of the gun's operator (machineGunCrewSpot(), slot 0).
static func operator_y(index: int) -> float:
	var gun_y: float = Combat.GUN_POSITIONS[index] if index < Combat.GUN_POSITIONS.size() else Combat.GUN_POSITIONS[0]
	var best: float = Config.BILLET_ROWS[0]
	for y in Config.BILLET_ROWS:
		if absf(y - (gun_y - 6.0)) < absf(best - (gun_y - 6.0)):
			best = y
	return best


## The tripod's feet in the scene, on the ground at the stand point.
func feet_world(t: int, index: int) -> Vector3:
	var p := stand_point(t, index)
	var h: float = ground.call(p) if ground.is_valid() else 0.0
	return TrenchTerrain.world(p.x, p.y, h)


## The end of the barrel in the scene: the rounds leave from here.
func muzzle_world(t: int, index: int, _h = null) -> Vector3:
	var d: float = Game.combat.gun_position(t, index).direction
	var stretch := 1.0 / cos(deg_to_rad(52.0))
	return feet_world(t, index) + Vector3((ANCHOR.x - FEET.x) * d * S, (FEET.y - ANCHOR.y) * stretch * S, 0.0) + _nudge()


## The gun's grips in the scene, where the gunner's hands go.
func grips_world(t: int, index: int) -> Vector3:
	var d: float = Game.combat.gun_position(t, index).direction
	var stretch := 1.0 / cos(deg_to_rad(52.0))
	return feet_world(t, index) + Vector3((GRIPS.x - FEET.x) * d * S, (FEET.y - GRIPS.y) * stretch * S, 0.0) + _nudge()


## A hair toward the camera, so the feet never flicker into the mud.
func _nudge() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return Vector3.ZERO
	return camera.global_transform.basis.z * NUDGE


## The gun whose orders are open ("mg:T:I") glows yellow round its outline.
var _lit := ""


static var _glow_textures := {}
## The guns being worked, "T:I", and by which side: Battlefield keeps it.
var held := {}
static var _held_textures := {}
## Where the gunner's fists close round the two grips, in picture texels, and
## the colour of each side's hands.
const FISTS: Array[Rect2i] = [Rect2i(40, 34, 18, 14), Rect2i(65, 32, 18, 14)]
## The far arm, reaching past the near grip to the other.
const SLEEVE := Rect2i(54, 34, 14, 10)
const SKIN: Array[Color] = [Color("#efd0b3"), Color("#efd0b3")]


## Shows a picture on a sprite, read as SHADER does.
static func _show(s: Sprite3D, texture: Texture2D) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	if s.material_override == null:
		s.material_override = ShaderMaterial.new()
		s.material_override.shader = _shader
	s.texture = _steady(texture)
	s.material_override.set_shader_parameter("sheet", s.texture)


static var _steadied := {}


## A picture with its smaller copies, made once. What is clear takes the colour
## beside it, so no pale rim is blended in.
static func _steady(texture: Texture2D) -> Texture2D:
	var key := texture.get_instance_id()
	if not _steadied.has(key):
		var picture := texture.get_image()
		picture.convert(Image.FORMAT_RGBA8)
		picture.fix_alpha_edges()
		picture.generate_mipmaps()
		_steadied[key] = ImageTexture.create_from_image(picture)
	return _steadied[key]


## The gun's picture: alone, or with the gunner's fists round its grips.
func _art(side: int) -> Texture2D:
	if side == WRECKED:
		return WRECK
	if side < 0:
		return _texture
	if not _held_textures.has(side):
		var image := (load(SHEET) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		image = image.get_region(Rect2i(REGION))
		image.fill_rect(SLEEVE, SoldierView.INK)
		image.fill_rect(SLEEVE.grow_individual(0, -2, 0, -2), Color(SoldierView.WALK_ART["blue" if side == 0 else "red"].cloth))
		for fist in FISTS:
			image.fill_rect(fist, SoldierView.INK)
			image.fill_rect(fist.grow(-2), SKIN[side])
			# The shadow under the knuckles, and the lines between the fingers.
			var inner := fist.grow(-2)
			image.fill_rect(Rect2i(inner.position.x, inner.end.y - 2, inner.size.x, 2), SKIN[side].darkened(0.28))
			image.fill_rect(Rect2i(inner.position.x + inner.size.x / 2, inner.position.y + 4, inner.size.x / 2, 1), SKIN[side].darkened(0.4))
		_held_textures[side] = ImageTexture.create_from_image(image)
	return _held_textures[side]


## The gun's picture with a soft yellow glow round its outline, as a chosen
## soldier glows: its shape spread outward in yellow, strongest at the edge,
## under the picture itself. Built once for each way it is held.
func _glowing(side: int) -> Texture2D:
	if _glow_textures.has(side):
		return _glow_textures[side]
	var plain := SoldierView.outlined(_art(side), WIDTH / REGION.size.x).get_image()
	plain.convert(Image.FORMAT_RGBA8)
	var w := plain.get_width()
	var h := plain.get_height()
	var reach := GLOW_TEXELS
	var out := Image.create(w + reach * 2, h + reach * 2, false, Image.FORMAT_RGBA8)
	var glow: Color = SoldierView.SELECT_COLOURS.off
	for ring in [[reach, 0.35], [reach * 2 / 3, 0.6], [reach / 3, 1.0]]:
		var mask := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				if plain.get_pixel(x, y).a > 0.5:
					mask.set_pixel(x, y, Color(glow, ring[1]))
		var steps := 32
		for k in steps:
			var a := TAU * k / steps
			var at := Vector2i(reach + roundi(cos(a) * ring[0]), reach + roundi(sin(a) * ring[0]))
			out.blend_rect(mask, Rect2i(0, 0, w, h), at)
	out.blend_rect(plain, Rect2i(0, 0, w, h), Vector2i(reach, reach))
	_glow_textures[side] = ImageTexture.create_from_image(out)
	return _glow_textures[side]


## Nothing is left in the air when a battle begins.
func reset() -> void:
	for key in _blasts:
		_blasts[key].node.queue_free()
	_blasts.clear()
	_whole.clear()


## The gun's picture cut into its pieces, each with the figures' dark edge.
static func _pieces() -> Array[Texture2D]:
	if _piece_art.is_empty():
		for piece in PIECES:
			var cut := AtlasTexture.new()
			cut.atlas = load(SHEET)
			cut.region = Rect2(REGION.position.floor() + piece[0].position, piece[0].size)
			_piece_art.append(SoldierView.outlined(cut, WIDTH / REGION.size.x))
	return _piece_art


func _blow_up(key: String, t: int, index: int, d: float) -> void:
	var node := Node3D.new()
	# Stretched to stand as tall as the gun, and turned the way it faced.
	node.scale = Vector3(d, 1.0 / cos(deg_to_rad(52.0)), 1.0)
	node.position = feet_world(t, index) + _nudge()
	add_child(node)
	var parts: Array[Sprite3D] = []
	for i in PIECES.size():
		var s := Sprite3D.new()
		_show(s, _pieces()[i])
		s.pixel_size = S * WIDTH / REGION.size.x
		s.shaded = false
		s.double_sided = true
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(s)
		parts.append(s)
	var pan := clampf((stand_point(t, index).x - 500.0) / 500.0, -1.0, 1.0)
	_blasts[key] = {"node": node, "parts": parts, "age": 0.0, "down": 0, "pan": pan}
	Sound.gun_blast(pan)
	if effects != null:
		effects.gun_blast(node.position + Vector3(0.0, 0.5, 0.0), stand_point(t, index))


## The pieces on their way through the air. Done once the last is down.
func _step_blast(blast: Dictionary, light: Color, step: float) -> bool:
	blast.age += step
	var texel := S * WIDTH / REGION.size.x
	for i in PIECES.size():
		var piece: Array = PIECES[i]
		var u := clampf(blast.age / float(piece[5]), 0.0, 1.0)
		var from: Vector2 = piece[0].get_center()
		var at := from.lerp(piece[1], u) - Vector2(0.0, float(piece[4]) * 4.0 * u * (1.0 - u))
		# From the picture's frame to its feet: the foot of the tripod's middle.
		var s: Sprite3D = blast.parts[i]
		s.position = Vector3((at.x * WIDTH / REGION.size.x + LEFT - FEET.x) * S, (REGION.size.y - at.y) * texel, i * 0.004)
		s.rotation.z = -deg_to_rad(float(piece[2]) * u)
		s.scale.y = lerpf(1.0, piece[3], u)
		s.modulate = light
		if u >= 1.0 and not blast.down & (1 << i):
			blast.down |= 1 << i
			# The box, the body and the barrel; the tripod only folds up.
			if i > 0:
				Sound.gun_piece([0.0, 0.2, 0.6, 1.0][i], blast.pan)
			if effects != null:
				effects.thud(blast.node.to_global(Vector3(s.position.x, 0.0, 0.0)))
	return blast.age >= BLAST_TIME


func highlight(kind: String) -> void:
	_lit = kind if kind.begins_with("mg:") else ""


func refresh(light: Color, top_view := false, step := 0.0) -> void:
	if Game.G.is_empty():
		return
	var seen := {}
	var per_pixel := WIDTH / REGION.size.x
	for t in 6:
		for gun in Game.combat.guns(t):
			# Guns in the enemy's fogged rear are not seen until scouted.
			if RearFog.hides(t):
				continue
			var key := "%d:%d" % [t, gun.index]
			seen[key] = true
			if not gun.mgDestroyed:
				_whole[key] = true
				if _blasts.has(key):
					_blasts[key].node.queue_free()
					_blasts.erase(key)
			elif _whole.has(key):
				_whole.erase(key)
				if not top_view:
					_blow_up(key, t, gun.index, Game.combat.gun_position(t, gun.index).direction)
			var s: Sprite3D = _sprites.get(key)
			if s == null:
				s = _sprite()
				_sprites[key] = s
			if _blasts.has(key):
				# The wreck lies there once its pieces are down.
				s.visible = _step_blast(_blasts[key], light, step)
				if not s.visible:
					continue
				_blasts[key].node.queue_free()
				_blasts.erase(key)
			var gp: Dictionary = Game.combat.gun_position(t, gun.index)
			var d: float = gp.direction
			s.visible = true
			if top_view:
				s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				s.scale = Vector3.ONE
				s.no_depth_test = true
				s.render_priority = 1
				s.position = TrenchTerrain.world(gp.x + d * FEET.x, gp.y + FEET.y, 0.62)
			else:
				s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				s.scale = Vector3(1.0, 1.0 / cos(deg_to_rad(52.0)), 1.0)
				s.no_depth_test = false
				s.render_priority = 0
				s.position = feet_world(t, gun.index) + _nudge()
			var wrecked: bool = gun.mgDestroyed
			# Offset of the sprite's centre from the tripod's feet, in sprite pixels (y up).
			var centre := Vector2(LEFT + WIDTH / 2.0, TOP + HEIGHT / 2.0) - FEET
			if wrecked:
				# Its lowest edge lies where the feet stood.
				centre.y = -WRECK.get_height() * per_pixel / 2.0
			s.offset = Vector2(centre.x * d, -centre.y) / per_pixel
			s.flip_h = d < 0
			var crewed: bool = wrecked or Game.owner(t) == 1 or not Game.combat.gun_crew(t, gun.index).is_empty()
			s.modulate = Color(light, 1.0 if crewed else 0.78)
			# The chosen gun glows round its outline like a chosen soldier.
			var lit := key == _lit.substr(3)
			var by: int = WRECKED if wrecked else int(held.get(key, -1))
			if s.get_meta("lit", false) != lit or s.get_meta("by", -1) != by:
				s.set_meta("lit", lit)
				s.set_meta("by", by)
				_show(s, _glowing(by) if lit else SoldierView.outlined(_art(by), WIDTH / REGION.size.x))
	for key in _sprites.keys():
		if not seen.has(key):
			_whole.erase(key)
			if _blasts.has(key):
				_blasts[key].node.queue_free()
				_blasts.erase(key)
			_sprites[key].queue_free()
			_sprites.erase(key)
