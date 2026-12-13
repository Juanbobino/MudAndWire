class_name CombatEffects
extends Node3D
## Draws the fighting: bullet tracers, muzzle flashes, dust from impacts,
## grenades in flight and their bursts, the fallen, and barbed wire.
## Everything is read from Game.G each frame; nothing here changes the rules.

const S := TrenchTerrain.S
const TRACER_RIFLE := 30.0
const TRACER_MG := 44.0
const FLASH_TIME := 0.09
## Rounds are aimed at a man's chest: this far over the ground at the target, in world units.
const TARGET_CHEST := 1.15
const BURST_TIME := 1.85

## Returns the ground height at a map point (Vector2) in world units.
var ground: Callable
var top_view := true
## The world point a bullet leaves from (a rifle's tip, a gun's barrel end),
## or null to start it low over its map origin as before.
var muzzle_of: Callable

var _tracer_mesh: BoxMesh
var _quad: QuadMesh
var _tracer_material: StandardMaterial3D
var _flash_material: StandardMaterial3D
var _dust_material: StandardMaterial3D
var _smoke_material: StandardMaterial3D
var _grenade_material: StandardMaterial3D
var _pools: Dictionary = {}
var _flashes: Array = []
var _dead_layer: Node3D
var _dead_views: Array[Sprite3D] = []
var _wire: Array[MultiMeshInstance3D] = []
var _wire_keys: Array[String] = []


func _ready() -> void:
	_tracer_mesh = BoxMesh.new()
	_quad = QuadMesh.new()
	_tracer_material = _unshaded(Color(1.0, 0.86, 0.45, 0.9), true)
	_flash_material = _unshaded(Color(1.0, 0.78, 0.35, 0.95), true)
	_flash_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_dust_material = _unshaded(Color(0.47, 0.39, 0.29, 0.7), false)
	_dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_smoke_material = _unshaded(Color(0.32, 0.31, 0.29, 0.6), false)
	_smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_grenade_material = _unshaded(Color(0.12, 0.12, 0.1), false)
	var soft := _soft_texture()
	for m in [_flash_material, _dust_material, _smoke_material]:
		m.albedo_texture = soft
	_dead_layer = Node3D.new()
	add_child(_dead_layer)
	for t in Config.XS.size():
		var wire := MultiMeshInstance3D.new()
		wire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(wire)
		_wire.append(wire)
		_wire_keys.append("")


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
	_draw_impacts()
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
		var node := _take("tracer", n, _tracer_mesh, _tracer_material)
		var axis := c - a
		if axis.length() < 0.0001:
			node.visible = false
			continue
		var side := axis.cross(Vector3.UP if not top_view else Vector3.FORWARD).normalized()
		var up := side.cross(axis).normalized()
		var thick := 0.13 if b.machineGun else 0.1
		node.transform = Transform3D(Basis(axis, up * thick, side * thick), (a + c) * 0.5)
		n += 1
	_hide_from("tracer", n)


func _draw_flashes(step: float) -> void:
	var n := 0
	for f in _flashes:
		f.age += step
		if f.age > FLASH_TIME:
			continue
		var node := _take("flash", n, _quad, _flash_material)
		var size: float = (0.9 if f.mg else 0.6) * (1.0 - f.age / FLASH_TIME * 0.5)
		node.position = f.at if f.get("at") is Vector3 and not top_view else TrenchTerrain.world(f.x, f.y, _height(f.x, f.y, 0.6))
		node.scale = Vector3.ONE * size
		n += 1
	_flashes = _flashes.filter(func(f): return f.age <= FLASH_TIME)
	_hide_from("flash", n)


func _draw_impacts() -> void:
	var n := 0
	for p in Game.G.impacts:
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


## The fallen lie where they were hit; enemy dead show only if someone saw them fall.
func _draw_dead() -> void:
	var shown: Array = Game.G.dead.filter(func(d): return d.side == 0 or d.witnessed)
	while _dead_views.size() < shown.size():
		var view := Sprite3D.new()
		view.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		view.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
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
		var f := SoldierView.frame(("blue" if d.side == 0 else "red") + "-dead")
		var flip: bool = (d.side == 1) != (int(d.get("id", i)) % 3 == 0)
		view.visible = true
		view.texture = SoldierView.outlined(f.texture, f.pixel_size / S)
		view.pixel_size = f.pixel_size
		view.flip_h = flip
		view.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
		view.modulate = Color(0.62, 0.6, 0.56)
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


## Concertina coils along each wired line, thinned where the wire is cut.
func _draw_wire() -> void:
	var G := Game.G
	for t in Config.XS.size():
		var T: Dictionary = G.trenches[t]
		var key := "%s:%d:%s" % [top_view, G.F, ",".join(T.wireSections.map(func(v): return str(roundi(v / 10.0))))]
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
	material.albedo_color = Color(0.3, 0.29, 0.26)
	material.roughness = 0.6
	material.metallic = 0.4
	coil.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coil
	var transforms := []
	var x := Game.combat.wire_x(t)
	var per := 520.0 / sections.size()
	for i in sections.size():
		var v: float = sections[i]
		if v < 6.0:
			continue
		var loops := maxi(1, roundi(v / 100.0 * 4.0))
		for k in loops:
			var y := (i + (k + 0.5) / loops) * per
			var jitter := sin(y * 0.37 + t) * 2.0
			var scale := 0.6 + 0.4 * v / 100.0
			var basis := Basis(Vector3.RIGHT, PI / 2.0).rotated(Vector3.UP, 0.25 * sin(y)).scaled(Vector3(scale, scale, scale))
			var h := _height(x + jitter, y, 0.18 * scale) if not top_view else 0.35
			transforms.append(Transform3D(basis, TrenchTerrain.world(x + jitter, y, h)))
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	return mm
