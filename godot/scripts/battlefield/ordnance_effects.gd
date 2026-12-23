class_name OrdnanceEffects
extends Node3D
## Draws the artillery: shells in flight with their shadows, the guns' muzzle
## flashes, shell bursts with their earth fountains, lasting craters, smoke and
## gas clouds, Very lights and the trench lamps at night. Ports
## ordnance-effects.js, shellCraterArt(), flareSvg() and trenchLights().
## Everything is read from Game.G; nothing here changes the rules.

const S := TrenchTerrain.S
## MW_CLOUD_PUFFS: x, y, rx, ry of each puff in a cloud, in map units.
const CLOUD_PUFFS := [[0, 0, 42, 61], [-23, -42, 33, 45], [20, -63, 31, 40], [-24, 47, 35, 48],
	[22, 62, 31, 43], [-43, 3, 28, 40], [39, -17, 30, 44], [14, 20, 37, 48]]
const GAS_COLOURS := [Color("#939b6c"), Color("#b3b786"), Color("#757e52")]
const SMOKE_COLOURS := [Color("#b4b1a6"), Color("#cfcbbe"), Color("#92928a")]
const LAMP_COLOUR := Color(1.0, 0.72, 0.36)

var ground: Callable
var top_view := true

var _soft: Texture2D
var _quad: QuadMesh
var _lamp_texture: GradientTexture2D
var _shell_mesh: CapsuleMesh
var _crater_texture: Texture2D
var _scorch_texture: Texture2D
var _materials: Dictionary = {}
var _pools: Dictionary = {}
var _clock := 0.0
var _bursts: Array = []
var _muzzles: Array = []
var _crater_layer: Node3D
var _crater_key := ""
var _flare_light: OmniLight3D
var _lamps: Array = []


func _ready() -> void:
	_soft = CombatEffects._soft_texture()
	_quad = QuadMesh.new()
	_shell_mesh = CapsuleMesh.new()
	_shell_mesh.radius = 0.06
	_shell_mesh.height = 0.42
	_shell_mesh.radial_segments = 8
	_shell_mesh.rings = 2
	_crater_texture = _crater_art(Color("#1d1610"), Color("#33281e"), Color("#5c4a37"))
	_scorch_texture = _crater_art(Color("#3b342a"), Color("#4a4134"), Color("#5f5545"))
	_crater_layer = Node3D.new()
	add_child(_crater_layer)
	_flare_light = OmniLight3D.new()
	_flare_light.light_color = Color(1.0, 0.95, 0.82)
	_flare_light.omni_range = 13.0
	_flare_light.omni_attenuation = 1.3
	_flare_light.shadow_enabled = false
	_flare_light.visible = false
	add_child(_flare_light)
	Game.craters_changed.connect(func(): _crater_key = "")


## A shell hole seen from above: dark wet centre, broken earth rim, soft edge.
static func _crater_art(centre: Color, inner: Color, rim: Color) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, centre)
	g.set_offset(0, 0.0)
	g.set_color(1, Color(rim, 0.0))
	g.set_offset(1, 1.0)
	g.add_point(0.45, inner)
	g.add_point(0.66, Color(rim, 0.85))
	g.add_point(0.84, Color(rim, 0.35))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 96
	t.height = 96
	return t


func _material(key: String, colour: Color, additive := false, billboard := true, texture: Texture2D = null) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := CombatEffects._unshaded(colour, additive)
	m.albedo_texture = texture if texture else _soft
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_materials[key] = m
	return m


## Clears per-battle effects.
func reset() -> void:
	for key in _pools:
		for node in _pools[key]:
			node.visible = false
	_bursts.clear()
	_muzzles.clear()
	_crater_key = ""
	_flare_light.visible = false


func _height(x: float, y: float, lift: float) -> float:
	return 0.7 + lift * 0.15 if top_view else ground.call(Vector2(x, y)) + lift


func _take(pool: String, index: int, mesh: Mesh, material: Material) -> MeshInstance3D:
	if not _pools.has(pool):
		_pools[pool] = []
	var list: Array = _pools[pool]
	while list.size() <= index:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		list.append(node)
	var node: MeshInstance3D = list[index]
	node.material_override = material
	node.visible = true
	return node


