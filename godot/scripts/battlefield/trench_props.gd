class_name TrenchProps
extends Node3D
## Things built into the trenches, as models standing in the relief:
## - the scaling ladders on every fire step that assault parties climb to go
##   over the top (Combat.LADDER_ROWS);
## - the sandbag horseshoe round every machine gun, ours and the enemy's;
## - the trench upgrades (trenchUpgradeArt in the original, where they are
##   small flat marks): level 1 a sandbag parapet in staggered courses along
##   the enemy-side crest, level 2 plank revetments lining the rear wall
##   between posts, level 3 duckboards along the floor and boards facing the
##   fire step.
## Bags are rounded pillows and timber is in separate planks, each a little
## different in colour and set, so the work reads as made by hand.

const S := TrenchTerrain.S
const LIFT := TrenchTerrain.LIFT
## How far a ladder's rails stand off the wall and parapet, in world units.
const LADDER_CLEAR := 0.9 * LIFT
## How close a ladder's rails lie along the wall, in world units.
const RUNG_GAP := 2.7
const HUG := 0.35 * LIFT
## A sandbag, in map units: long, high, deep. Heights are stretched as the
## figures are (1 / cos 52°) so the bags stand true beside the men.
const BAG := Vector3(9.0, 2.8 / 0.6157, 5.6)

const COLOURS := {
	"bag": Color("#86734f"), "bag_dark": Color("#736241"), "bag_light": Color("#957f59"),
	"wood": Color("#6f593c"), "wood_light": Color("#84694a"), "ladder": Color("#8e724d"), "rung": Color("#a08259"), "wood_dark": Color("#43341f"),
}

## Boards and sacking after a shell: caked in the earth they lie in.
const MUDDY: Array[Color] = [Color("#5a4732"), Color("#493a2a"), Color("#66513a"), Color("#5f5039")]

## The ladders' rails and rungs are one or two screen pixels thick, too thin for
## the scene's own smoothing: their edges glittered as the view zoomed. Each is
## drawn as the box it is, seen from the camera, on a strip along its length,
## and works out itself how much of every screen pixel it covers and with which
## of its three faces (in NightDim's tones). First their look is laid, then how
## near they are, as with the wire (GroundPieces), so that a man behind a ladder
## is behind it. The pieces go from the far rail to the near one.
const ROD := "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, world_vertex_coords, %s;
uniform vec3 tint = vec3(1.0);
uniform vec4 tones; // up, front, side, away
varying flat vec2 ex;
varying flat vec2 ey;
varying flat vec2 ez;
varying flat vec3 turned;
varying flat float pixel;
varying vec2 at;
void vertex() {
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 u = INV_VIEW_MATRIX[1].xyz;
	vec3 o = INV_VIEW_MATRIX[2].xyz;
	pixel = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	vec3 a[3] = vec3[3](MODEL_MATRIX[0].xyz * 0.5, MODEL_MATRIX[1].xyz * 0.5, MODEL_MATRIX[2].xyz * 0.5);
	ex = vec2(dot(a[0], r), dot(a[0], u));
	ey = vec2(dot(a[1], r), dot(a[1], u));
	ez = vec2(dot(a[2], r), dot(a[2], u));
	turned = vec3(dot(a[0], o), dot(a[1], o), dot(a[2], o));
	// Along the longest edge, and across it on the screen.
	int k = length(a[0]) > length(a[1]) ? 0 : 1;
	vec2 run = k == 0 ? ex : ey;
	float reach = max(length(run), 1e-5);
	vec2 dir = run / reach;
	vec2 n = vec2(-dir.y, dir.x);
	float far = abs(dot(ex, dir)) + abs(dot(ey, dir)) + abs(dot(ez, dir)) + pixel;
	float wide = abs(dot(ex, n)) + abs(dot(ey, n)) + abs(dot(ez, n)) + pixel;
	vec2 corner = sign(UV - 0.5) * vec2(far, wide);
	at = dir * corner.x + n * corner.y;
	VERTEX = MODEL_MATRIX[3].xyz + a[k] * (corner.x / reach) + (r * n.x + u * n.y) * corner.y + o * (abs(turned.x) + abs(turned.y) + abs(turned.z) - abs(turned[k]));
}
// How much of a pixel at x lies between -h and h.
float covered(float x, float h) {
	x /= pixel;
	h /= pixel;
	return clamp(min(x + 0.5, h) - max(x - 0.5, -h), 0.0, 1.0);
}
vec2 across(vec2 e) {
	return vec2(-e.y, e.x) / max(length(e), 1e-6);
}
float whole(vec2 e, vec2 b, vec2 c) {
	vec2 n = across(e);
	return length(e) < 1e-5 ? 1.0 : covered(dot(at, n), abs(dot(b, n)) + abs(dot(c, n)));
}
float face(vec2 middle, vec2 b, vec2 c) {
	vec2 n = across(b);
	vec2 m = across(c);
	return covered(dot(at - middle, n), abs(dot(c, n))) * covered(dot(at - middle, m), abs(dot(b, m)));
}
void fragment() {
	vec3 part = vec3(face(ex * sign(turned.x), ey, ez), face(ey * sign(turned.y), ex, ez), face(ez * sign(turned.z), ex, ey));
	vec3 tone = vec3(tones.z, turned.y > 0.0 ? tones.x : tones.w, turned.z > 0.0 ? tones.y : tones.w);
	float sum = part.x + part.y + part.z;
	ALBEDO = COLOR.rgb * tint * (dot(part, tone) + 1e-4 * tone.y) / (sum + 1e-4);
	float cover = whole(ex, ey, ez) * whole(ey, ex, ez) * whole(ez, ex, ey);
	%s
}
"
static var _rod: ShaderMaterial


