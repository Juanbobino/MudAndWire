class_name GroundPieces
extends Node3D
## What lies and stands on the pixel art ground (GroundStyle), each kind apart
## from the others and with a picture of its own: shell holes, the shade of
## trees and duckboards lie on it; wire and grass stand up from it. Nothing is
## painted into the ground, so one new shell hole repaints nothing else.

const S := TrenchTerrain.S
const PIXEL := GroundStyle.PIXEL
## How far out from its middle a crater's picture reaches, to its own edge.
const CRATER_EDGE := 0.72
const BOARDS_WIDTH := 11.0
## Wire: rows of a belt this far apart, set by turns to its left and right so
## that they knit into one tangle.
const WIRE_ROW := 11.5
const WIRE_ASIDE := 11.0
const WIRE_FRAMES := 6
const WIRE_WHOLE := 4
const GRASS := 70

const HEAD := "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled%s;
uniform sampler2D picture : filter_nearest_mipmap%s;
uniform vec3 tint = vec3(1.0);
"
## A picture lying on the ground, with the ground's own light on it (COLOR.r).
const LYING := "
varying float lit;
void vertex() {
	cam = vec2(dot(VERTEX, cam_right), dot(VERTEX, cam_up));
	lit = COLOR.r * 2.0;
}
void fragment() {
	float sharp;
	float lod;
	vec2 off = to_cell(sharp, lod);
	vec2 at = UV + dFdx(UV) * off.x + dFdy(UV) * off.y;
	float l = lit + dFdx(lit) * off.x + dFdy(lit) * off.y;
	vec4 c = textureLod(picture, at, lod);
	ALBEDO = c.rgb * (floor(l * 9.0 + 0.5) / 9.0) * tint;
	ALPHA = c.a;
}
"
## A picture standing to the camera.
const STANDING := "
void fragment() {
	vec4 c = texture(picture, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
"

var _materials := {}
var _nodes := {}
var _key := ""
var _check := 0.0


func _ready() -> void:
	for kind in ["crater", "crater_wet", "shadow"]:
		_add(kind, LYING, GroundStyle.LAYER_MARKS, "")
	_add("boards", LYING, GroundStyle.LAYER_BOARDS, ", repeat_enable")
	for kind in ["wire", "grass"]:
		_add(kind, STANDING, 0, "")


func _add(kind: String, body: String, layer: int, hint: String) -> void:
	var lying := body == LYING
	var shader := Shader.new()
	shader.code = HEAD % [", depth_draw_never" if lying else "", hint] + (GroundStyle.SNAP if lying else "") + body
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = layer
	material.set_shader_parameter("picture", GroundStyle.texture(kind))
	if lying:
		GroundStyle.set_camera(material)
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = material
	add_child(node)
	_materials[kind] = material
	_nodes[kind] = node


## The hour's light, as it falls on the ground.
func light(tint: Color) -> void:
	for m in _materials.values():
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))


func _process(delta: float) -> void:
	visible = GroundStyle.on
	_check -= delta
	if not visible or _check > 0.0 or Game.G.is_empty() or TrenchTerrain.heights.is_empty():
		return
	_check = 0.3
	var G := Game.G
	var key := str([TrenchTerrain.breach_version, TrenchTerrain.holes.size(), G.craters.size(), TrenchTerrain.with_sap, TrenchTerrain.built_link,
		TrenchTerrain.built_dig, G.F, G.trenches.map(func(T): return T.wireSections.map(func(v): return roundi(v / 10.0)))])
	if key != _key:
		_key = key
		build()


func build() -> void:
	_craters()
	_shadows()
	_boards()
	_wire()
	_grass()


# ---------- lying on the ground ----------

static func _light(p: Vector2) -> float:
	# The ground shader's own light (TrenchTerrain).
	var e := TrenchTerrain.STEP
	var g := Vector2(TrenchTerrain.height_at(p + Vector2(e, 0)) - TrenchTerrain.height_at(p - Vector2(e, 0)),
		TrenchTerrain.height_at(p + Vector2(0, e)) - TrenchTerrain.height_at(p - Vector2(0, e))) / (2.0 * e * TrenchTerrain.LIFT) * 1.9
	return clampf(0.45 + 0.55 * (0.45 * g.x + 0.55 * g.y + 0.7) / (0.7 * Vector3(g.x, g.y, 1.0).length()), 0.66, 1.12)


