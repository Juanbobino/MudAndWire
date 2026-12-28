class_name CombatEffects
extends Node3D
## Draws the fighting: bullet tracers, muzzle flashes, dust from impacts,
## grenades in flight and their bursts, the fallen, and barbed wire.
## Everything is read from Game.G each frame; nothing here changes the rules.

const S := TrenchTerrain.S
## A round is a hair-thin streak, bright at the head and fading out behind,
## no longer than a third of a man for a rifle. Lengths in map units, widths
## in world units (a rifle barrel is about 0.05), and never thinner on screen
## than TRACER_PIXELS so it still reads zoomed out.
const TRACER_RIFLE := 13.0
const TRACER_MG := 19.0
const WIDTH_RIFLE := 0.028
const WIDTH_MG := 0.036
const TRACER_PIXELS := 1.5
const FLASH_TIME := 0.11
## Rounds are aimed at a man's chest: this far over the ground at the target, in world units.
const TARGET_CHEST := 1.15
const BURST_TIME := 1.85
## Gun smoke left hanging where a round was fired, drifting with the wind.
const PUFF_RIFLE := 1.7
const PUFF_MG := 1.1
## How far the wind carries the smoke and how fast it rises, map units a second.
const PUFF_DRIFT := 7.0
const PUFF_RISE := 0.35
## Earth thrown up where a round lands, and sparks where it strikes the wire.
const CLODS := 4
const CLOD_LIFE := 0.7
const SPARKS := 3
const SPARK_LIFE := 0.22
const GRAVITY := 9.0
## At night every flash lights the ground around it for a moment.
const NIGHT_LIGHTS := 6
const LIGHT_TIME := 0.12

## Returns the ground height at a map point (Vector2) in world units.
var ground: Callable
var top_view := true
## The world point a bullet leaves from (a rifle's tip, a gun's barrel end),
## or null to start it low over its map origin as before.
var muzzle_of: Callable

var _tracer_mesh: BoxMesh
var _quad: QuadMesh
var _tracer_material: StandardMaterial3D
var _streak: QuadMesh
## The light on the men now, and where each man who has just died was drawn
## (set by Battlefield).
var light := Color.WHITE
var last_seen: Dictionary = {}
var _flash_material: StandardMaterial3D
var _dust_material: StandardMaterial3D
var _smoke_material: StandardMaterial3D
var _grenade_material: StandardMaterial3D
var _pools: Dictionary = {}
var _flashes: Array = []
var _puffs: Array = []
var _bits: Array = []
var _lights: Array[OmniLight3D] = []
var _light_age: Array[float] = []
var _next_light := 0
var _puff_material: StandardMaterial3D
var _clod_material: StandardMaterial3D
var _spark_material: StandardMaterial3D
var _bag_material: StandardMaterial3D
var _dead_layer: Node3D
var _dead_views: Array[Sprite3D] = []
var _wire: Array[MultiMeshInstance3D] = []
var _wire_keys: Array[String] = []


func _ready() -> void:
	_tracer_mesh = BoxMesh.new()
	_quad = QuadMesh.new()
	_streak = QuadMesh.new()
	_tracer_material = _unshaded(Color(1.0, 0.9, 0.66, 0.95), false)
	_tracer_material.albedo_texture = _streak_texture()
	_tracer_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_flash_material = _unshaded(Color(1.0, 0.78, 0.35, 0.95), true)
	_flash_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_material = _unshaded(Color(0.47, 0.39, 0.29, 0.7), false)
	_dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_smoke_material = _unshaded(Color(0.32, 0.31, 0.29, 0.6), false)
	_smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_grenade_material = _unshaded(Color(0.12, 0.12, 0.1), false)
	_puff_material = _unshaded(Color(0.78, 0.76, 0.7, 0.5), false)
	_puff_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_bag_material = _unshaded(Color(0.66, 0.58, 0.44, 0.75), false)
	_bag_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_clod_material = StandardMaterial3D.new()
	_clod_material.albedo_color = Color(0.24, 0.19, 0.14)
	_clod_material.roughness = 1.0
	_spark_material = _unshaded(Color(0.95, 0.5, 0.14, 1.0), true)
	var soft := _soft_texture()
	for m in [_flash_material, _dust_material, _smoke_material, _puff_material, _bag_material]:
		m.albedo_texture = soft
	for i in NIGHT_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.38)
		light.omni_range = 2.4
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_age.append(99.0)
	_dead_layer = Node3D.new()
	add_child(_dead_layer)
	for t in Config.XS.size():
		var wire := MultiMeshInstance3D.new()
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(wire)
		_wire.append(wire)
		_wire_keys.append("")