static func _rod_material() -> ShaderMaterial:
	if _rod == null:
		_rod = ShaderMaterial.new()
		_rod.shader = Shader.new()
		_rod.shader.code = ROD % ["depth_draw_never", "ALPHA = cover;"]
		_rod.render_priority = GroundStyle.LAYER_STANDING
		_rod.set_shader_parameter("tones", Vector4(NightDim.UP, NightDim.FRONT, NightDim.SIDE, NightDim.AWAY))
		var depth := ShaderMaterial.new()
		depth.shader = Shader.new()
		depth.shader.code = ROD % ["depth_draw_always", "if (cover < 0.5) { discard; }\n\tALPHA = 0.0;"]
		depth.render_priority = GroundStyle.LAYER_STANDING_DEPTH
		_rod.next_pass = depth
	return _rod


## What each trench was last built from, and the breaches the wreckage was.
var _keys := {}
var _wreck_version := -1
## Where each ladder stands, by "trench:row": foot and head on the map and
## their heights, for the men climbing them.
static var ladders: Dictionary = {}


## The ladder nearest a map point (a climber's way up), or {}.
static func ladder_near(p: Vector2) -> Dictionary:
	var best := {}
	var gap := 40.0
	for k in ladders:
		var l: Dictionary = ladders[k]
		var d: float = (l.head as Vector2).distance_to(p)
		if d < gap:
			gap = d
			best = l
	return best


## The ladder whose foot is within reach of p (a man standing at it), or {}.
static func ladder_at_foot(p: Vector2, reach := 6.0) -> Dictionary:
	for k in ladders:
		var l: Dictionary = ladders[k]
		if (l.foot as Vector2).distance_to(p) < reach:
			return l
	return {}


## The built nodes by trench (-1 for the wreckage).
var _layers := {}
## Collected pieces by mesh ("box", "bag" or "rod"): [transform, colour] pairs.
var _parts: Dictionary = {}
var _random := RandomNumberGenerator.new()


static func _mesh(kind: String) -> Mesh:
	if kind == "bag":
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 12
		sphere.rings = 6
		return NightDim.painted(sphere)
	if kind == "rod":
		return QuadMesh.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	return NightDim.painted(box)


