class_name TrenchFlag
extends Node3D
## Ownership flag for one trench: a wooden pole and a cloth that ripples in the
## wind. Clicking a friendly flag selects that line's riflemen.

const S := TrenchTerrain.S
const POLE_HEIGHT := 2.1
const CLOTH_SIZE := Vector2(1.25, 0.7)

const CLOTH_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 cloth;
// The light of the hour on the ground (NightDim.tint).
uniform vec4 tint = vec4(1.0);
uniform float wind = 1.0;
uniform float phase = 0.0;
// The wind's strength now (0 calm, 1 a hard gust) and its clock, which runs
// faster in a gust so the cloth snaps quicker.
uniform float gust = 0.0;
uniform float clock = 0.0;
varying float fold;

void vertex() {
	// UV.x runs from the pole (0) to the fly end (1).
	float along = UV.x;
	float wave = sin(along * 7.0 - clock * 5.5 + phase) * along;
	VERTEX.z += wave * (0.12 + 0.12 * gust);
	VERTEX.y -= along * along * 0.08 * (1.0 - 0.75 * gust);
	fold = cos(along * 7.0 - clock * 5.5 + phase);
}

void fragment() {
	float edge = step(0.06, UV.y) * step(UV.y, 0.94) * step(UV.x, 0.97);
	vec3 shade = cloth.rgb * (0.68 + 0.2 * fold);
	ALBEDO = mix(vec3(0.15, 0.137, 0.118), shade, edge) * tint.rgb;
}
"""

static var _shader: Shader

var trench := 0
var own := false
var _cloth: MeshInstance3D
var _material: ShaderMaterial


func _init(t: int) -> void:
	trench = t
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CLOTH_SHADER
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.045
	pole_mesh.bottom_radius = 0.06
	pole_mesh.height = POLE_HEIGHT
	pole_mesh.radial_segments = 8
	pole.mesh = NightDim.painted(pole_mesh)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#816b50")
	wood.roughness = 0.9
	pole.material_override = NightDim.register(wood)
	pole.position.y = POLE_HEIGHT * 0.5
	add_child(pole)
	var finial := MeshInstance3D.new()
	var knob := SphereMesh.new()
	knob.radius = 0.09
	knob.height = 0.18
	finial.mesh = NightDim.painted(knob)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("#c9a96a")
	brass.metallic = 0.6
	brass.roughness = 0.4
	finial.material_override = NightDim.register(brass)
	finial.position.y = POLE_HEIGHT + 0.06
	add_child(finial)
	var base := MeshInstance3D.new()
	var mound := CylinderMesh.new()
	mound.top_radius = 0.16
	mound.bottom_radius = 0.3
	mound.height = 0.16
	base.mesh = NightDim.painted(mound)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color("#4a3c2c")
	earth.roughness = 1.0
	base.material_override = NightDim.register(earth)
	base.position.y = 0.06
	add_child(base)
	_cloth = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = CLOTH_SIZE
	plane.subdivide_width = 16
	plane.orientation = PlaneMesh.FACE_Z
	_cloth.mesh = plane
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_material.set_shader_parameter("phase", float(t) * 1.7)
	_cloth.material_override = _material
	add_child(_cloth)


## Sets allegiance and wind: the cloth streams downwind along the map's x axis.
func configure(friendly: bool, wind: int) -> void:
	own = friendly
	_material.set_shader_parameter("cloth", UserSettings.ally_colour() if friendly else UserSettings.enemy_colour())
	var side := 1.0 if wind >= 0 else -1.0
	_cloth.position = Vector3(side * CLOTH_SIZE.x * 0.5, POLE_HEIGHT - CLOTH_SIZE.y * 0.5 - 0.05, 0.0)
	_cloth.scale.x = side


## The wind on the cloth this frame (AtmosphereOverlay.gust and its clock).
func blow(gust: float, clock: float) -> void:
	_material.set_shader_parameter("gust", gust)
	_material.set_shader_parameter("clock", clock)
	_material.set_shader_parameter("tint", NightDim.tint)
