class_name LandscapeView
extends Node3D
## Draws the trees of the battlefield (Landscape): shattered snags and
## stumps standing in no man's land and between the lines, fallen trunks,
## whole trees, hedges and bushes in the rear, and tufts of grass where
## the ground has not been churned to mud.

const S := TrenchTerrain.S
const BARK := [Color("#4a4137"), Color("#3f382f"), Color("#55493b")]
const SPLINTER := Color("#a99a7c")
const LEAVES := [Color("#4d5832"), Color("#5b6739"), Color("#42502c"), Color("#66703f")]
const GRASS_GREEN := Color("#6f7442")
const GRASS_DEAD := Color("#857650")
## Tufts of grass, in the rear (thick) and near the lines (sparse, dead).
const TUFTS_REAR := 520
const TUFTS_FRONT := 140

## Leaves and grass bend with the wind (AtmosphereOverlay.gust): the crowns
## sway from the trunk, the blades from their roots, each a little out of
## step with its neighbours. Map x is the wind's line; G.wind its sense.
const SWAY_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 colour : source_color;
uniform float gust = 0.2;
uniform float clock = 0.0;
uniform float wind = 1.0;
// 0: grass (bends by the blade's own height), 1: leaves (by height off the ground).
uniform float leaves = 0.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = mix(max(VERTEX.y, 0.0) * 0.9, max(w.y, 0.0) * 0.05, leaves);
	float wave = 0.5 + 0.5 * sin(clock * 2.1 + w.x * 0.7 + w.z * 0.45);
	float flutter = sin(clock * 6.3 + w.x * 3.1 + w.z * 2.3) * 0.25;
	float bend = (0.15 + gust * 1.1) * (0.55 + 0.45 * wave + flutter * gust) * h;
	vec3 push = vec3(wind * bend, -abs(bend) * 0.25, bend * 0.3 * sin(clock * 1.3 + w.x));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	ALBEDO = colour.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