## One piece from its centre and its three edge vectors (full lengths, world).
func _put(kind: String, colour: Color, centre: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:
	if not _parts.has(kind):
		_parts[kind] = []
	# The pieces are alike front and back; edges given left-handed would turn
	# them inside out, showing their far sides.
	if x.cross(y).dot(z) < 0.0:
		z = -z
	_parts[kind].append([Transform3D(Basis(x, y, z), centre), colour])


## A colour a little lighter or darker, for hand-made variety.
func _vary(name: String, amount := 0.08) -> Color:
	var c: Color = COLOURS[name]
	var k := _random.randf_range(-amount, amount)
	return c.lightened(k) if k > 0.0 else c.darkened(-k)


## Collects one box: size in map units (along the trench, high, across), the
## centre as a map point and a relief height, turned with the trench line.
func _add(colour: String, size: Vector3, p: Vector2, height: float, angle: float, tilt := 0.0, kind := "box") -> void:
	# Local x runs down the trench line (map direction (sin a, cos a)), y up,
	# z across it; tilt leans y about the trench line.
	var basis := Basis(Vector3.UP, angle - PI / 2.0) * Basis(Vector3.RIGHT, tilt)
	basis = basis.scaled_local(Vector3(size.x * S, size.y * S, size.z * S))
	_put(kind, COLOURS[colour], TrenchTerrain.world(p.x, p.y, height), basis.x, basis.y, basis.z)


func _build(group: int) -> void:
	for layer in _layers.get(group, []):
		layer.queue_free()
	_layers[group] = []
	for kind in _parts:
		var list: Array = _parts[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		if kind == "rod":
			node.material_override = _rod_material()
		else:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.roughness = 1.0
			node.material_override = NightDim.register(m)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_layers[group].append(node)
	_parts.clear()


static func _near(y: float, rows: Array, gap: float) -> bool:
	for r in rows:
		if absf(y - r) < gap:
			return true
	return false


func refresh() -> void:
	var G := Game.G
	if G.is_empty() or TrenchTerrain.heights.is_empty():
		return
	_rod_material().set_shader_parameter("tint", NightDim.tint)
	# Each trench is rebuilt only when it has changed itself (or lies on another
	# map, at another height): a barrage would otherwise rebuild them all at every hit.
	for t in Config.XS.size():
		var guns: Array = Game.combat.guns(t).map(func(gun): return gun.index)
		var hits: Array = TrenchTerrain.breaches.filter(func(b): return absf(b.x - Config.XS[t]) < 75.0).map(func(b): return [b.x, b.y, b.radius, b.fill])
		var key := str([TrenchTerrain.built_map, G.trenches[t].upgrade, G.trenches[t].dugout, TrenchTerrain.with_sap, TrenchTerrain.built_link > 0.0, TrenchTerrain.built_front, guns, Game.owner(t), G.F, hits])
		if key == _keys.get(t, ""):
			continue
		_keys[t] = key
		_random.seed = 0x5a4d + t
		_ladders(t)
		var level: int = G.trenches[t].upgrade
		if level >= 1:
			_sandbags(t)
		if level >= 2:
			_revetments(t)
		if level >= 3:
			_landings(t)
		for index in guns:
			_emplacement(t, index)
		_build(t)
	if TrenchTerrain.breach_version != _wreck_version:
		_wreck_version = TrenchTerrain.breach_version
		_wreckage()
		_build(-1)


## What is left of the works where shells broke in: splintered boards, posts
## snapped off or leaning, and burst sandbags half sunk in the loose earth.
func _wreckage() -> void:
	for b in TrenchTerrain.breaches:
		_random.seed = roundi(b.seed * 1000.0) + roundi(b.x) * 31 + roundi(b.y)
		var middle := Vector2(b.x, b.y)
		for k in roundi(b.radius * 0.36):
			var p: Vector2 = middle + Vector2.from_angle(_random.randf() * TAU) * float(b.radius) * _random.randf_range(0.15, 0.85)
			if TrenchTerrain.whole_relief_at(p) > -1.0:
				continue
			var dir := Vector2.from_angle(_random.randf() * TAU)
			if k % 3 == 2:
				# Burst and trodden flat.
				var long := BAG.x * _random.randf_range(0.7, 0.95) * S
				var lie := TrenchTerrain.world(p.x, p.y, TrenchTerrain.relief_at(p) * LIFT + 0.3 * S)
				_put("bag", MUDDY[3].darkened(_random.randf() * 0.2), lie, Vector3(dir.x, 0.0, dir.y) * long,
					Vector3.UP * BAG.y * 0.55 * S, Vector3(-dir.y, 0.0, dir.x) * BAG.z * 0.8 * S)
				continue
			# Lying along the slope, one end dug in.
			var length := _random.randf_range(6.0, 13.0)
			var a := p - dir * length * 0.5
			var c := p + dir * length * 0.5
			var from := TrenchTerrain.world(a.x, a.y, TrenchTerrain.relief_at(a) * LIFT - 0.6 * S)
			var to := TrenchTerrain.world(c.x, c.y, TrenchTerrain.relief_at(c) * LIFT + _random.randf_range(0.6, 3.5) * S)
			var X := to - from
			var Z := Vector3(-dir.y, 0.0, dir.x) * _random.randf_range(1.3, 2.4) * S
			_put("box", MUDDY[_random.randi() % 3].darkened(_random.randf() * 0.2), (from + to) * 0.5, X, Z.cross(X).normalized() * 0.8 * S, Z)


## A ladder up the enemy-side wall onto the parapet: two rails and seven
## rungs. Every ladder is set the same way, steep against the edge of the
## trench: its head rests on the crest of the wall and its foot stands seven
## to eleven units in from it (as close in as the rails can lie along the
## wall without passing into the earth). Where each one stands is kept in `ladders`, for the climbers.
func _ladders(t: int) -> void:
	for y in Combat.LADDER_ROWS:
		var crest := _crest(t, y)
		var head: Dictionary = TrenchTerrain.across(t, y, crest + 0.5)
		var along := Vector2(sin(head.angle), cos(head.angle)) # down the trench line
		var high := _ground_under(head.p, along) + 1.2 * LIFT
		# The foot stands where the ladder clears the wall; where the lip bulges,
		# its head reaches a little higher over the parapet instead.
		var foot: Dictionary = {}
		var low := 0.0
		var reach := INF
		for k in range(0, 9):
			var spot := TrenchTerrain.across(t, y, crest - 7.0 - k * 0.5)
			var base := _ground_under(spot.p, along) + 0.2 * LIFT
			var top := high
			for j in range(4, 16):
				var f := j / 16.0
				var need := _ground_under(spot.p.lerp(head.p, f), along) + HUG
				top = maxf(top, (need - base * (1.0 - f)) / f)
			if top < reach - 0.01:
				reach = top
				foot = spot
				low = base
			if top <= high:
				break
		high = reach
		ladders["%d:%d" % [t, int(y)]] = {"foot": foot.p, "low": low, "head": head.p, "high": high}
		var a := TrenchTerrain.world(foot.p.x, foot.p.y, low)
		var b := TrenchTerrain.world(head.p.x, head.p.y, high)
		var length := a.distance_to(b) / S
		var tilt := atan2((b - a).y, Vector2(b.x - a.x, b.z - a.z).length())
		var facing := TrenchTerrain.facing(t)
		var rail := func(side: float) -> void:
			var mid: Vector2 = (foot.p + head.p) / 2.0 + along * side
			_add("ladder", Vector3(1.5, length, 1.5), mid, (low + high) / 2.0, foot.angle, -facing * (PI / 2.0 - tilt), "rod")
		rail.call(-4.0)
		# A broken wall takes a shorter climb, and fewer rungs.
		var rungs := clampi(roundi(length / RUNG_GAP), 3, 7)
		for k in rungs:
			var f := (k + 0.6) / (rungs + 0.6)
			var p: Vector2 = foot.p.lerp(head.p, f)
			_add("rung", Vector3(6.5, 1.1, 1.1), p, lerpf(low, high, f), foot.angle, 0.0, "rod")
		rail.call(4.0)


## The highest ground under a ladder's two rails and its middle at p.
func _ground_under(p: Vector2, along: Vector2) -> float:
	var top := -INF
	for side in [-4.8, 0.0, 4.8]:
		top = maxf(top, TrenchTerrain.relief_at(p + along * side) * LIFT)
	return top


# ---------- sandbags ----------

## One bag lying with its length along `dir` (a map direction) at map point p,
## its bottom resting on `floor` (world height) or the ground under it.
func _bag(p: Vector2, dir: Vector2, floor := -INF) -> float:
	var length := BAG.x * _random.randf_range(0.9, 1.06)
	var high := BAG.y * _random.randf_range(0.88, 1.08)
	var deep := BAG.z * _random.randf_range(0.92, 1.06)
	var side := Vector2(-dir.y, dir.x)
	var ground := -INF
	for c in [p + dir * length * 0.4, p - dir * length * 0.4, p + side * deep * 0.4, p - side * deep * 0.4, p]:
		ground = maxf(ground, TrenchTerrain.relief_at(c) * LIFT)
	var base := maxf(ground - 0.25 * S, floor)
	var turn := _random.randf_range(-0.12, 0.12)
	var d := dir.rotated(turn)
	var x := Vector3(d.x, 0.0, d.y) * length * S
	var z := Vector3(-d.y, 0.0, d.x) * deep * S
	var y := Vector3.UP * high * S
	var shade: String = ["bag", "bag", "bag_dark", "bag_light"][_random.randi() % 4]
	_put("bag", _vary(shade, 0.06), TrenchTerrain.world(p.x, p.y, base + high * S * 0.5), x, y, z)
	return base + high * S * 0.82


## The across offset of the enemy-side crest at row y: where the ground
## stands highest just beyond the fire step.
static func _crest(t: int, y: float) -> float:
	var best := 19.0
	var top := -INF
	for o in range(12, 29):
		var h := TrenchTerrain.relief_at(TrenchTerrain.across(t, y, float(o)).p)
		if h > top:
			top = h
			best = o
	return best


## A sandbag parapet along the enemy-side crest: two bags deep at the bottom,
## a staggered course over them, a capping course on top. Gaps are left for
## the connections, the gun emplacements, the ladders and the sap's mouth.
func _sandbags(t: int) -> void:
	var y := 4.0
	var row := 0
	while y < 516.0:
		if TrenchTerrain.is_open(y, t) or _near(y, Combat.GUN_POSITIONS, 24.0) or _near(y, Combat.LADDER_ROWS, 7.0) \
				or (t == Raids.SAP_FROM and absf(y - Raids.SAP_Y) < 12.0):
			y += BAG.x
			row += 1
			continue
		if TrenchTerrain.in_breach(TrenchTerrain.across(t, y, 20.0).p):
			y += BAG.x
			row += 1
			continue
		var crest := _crest(t, y)
		var line: Dictionary = TrenchTerrain.across(t, y, crest)
		var along := Vector2(sin(line.angle), cos(line.angle))
		var front: Vector2 = TrenchTerrain.across(t, y, crest + 2.2).p
		var back: Vector2 = TrenchTerrain.across(t, y, crest - 2.2).p
		var top := maxf(_bag(front, along), _bag(back, along))
		var mid: Vector2 = TrenchTerrain.across(t, y + BAG.x * 0.5, crest).p
		if not TrenchTerrain.is_open(y + BAG.x * 0.5, t):
			var top2 := _bag(mid, along, top)
			if row % 2 == 0:
				_bag(TrenchTerrain.across(t, y, crest + 0.4).p, along, top2)
		y += BAG.x
		row += 1


## The horseshoe of bags round a machine gun's tripod (MachineGuns.stand_point),
## open toward its own trench so the gunner can reach it: three courses, each
## set half a bag round from the one below and a little smaller.
func _emplacement(t: int, index: int) -> void:
	var foot := MachineGuns.stand_point(t, index)
	var y := MachineGuns.operator_y(index)
	var line: Dictionary = TrenchTerrain.across(t, y, 0.0)
	var outward: Vector2 = (TrenchTerrain.across(t, y, 1.0).p - line.p).normalized()
	var centre := foot + outward * 5.0
	var tops := {}
	for course in 3:
		var count := 9 - course
		var spread := deg_to_rad(220.0 - course * 26.0)
		var radius := 13.0 - course * 0.7
		for i in count:
			var a := -spread / 2.0 + spread * i / (count - 1)
			var out := outward.rotated(a)
			var p := centre + out * radius
			var tangent := Vector2(-out.y, out.x)
			var slot := roundi(rad_to_deg(a) / 11.0)
			var floor: float = tops.get(slot, -INF) if course > 0 else -INF
			var top := _bag(p, tangent, floor)
			for k in [slot - 1, slot, slot + 1]:
				tops[k] = maxf(tops.get(k, -INF), top)


# ---------- timber ----------

## The rear wall at row y: the offsets where it leaves the floor and meets
## the ground above, found from the relief.
static func _wall(t: int, y: float, sign: float) -> Vector2:
	var floor_h := TrenchTerrain.relief_at(TrenchTerrain.across(t, y, 0.0).p)
	var bottom := 4.0
	var top := 16.0
	for o in range(2, 26):
		var h := TrenchTerrain.relief_at(TrenchTerrain.across(t, y, sign * o).p)
		if h < floor_h + 1.2:
			bottom = o
		if h < -1.0:
			top = o + 1
	return Vector2(bottom, maxf(top, bottom + 4.0))


## Plank revetments lining the rear wall: boards laid along the trench up
## the slope of the wall, held by dark posts every bay.
func _revetments(t: int) -> void:
	var y := 4.0
	var board := 7.0
	# Rows kept clear on the rear wall: the dugout door and the crate alcoves.
	var keep := []
	if Game.G.trenches[t].dugout:
		keep.append(333.0)
	for c in Game.rifle_crate_positions(t):
		keep.append(c.y)
	while y < 516.0:
		if TrenchTerrain.is_open(y, t) or _near(y + board * 0.5, keep, 15.0):
			y += board
			continue
		_planks(t, y, board, -1.0, 4)
		y += board


## Boards on one wall at row y, from its foot to its top, with a post at the
## start of each length.
func _planks(t: int, y: float, length: float, sign: float, count: int) -> void:
	if TrenchTerrain.in_breach(TrenchTerrain.across(t, y + length * 0.5, sign * 12.0).p, 1.0):
		return
	var wall := _wall(t, y, sign)
	var along_p: Dictionary = TrenchTerrain.across(t, y, 0.0)
	var along := Vector2(sin(along_p.angle), cos(along_p.angle))
	var X := Vector3(along.x, 0.0, along.y) * length * 0.96 * S
	var points := []
	for k in count + 1:
		var o := lerpf(wall.x, wall.y, float(k) / count)
		var p: Vector2 = TrenchTerrain.across(t, y + length * 0.5, sign * o).p
		points.append(TrenchTerrain.world(p.x, p.y, TrenchTerrain.relief_at(p) * LIFT + 0.35 * S))
	for k in count:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var Z := (b - a) * 0.92
		var Y := X.cross(Z).normalized() * 0.7 * S
		if Y.y < 0.0:
			Y = -Y
		_put("box", _vary("wood_light" if k % 2 == 0 else "wood", 0.1), (a + b) * 0.5 + Y * 0.5, X, Y, Z)
	# A post at the start of the length, standing proud of the boards.
	var foot: Vector3 = points[0]
	var head: Vector3 = points[count]
	var start := -X * 0.5
	var post := (head - foot)
	var thick := X.cross(post).normalized() * 1.4 * S
	if thick.y < 0.0:
		thick = -thick
	_put("box", _vary("wood_dark", 0.06), (foot + head) * 0.5 + start + thick * 0.9, X.normalized() * 1.5 * S, thick, post * 1.06)


## The boarded fire step at row y: a board set on edge against its riser and
## two laid flat along the top, for the men to stand on.
func _step_boards(t: int, y: float, length: float) -> void:
	var at := y + length * 0.5
	var ledge := TrenchTerrain.STEP_OFFSET
	if TrenchTerrain.in_breach(TrenchTerrain.across(t, at, ledge).p, 1.0):
		return
	var line: Dictionary = TrenchTerrain.across(t, at, 0.0)
	var along := Vector2(sin(line.angle), cos(line.angle))
	var X := Vector3(along.x, 0.0, along.y) * length * 0.97 * S
	var point := func(o: float, h: float) -> Vector3:
		var p: Vector2 = TrenchTerrain.across(t, at, o).p
		return TrenchTerrain.world(p.x, p.y, h)
	var top := -INF
	for o in [ledge - 2.0, ledge, ledge + 1.0]:
		top = maxf(top, TrenchTerrain.relief_at(TrenchTerrain.across(t, at, o).p) * LIFT)
	top += 0.3 * S
	for k in 2:
		var a: Vector3 = point.call(ledge - 3.6 + k * 2.6, top)
		var b: Vector3 = point.call(ledge - 1.2 + k * 2.6, top)
		_put("box", _vary("wood_light", 0.08), (a + b) * 0.5, X, Vector3.UP * 0.7 * S, b - a)
	var foot := TrenchTerrain.relief_at(line.p) * LIFT
	var face: Vector3 = point.call(ledge - 3.7, (top + foot) * 0.5)
	var out: Vector3 = (point.call(ledge - 2.9, top) - point.call(ledge - 3.7, top))
	_put("box", _vary("wood", 0.08).darkened(0.22), face, X, Vector3.UP * (top - foot), out)


## Duckboards along the floor, two runners under close slats, and boards
## facing the fire step where there is one.
func _landings(t: int) -> void:
	var y := 3.0
	while y < 517.0:
		if TrenchTerrain.is_open(y, t):
			y += 2.6
			continue
		var c: Dictionary = TrenchTerrain.across(t, y, 0.0)
		if TrenchTerrain.in_breach(c.p):
			y += 2.6
			continue
		var along := Vector2(sin(c.angle), cos(c.angle))
		var floor_h := TrenchTerrain.relief_at(c.p) * LIFT
		var across3 := Vector3(-along.y, 0.0, along.x) * TrenchTerrain.facing(t)
		var A := Vector3(along.x, 0.0, along.y)
		var at := TrenchTerrain.world(c.p.x, c.p.y, floor_h + 0.75 * S)
		_put("box", _vary("wood_light", 0.1), at, A * 1.5 * S, Vector3.UP * 0.5 * S, across3 * 7.0 * S)
		if int(y) % 13 < 3:
			for side in [-2.6, 2.6]:
				_put("box", _vary("wood_dark", 0.05), at + across3 * side * S - Vector3.UP * 0.5 * S, A * 13.0 * S, Vector3.UP * 0.6 * S, across3 * 1.1 * S)
		y += 2.6
	var y2 := 4.0
	while y2 < 516.0:
		if not TrenchTerrain.is_open(y2, t) and TrenchTerrain.facing(t) != 0:
			var riser := TrenchTerrain.relief_at(TrenchTerrain.across(t, y2, TrenchTerrain.STEP_OFFSET).p)
			if riser > -11.0 and riser < -4.0:
				_step_boards(t, y2, 7.0)
		y2 += 7.0