func _hide_from(pool: String, count: int) -> void:
	if _pools.has(pool):
		var list: Array = _pools[pool]
		for i in range(count, list.size()):
			list[i].visible = false


static func _ease(v: float) -> float:
	var t := clampf(v, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _process(delta: float) -> void:
	var G := Game.G
	if G.is_empty() or not G.has("shellSupply"):
		return
	if G.running:
		_clock += delta
	_track_new()
	_draw_craters()
	_draw_shells()
	_draw_muzzles()
	_draw_bursts()
	_draw_clouds()
	_draw_flare()
	_draw_lamps()


## Starts a burst for each new blast and a muzzle flash for each new shell.
func _track_new() -> void:
	var G := Game.G
	for blast in G.blasts:
		if blast.get("fx", false):
			continue
		blast.fx = true
		_bursts.append({"x": blast.x, "y": blast.y, "kind": blast.get("payload", "he"), "at": _clock - minf(0.6, blast.age),
			"life": 1.5 if blast.get("payload", "he") == "he" else 1.05, "seed": randi() % 97})
	for shell in G.shells:
		if shell.get("fx", false):
			continue
		shell.fx = true
		if shell.get("elapsed", 0.0) > shell.get("flight", 1.0) * 0.3:
			continue
		_muzzles.append({"x": shell.ox, "y": shell.oy, "at": _clock})
	_bursts = _bursts.filter(func(b): return _clock - b.at < b.life)
	_muzzles = _muzzles.filter(func(m): return _clock - m.at < 0.65)


# ---------- craters ----------

func _draw_craters() -> void:
	var G := Game.G
	var key := "%d:%s:%d" % [G.craters.size(), top_view, G.craters.back().seed if not G.craters.is_empty() else 0]
	if key == _crater_key:
		return
	_crater_key = key
	var n := 0
	# Seen at a slant the holes are dug and painted into the ground itself; a
	# flat picture over them would only poke out of their sides.
	for c in G.craters if top_view else []:
		var dry: bool = c.get("kind", "mud") == "dry"
		var tex := _scorch_texture if dry else _crater_texture
		var m := _material("crater-dry" if dry else "crater", Color(1, 1, 1, 0.92 if not dry else 0.6), false, false, tex)
		m.render_priority = -1
		var node := _take("crater", n, _quad, m)
		var r: float = c.radius * 2.3 * S
		var d: float = c.depth * 2.3 * S
		node.rotation = Vector3(-PI / 2.0, float(c.seed % 628) / 100.0 * 0.15, 0.0)
		node.scale = Vector3(r, d * 1.25, 1.0)
		node.position = TrenchTerrain.world(c.x, c.y, 0.3 if top_view else ground.call(Vector2(c.x, c.y)) + 0.06)
		n += 1
	_hide_from("crater", n)


# ---------- shells in flight ----------

func _draw_shells() -> void:
	var n := 0
	for sh in Game.G.shells:
		var p := clampf(sh.elapsed / sh.flight, 0.0, 1.0)
		var gx: float = lerpf(sh.ox, sh.tx, p)
		var gy: float = lerpf(sh.oy, sh.ty, p)
		var lift := sin(p * PI)
		var band := GAS_COLOURS[0] if sh.get("gas", false) else (SMOKE_COLOURS[1] if sh.get("smoke", false) else Color("#5f6650"))
		var body := _take("shell", n, _shell_mesh, _material("shell-" + band.to_html(), band.darkened(0.25), false, false))
		var shadow := _take("shell-shadow", n, _quad, _material("shadow", Color(0.07, 0.08, 0.06, 0.3)))
		var pos: Vector3
		var next: Vector3
		if top_view:
			# As in the 2D original: the arc lifts the shell up the screen.
			pos = TrenchTerrain.world(sh.x, sh.y, 1.2)
			var q := minf(1.0, p + 0.02)
			next = TrenchTerrain.world(lerpf(sh.ox, sh.tx, q), lerpf(sh.oy, sh.ty, q) - sin(q * PI) * sh.arc, 1.2)
			shadow.position = TrenchTerrain.world(gx, gy + 5.0, 0.65)
		else:
			var arc: float = (sh.arc + Vector2(sh.tx - sh.ox, sh.ty - sh.oy).length() * 0.22) * S
			pos = TrenchTerrain.world(gx, gy, ground.call(Vector2(gx, gy)) + 0.2 + lift * arc)
			var q := minf(1.0, p + 0.02)
			var nx: float = lerpf(sh.ox, sh.tx, q)
			var ny: float = lerpf(sh.oy, sh.ty, q)
			next = TrenchTerrain.world(nx, ny, ground.call(Vector2(nx, ny)) + 0.2 + sin(q * PI) * arc)
			shadow.position = TrenchTerrain.world(gx, gy, ground.call(Vector2(gx, gy)) + 0.05)
		var dir := next - pos
		if dir.length() < 0.0001:
			dir = Vector3.RIGHT
		body.transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.FORWARD) * Basis(Vector3.RIGHT, PI / 2.0), pos)
		shadow.scale = Vector3(0.6, 0.22, 1.0) * (1.0 - 0.35 * lift)
		n += 1
	_hide_from("shell", n)
	_hide_from("shell-shadow", n)