"""

var ground: Callable
var _materials := {}
var _sway: Array[ShaderMaterial] = []
## Where a crow can sit: the broken tops of snags and the crowns of trees,
## as world points, with their map points (FieldLife).
var perches: Array = []
static var _sway_shader: Shader
var _meshes := {}
var _built := ""


## Builds the trees for the battle once its ground is known.
func build() -> void:
	var trees: Array = Game.landscape.trees()
	var key := "%d:%d" % [trees.size(), int(trees[0].seed) if not trees.is_empty() else 0]
	if key == _built:
		return
	_built = key
	for child in get_children():
		child.queue_free()
	_materials.clear()
	_sway.clear()
	perches.clear()
	for t in trees:
		var random := RandomNumberGenerator.new()
		random.seed = int(t.seed)
		match str(t.kind):
			"snag":
				_snag(t, random)
			"stump":
				_stump(t, random)
			"log":
				_log(t, random)
			"tree":
				_tree(t, random)
			"bush":
				_bush(t, random)
	_grass()


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return TrenchTerrain.world(p.x, p.y, (ground.call(p) if ground.is_valid() else 0.0) + lift)


## A material that bends in the wind, for leaves and grass.
func _swaying(colour: Color, leaves: bool) -> ShaderMaterial:
	var key := "sway:%s:%s" % [colour.to_html(), leaves]
	if not _materials.has(key):
		if _sway_shader == null:
			_sway_shader = Shader.new()
			_sway_shader.code = SWAY_SHADER
		var m := ShaderMaterial.new()
		m.shader = _sway_shader
		m.set_shader_parameter("colour", colour)
		m.set_shader_parameter("leaves", 1.0 if leaves else 0.0)
		_materials[key] = m
		_sway.append(m)
	return _materials[key]


func _process(_delta: float) -> void:
	if _sway.is_empty() or Game.G.is_empty():
		return
	var wind: float = Game.G.get("wind", 1)
	for m in _sway:
		m.set_shader_parameter("gust", AtmosphereOverlay.gust)
		m.set_shader_parameter("clock", AtmosphereOverlay.wind_clock)
		m.set_shader_parameter("wind", wind)


func _material(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html()
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = 1.0
		_materials[key] = m
	return _materials[key]


func _cylinder(top: float, bottom: float, height: float, sides := 7) -> CylinderMesh:
	var key := "c%.2f:%.2f:%.2f:%d" % [top, bottom, height, sides]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		_meshes[key] = m
	return _meshes[key]


func _sphere(radius: float) -> SphereMesh:
	var key := "s%.2f" % radius
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 1.7
		m.radial_segments = 9
		m.rings = 5
		_meshes[key] = m
	return _meshes[key]


func _part(mesh: Mesh, colour: Color, xf: Transform3D, sways := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _swaying(colour, true) if sways else _material(colour)
	node.transform = xf
	add_child(node)
	return node


## A piece standing on `base` (world), `length` long, tilted by `tilt`
## (radians off upright) toward `heading` (radians round the vertical).
func _limb(base: Vector3, length: float, r_top: float, r_bottom: float, tilt: float, heading: float, colour: Color, sides := 6) -> Vector3:
	var basis := Basis(Vector3.UP, heading) * Basis(Vector3.FORWARD, tilt)
	var up := basis * Vector3.UP
	_part(_cylinder(r_top, r_bottom, length, sides), colour, Transform3D(basis, base + up * length / 2.0))
	return base + up * length


## Jagged splinters where a trunk was blown off.
func _splinters(top: Vector3, radius: float, random: RandomNumberGenerator) -> void:
	for i in random.randi_range(3, 5):
		var a := i * TAU / 4.0 + random.randf() * 0.8
		var at := top + Vector3(cos(a), 0, sin(a)) * radius * 0.5
		_limb(at - Vector3(0, radius * 0.6, 0), random.randf_range(0.5, 1.6) * radius * 1.4, 0.0, radius * 0.38, random.randf_range(-0.25, 0.25), a, SPLINTER if i % 2 == 0 else BARK[2], 3)


## A trunk blown off high: a few stubs of branch, splintered at the top.
func _snag(t: Dictionary, random: RandomNumberGenerator) -> void:
	var h: float = t.h * S
	var r := random.randf_range(3.6, 5.4) * S
	var heading := random.randf() * TAU
	var base := _at(Vector2(t.x, t.y), -0.1)
	var bark: Color = BARK[random.randi() % BARK.size()]
	var top := _limb(base, h, r * 0.62, r, float(t.lean) * 0.5, heading, bark, 7)
	_splinters(top, r * 0.62, random)
	perches.append({"at": top + Vector3(0, r * 0.3, 0), "map": Vector2(t.x, t.y)})
	for i in random.randi_range(1, 4):
		var at := base.lerp(top, random.randf_range(0.45, 0.9))
		_limb(at, random.randf_range(0.18, 0.4) * h, r * 0.12, r * 0.32, random.randf_range(0.8, 1.25), random.randf() * TAU, bark, 5)


## A shattered stump, knee high.
func _stump(t: Dictionary, random: RandomNumberGenerator) -> void:
	var h: float = t.h * S
	var r := random.randf_range(4.0, 6.0) * S
	var base := _at(Vector2(t.x, t.y), -0.1)
	var top := _limb(base, h, r * 0.85, r * 1.1, float(t.lean) * 0.3, random.randf() * TAU, BARK[random.randi() % BARK.size()], 8)
	_splinters(top, r * 0.85, random)


## A trunk lying where it fell.
func _log(t: Dictionary, random: RandomNumberGenerator) -> void:
	var length := random.randf_range(26, 40) * S
	var r := random.randf_range(2.2, 3.2) * S
	var heading := random.randf() * TAU
	var base := _at(Vector2(t.x, t.y), r * 0.7)
	var basis := Basis(Vector3.UP, heading) * Basis(Vector3.FORWARD, PI / 2.0)
	var bark: Color = BARK[random.randi() % BARK.size()]
	_part(_cylinder(r * 0.8, r, length, 7), bark, Transform3D(basis, base))
	var along := basis * Vector3.UP
	_splinters(base + along * length / 2.0, r * 0.8, random)
	for i in 2:
		var at := base + along * random.randf_range(-0.35, 0.35) * length
		_limb(at, random.randf_range(4, 9) * S, r * 0.1, r * 0.3, random.randf_range(0.3, 0.9), random.randf() * TAU, bark, 5)


## A whole tree in leaf.
func _tree(t: Dictionary, random: RandomNumberGenerator) -> void:
	var h: float = t.h * S
	var r := random.randf_range(2.6, 3.8) * S
	var base := _at(Vector2(t.x, t.y), -0.1)
	var top := _limb(base, h * 0.62, r * 0.6, r, float(t.lean) * 0.15, random.randf() * TAU, BARK[random.randi() % BARK.size()], 7)
	var crown := h * random.randf_range(0.26, 0.34)
	perches.append({"at": top + Vector3(0, crown * 0.95, 0), "map": Vector2(t.x, t.y)})
	for i in random.randi_range(4, 7):
		var a := random.randf() * TAU
		var spread := crown * random.randf_range(0.2, 0.85)
		var at := top + Vector3(cos(a) * spread, random.randf_range(-0.25, 0.55) * crown, sin(a) * spread)
		_part(_sphere(crown * random.randf_range(0.55, 0.85)), LEAVES[random.randi() % LEAVES.size()], Transform3D(Basis(), at), true)


## A bush or a stretch of hedge.
func _bush(t: Dictionary, random: RandomNumberGenerator) -> void:
	var size: float = t.h * S
	var base := _at(Vector2(t.x, t.y))
	for i in random.randi_range(2, 5):
		var a := random.randf() * TAU
		var at := base + Vector3(cos(a), 0, sin(a)) * size * random.randf_range(0.1, 0.8) + Vector3(0, size * 0.35, 0)
		_part(_sphere(size * random.randf_range(0.45, 0.7)), LEAVES[random.randi() % LEAVES.size()].darkened(random.randf() * 0.15), Transform3D(Basis(), at), true)


## Tufts of grass: thick in the rear, a few dead ones near the lines.
func _grass() -> void:
	var tuft := _tuft_mesh()
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	for pass_ in 2:
		var rear := pass_ == 0
		var count := TUFTS_REAR if rear else TUFTS_FRONT
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = tuft
		var xfs: Array = []
		var tries := 0
		while xfs.size() < count and tries < count * 6:
			tries += 1
			var p: Vector2
			if rear:
				p = Vector2(random.randf_range(-440, 40), random.randf_range(-280, 800))
				if p.distance_to(Vector2(-82, 95)) < 40 or p.distance_to(Vector2(-82, 425)) < 40 or p.distance_to(Vector2(-88, 260)) < 48:
					continue
			else:
				p = Vector2(random.randf_range(40, 960), random.randf_range(-200, 720))
				if p.x > Config.XS[2] + 30 and p.x < Config.XS[3] - 30 and random.randf() < 0.75:
					continue
			if Landscape._near_works(p, 16.0):
				continue
			var size := random.randf_range(0.7, 1.4)
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size)
			xfs.append(Transform3D(basis, _at(p, -0.02)))
		multi.instance_count = xfs.size()
		for i in xfs.size():
			multi.set_instance_transform(i, xfs[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = _swaying(GRASS_GREEN if rear else GRASS_DEAD, false)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## A tuft: a fan of thin blades.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := i * TAU / 7.0
		var lean := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.05
		var height := 0.28 + 0.14 * float(i % 3)
		var tip := lean * 0.22 + Vector3(0, height, 0)
		st.set_normal(Vector3.UP)
		st.add_vertex(-side)
		st.add_vertex(side)
		st.add_vertex(tip)
	return st.commit()
