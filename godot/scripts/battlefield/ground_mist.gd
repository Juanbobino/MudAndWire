class_name GroundMist
extends Node3D
## The morning mist: before first light it settles thin and low over the
## whole field, lies thickest about stand-to, and burns off by mid-morning.
## The rules' mist (G.fog: the dawn mist that hides an attack, or the
## sandbox's) lies thicker still, up to FOG_WEIGHT. It is made as the fog over
## the enemy's rear is (RearFog): the same drifting mist, in as many layers
## and as high, so that banks, parapets and trees stand in it and not over it,
## and to the very edges of the ground.

const S := TrenchTerrain.S
## Heights (world units) and weight of its layers: thickest on the ground.
const LAYERS := [[0.12, 0.12], [0.65, 0.09], [1.3, 0.07], [2.1, 0.05]]
## Hours: it gathers from GATHER, is full from FULL to THINS, gone by GONE.
const GATHER := 4.0
const FULL := 5.5
const THINS := 7.0
const GONE := 9.0
## How much thicker than the eye-only morning haze a full rules mist lies.
const FOG_WEIGHT := 2.0
## Spread wide, so that no pattern shows over the whole field (RearFog.SHADER).
const SPREAD := Vector2(0.017, 0.043)

var _layers: Array[MeshInstance3D] = []
var _flare := 0.0
var _flare_at := Vector2(-999, -999)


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
		m.set_shader_parameter("spread", SPREAD * (1.0 + i * 0.23))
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


func refresh(light: Color, delta := 0.0) -> void:
	if Game.G.is_empty():
		return
	var w := maxf(weight(Game.G.dayMinute / 60.0) * (0.5 if Game.is_rain() else 1.0), float(Game.G.get("fog", 0.0)) * FOG_WEIGHT)
	visible = w > 0.01
	if not visible:
		return
	var field := TrenchTerrain.REGION.grow(TrenchTerrain.APRON)
	var tint := Color(0.62, 0.62, 0.6) * light.lerp(Color.WHITE, 0.25) * RearFog.dimming()
	var flare = Game.G.flare
	var lit: bool = flare != null and flare.get("lit", false)
	_flare = move_toward(_flare, 1.0 if lit else 0.0, delta / 0.6)
	if lit:
		_flare_at = Vector2(flare.x * S, flare.y * S)
	for i in _layers.size():
		var node := _layers[i]
		var spec: Array = LAYERS[i]
		node.position = TrenchTerrain.world(field.get_center().x, field.get_center().y, spec[0])
		node.scale = Vector3(field.size.x * S, 1.0, field.size.y * S)
		var m: ShaderMaterial = node.material_override
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("density", float(spec[1]) * w)
		# No front to it: it is as thick at the edges as in the middle.
		m.set_shader_parameter("edge_x", (field.position.x - 100.0) * S)
		m.set_shader_parameter("soft", 10.0 * S)
		m.set_shader_parameter("full_x", (field.position.x - 99.0) * S)
		m.set_shader_parameter("flare", _flare_at)
		m.set_shader_parameter("flare_on", _flare)