## Lays a picture over the ground round `at`, reaching `reach` out from it,
## on the ground's own grid so that the two never cut into each other.
func _lay(tool: SurfaceTool, at: Vector2, reach: Vector2, turn := 0.0) -> void:
	var step := TrenchTerrain.STEP
	var from := TrenchTerrain.REGION.position
	var out := GroundStyle.facing().z * GroundStyle.NEARER_MARKS
	var wide := reach.rotated(0.0).abs() if turn == 0.0 else Vector2.ONE * reach.length()
	var a := ((at - wide - from) / step).floor()
	var b := ((at + wide - from) / step).ceil()
	for j in range(int(a.y), int(b.y)):
		for i in range(int(a.x), int(b.x)):
			for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var p := from + (Vector2(i, j) + c) * step
				var l := _light(p) * 0.5
				tool.set_color(Color(l, l, l))
				tool.set_uv((p - at).rotated(-turn) / reach * 0.5 + Vector2(0.5, 0.5))
				tool.add_vertex(TrenchTerrain.world(p.x, p.y, TrenchTerrain.height_at(p)) + out)


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _craters() -> void:
	var tools := {"crater": _tool(), "crater_wet": _tool()}
	for h: Vector4 in TrenchTerrain.holes:
		var at := Vector2(h.x, h.y)
		if not GroundStyle.covers(at) or TrenchTerrain.surface_at(at) < 0.5:
			continue
		# About one in four stands in water, the larger ones; always the same.
		var n := absi(hash([roundi(h.x), roundi(h.y)]))
		var kind := "crater_wet" if h.z > 13.0 and n % 5 < 2 else "crater"
		_lay(tools[kind], at, Vector2(h.z, h.w) / CRATER_EDGE)
	for kind in tools:
		_nodes[kind].mesh = tools[kind].commit()


func _shadows() -> void:
	var tool := _tool()
	for t in Game.landscape.trees():
		var at := Vector2(t.x, t.y)
		if t.kind != "log" and GroundStyle.covers(at) and MapArt.tree_shown(t):
			_lay(tool, at + Vector2(1.5, 0.5), Vector2(clampf(float(t.h) * 0.32, 5.0, 14.0), clampf(float(t.h) * 0.16, 3.0, 8.0)))
	_nodes.shadow.mesh = tool.commit()


## Duckboards down the middle of every trench and connection.
func _boards() -> void:
	var tool := _tool()
	var lines: Array = []
	for d in MapArt.connection_paths():
		var p := MapArt.pts(d)
		p.pop_back()
		p[-1] = Vector2(Game.trench_x_at(2 if p[-1].x < 500.0 else 3, p[-1].y), p[-1].y)
		lines.append(p)
	lines.append_array(Config.TRENCH_PATHS.map(func(d): return MapArt.pts(d)))
	if Game.central_sap_built():
		lines.append_array(MapArt.link_paths(2).map(func(r): return r.pts))
	var picture := GroundStyle.texture("boards").get_size() * PIXEL
	for k in lines.size():
		_ribbon(tool, lines[k], BOARDS_WIDTH, picture.y, 0.25 + 0.1 * float(k >= 4))
	_nodes.boards.mesh = tool.commit()