func _draw_muzzles() -> void:
	var n := 0
	for m in _muzzles:
		var age: float = _clock - m.at
		var flash := _take("muzzle", n, _quad, _material("muzzle", Color("#edc686"), true))
		flash.position = TrenchTerrain.world(m.x, m.y, _height(m.x, m.y, 0.5))
		flash.scale = Vector3.ONE * 1.4
		flash.transparency = clampf(age / 0.13, 0.0, 1.0)
		var puff := _take("muzzle-smoke", n, _quad, _material("muzzle-smoke", Color("#a49b88", 0.42)))
		puff.position = TrenchTerrain.world(m.x - age * 9.0, m.y - age * 5.0, _height(m.x, m.y, 0.5 + age))
		puff.scale = Vector3.ONE * 0.8 * (1.0 + age * 2.0)
		puff.transparency = clampf(age / 0.65, 0.0, 1.0)
		n += 1
	_hide_from("muzzle", n)
	_hide_from("muzzle-smoke", n)


# ---------- bursts (mwOrdnancePaintBurst) ----------

func _draw_bursts() -> void:
	var counts := {"burst-flash": 0, "burst-earth": 0, "burst-dust": 0, "burst-debris": 0}
	for b in _bursts:
		var age: float = _clock - b.at
		var he: bool = b.kind == "he"
		var size := 1.0 if he else 0.48
		var progress := _ease(age / (0.65 if he else 0.42))
		var fade := clampf((b.life - age) / 0.65, 0.0, 1.0)
		var base := _height(b.x, b.y, 0.0)
		var flash_alpha := clampf(1.0 - age / (0.16 if he else 0.11), 0.0, 1.0)
		if flash_alpha > 0:
			var f := _take("burst-flash", counts["burst-flash"], _quad, _material("burst-flash" if he else "burst-flash-dull", Color("#ffd98f") if he else Color("#c8c0a0"), true))
			f.position = TrenchTerrain.world(b.x, b.y, base + 0.4)
			f.scale = Vector3.ONE * (0.35 + progress * 0.9) * size * 4.2
			f.transparency = 1.0 - flash_alpha
			counts["burst-flash"] += 1
		# The earth fountain: clods thrown up and falling back.
		var earth_alpha := clampf(1.0 - age / 0.95, 0.0, 1.0) * (1.0 if he else 0.55)
		if earth_alpha > 0:
			# Four columns of thrown earth (the original's earth-fountain shapes).
			var clods := 8 if he else 3
			for i in clods:
				var angle: float = i * 2.399 + b.seed * 0.71
				var speed := (2.6 + (i % 3) * 1.1) * size
				var e := _take("burst-earth", counts["burst-earth"], _quad, _material("earth-%d" % (i % 2) if he else "earth-dry", (Color("#3d3127") if i % 2 else Color("#5a4632")) if he else Color("#8c826d")))
				var spread := Vector2(cos(angle), sin(angle) * 0.6) * (4.0 + 16.0 * progress) * size
				var rise := maxf(0.0, speed * age * 2.4 - 5.5 * age * age)
				if top_view:
					e.position = TrenchTerrain.world(b.x + spread.x, b.y + spread.y - rise / S * 0.45, base + 0.3)
				else:
					e.position = TrenchTerrain.world(b.x + spread.x, b.y + spread.y, base + 0.25 + rise)
				e.scale = Vector3(1.0, 1.7, 1.0) * size * (0.55 + progress * 0.7)
				e.transparency = 1.0 - earth_alpha
				counts["burst-earth"] += 1
		var dust_colour := Color("#81715b") if he else (Color("#9ca578") if b.kind == "gas" else Color("#b8b5a9"))
		var dust_alpha := clampf(age / 0.14, 0.0, 1.0) * fade * (0.8 if he else 0.55)
		for i in 4:
			var offsets := [Vector2(-17, 1), Vector2(0, -7), Vector2(20, 5), Vector2(4, 13)]
			var radii := [18.0, 23.0, 19.0, 25.0]
			var k := (0.22 + progress * 1.18) * size
			var d := _take("burst-dust", counts["burst-dust"], _quad, _material("dust-" + b.kind, dust_colour))
			var o: Vector2 = offsets[i] * k
			d.position = TrenchTerrain.world(b.x + o.x, b.y + o.y, base + 0.3 + age * 0.5)
			d.scale = Vector3.ONE * radii[i] * 2.0 * S * k * 1.6
			d.transparency = 1.0 - dust_alpha
			counts["burst-dust"] += 1
		var debris_alpha := clampf(1.0 - age / 1.1, 0.0, 1.0) * fade
		if debris_alpha > 0:
			for i in (7 if he else 3):
				var angle: float = i * 2.399 + b.seed * 0.71
				var velocity := (27.0 + (i % 3) * 13.0) * size
				var dx := sin(angle) * velocity * age
				var up := absf(cos(angle)) * velocity * age - 36.0 * age * age
				var q := _take("burst-debris", counts["burst-debris"], _quad, _material("debris", Color("#514330")))
				if top_view:
					q.position = TrenchTerrain.world(b.x + dx, b.y - up, base + 0.5)
				else:
					q.position = TrenchTerrain.world(b.x + dx, b.y, base + 0.2 + maxf(0.0, up * S * 2.0))
				q.scale = Vector3.ONE * 0.14
				q.transparency = 1.0 - debris_alpha
				counts["burst-debris"] += 1
	for pool in counts:
		_hide_from(pool, counts[pool])