## A tracer's fade: clear at the tail (left), solid at the head.
static func _streak_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 0.72, 0.4, 0.0))
	gradient.set_color(1, Color(1, 1, 1, 1))
	gradient.add_point(0.6, Color(1.0, 0.84, 0.6, 0.35))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 64
	return texture


## A round, soft-edged spot used for flashes, dust and smoke.
static func _soft_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.45, Color(1, 1, 1, 0.75))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


static func _unshaded(colour: Color, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = colour
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = false
	return m


## Clears per-battle effects.
func reset() -> void:
	for key in _pools:
		for node in _pools[key]:
			node.visible = false
	_flashes.clear()
	_puffs.clear()
	_bits.clear()
	for light in _lights:
		light.visible = false
	for view in _dead_views:
		view.queue_free()
	_dead_views.clear()
	for i in _wire_keys.size():
		_wire_keys[i] = ""


func _height(x: float, y: float, lift: float) -> float:
	return 0.6 + lift * 0.2 if top_view else ground.call(Vector2(x, y)) + lift


## Hands out mesh instances from a named pool; hides those not used this frame.
func _take(pool: String, index: int, mesh: Mesh, material: Material) -> MeshInstance3D:
	if not _pools.has(pool):
		_pools[pool] = []
	var list: Array = _pools[pool]
	while list.size() <= index:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		list.append(node)
	var node: MeshInstance3D = list[index]
	node.visible = true
	return node


func _hide_from(pool: String, count: int) -> void:
	if not _pools.has(pool):
		return
	var list: Array = _pools[pool]
	for i in range(count, list.size()):
		list[i].visible = false


func _process(delta: float) -> void:
	var G := Game.G
	if G.is_empty() or not G.has("grenadeShots"):
		return
	var step: float = delta * (G.timeSpeed if G.running else 0.0)
	_draw_bullets()
	_draw_flashes(step)
	_draw_puffs(step)
	_draw_impacts()
	_draw_bits(step)
	_draw_lights(step)
	_draw_grenades()
	_draw_dead()
	_draw_wire()


func _draw_bullets() -> void:
	var n := 0
	for b in Game.G.bullets:
		if not b.get("flashed", false):
			b.flashed = true
			var m = muzzle_of.call(b) if muzzle_of.is_valid() else null
			# Kept as plain numbers so the round stays saveable.
			b.mz = [m.x, m.y, m.z] if m is Vector3 else null
			_flashes.append({"x": b.originX, "y": b.originY, "age": 0.0, "mg": b.machineGun, "at": m})
			var from: Vector3 = m if m is Vector3 and not top_view else TrenchTerrain.world(b.originX, b.originY, _height(b.originX, b.originY, 0.6))
			_fired_from(from, b.machineGun, Vector2(b.ux, b.uy))
		var length := TRACER_MG if b.machineGun else TRACER_RIFLE
		var head := Vector2(b.x, b.y)
		var origin := Vector2(b.originX, b.originY)
		# A fresh round's streak never reaches back past the muzzle.
		var travelled := head.distance_to(origin)
		var a: Vector3
		var c: Vector3
		if b.get("mz") is Array and not top_view:
			# From the muzzle as drawn toward the target's chest, along the line of fire.
			var muzzle := Vector3(b.mz[0], b.mz[1], b.mz[2])
			var aim := TrenchTerrain.world(b.tx, b.ty, _height(b.tx, b.ty, TARGET_CHEST))
			var total := maxf(origin.distance_to(Vector2(b.tx, b.ty)), 1.0)
			c = muzzle.lerp(aim, travelled / total)
			a = muzzle.lerp(aim, maxf(0.0, travelled - length) / total)
		else:
			var tail := head - Vector2(b.ux, b.uy) * minf(length, maxf(travelled, 2.0))
			var lift := 0.55
			a = TrenchTerrain.world(tail.x, tail.y, _height(tail.x, tail.y, lift))
			c = TrenchTerrain.world(head.x, head.y, _height(head.x, head.y, lift))
		var axis := c - a
		var view := get_viewport().get_camera_3d()
		if axis.length() < 0.0001 or view == null:
			continue
		var node := _take("tracer", n, _streak, _tracer_material)
		var middle := (a + c) * 0.5
		# A flat streak turned about its own length to face the camera.
		var toward: Vector3 = view.global_basis.z
		var across := toward.cross(axis).normalized()
		var tall := maxf(1.0, get_viewport().get_visible_rect().size.y)
		var pixel: float = view.size / tall if view.projection == Camera3D.PROJECTION_ORTHOGONAL \
			else 2.0 * view.global_position.distance_to(middle) * tan(deg_to_rad(view.fov) * 0.5) / tall
		var thick := maxf(WIDTH_MG if b.machineGun else WIDTH_RIFLE, pixel * TRACER_PIXELS)
		node.transform = Transform3D(Basis(axis, across * thick, axis.cross(across).normalized()), middle)
		n += 1
	_hide_from("tracer", n)


func _draw_flashes(step: float) -> void:
	var n := 0
	for f in _flashes:
		f.age += step
		if f.age > FLASH_TIME:
			continue
		var node := _take("flash", n, _quad, _flash_material)
		var size: float = (2.8 if f.get("big", false) else (1.15 if f.mg else 0.85)) * (1.0 - f.age / FLASH_TIME * 0.5)
		node.position = f.at if f.get("at") is Vector3 and not top_view else TrenchTerrain.world(f.x, f.y, _height(f.x, f.y, 0.6))
		node.scale = Vector3.ONE * size
		n += 1
	_flashes = _flashes.filter(func(f): return f.age <= FLASH_TIME)
	_hide_from("flash", n)


## The field gun's shot: a great flash at the muzzle, a bank of smoke
## rolling out ahead of it and, at night, the ground lit around the battery.
func cannon_blast(at: Vector3, map_at: Vector2) -> void:
	_flashes.append({"at": at, "x": map_at.x, "y": map_at.y, "age": 0.0, "mg": false, "big": true})
	for i in 5:
		var ahead := Vector3(float(i) * 1.6 * S, 0.0, randf_range(-2.5, 2.5) * S)
		_puffs.append({"p": at + ahead, "age": 0.0, "life": 3.2 + randf() * 1.2, "size": 1.3 + i * 0.25, "seed": randf()})
	if Game.night_strength() > 0.12 and not top_view:
		var n := _next_light
		_next_light = (_next_light + 1) % NIGHT_LIGHTS
		_lights[n].position = at + Vector3(0, 0.4, 0)
		_light_age[n] = -0.1


## A machine gun going up: a flash, sparks and earth thrown wide, dirty smoke
## and the dust of its sandbags.
func gun_blast(at: Vector3, map_at: Vector2) -> void:
	_flashes.append({"at": at, "x": map_at.x, "y": map_at.y, "age": 0.0, "mg": false, "big": true})
	for i in 16:
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(0.5, 1.6), randf_range(-0.7, 0.7)).normalized()
		_bits.append({"p": at, "v": v * randf_range(3.0, 6.5), "age": 0.0, "life": randf_range(0.25, 0.5), "spark": true})
	for i in 18:
		var v := Vector3(randf_range(-2.2, 2.2), randf_range(2.6, 5.4), randf_range(-1.4, 1.4))
		_bits.append({"p": at - Vector3(0.0, 0.4, 0.0), "v": v, "age": 0.0, "life": randf_range(0.7, 1.1), "spark": false, "size": randf_range(0.05, 0.13)})
	for i in 5:
		var off := Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.3), randf_range(-0.3, 0.3))
		_puffs.append({"p": at + off, "age": 0.0, "life": randf_range(1.6, 2.6), "size": randf_range(0.8, 1.2), "seed": randf(), "dark": true})
	for i in 3:
		_puffs.append({"p": at + Vector3(randf_range(-0.8, 0.8), -0.4, randf_range(-0.3, 0.3)), "age": 0.0, "life": 1.1, "size": 0.9, "seed": randf(), "bag": true})
	if Game.night_strength() > 0.12 and not top_view:
		var n := _next_light
		_next_light = (_next_light + 1) % NIGHT_LIGHTS
		_lights[n].position = at + Vector3(0, 0.4, 0)
		_light_age[n] = -0.15


