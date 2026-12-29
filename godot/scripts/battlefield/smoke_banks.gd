class_name SmokeBanks
extends Node3D
## Smoke and gas: a bank that wells up where the shell broke and rolls over the
## ground with the wind, puff after puff out of its near side, each swelling,
## turning over and thinning away downwind.
##
## Each bank is painted small, one texel to a pixel of the field, into a
## picture of its own (PAINT), a few times a second as pixel art moves; then
## laid on the field in ROWS strips, one behind the other, so that men stand
## among the smoke and not under it (SHOW). Its tones are assets/ground/
## smoke_tones.png. Nothing here changes the rules.

const S := TrenchTerrain.S
const ROWS := 6
## The picture's size in pixels, and where the bank's middle is in it.
const SIZE := Vector2i(400, 330)
const MIDDLE := Vector2(200, 205)
## How often it is painted, a second.
const RATE := 15.0
## Half its breadth and depth on the ground in map units, by the rules' own
## reach (Vision, Artillery.gas_tick); how high it stands; how solid it is; how
## long it lasts, and how long it takes to thin away.
const KINDS := {
	"smoke": {"reach": Vector2(70, 80), "high": 1.0, "solid": 0.92, "life": 45.0, "fade": 9.0, "tones": 0},
	"gas": {"reach": Vector2(58, 84), "high": 0.62, "solid": 0.8, "life": 11.0, "fade": 3.0, "tones": 1},
}
## Seconds to well up to its full size.
const WELL := 2.6
## How far to each side a bank takes the slope of the land from.
const LEANS := 70.0

## Red: the tone. Green: the strip it belongs to. Alpha: how much is there.
const PAINT := "
shader_type canvas_item;
render_mode unshaded, blend_disabled;
const int PUFFS = 46;
uniform float clock;
uniform float seed;
uniform float wind = 1.0;
uniform float grow = 1.0;
uniform float fade = 1.0;
uniform float high = 1.0;
uniform vec2 reach;
uniform vec2 size;
uniform vec2 middle;
uniform float pixel;
uniform float rows;
// How the land under it rises from left to right.
uniform float slope = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}
float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Heads of smoke, large and small.
float heads(vec2 p) {
	return soft(p) * 0.72 + soft(p * 2.3 + 7.7) * 0.28;
}

void fragment() {
	vec2 p = (floor(UV * size) + 0.5 - middle) * vec2(pixel, -pixel);
	p.y -= floor(slope * p.x / pixel + 0.5) * pixel;
	float tone = 0.0;
	float strip = 0.0;
	float there = 0.0;
	// The body of it: one low sheet of haze streaming off to lee, with folds
	// running through it, its windward side steep and its lee side drawn out.
	vec2 g = p / (reach * grow);
	float along = g.x * wind;
	float fold = heads(vec2(p.x * 0.045 - wind * clock * 0.5, p.y * 0.075 + seed) + 0.5 * soft(p * 0.03 + clock * 0.1));
	float out_to = along < 0.0 ? 0.98 : 1.5;
	float body = 1.0 - length(vec2(along / out_to, g.y * 0.95 - 0.08)) + (fold - 0.5) * 0.55;
	if (body > 0.0) {
		there = body > 0.24 ? 0.86 : (body > 0.1 ? 0.62 : 0.34);
		tone = 0.2 + 0.5 * fold - 0.1 * along + 0.1 * g.y;
		strip = clamp(floor((0.5 - 0.5 * g.y) * rows), 0.0, rows - 1.0);
	}
	// From the far side to the near, each before the last.
	for (int i = 0; i < PUFFS; i++) {
		float n = float(i);
		float h1 = hash(vec2(n * 3.7 + 1.0, seed));
		float h2 = hash(vec2(n * 5.3 + 2.0, seed + 11.0));
		float h3 = hash(vec2(n * 7.9 + 3.0, seed + 23.0));
		// Every other one is a low tongue, creeping along the ground.
		float tongue = float(i % 2);
		float v = 1.0 - 2.0 * (n + 0.5) / float(PUFFS);
		// Round and round: born at the windward edge, gone at the lee.
		// Evenly spaced in time, so that it flows and never beats.
		float life = fract(clock * (0.066 + 0.006 * h2) + n * 0.618034 + 0.12 * h1);
		float swell = smoothstep(0.0, 0.24, life) * (0.8 + 0.35 * life) * (1.0 - smoothstep(0.6, 1.0, life));
		float r = mix(15.0, 24.0, h3) * swell * mix(0.35, 1.0, grow) * mix(0.55, 1.0, fade);
		if (r < 1.5) {
			continue;
		}
		float wide = reach.x * sqrt(1.0 - v * v * 0.8) * (1.0 + 0.25 * tongue);
		vec2 foot = vec2(wind * (life * 2.0 - 0.9) * wide, v * reach.y) * grow;
		vec2 radii = mix(vec2(r * 1.15, r * high), vec2(r * 1.7, r * 0.5 * high), tongue);
		vec2 c = foot + vec2(0.0, radii.y * 0.7 + life * 7.0 * high * (1.0 - tongue));
		vec2 q = (p - c) / radii;
		if (dot(q, q) > 2.2) {
			continue;
		}
		// Its heads turn over as it rolls.
		float lump = heads(q * vec2(1.7, 1.5) + vec2(h1 * 40.0 - wind * clock * 0.22, h2 * 40.0 - clock * 0.16));
		float d = length(q) - (lump - 0.45) * 0.8;
		if (d >= 1.0 || (d > 0.86 && there > 0.6)) {
			continue;
		}
		float up = sqrt(max(0.0, 1.0 - d * d));
		// Lit from the upper left; white and lively to windward, dull to lee.
		float lit = dot(vec3(q, up), normalize(vec3(-0.5, 0.7, 0.5)));
		tone = 0.42 + 0.34 * lit + (lump - 0.5) * 0.55 - 0.34 * life - 0.08 * tongue;
		strip = floor((n + 0.5) / float(PUFFS) * rows);
		there = max(there, d > 0.86 ? 0.55 : mix(1.0, 0.86, step(0.62, life)));
	}
	// It tears into holes as it thins.
	if (fade < 1.0) {
		float torn = heads(p * 0.09 + vec2(-wind * clock * 0.3, seed));
		float left = fade * 1.25 - torn;
		there *= left < 0.0 ? 0.0 : (left < 0.12 ? 0.5 : 1.0);
	}
	COLOR = vec4(clamp(tone, 0.0, 1.0), (strip + 0.5) / rows, 0.0, there);
}
"