# ---------- smoke and gas clouds (mwOrdnancePaintCloud) ----------

func _draw_clouds() -> void:
	var G := Game.G
	var n := 0
	var entries: Array = []
	for c in G.smoke:
		entries.append([c, false])
	for c in G.gas:
		entries.append([c, true])
	# In the 2.5D view a billboard shows the map's depth foreshortened.
	var squash := 1.0 if top_view else sin(deg_to_rad(52.0))
	for entry in entries:
		var cloud: Dictionary = entry[0]
		var gas: bool = entry[1]
		var age := maxf(0.0, cloud.age)
		var lifetime := 11.0 if gas else 45.0
		var fade := clampf((lifetime - age) / (1.0 if gas else 8.0), 0.0, 1.0)
		var grow := _ease(age / 0.9)
		var alpha := (0.35 + 0.65 * grow) * (0.78 if gas else 0.85) * fade
		var phase := float(int(cloud.x * 7.0 + cloud.y) % 11)
		var colours: Array = GAS_COLOURS if gas else SMOKE_COLOURS
		var puffs := PackedVector4Array()
		var shades := PackedFloat32Array()
		for i in CLOUD_PUFFS.size():
			var p: Array = CLOUD_PUFFS[i]
			var progress := _ease((age - (i % 3) * 0.06) / 0.85)
			var size := 0.13 + 0.87 * progress
			var wave := sin(_clock * 0.58 + i * 1.7 + phase)
			var roll := 1.0 + 0.025 * cos(_clock * 0.65 + i * 1.3 + phase)
			var spread := 0.93 if gas else 1.0
			var x: float = p[0] * size * spread + wave * 2.4 * progress
			var y: float = p[1] * size + cos(_clock * 0.46 + i + phase) * 2.0 * progress
			puffs.append(Vector4(x, y, p[2] * size * roll, p[3] * size * roll))
			shades.append(0.5 + (0.18 if i == 0 else 0.0) + 0.07 * wave)
		var node := _take("cloud", n, _quad, _cloud_material(n))
		var m: ShaderMaterial = node.material_override
		m.set_shader_parameter("puffs", puffs)
		m.set_shader_parameter("shades", shades)
		m.set_shader_parameter("colours", PackedColorArray(colours))
		m.set_shader_parameter("alpha", alpha)
		m.set_shader_parameter("extent", CLOUD_EXTENT)
		node.position = TrenchTerrain.world(cloud.x, cloud.y, _height(cloud.x, cloud.y, 0.6))
		node.scale = Vector3(2.0 * CLOUD_EXTENT * S, 2.0 * CLOUD_EXTENT * S * squash, 1.0)
		node.transparency = 0.0
		n += 1
	_hide_from("cloud", n)