## Something heavy coming down in the mud.
func thud(at: Vector3) -> void:
	_puffs.append({"p": at, "age": 0.0, "life": 0.7, "size": 0.45, "seed": randf(), "bag": true})
	for i in 3:
		_bits.append({"p": at, "v": Vector3(randf_range(-1.0, 1.0), randf_range(1.2, 2.2), randf_range(-0.6, 0.6)), "age": 0.0, "life": 0.45, "spark": false, "size": randf_range(0.04, 0.08)})


## Smoke at the muzzle and, at night, a moment's light on the ground.
func _fired_from(at: Vector3, mg: bool, heading: Vector2) -> void:
	var ahead := Vector3(heading.x, 0.0, heading.y) * S * 3.0
	_puffs.append({"p": at + ahead, "age": 0.0, "life": PUFF_MG if mg else PUFF_RIFLE,
		"size": 0.5 if mg else 0.6, "seed": randf()})
	if Game.night_strength() > 0.12 and not top_view:
		var i := _next_light
		_next_light = (_next_light + 1) % NIGHT_LIGHTS
		_lights[i].position = at + Vector3(0, 0.25, 0)
		_light_age[i] = 0.0


func _draw_puffs(step: float) -> void:
	var n := 0
	var bags := 0
	var darks := 0
	var wind: float = Game.G.get("wind", 1)
	for f in _puffs:
		f.age += step
		if f.age > f.life:
			continue
		var t: float = f.age / f.life
		var bag: bool = f.get("bag", false)
		var dark: bool = f.get("dark", false)
		var node := _take("bagpuff", bags, _quad, _bag_material) if bag else (
			_take("darkpuff", darks, _quad, _smoke_material) if dark else _take("puff", n, _quad, _puff_material))
		var drift := Vector3(wind * PUFF_DRIFT * f.age * S, PUFF_RISE * f.age + 0.1, (f.seed - 0.5) * f.age * S * 4.0)
		node.position = f.p + drift
		node.scale = Vector3.ONE * (f.size * (0.5 + t * 1.6))
		node.transparency = 0.25 + t * 0.75
		if bag:
			bags += 1
		elif dark:
			darks += 1
		else:
			n += 1
	_puffs = _puffs.filter(func(f): return f.age <= f.life)
	_hide_from("puff", n)
	_hide_from("bagpuff", bags)
	_hide_from("darkpuff", darks)


