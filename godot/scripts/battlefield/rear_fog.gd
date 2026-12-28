class_name RearFog
extends Node3D
## The fog of war over the ground behind the enemy's front trench: what lies
## beyond is only guessed at. Four layers of slow-drifting mist stand over
## it from just behind their front line to the far edge of the field: thin
## at first, thickening steadily toward their last line, so trenches, guns
## and men there show only as shapes. Fresh scouting (Raids.rear_revealed)
## thins it away for a while; it rolls back in when the reports go stale.
## It follows their front line both ways: taking their front trench pushes
## it back a line, and when they take one of ours it rolls forward over no
## man's land and the trench they have left behind. A flare burning over it
## lights a hole through it for as long as it hangs in the sky.

const S := TrenchTerrain.S
## Heights of the layers (world units) and how much each one hides.
const LAYERS := [[0.12, 0.5], [0.65, 0.4], [1.3, 0.34], [2.1, 0.3]]
## The fog begins this far behind the enemy's front trench, fades in over
## FADE map units, and is all but full weight (THIN) from there on, so that
## their next trench is hidden, not just hazy; a little thicker still beyond.
const BEHIND := 30.0
const FADE := 30.0
const THIN := 0.85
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
uniform float full_x = 10.0;
uniform float thin = 0.22;
// A lit flare burns a hole in the fog: its centre (world x, z) and radii.
uniform vec2 flare = vec2(-999.0);
uniform vec2 flare_r = vec2(8.5, 6.1);
uniform float flare_on = 0.0;
uniform float seed = 0.0;
// How closely the drifts lie: smaller spreads them wider before they repeat.
uniform vec2 spread = vec2(0.045, 0.16);
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 drift = vec2(TIME * 0.012, TIME * 0.004);
	float a = texture(broad, world.xz * spread.x + drift + seed).r;
	float b = texture(fine, world.zx * spread.y - drift * 2.3 + seed * 1.7).r;
	float body = smoothstep(0.25, 0.8, a * 0.75 + b * 0.45);
	// A ragged front: the edge itself drifts in and out with the mist.
	float ragged = (texture(broad, vec2(world.z * 0.05, TIME * 0.003) + seed).r - 0.5) * soft * 1.6;
	float edge = smoothstep(edge_x + ragged, edge_x + ragged + soft, world.x);
	// Thin just behind their front line, thick over their rear.
	float deep = clamp((world.x - edge_x) / max(0.01, full_x - edge_x), 0.0, 1.25);
	edge *= mix(thin, 1.0, deep);
	float d = length((world.xz - flare) / flare_r);
	edge *= 1.0 - flare_on * 0.8 * (1.0 - smoothstep(0.35, 1.0, d));
	ALBEDO = tint * (0.82 + 0.3 * b);
	ALPHA = clamp(density * edge * (0.4 + 0.8 * body), 0.0, 1.0);
}
"""

var _layers: Array[MeshInstance3D] = []
var _rumour_labels: Array[Label3D] = []
var _flare := 0.0
var _flare_at := Vector2(-999, -999)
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


## How much to dim mist against the light of the hour: lower through dusk
## and by night, so it never glows brighter than the ground it lies on.
static func dimming() -> float:
	var h: float = Game.G.dayMinute / 60.0
	var dusk := smoothstep(16.0, 18.0, h) if h >= 16.0 and h < 21.0 else 0.0
	var night := clampf(Game.night_strength() * 1.6, 0.0, 1.0)
	return 1.0 - 0.6 * maxf(dusk, night)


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
	var front: int = Game.raids.fogged_from() - 1
	var target := 0.0 if Game.raids.rear_revealed() or front >= Config.XS.size() - 1 else 1.0
	_shown = target if _shown < 0.0 else move_toward(_shown, target, delta / ROLL)
	visible = _shown > 0.001
	if not visible:
		return
	_show_rumours(light)
	var last: float = Config.XS[Config.XS.size() - 1]
	var start: float = Config.XS[clampi(front, 0, Config.XS.size() - 1)] + BEHIND
	# To the very edges of the ground, so it never ends in a straight line.
	var field := TrenchTerrain.REGION.grow(TrenchTerrain.APRON)
	var right: float = field.end.x
	# Dimmed with the day's light, so it does not glow at dusk or by night.
	var tint := Color(0.55, 0.53, 0.47) * light * RearFog.dimming()
	# A flare overhead lights up the ground under it (Game.flare_light_at).
	var flare = G.flare
	var lit: bool = flare != null and flare.get("lit", false)
	_flare = move_toward(_flare, 1.0 if lit else 0.0, delta / 0.6)
	if lit:
		_flare_at = Vector2(flare.x * S, flare.y * S)
	var flare_at := _flare_at
	var flare_on := _flare
	for i in _layers.size():
		var node := _layers[i]
		var spec: Array = LAYERS[i]
		node.position = TrenchTerrain.world((start + right) / 2.0, field.get_center().y, spec[0])
		node.scale = Vector3((right - start) * S, 1.0, field.size.y * S)
		var m: ShaderMaterial = node.material_override
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("density", float(spec[1]) * _shown)
		# The ragged front swings 0.8 of FADE either way: kept within the layer.
		m.set_shader_parameter("edge_x", (start + 0.8 * FADE) * S)
		m.set_shader_parameter("soft", FADE * S)
		m.set_shader_parameter("full_x", (last + 20.0) * S)
		m.set_shader_parameter("thin", THIN)
		m.set_shader_parameter("flare", flare_at)
		m.set_shader_parameter("flare_on", flare_on)


## The last look's rumours (Raids.note_rear), pencilled over the fog where
## they were made out: pale and uncertain, fading as the report ages.
func _show_rumours(light: Color) -> void:
	var rumours: Array = Game.G.get("rumours", [])
	var start: float = Config.XS[clampi(Game.raids.fogged_from() - 1, 0, Config.XS.size() - 1)] + BEHIND
	var shown := 0
	for r in rumours:
		var age: float = Game.G.seconds - float(r.at)
		if age > Raids.RUMOUR_LIFE or float(r.x) < start + 10.0:
			continue
		if shown >= _rumour_labels.size():
			var label := Label3D.new()
			label.font_size = 34
			label.pixel_size = 0.011
			label.outline_size = 10
			label.outline_modulate = Color("#171914")
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.render_priority = 3
			label.outline_render_priority = 2
			add_child(MapLabel.dress(label))
			_rumour_labels.append(label)
		var label := _rumour_labels[shown]
		shown += 1
		label.visible = true
		label.text = r.kind
		var p := Vector2(r.x, r.y)
		label.position = TrenchTerrain.world(p.x, p.y, TrenchTerrain.relief_at(p) * TrenchTerrain.LIFT + 0.9)
		var fade := (1.0 - age / Raids.RUMOUR_LIFE) * _shown
		label.modulate = Color(Color("#e8dcb4") * light.lerp(Color.WHITE, 0.5), 0.8 * fade)
		label.outline_modulate = Color(Color("#171914"), 0.7 * fade)
	for i in range(shown, _rumour_labels.size()):
		_rumour_labels[i].visible = false