## Half the side of the square a whole cloud is drawn in (map units): the
## farthest puff's reach (63 + 61) and the soft edge.
const CLOUD_EXTENT := 140.0
## Smoke and gas, as the original drew them: the puffs of a cloud merged
## into one soft shape (a group blurred, then faded as a whole), not a heap
## of separately see-through balls. One billboard per cloud; the puffs are
## ellipses in map units about its centre.
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix;
uniform vec4 puffs[8];
uniform float shades[8];
uniform vec4 colours[3];
uniform float alpha = 1.0;
uniform float extent = 140.0;
// The original's Gaussian blur (3.2) over its ellipses, in map units.
const float SOFT = 9.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * extent;
	vec3 colour = vec3(0.0);
	float cover = 0.0;
	// Painted in order, each puff over the last, as the SVG group was.
	for (int i = 0; i < 8; i++) {
		vec4 e = puffs[i];
		vec2 q = (p - e.xy) / max(e.zw, vec2(1.0));
		float r = length(q);
		float edge = SOFT / max(min(e.z, e.w), 1.0);
		float a = (1.0 - smoothstep(1.0 - edge, 1.0 + edge, r)) * shades[i];
		colour = mix(colour, colours[i % 3].rgb, a / max(cover + a * (1.0 - cover), 0.001));
		cover = cover + a * (1.0 - cover);
	}
	ALBEDO = colour;
	ALPHA = cover * alpha;
}
"""
var _cloud_shader: Shader
var _cloud_materials: Array = []


func _cloud_material(index: int) -> ShaderMaterial:
	if _cloud_shader == null:
		_cloud_shader = Shader.new()
		_cloud_shader.code = CLOUD_SHADER
	while _cloud_materials.size() <= index:
		var m := ShaderMaterial.new()
		m.shader = _cloud_shader
		_cloud_materials.append(m)
	return _cloud_materials[index]


# ---------- Very lights (flareSvg) ----------

func _draw_flare() -> void:
	var f = Game.G.flare
	if f == null:
		_flare_light.visible = false
		_hide_from("flare", 0)
		_hide_from("flare-glow", 0)
		return
	var pose: Vector3 = Game.artillery.flare_pose(f)
	var bright: float = Game.artillery.flare_brightness(f)
	var star := _take("flare", 0, _quad, _material("flare", Color(1.0, 0.97, 0.85), true))
	var at: Vector3
	if top_view:
		at = TrenchTerrain.world(pose.x, pose.y, 1.4)
	else:
		at = TrenchTerrain.world(pose.x, f.y, ground.call(Vector2(pose.x, f.y)) + pose.z * S)
	star.position = at
	star.scale = Vector3.ONE * (0.35 + 0.25 * bright)
	if f.lit:
		var glow := _take("flare-glow", 0, _quad, _material("flare-glow", Color(1.0, 0.94, 0.75, 0.5), true, false))
		glow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		glow.position = TrenchTerrain.world(f.x, f.y, 0.72 if top_view else 0.3)
		glow.scale = Vector3(380.0 * S, 290.0 * S, 1.0)
		glow.transparency = 1.0 - bright * Game.night_strength() / 0.68 * 0.8
		_flare_light.visible = true
		_flare_light.position = at + Vector3(0, 1.5 if top_view else 0.0, 0)
		_flare_light.light_energy = 3.2 * bright * clampf(Game.night_strength() / 0.68, 0.15, 1.0)
	else:
		_hide_from("flare-glow", 0)
		_flare_light.visible = false


# ---------- trench lamps at night (trenchLights) ----------

func _lamp_positions() -> Array:
	var G := Game.G
	var out: Array = []
	for t in Config.XS.size():
		var rear := -1.0 if t < 3 else 1.0
		var front: bool = t == G.F or t == G.F + 1
		var mount := func(station: float, offset: float, along: float, kind: String) -> void:
			var slope := (Game.trench_x_at(t, station + 1.0) - Game.trench_x_at(t, station - 1.0)) / 2.0
			var normal := 1.0 / sqrt(1.0 + slope * slope)
			out.append({"x": Game.trench_x_at(t, station) + (rear * offset + along * slope) * normal,
				"y": station + (-rear * offset * slope + along) * normal, "kind": kind})
		if not front:
			mount.call(104.0, 19.0, 0.0, "lamp")
			mount.call(445.0, 19.0, 0.0, "lamp")
		if G.trenches[t].dugout:
			mount.call(333.0, 32.0, -9.0, "door" if front else "lamp")
		elif not front:
			mount.call(343.0, 19.0, 0.0, "lamp")
	for p in [[175, 65], [825, 65], [175, 485], [825, 485]]:
		out.append({"x": float(p[0]), "y": float(p[1]), "kind": "lamp"})
	return out


## The lamplight gradient (radialGradient#lamplight).
func _lamp_light() -> Texture2D:
	if _lamp_texture == null:
		var g := Gradient.new()
		g.set_offset(0, 0.0)
		g.set_color(0, Color(Color("#ffb65a"), 0.75))
		g.set_offset(1, 1.0)
		g.set_color(1, Color(Color("#e98d3a"), 0.0))
		g.add_point(0.35, Color(Color("#e98d3a"), 0.3))
		_lamp_texture = GradientTexture2D.new()
		_lamp_texture.gradient = g
		_lamp_texture.fill = GradientTexture2D.FILL_RADIAL
		_lamp_texture.fill_from = Vector2(0.5, 0.5)
		_lamp_texture.fill_to = Vector2(1.0, 0.5)
		_lamp_texture.width = 128
		_lamp_texture.height = 128
	return _lamp_texture


func _draw_lamps() -> void:
	var opacity := minf(1.0, Game.night_strength() / 0.68)
	if opacity < 0.05:
		_hide_from("lamp-glow", 0)
		_hide_from("lamp", 0)
		return
	var flicker := 0.94 + 0.06 * sin(_clock * 9.0)
	var n := 0
	for p in _lamp_positions():
		var door: bool = p.kind == "door"
		var glow := _take("lamp-glow", n, _quad, _material("lamp-glow", Color.WHITE, false, false, _lamp_light()))
		glow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		glow.position = TrenchTerrain.world(p.x, p.y, 0.68 if top_view else ground.call(Vector2(p.x, p.y)) + 0.08)
		# The original's lamplight: a radial glow of 20 or 42 units, screened over the ground.
		glow.scale = Vector3.ONE * (40.0 if door else 84.0) * S
		glow.transparency = 1.0 - opacity * (0.5 if door else 1.0) * flicker
		var lamp := _take("lamp", n, _quad, _material("lamp", Color("#f3c96b"), false))
		lamp.position = TrenchTerrain.world(p.x, p.y, _height(p.x, p.y, 0.45))
		lamp.scale = Vector3.ONE * (0.0 if door else 0.2)
		lamp.transparency = 1.0 - opacity
		n += 1
	_hide_from("lamp-glow", n)
	_hide_from("lamp", n)