## A round striking at a map point from `heading` (a sniper's at a sentry).
func strike(at: Vector2, heading: Vector2) -> void:
	_struck({"x": at.x, "y": at.y, "ux": heading.x, "uy": heading.y})


## Something thrown up where a round lands: earth from the mud, a puff of
## sand off a parapet's bags, sparks off the wire.
func _struck(p: Dictionary) -> void:
	var at := Vector2(p.x, p.y)
	var back := -Vector3(float(p.get("ux", 0.0)), 0.0, float(p.get("uy", 0.0)))
	var base := TrenchTerrain.world(at.x, at.y, _height(at.x, at.y, 0.05))
	var wired := false
	var bagged := false
	for t in Config.XS.size():
		if absf(at.x - Game.combat.wire_x(t)) < 7.0:
			wired = true
		if absf(at.x - Game.trench_x_at(t, at.y)) < 12.0:
			bagged = true
	if wired:
		for i in SPARKS:
			var v := (back * 2.0 + Vector3(randf_range(-1.5, 1.5), randf_range(1.2, 3.0), randf_range(-1.5, 1.5))).normalized() * randf_range(2.5, 4.5)
			_bits.append({"p": base + Vector3(0, 0.2, 0), "v": v, "age": 0.0, "life": SPARK_LIFE, "spark": true})
	var clods := CLODS if not wired else 1
	for i in clods:
		var v := back * randf_range(0.3, 1.2) + Vector3(randf_range(-0.8, 0.8), randf_range(2.0, 3.6), randf_range(-0.8, 0.8))
		_bits.append({"p": base, "v": v, "age": 0.0, "life": CLOD_LIFE, "spark": false, "size": randf_range(0.05, 0.1)})
	if bagged:
		_puffs.append({"p": base + Vector3(0, 0.15, 0), "age": 0.0, "life": 0.9, "size": 0.55, "seed": randf(), "bag": true})


func _draw_bits(step: float) -> void:
	var clods := 0
	var sparks := 0
	for b in _bits:
		b.age += step
		if b.age > b.life:
			continue
		b.v.y -= GRAVITY * step
		b.p += b.v * step
		if b.spark:
			var node := _take("spark", sparks, _tracer_mesh, _spark_material)
			var axis: Vector3 = b.v * 0.03
			var side := axis.cross(Vector3.UP).normalized() if absf(axis.normalized().y) < 0.95 else Vector3.RIGHT
			var up := side.cross(axis).normalized()
			node.transform = Transform3D(Basis(axis, up * 0.025, side * 0.025), b.p)
			node.transparency = b.age / b.life
			sparks += 1
		else:
			var node := _take("clod", clods, _tracer_mesh, _clod_material)
			node.transform = Transform3D(Basis(Vector3(1, 0.6, 0.3).normalized(), b.age * 14.0).scaled(Vector3.ONE * b.size), b.p)
			clods += 1
	_bits = _bits.filter(func(b): return b.age <= b.life)
	_hide_from("spark", sparks)
	_hide_from("clod", clods)