## The painted picture on the field: one strip of it, its edges blended as
## every standing picture's are (GroundStyle.UPRIGHT).
const SHOW := "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D picture : filter_nearest, repeat_disable;
uniform sampler2D tones : filter_nearest, repeat_disable;
uniform int kind = 0;
uniform float strip;
uniform float rows;
uniform float solid = 0.9;
uniform vec3 tint = vec3(1.0);
void fragment() {
	ivec2 whole = textureSize(picture, 0);
	vec2 p = UV * vec2(whole);
	float wide = max(max(fwidth(p.x), fwidth(p.y)), 1e-5);
	float sharp = clamp((1.0 / wide - 0.9) / 0.5, 0.0, 1.0);
	float reach = min(0.5 * wide, 0.5);
	vec2 lo = floor(p - reach);
	vec2 hi = floor(p + reach);
	vec2 far = clamp((p + reach - hi) / (2.0 * reach), 0.0, 1.0) * (hi - lo);
	vec4 sum = vec4(0.0);
	// One strip alone draws each screen pixel, the one most of it belongs to:
	// where two meet no line shows between them.
	float most = 0.0;
	float owner = -1.0;
	for (int i = 0; i < 4; i++) {
		vec2 n = vec2(float(i % 2), float(i / 2));
		vec2 part = mix(1.0 - far, far, n);
		vec2 at = mix(p + (n - 0.5) * 0.5 * wide, lo + n + 0.5, sharp);
		vec4 c = texelFetch(picture, clamp(ivec2(at), ivec2(0), whole - 1), 0);
		float share = mix(0.25, part.x * part.y, sharp) * c.a;
		sum += share * vec4(texelFetch(tones, ivec2(clamp(int(c.r * 6.0), 0, 5), kind), 0).rgb, 1.0);
		if (share > most) {
			most = share;
			owner = floor(c.g * rows);
		}
	}
	if (abs(owner - strip) > 0.5) {
		discard;
	}
	ALBEDO = sum.rgb / max(sum.a, 0.001) * tint;
	ALPHA = sum.a * solid;
}
"

## The banks drawn, by the number each cloud is given when first seen: never
## by its place in the list, which changes as the older ones go.
var _banks := {}
var _spare: Array = []
static var _paint: Shader
static var _show: Shader


func reset() -> void:
	for id in _banks:
		_put_away(_banks[id])
	_banks.clear()


func draw(clock: float) -> void:
	var G := Game.G
	var seen := {}
	for kind in KINDS:
		for cloud in G[kind]:
			var id: int = cloud.get("bank", 0)
			if id == 0:
				id = 1 + randi() % 1000000000
				cloud.bank = id
			seen[id] = true
			if not _banks.has(id):
				_banks[id] = _take()
				_banks[id].painted = -1.0
			_draw_bank(_banks[id], cloud, KINDS[kind], id, clock)
	for id in _banks.keys():
		if not seen.has(id):
			_put_away(_banks[id])
			_banks.erase(id)


