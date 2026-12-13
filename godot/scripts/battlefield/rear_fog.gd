class_name RearFog
extends Node3D
## The fog of war over the enemy's lines behind their front trench: what lies
## beyond is only guessed at. Four layers of slow-drifting mist stand over
## the ground from just behind the enemy front line to the far edge of the
## field, thickest near the earth, so trenches, guns and men behind it show
## only as shapes. Fresh scouting (Raids.rear_revealed) thins it away for a
## while; it rolls back in when the reports go stale. Taking the enemy front
## trench pushes the fog back a line.

const S := TrenchTerrain.S
## Heights of the layers (world units) and how much each one hides.
const LAYERS := [[0.12, 0.42], [0.65, 0.34], [1.3, 0.3], [2.1, 0.26]]
## The fog starts this far before the first hidden trench line and is full
## FADE map units further on.
const LEAD := 85.0
const FADE := 60.0
## Seconds for the fog to thin away or roll back in.
const ROLL := 3.5

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D broad : repeat_enable, filter_linear;
uniform sampler2D fine : repeat_enable, filter_linear;
uniform vec3 tint = vec3(0.55, 0.53, 0.47);
uniform float density = 0.4;
uniform float edge_x = 0.0;
uniform float soft = 3.0;
uniform float seed = 0.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 drift = vec2(TIME * 0.012, TIME * 0.004);
	float a = texture(broad, world.xz * 0.045 + drift + seed).r;
	float b = texture(fine, world.xz * 0.16 - drift * 2.3 + seed * 1.7).r;
	float body = smoothstep(0.25, 0.8, a * 0.75 + b * 0.45);
	// A ragged front: the edge itself drifts in and out with the mist.
	float ragged = (texture(broad, vec2(world.z * 0.05, TIME * 0.003) + seed).r - 0.5) * soft * 1.6;
	float edge = smoothstep(edge_x + ragged, edge_x + ragged + soft, world.x);
	ALBEDO = tint * (0.82 + 0.3 * b);
	ALPHA = clamp(density * edge * (0.4 + 0.8 * body), 0.0, 1.0);
}
"""

var _layers: Array[MeshInstance3D] = []
## How thick the fog is drawn now (0 lifted … 1 full); -1 until the first
## frame, which takes the state as it is without rolling.
var _shown := -1.0


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SHADER
	var broad := _noise(0.9, 3)
	var fine := _noise(2.6, 4)
	for i in LAYERS.size():
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.0, 1.0)
		var node := MeshInstance3D.new()
		node.mesh = plane
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("broad", broad)
		m.set_shader_parameter("fine", fine)
		m.set_shader_parameter("seed", i * 0.37)
		m.render_priority = 1
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_layers.append(node)


static func _noise(frequency: float, octaves: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = frequency / 64.0
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	return t


## Whether trench t of the enemy is hidden in the fog now.
static func hides(t: int) -> bool:
	return t >= Game.raids.fogged_from() and Game.owner(t) == 1 and not Game.raids.rear_revealed()


func refresh(light: Color, delta: float) -> void:
	var G := Game.G
	if G.is_empty():
		return
	var first: int = Game.raids.fogged_from()
	var target := 0.0 if Game.raids.rear_revealed() or first >= Config.XS.size() else 1.0
	_shown = target if _shown < 0.0 else move_toward(_shown, target, delta / ROLL)
	visible = _shown > 0.001
	if not visible:
		return
	var start: float = Config.XS[mini(first, Config.XS.size() - 1)] - LEAD
	var right: float = Config.XS[Config.XS.size() - 1] + 320.0
	var tint := Color(0.55, 0.53, 0.47) * light
	for i in _layers.size():
		var node := _layers[i]
		var spec: Array = LAYERS[i]
		node.position = TrenchTerrain.world((start + right) / 2.0, 260.0, spec[0])
		node.scale = Vector3((right - start) * S, 1.0, 900.0 * S)
		var m: ShaderMaterial = node.material_override
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("density", float(spec[1]) * _shown)
		m.set_shader_parameter("edge_x", start * S)
		m.set_shader_parameter("soft", FADE * S)
