class_name NightDim
extends RefCounted
## The light on everything built and placed: ladders, sandbags, boards,
## crates, dugouts, flags and wire. They are painted, like the ground they
## stand on: each face has its own fixed tone (painted) and the whole takes
## the ground's own tint of the hour, so they never glow by day or turn to
## black shapes by night. The men and the guns are drawn by their own light
## and stand out after dark. Each material registers once with its daytime
## colour; apply() tints them all.

## The tones of a face turned up, toward the camera, to a side and away.
const UP := 1.0
const FRONT := 0.6
const SIDE := 0.48
const AWAY := 0.3

static var _materials: Array = []
static var tint := Color.WHITE


static func register(m: StandardMaterial3D) -> StandardMaterial3D:
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.set_meta("day_colour", m.albedo_color)
	m.albedo_color = m.albedo_color * tint
	_materials.append(weakref(m))
	return m


static func apply(now: Color) -> void:
	if now.is_equal_approx(tint):
		return
	tint = now
	var live: Array = []
	for ref in _materials:
		var m = ref.get_ref()
		if m == null:
			continue
		live.append(ref)
		m.albedo_color = (m.get_meta("day_colour") as Color) * tint
	_materials = live


## The same shape with each face's tone painted on it.
static func painted(mesh: PrimitiveMesh) -> ArrayMesh:
	var arrays := mesh.get_mesh_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours := PackedColorArray()
	colours.resize(normals.size())
	for i in normals.size():
		var v := normals[i]
		var level := v.x * v.x * SIDE + v.y * v.y * (UP if v.y > 0.0 else AWAY) + v.z * v.z * (FRONT if v.z > 0.0 else AWAY)
		colours[i] = Color(level, level, level)
	arrays[Mesh.ARRAY_COLOR] = colours
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