func _draw_bank(bank: Dictionary, cloud: Dictionary, spec: Dictionary, id: int, clock: float) -> void:
	var at := Vector2(cloud.x, cloud.y)
	# At the level of the open field: it rolls over a trench, not down into it.
	bank.node.position = TrenchFlag.on_grid(TrenchTerrain.world(at.x, at.y, 0.0))
	for m in bank.strips:
		m.set_shader_parameter("tint", Vector3(NightDim.tint.r, NightDim.tint.g, NightDim.tint.b))
		m.set_shader_parameter("solid", spec.solid)
		m.set_shader_parameter("kind", spec.tones)
	var lean := TrenchTerrain.hill_slope(at, LEANS)
	if not TrenchTerrain.hills.is_empty() or bank.leant:
		# Clear of whatever stands above that slope, a bank or a knoll.
		var over := 0.0
		for x in [-75.0, -45.0, -20.0, 20.0, 45.0, 75.0]:
			for y in [-70.0, 0.0, 70.0]:
				over = maxf(over, TrenchTerrain.hill_at(at + Vector2(x, y)) - TrenchTerrain.hill_at(at) - lean.x * x)
		for k in ROWS:
			_set_near(bank.quads[k], k, lean.x, over)
		bank.leant = not TrenchTerrain.hills.is_empty()
	var beat := floorf(clock * RATE)
	if beat == bank.painted:
		return
	bank.painted = beat
	var m: ShaderMaterial = bank.paint
	var age := maxf(0.0, cloud.age)
	var well := 1.0 - pow(1.0 - clampf(age / WELL, 0.0, 1.0), 3.0)
	m.set_shader_parameter("clock", beat / RATE)
	m.set_shader_parameter("slope", lean.x)
	m.set_shader_parameter("seed", float(id % 89) + 0.5)
	m.set_shader_parameter("wind", 1.0 if cloud.get("wind", 1) >= 0 else -1.0)
	m.set_shader_parameter("grow", 0.15 + 0.85 * well)
	m.set_shader_parameter("fade", clampf((spec.life - age) / spec.fade, 0.0, 1.0))
	m.set_shader_parameter("high", spec.high)
	m.set_shader_parameter("reach", spec.reach * Vector2(1.0, sin(CameraRig.ELEVATION)))
	bank.view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _put_away(bank: Dictionary) -> void:
	bank.node.visible = false
	_spare.append(bank)


func _take() -> Dictionary:
	if not _spare.is_empty():
		var old: Dictionary = _spare.pop_back()
		old.node.visible = true
		return old
	if _paint == null:
		_paint = Shader.new()
		_paint.code = PAINT
		_show = Shader.new()
		_show.code = SHOW
	var view := SubViewport.new()
	view.size = SIZE
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var sheet := ColorRect.new()
	sheet.size = SIZE
	var paint := ShaderMaterial.new()
	paint.shader = _paint
	paint.set_shader_parameter("size", Vector2(SIZE))
	paint.set_shader_parameter("middle", MIDDLE)
	paint.set_shader_parameter("pixel", GroundStyle.PIXEL)
	paint.set_shader_parameter("rows", float(ROWS))
	sheet.material = paint
	view.add_child(sheet)
	var node := Node3D.new()
	add_child(node)
	var strips: Array = []
	var quads: Array = []
	var cell := GroundStyle.PIXEL * S
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE) * cell
	for k in ROWS:
		var m := ShaderMaterial.new()
		m.shader = _show
		m.set_shader_parameter("picture", view.get_texture())
		m.set_shader_parameter("tones", GroundStyle.texture("smoke_tones"))
		m.set_shader_parameter("strip", float(k))
		m.set_shader_parameter("rows", float(ROWS))
		strips.append(m)
		var strip := MeshInstance3D.new()
		strip.mesh = quad
		strip.material_override = m
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_near(strip, k)
		quads.append(strip)
		# Among the men by where they stand, not by the middle of their bodies.
		strip.sorting_use_aabb_center = false
		strip.sorting_offset = MAN_MIDDLE - NEARER + 0.3
		node.add_child(strip)
	return {"view": view, "paint": paint, "node": node, "strips": strips, "quads": quads, "leant": false, "painted": -1.0}


## Sets a strip as near the camera as the ground its puffs stand on, and clear
## of its bumps. Where the land rises to one side it is turned with it, in depth
## alone: on the screen nothing of it moves.
static func _set_near(strip: MeshInstance3D, k: int, lean := 0.0, over := 0.0) -> void:
	var axes := GroundStyle.facing()
	var cell := GroundStyle.PIXEL * S
	var down := (2.0 * (k + 0.5) / ROWS - 1.0) * 75.0 * sin(CameraRig.ELEVATION) * S
	var near := down / tan(CameraRig.ELEVATION) + NEARER + over * TrenchTerrain.LIFT / sin(CameraRig.ELEVATION)
	var turned := axes
	turned.x += axes.z * lean * TrenchTerrain.LIFT / S / sin(CameraRig.ELEVATION)
	strip.basis = turned
	strip.position = axes.x * (SIZE.x / 2.0 - MIDDLE.x) * cell + axes.y * (MIDDLE.y - SIZE.y / 2.0) * cell + axes.z * near


## Far enough before the ground that parapets and wire do not cut into it.
const NEARER := 1.0
## How much nearer the camera a man's middle is than his feet.
const MAN_MIDDLE := 0.7