func _ribbon(tool: SurfaceTool, line: Array, width: float, repeat: float, up: float) -> void:
	var out := GroundStyle.facing().z * GroundStyle.NEARER_BOARDS
	var s := 0.0
	var edge: Array = []
	for i in line.size():
		var here: Vector2 = line[i]
		var before: Vector2 = (here - line[i - 1]).normalized() if i > 0 else (line[1] - here).normalized()
		var after: Vector2 = (line[i + 1] - here).normalized() if i + 1 < line.size() else before
		var across := (before + after).normalized().orthogonal()
		across /= maxf(0.5, across.dot(before.orthogonal()))
		if i > 0:
			s += here.distance_to(line[i - 1])
		edge.append([here - across * width / 2.0, here + across * width / 2.0, s])
	for i in range(1, edge.size()):
		var a: Array = edge[i - 1]
		var b: Array = edge[i]
		var n := maxi(1, ceili((b[2] - a[2]) / 4.0))
		for k in n:
			var f := float(k) / n
			var g := float(k + 1) / n
			var mid: Vector2 = (a[0] + a[1]).lerp(b[0] + b[1], (f + g) / 2.0) / 2.0
			if not GroundStyle.covers(mid) or TrenchTerrain.in_breach(mid, 0.7):
				continue
			for c: Vector2 in [Vector2(0, f), Vector2(1, f), Vector2(0, g), Vector2(1, f), Vector2(1, g), Vector2(0, g)]:
				var p: Vector2 = (a[int(c.x)] as Vector2).lerp(b[int(c.x)], c.y)
				var l: Vector2 = ((a[0] + a[1]) as Vector2).lerp(b[0] + b[1], c.y) / 2.0
				tool.set_color(Color(0.5, 0.5, 0.5))
				tool.set_uv(Vector2(c.x, lerpf(a[2], b[2], c.y) / repeat))
				tool.add_vertex(TrenchTerrain.world(p.x, p.y, TrenchTerrain.height_at(l) + up * TrenchTerrain.LIFT) + out)


# ---------- standing up from it ----------

## One frame of a sheet standing at p, `size` texels large, its foot in the
## middle of the bottom edge and its pixels in line with the ground's.
func _stand(tool: SurfaceTool, p: Vector2, frame: int, frames: int, size: Vector2) -> void:
	var view := GroundStyle.facing()
	var cell := PIXEL * S
	# On the highest ground under it, so that no lip of a hole cuts it off.
	var high := -INF
	for k in 5:
		high = maxf(high, TrenchTerrain.height_at(p + Vector2((k - 2) * size.x * PIXEL * 0.24, 0.0)))
	var foot := TrenchTerrain.world(p.x, p.y, high)
	var u := snappedf(foot.dot(view.x) - size.x * cell / 2.0, cell)
	var v := snappedf(foot.dot(view.y), cell)
	var corner := view.x * u + view.y * v + view.z * (foot.dot(view.z) + GroundStyle.NEARER_STANDING)
	# It leans back from the camera no more than it must: it stands on its foot.
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_uv(Vector2((frame + c.x) / frames, 1.0 - c.y))
		tool.add_vertex(corner + view.x * c.x * size.x * cell + view.y * c.y * size.y * cell)


func _wire() -> void:
	var tool := _tool()
	var sheet := GroundStyle.texture("wire").get_size()
	var size := Vector2(sheet.x / WIRE_FRAMES, sheet.y)
	for t in Config.XS.size():
		var sections: Array = Game.G.trenches[t].wireSections
		var x := Game.combat.wire_x(t)
		if not GroundStyle.covers(Vector2(x, GroundStyle.AREA.get_center().y)):
			continue
		var gaps := MapArt.wire_gaps(x)
		var row := 0
		while row * WIRE_ROW < 520.0:
			var y := row * WIRE_ROW + 2.0
			row += 1
			var n := absi(hash([t, row]))
			var p := Vector2(x + (WIRE_ASIDE if row % 2 else -WIRE_ASIDE) + float(n % 9) - 4.0, y)
			var strength: float = sections[clampi(int(y / 520.0 * sections.size()), 0, sections.size() - 1)]
			if not GroundStyle.covers(p) or gaps.any(func(g): return y > g.x and y < g.y) or strength < 6.0:
				continue
			# The weaker the wire here, the more of its rows are cut.
			var whole := float(n / 11 % 100) < strength
			_stand(tool, p, n % WIRE_WHOLE if whole else WIRE_WHOLE + n % (WIRE_FRAMES - WIRE_WHOLE), WIRE_FRAMES, size)
	_nodes.wire.mesh = tool.commit()


func _grass() -> void:
	var tool := _tool()
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	var area := GroundStyle.AREA
	for i in GRASS:
		var p := area.position + Vector2(random.randf(), random.randf()) * area.size
		var frame := random.randi() % 4
		if TrenchTerrain.surface_at(p) > 0.95 and absf(TrenchTerrain.hole_dip(p)) < 0.4:
			_stand(tool, p, frame, 4, Vector2(14, 12))
	_nodes.grass.mesh = tool.commit()
