class_name GroundMist
extends Node3D
## The morning mist: before first light it settles thin and low over the
## whole field, lies thickest about stand-to, and burns off by mid-morning.
## The rules' mist (G.fog: the dawn mist that hides an attack, or the
## sandbox's) lies thicker still, up to FOG_WEIGHT. Uses the drifting-mist
## shader of RearFog.

const S := TrenchTerrain.S
## Heights (world units) and weight of its two layers.
const LAYERS := [[0.08, 0.13], [0.45, 0.08]]
## Hours: it gathers from GATHER, is full from FULL to THINS, gone by GONE.
const GATHER := 4.0
const FULL := 5.5
const THINS := 7.0
const GONE := 9.0
## How much thicker than the eye-only morning haze a full rules mist lies.
const FOG_WEIGHT := 2.6

var _layers: Array[MeshInstance3D] = []


func _ready() -> void:
	var shader := Shader.new()
	shader.code = RearFog.SHADER
	var broad := RearFog._noise(0.7, 3)
	var fine := RearFog._noise(2.2, 4)
	for i in LAYERS.size():
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.0, 1.0)
		var node := MeshInstance3D.new()
		node.mesh = plane
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("broad", broad)
		m.set_shader_parameter("fine", fine)
		m.set_shader_parameter("seed", 3.1 + i * 0.53)
		m.set_shader_parameter("thin", 1.0)
		m.render_priority = 1
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_layers.append(node)


## How thick the mist is at this hour (0 … 1).
static func weight(hour: float) -> float:
	if hour < GATHER or hour >= GONE:
		return 0.0
	if hour < FULL:
		return smoothstep(GATHER, FULL, hour)
	if hour < THINS:
		return 1.0
	return 1.0 - smoothstep(THINS, GONE, hour)


func refresh(light: Color) -> void:
	if Game.G.is_empty():
		return
	var w := maxf(weight(Game.G.dayMinute / 60.0) * (0.5 if Game.is_rain() else 1.0), float(Game.G.get("fog", 0.0)) * FOG_WEIGHT)
	visible = w > 0.01
	if not visible:
		return
	var left := -400.0
	var right := 1500.0
	var tint := Color(0.62, 0.62, 0.6) * light.lerp(Color.WHITE, 0.25) * RearFog.dimming()
	for i in _layers.size():
		var node := _layers[i]
		var spec: Array = LAYERS[i]
		node.position = TrenchTerrain.world((left + right) / 2.0, 260.0, spec[0])
		node.scale = Vector3((right - left) * S, 1.0, 900.0 * S)
		var m: ShaderMaterial = node.material_override
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("density", float(spec[1]) * w)
		m.set_shader_parameter("edge_x", left * S)
		m.set_shader_parameter("soft", 10.0 * S)
		m.set_shader_parameter("full_x", (left + 1.0) * S)