func _draw_lights(step: float) -> void:
	var night := clampf(Game.night_strength() / 0.68, 0.0, 1.0)
	for i in NIGHT_LIGHTS:
		_light_age[i] += step
		var on := _light_age[i] < LIGHT_TIME and night > 0.1 and not top_view
		_lights[i].visible = on
		if on:
			_lights[i].light_energy = 2.2 * night * (1.0 - _light_age[i] / LIGHT_TIME)


func _draw_impacts() -> void:
	var n := 0
	for p in Game.G.impacts:
		if not p.get("fx", false):
			p.fx = true
			_struck(p)
		var t: float = p.age / 0.38
		var node := _take("dust", n, _quad, _dust_material)
		node.position = TrenchTerrain.world(p.x, p.y, _height(p.x, p.y, 0.12 + t * 0.2))
		node.scale = Vector3.ONE * (0.18 + t * (0.35 if p.kind == "mg" else 0.25))
		node.transparency = t
		n += 1
	_hide_from("dust", n)


func _draw_grenades() -> void:
	var G := Game.G
	var n := 0
	for shot in G.grenadeShots:
		var p := clampf((G.seconds - shot.at) / Combat.GRENADE_FLIGHT, 0.0, 1.0)
		var x: float = lerpf(shot.ox, shot.tx, p)
		var y: float = lerpf(shot.oy, shot.ty, p)
		var arc := sin(p * PI) * 1.4
		var node := _take("grenade", n, _tracer_mesh, _grenade_material)
		node.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.09), TrenchTerrain.world(x, y, _height(x, y, 0.25 + arc)))
		n += 1
	_hide_from("grenade", n)
	var flashes := 0
	var smokes := 0
	for b in G.grenadeBursts:
		var age: float = G.seconds - b.at
		if age < 0.18:
			var flash := _take("burst", flashes, _quad, _flash_material)
			flash.position = TrenchTerrain.world(b.x, b.y, _height(b.x, b.y, 0.4))
			flash.scale = Vector3.ONE * (1.2 + age * 6.0)
			flashes += 1
		var t := age / BURST_TIME
		var smoke := _take("smoke", smokes, _quad, _smoke_material)
		smoke.position = TrenchTerrain.world(b.x, b.y, _height(b.x, b.y, 0.4 + t * 0.9))
		smoke.scale = Vector3.ONE * (0.7 + t * 1.6)
		smoke.transparency = clampf(t, 0.0, 1.0)
		smokes += 1
	_hide_from("burst", flashes)
	_hide_from("smoke", smokes)


## Seconds an unwitnessed death is half seen before the man is lost to view.
const GLIMPSE := 2.0


## Which way a dead man faces as he falls and lies: the way he was last seen
## facing, kept with him; or toward the other side, if nobody saw.
func falls_flipped(d: Dictionary) -> bool:
	if not d.has("flip") and last_seen.has(d.get("id", -1)):
		d.flip = bool(last_seen[d.id].flip)
	return bool(d.get("flip", d.side == 1))


## The fallen lie where they were hit; enemy dead show only if someone saw them fall.
func _draw_dead() -> void:
	var now: float = Game.G.seconds
	# One who dropped half seen is glimpsed falling, and lost to view.
	var shown: Array = Game.G.dead.filter(func(d): return d.side == 0 or d.witnessed \
		or (last_seen.has(d.get("id", -1)) and now - float(d.get("at", -100.0)) < GLIMPSE and now >= float(d.get("at", -100.0))))
	while _dead_views.size() < shown.size():
		var view := Sprite3D.new()
		view.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		view.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		view.shaded = false
		view.double_sided = true
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dead_layer.add_child(view)
		_dead_views.append(view)
	for i in _dead_views.size():
		var view := _dead_views[i]
		if i >= shown.size():
			view.visible = false
			continue
		var d: Dictionary = shown[i]
		# The fallen figure from the sheet, standing in the scene like the living
		# (2.5D): square to the camera, stretched to full height, on the ground.
		var team := "blue" if d.side == 0 else "red"
		var flip := falls_flipped(d)
		# He goes down over FALL_TIME; one already on the ground only settles.
		var u: float = (now - float(d.get("at", -100.0))) / SoldierView.FALL_TIME
		if u < 0.0:
			u = 1.0
		if d.get("low", false):
			u = lerpf(0.84, 1.0, clampf(u * 2.0, 0.0, 1.0)) if u < 0.5 else 1.0
		var down := u >= 1.0
		var f: Dictionary = SoldierView.frame(team + "-dead") if down \
			else SoldierView.fall_frame(team, "fore", int(u * (SoldierView.FALL_FRAMES - 1)))
		var seen = last_seen.get(d.get("id", -1))
		view.visible = true
		view.texture = SoldierView.outlined(f.texture, f.pixel_size / S)
		view.pixel_size = f.pixel_size
		view.flip_h = flip
		view.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
		# The life goes out of the colours as he falls.
		view.modulate = light.lerp(Color(0.62, 0.6, 0.56), smoothstep(0.7, 1.6, u * SoldierView.FALL_TIME / 1.5 if not down else (now - float(d.get("at", -100.0))) / SoldierView.FALL_TIME))
		view.modulate.a = 1.0
		if seen != null:
			var share := clampf((now - float(d.get("at", -100.0))) / SoldierView.FALL_TIME, 0.0, 1.0)
			view.modulate.a = lerpf(seen.presence, 1.0, share) if d.side == 0 or d.witnessed \
				else float(seen.presence) * (1.0 - clampf((now - float(d.at)) / GLIMPSE, 0.0, 1.0))
		if top_view:
			view.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			view.rotation = Vector3.ZERO
			view.scale = Vector3.ONE
			view.position = TrenchTerrain.world(d.x, d.y + Config.FEET_OFFSET, 0.5)
		else:
			view.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			view.rotation = Vector3(0.0, CameraRig.YAW, 0.0)
			view.scale = Vector3(1.0, 1.0 / cos(CameraRig.ELEVATION), 1.0)
			view.position = TrenchTerrain.world(d.x, d.y, _height(d.x, d.y, 0.0))
			if seen != null and not down:
				# From where he stood (the fire step, a ladder) to where he lies.
				view.position = (seen.at as Vector3).lerp(view.position, smoothstep(0.25, 0.95, u))


## Concertina coils along each wired line, thinned where the wire is cut.
func _draw_wire() -> void:
	var G := Game.G
	var holes := str([G.F, Game.raids.link_dug(), Game.raids.sap_drawn(), Game.central_sap_built(), GroundStyle.on])
	for t in Config.XS.size():
		var T: Dictionary = G.trenches[t]
		var key := "%s:%s:%s" % [top_view, holes, ",".join(T.wireSections.map(func(v): return str(roundi(v / 10.0))))]
		if key == _wire_keys[t]:
			continue
		_wire_keys[t] = key
		_wire[t].multimesh = _build_wire(t, T.wireSections)


func _build_wire(t: int, sections: Array) -> MultiMesh:
	var coil := TorusMesh.new()
	coil.inner_radius = 0.17
	coil.outer_radius = 0.21
	coil.rings = 10
	coil.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.18, 0.15)
	material.roughness = 0.6
	material.metallic = 0.4
	coil.material = NightDim.register(material)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coil
	var transforms := []
	var x := Game.combat.wire_x(t)
	var per := 520.0 / sections.size()
	# None hangs over a trench or a sap.
	var gaps := MapArt.wire_gaps(x)
	for i in sections.size():
		var v: float = sections[i]
		if v < 6.0:
			continue
		var loops := maxi(1, roundi(v / 100.0 * 4.0))
		for k in loops:
			var y := (i + (k + 0.5) / loops) * per
			if gaps.any(func(g): return y > g.x and y < g.y) or GroundStyle.covers(Vector2(x, y)):
				continue
			var jitter := sin(y * 0.37 + t) * 2.0
			var scale := 0.6 + 0.4 * v / 100.0
			var basis := Basis(Vector3.RIGHT, PI / 2.0).rotated(Vector3.UP, 0.25 * sin(y)).scaled(Vector3(scale, scale, scale))
			var h := _height(x + jitter, y, 0.18 * scale) if not top_view else 0.35
			transforms.append(Transform3D(basis, TrenchTerrain.world(x + jitter, y, h)))
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	return mm
