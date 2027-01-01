class_name GroundPieces
extends Node3D
## What lies and stands on the field, each kind apart from the others and with
## a picture of its own in assets/ground (GroundStyle): trodden yards, shell
## holes, scorched earth, duckboards and puddles lie on the ground; wire, grass,
## sandbags and litter stand up from it. Nothing is painted into the ground, so
## one new shell hole repaints nothing else. The camp's tents, howitzers and
## shells are here too (CAMP_PIECES).

const S := TrenchTerrain.S
const PIXEL := GroundStyle.PIXEL
## How far out from its middle a crater's picture reaches, to its own edge.
const CRATER_EDGE := 0.72
const BOARDS_WIDTH := 11.0
const DUCKWALK_WIDTH := 36.0 * PIXEL
const STAIRS_WIDTH := 46.0 * PIXEL
## Where along the ways out of the supply trench the steps begin and end, and
## from where on they are a walk of boards over the surface.
const STAIRS_FROM := 23.0
const STAIRS_TO := 41.0
## The paths from that walk to the tents and the guns: row, and how far in.
const SPURS := [[260.0, -88.0], [95.0, -82.0], [425.0, -82.0]]
const WALK_X := -105.0
## Wire: rows of a belt this far apart. A broad belt's are set by turns to its
## left and right, so that they knit into one tangle.
const WIRE_ROW := 11.5
const WIRE_ASIDE := 11.0
const WIRE_FRAMES := 6
const WIRE_WHOLE := 4
## How far above and below the sector the wire runs on.
const WIRE_SPAN := Vector2(-364.0, 873.0)
const GRASS_FRAMES := 8
const BAG_FRAMES := 3
const LITTER_FRAMES := 5
## Standing wheat (FieldMap.wheat): its clumps, and how far apart they stand.
const WHEAT_FRAMES := 6
const WHEAT_STEP := Vector2(7.5, 6.0)
## What stands in the camp: where, and how many of its picture's rows lie on
## the ground before that point (`below` in make_ground_textures.py). A tent's
## foot is `round`, so many pixels to its side and to its front: the canvas
## stands on that line, and a man past it is inside, seen through the doorway
## with the dark (tent_inside) behind him.
const CAMP_PIECES := {
	"howitzer": {"at": MapArt.FIELD_GUNS, "below": 28},
	"shells": {"at": [Vector2(-137, 303)], "below": 6},
	"tent_inside": {"at": [RearArea.OFFICERS, RearArea.HOSPITAL], "below": 52},
	"tent": {"at": [RearArea.OFFICERS], "below": 52, "round": Vector2(54, 34)},
	"tent_hospital": {"at": [RearArea.HOSPITAL], "below": 52, "round": Vector2(54, 34)},
}

## The houses' sheets: kinds by states, how many rows of a picture lie before
## the middle of the house, and how many rows above that its far and near walls
## stand (HOUSE in tools/pixel_models.py).
const HOUSE_FRAMES := 9
const HOUSE_BELOW := 52
const HOUSE_WALLS := {"house_back": 27.0, "house_front": -27.0}

const HEAD := "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled%s;
uniform sampler2D picture : %s;
uniform vec3 tint = vec3(1.0);
"
## A picture draped over the ground, following its shape and light. UV2 tells
## a shell hole how near another one lies: x any other, y a larger.
const DRAPED := "
uniform float open_only = 1.0;
void fragment() {
	vec2 off[4];
	float share[4];
	float lod;
	cells(off, share, lod);
	vec4 uv = vec4(UV, UV2);
	vec4 ux = dFdx(uv);
	vec4 uy = dFdy(uv);
	vec2 k = vec2(open_k, shade);
	vec2 kx = dFdx(k);
	vec2 ky = dFdy(k);
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 at = uv + ux * off[i].x + uy * off[i].y;
		vec2 here = k + kx * off[i].x + ky * off[i].y;
		vec4 c = textureLod(picture, at.xy, lod);
		float r = length(at.xy * 2.0 - 1.0) / 0.72;
		if (here.x < 0.6 * open_only || at.w < 0.96 || (at.z < 0.94 && r > 0.88) || max(abs(at.x - 0.5), abs(at.y - 0.5)) > 0.5) {
			c.a = 0.0;
		}
		sum += share[i] * c.a * vec4(c.rgb * (floor(here.y * 9.0 + 0.5) / 9.0), 1.0);
	}
	ALBEDO = sum.rgb / max(sum.a, 0.001) * tint;
	ALPHA = sum.a;
}
"
## A ribbon of boards, laid level across. Water standing in the trench covers
## it as it covers the floor.
const RIBBON := "
uniform float water[6];
uniform float line_x[6];
varying float lit;
varying float stand;
void vertex() {
	cam = vec2(dot(VERTEX, cam_right), dot(VERTEX, cam_up));
	lit = COLOR.r * 2.0;
	stand = 0.0;
	if (COLOR.g > 0.5) {
		float x = VERTEX.x / 0.05;
		float w = water[0];
		for (int i = 0; i < 5; i++) {
			w = mix(w, water[i + 1], smoothstep(0.35, 0.65, (x - line_x[i]) / (line_x[i + 1] - line_x[i])));
		}
		stand = max(0.0, (w - 0.15) * 6.5);
		VERTEX += cam_out * stand * 0.09;
	}
}
void fragment() {
	vec2 off[4];
	float share[4];
	float lod;
	cells(off, share, lod);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec4 c = textureLod(picture, UV + ux * off[i].x + uy * off[i].y, lod);
		sum += share[i] * c.a * vec4(c.rgb, 1.0);
	}
	ALBEDO = sum.rgb / max(sum.a, 0.001) * lit * tint;
	ALPHA = sum.a * (stand < 0.05 ? 1.0 : clamp(0.65 - stand * 0.2, 0.0, 1.0));
}
"
## A picture standing to the camera.
const STANDING := "
void fragment() {
	vec4 c = upright(picture, UV);
	ALBEDO = c.rgb / max(c.a, 0.001) * tint;
	ALPHA = c.a;
}
"
## The same again, unseen: only how near it is, for what is drawn after it.
const STANDING_DEPTH := "
uniform vec3 back = vec3(0.0);
void vertex() {
	VERTEX -= back;
}
void fragment() {
	if (upright(picture, UV).a < 0.35) {
		discard;
	}
	ALBEDO = tint;
	ALPHA = 0.0;
}
"

var _materials := {}
var _nodes := {}
## What each kind was last laid from (_state).
var _keys := {}
var _check := 0.0
## Shell holes already draped, by what they were draped from.
var _draped := {}
var _draped_on := -1


func _ready() -> void:
	_add("yard", DRAPED, GroundStyle.LAYER_YARD, GroundStyle.NEARER_MARKS * 0.6)
	_add("cobbles", DRAPED, GroundStyle.LAYER_YARD, GroundStyle.NEARER_MARKS * 0.6)
	for kind in ["crater", "crater_wet", "pad", "scorch", "pit", "puddle"]:
		_add(kind, DRAPED, GroundStyle.LAYER_MARKS, GroundStyle.NEARER_MARKS)
	for kind in ["pad", "scorch", "pit", "puddle"]:
		_materials[kind].set_shader_parameter("open_only", 0.0)
	_add("shadow", DRAPED, GroundStyle.LAYER_WAYS, GroundStyle.NEARER_MARKS)
	for kind in ["duckwalk", "stairs", "boards"]:
		_add(kind, RIBBON, GroundStyle.LAYER_BOARDS, 0.0)
	for kind in CAMP_PIECES.keys() + HOUSE_WALLS.keys() + ["wire", "grass", "bags", "litter", "wheat"]:
		_add(kind, STANDING, _camp_layer(kind) if kind in CAMP_PIECES or kind in HOUSE_WALLS else GroundStyle.LAYER_STANDING, 0.0)
		var depth := ShaderMaterial.new()
		depth.shader = Shader.new()
		depth.shader.code = HEAD % [", depth_draw_always", "filter_nearest_mipmap"] + GroundStyle.UPRIGHT + STANDING_DEPTH
		# A house hides the wire and grass behind it, so it is measured before them.
		depth.render_priority = GroundStyle.LAYER_CAMP if kind in HOUSE_WALLS else GroundStyle.LAYER_STANDING_DEPTH
		depth.set_shader_parameter("picture", GroundStyle.texture(kind))
		if kind in CAMP_PIECES or kind in HOUSE_WALLS:
			var nearer: float = GroundStyle.NEARER_DOOR if kind.begins_with("tent") else (GroundStyle.NEARER_HOUSE if kind in HOUSE_WALLS else GroundStyle.NEARER_CAMP)
			depth.set_shader_parameter("back", GroundStyle.facing().z * maxf(0.0, nearer - GroundStyle.NEARER_CAMP_DEPTH))
		_materials[kind].next_pass = depth


## The dark of the tents is under their canvas, a house under its near wall.
static func _camp_layer(kind: String) -> int:
	return GroundStyle.LAYER_CAMP - (1 if kind in ["tent_inside", "house_back"] else 0)


func _add(kind: String, body: String, layer: int, nearer: float) -> void:
	var modes := ", depth_draw_never"
	var hint := "filter_nearest_mipmap"
	match body:
		RIBBON:
			hint += ", repeat_enable"
	var shared: String = {DRAPED: TrenchTerrain.SHAPE, RIBBON: GroundStyle.SNAP, STANDING: GroundStyle.UPRIGHT}.get(body, "")
	var shader := Shader.new()
	shader.code = HEAD % [modes, hint] + shared + body
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = layer
	material.set_shader_parameter("picture", GroundStyle.texture(kind))
	if body != STANDING:
		GroundStyle.set_camera(material)
		material.set_shader_parameter("nearer", nearer)
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = material
	# On hills the shader lifts it off the place its mesh was made for.
	node.extra_cull_margin = 12.0
	add_child(node)
	_materials[kind] = material
	_nodes[kind] = node


## The hour's light, as it falls on the ground.
func light(tint: Color) -> void:
	share("tint", Vector3(tint.r, tint.g, tint.b))


## Something the ground's shader is told that all that lies on it must know:
## the shell holes, the breaches, the water.
func share(name: String, value: Variant) -> void:
	for m in _materials.values():
		m.set_shader_parameter(name, value)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or Game.G.is_empty() or TrenchTerrain.grid_vertices.is_empty():
		return
	_check = 0.3
	refresh()


## Lays again whatever has changed, and only that.
func refresh() -> void:
	var G := Game.G
	var ground := [TrenchTerrain.version, TrenchTerrain.with_sap]
	var open := [TrenchTerrain.version, TrenchTerrain.holes]
	var guns: Array = []
	for t in Config.XS.size():
		for gun in Game.combat.guns(t):
			guns.append([t, gun.index, bool(gun.mgDestroyed) and (Game.owner(t) == 0 or bool(gun.get("mgObserved", false)))])
	var dug := [G.F, Game.raids.link_dug(), Game.raids.sap_drawn(), Game.central_sap_built()]
	_lay_if("camp", ground, _camp)
	_lay_if("holes", open, _craters)
	_lay_if("houses", [ground, Game.ruins.houses().map(func(h): return [h.x, h.y, h.kind, Ruins.state(h)])], _houses)
	_lay_if("trees", [ground, G.get("trees", []).size(), G.get("seed", 0)], _shadows)
	_lay_if("ways", ground, _ways)
	_lay_if("boards", [ground, TrenchTerrain.breach_version], _boards)
	_lay_if("guns", [ground, guns], _pads)
	_lay_if("pits", [ground, TrenchTerrain.breach_version, G.craters.size()], _pits)
	_lay_if("wire", [open, dug, G.trenches.map(func(T): return T.wireSections.map(func(v): return roundi(v / 10.0)))], _wire)
	_lay_if("grass", open + [Config.map.id], _grass)
	_lay_if("own", ground + [Config.map.id], _own)
	_lay_if("wheat", open + [Config.map.id], _wheat)
	_lay_if("litter", [ground, TrenchTerrain.breach_version], _litter)
	_lay_if("bags", [ground, G.F, G.trenches.map(func(T): return [T.get("captured", false), floorf(T.consol / 10.0)])], _bags)


func _lay_if(what: String, state: Array, lay: Callable) -> void:
	var key := hash(state)
	if _keys.get(what) != key:
		_keys[what] = key
		lay.call()


# ---------- draped over the ground ----------

## Drapes a picture over the ground round `at`, reaching `reach` out from it,
## on the ground's own grid points (TrenchTerrain.SHAPE). `other` gives each
## point's UV2.
static func _drape(at: Vector2, reach: Vector2, turn := 0.0, other := Callable()) -> Dictionary:
	var step := TrenchTerrain.STEP
	var from := TrenchTerrain.REGION.position
	var wide := reach if turn == 0.0 else Vector2.ONE * reach.length()
	var a := Vector2i(((at - wide - from) / step).floor()).clamp(Vector2i.ZERO, Vector2i(TrenchTerrain.nx - 1, TrenchTerrain.ny - 1))
	var b := Vector2i(((at + wide - from) / step).ceil()).clamp(Vector2i.ZERO, Vector2i(TrenchTerrain.nx - 1, TrenchTerrain.ny - 1))
	var out := {"v": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array()}
	var across := b.x - a.x + 1
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			var k := j * TrenchTerrain.nx + i
			var p := from + Vector2(i, j) * step
			out.v.append(TrenchTerrain.grid_vertices[k])
			out.c.append(TrenchTerrain.grid_colours[k])
			out.uv.append((p - at).rotated(-turn) / reach * 0.5 + Vector2(0.5, 0.5))
			out.uv2.append(other.call(p) if other.is_valid() else Vector2(9, 9))
			if i < b.x and j < b.y:
				var n := (j - a.y) * across + i - a.x
				out.i.append_array(PackedInt32Array([n, n + 1, n + across, n + 1, n + across + 1, n + across]))
	return out


## Puts draped pictures together as one mesh, first to last.
static func _join(list: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if list.is_empty():
		return mesh
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for d in list:
		var base := v.size()
		v.append_array(d.v)
		c.append_array(d.c)
		uv.append_array(d.uv)
		uv2.append_array(d.uv2)
		for i in d.i:
			index.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Half the size of a picture on the map.
static func _reach(name: String) -> Vector2:
	return GroundStyle.texture(name).get_size() * PIXEL / 2.0


## The howitzers, the shells and the tents, and the trodden ground round them.
func _camp() -> void:
	for kind in CAMP_PIECES:
		_nodes[kind].mesh = _camp_mesh(kind, GroundStyle.texture(kind).get_size(), CAMP_PIECES[kind].below)
	_nodes.yard.mesh = _join(MapArt.CAMP.map(func(at): return _drape(at + Vector2(-1, 2), _reach("yard"))))


## Every piece of one kind: standing from its place up (a tent from the round
## of its foot), and lying forward along the ground below it, so that a man
## passes before it or behind it by where his feet are. From the camera both
## parts are one flat picture.
static func _camp_mesh(kind: String, size: Vector2, below: int) -> ArrayMesh:
	var tool := _tool()
	var view := GroundStyle.facing()
	var cell := PIXEL * S
	var piece: Dictionary = CAMP_PIECES[kind]
	var bow: Vector2 = piece.get("round", Vector2.ZERO)
	var columns := 24 if piece.has("round") else 1
	# Close to its place, for those who pass through the door.
	var standing := GroundStyle.NEARER_DOOR if piece.has("round") or kind == "tent_inside" else GroundStyle.NEARER_CAMP
	for p: Vector2 in piece.at:
		var foot := TrenchTerrain.world(p.x, p.y, TrenchTerrain.height_at(p))
		var middle := view.x * snappedf(foot.dot(view.x), cell) + view.y * snappedf(foot.dot(view.y), cell) \
			+ view.z * foot.dot(view.z)
		var at := func(x: float, row: float, stands: bool) -> Array:
			# The ground comes this much nearer for every bit further down.
			var near := maxf(0.0, -row) * cell / tan(CameraRig.ELEVATION) + (standing if stands else GroundStyle.NEARER_CAMP)
			return [middle + view.x * x * cell + view.y * row * cell + view.z * near, Vector2(x / size.x + 0.5, 1.0 - (row + below) / size.y)]
		for n in columns:
			var x := [(float(n) / columns - 0.5) * size.x, (float(n + 1) / columns - 0.5) * size.x]
			var line := x.map(func(v): return -bow.y * sqrt(maxf(0.0, 1.0 - pow(v / maxf(bow.x, 1.0), 4.0))))
			var lower := [at.call(x[0], -below, kind == "tent_inside"), at.call(x[1], -below, kind == "tent_inside"), at.call(x[1], line[1], true), at.call(x[0], line[0], true)]
			var upper := [lower[3], lower[2], at.call(x[1], size.y - below, true), at.call(x[0], size.y - below, true)]
			# It stands: as near all the way up as at its foot.
			for k in 2:
				var foot_near: float = lower[3 - k][0].dot(view.z)
				upper[3 - k][0] += view.z * (foot_near - upper[3 - k][0].dot(view.z))
			for quad in [lower, upper]:
				for c in [0, 1, 2, 0, 2, 3]:
					tool.set_uv(quad[c][1])
					tool.add_vertex(quad[c][0])
	return tool.commit()


## How wide the yellow line round a chosen piece is, in pixels.
const LINE := 2
static var _lines := {}
var _line_nodes := {}


## A yellow line round the chosen pieces of the camp, as round a chosen man.
func highlight(kinds: Array) -> void:
	for kind in CAMP_PIECES:
		var on: bool = kind in kinds
		if on and not _line_nodes.has(kind):
			var material := ShaderMaterial.new()
			material.shader = Shader.new()
			material.shader.code = HEAD % [", depth_draw_never", "filter_nearest_mipmap"] + GroundStyle.UPRIGHT + STANDING
			material.render_priority = GroundStyle.LAYER_STANDING
			material.set_shader_parameter("picture", _line_round(kind))
			var node := MeshInstance3D.new()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.material_override = material
			var size := GroundStyle.texture(kind).get_size() + Vector2.ONE * LINE * 2
			node.mesh = _camp_mesh(kind, size, CAMP_PIECES[kind].below + LINE)
			add_child(node)
			_line_nodes[kind] = node
		elif not on and _line_nodes.has(kind):
			_line_nodes[kind].queue_free()
			_line_nodes.erase(kind)


## The line alone: the clear pixels within LINE of the picture's solid ones.
static func _line_round(kind: String) -> Texture2D:
	var colour: Color = SoldierView.SELECT_COLOURS.get(UserSettings.colour_mode, SoldierView.SELECT_COLOURS.off)
	var key := kind + colour.to_html()
	if not _lines.has(key):
		var picture := GroundStyle.image(kind)
		var w := picture.get_width()
		var h := picture.get_height()
		var out := Image.create(w + LINE * 2, h + LINE * 2, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				if picture.get_pixel(x, y).a > 0.9:
					out.fill_rect(Rect2i(x, y + 1, LINE * 2 + 1, LINE * 2 - 1), colour)
					out.fill_rect(Rect2i(x + 1, y, LINE * 2 - 1, LINE * 2 + 1), colour)
		# Kept only where the open ground reaches it: none between the spokes.
		var solid := BitMap.new()
		solid.create(out.get_size())
		for y in h:
			for x in w:
				solid.set_bit(x + LINE, y + LINE, picture.get_pixel(x, y).a > 0.9)
		var open := BitMap.new()
		open.create(out.get_size())
		open.set_bit(0, 0, true)
		var next: Array[Vector2i] = [Vector2i.ZERO]
		while not next.is_empty():
			var p: Vector2i = next.pop_back()
			for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q: Vector2i = p + step
				if Rect2i(Vector2i.ZERO, out.get_size()).has_point(q) and not solid.get_bitv(q) and not open.get_bitv(q):
					open.set_bitv(q, true)
					next.append(q)
		for y in out.get_height():
			for x in out.get_width():
				if not open.get_bit(x, y):
					out.set_pixel(x, y, Color(colour, 0.0))
		out.generate_mipmaps()
		_lines[key] = ImageTexture.create_from_image(out)
	return _lines[key]


func _craters() -> void:
	if _draped_on != TrenchTerrain.version:
		_draped_on = TrenchTerrain.version
		_draped.clear()
	var lists := {"crater": [], "crater_wet": []}
	var kept := {}
	var all := TrenchTerrain.holes
	for n in all.size():
		var h := all[n]
		var at := Vector2(h.x, h.y)
		if TrenchTerrain.surface_at(at) < 0.5:
			continue
		var near: Array = []
		for m in all.size():
			var o := all[m]
			if m != n and absf(o.x - h.x) < (o.z + h.z) * 1.3 and absf(o.y - h.y) < (o.w + h.w) * 1.3:
				near.append([o, o.z > h.z or (o.z == h.z and m < n)])
		var key := hash([h, near])
		if not _draped.has(key):
			_draped[key] = _drape(at, Vector2(h.z, h.w) / CRATER_EDGE, 0.0, func(p: Vector2) -> Vector2:
				var r := Vector2(9, 9)
				for o in near:
					var d := Vector2((p.x - o[0].x) / o[0].z, (p.y - o[0].y) / o[0].w).length()
					r.x = minf(r.x, d)
					if o[1]:
						r.y = minf(r.y, d)
				return r)
		kept[key] = _draped[key]
		# About one in four stands in water, the larger ones; always the same.
		var pick := absi(hash([roundi(h.x), roundi(h.y)]))
		lists["crater_wet" if h.z > 13.0 and pick % 5 < 2 else "crater"].append(kept[key])
	_draped = kept
	for kind in lists:
		_nodes[kind].mesh = _join(lists[kind])


func _shadows() -> void:
	var list: Array = []
	for t in Game.landscape.trees():
		if not MapArt.tree_shown(t):
			continue
		var h: float = t.h
		var reach: Vector2 = {"tree": Vector2(h * 0.42, h * 0.17), "bush": Vector2(h * 1.15, h * 0.45),
			"snag": Vector2(14, 6), "stump": Vector2(13, 5.5), "log": Vector2(20, 7), "rock": Vector2(8.0 + h * 0.7, 4.0 + h * 0.25), "wall_ruin": Vector2(19, 8)}[t.kind]
		list.append(_drape(Vector2(t.x + 2.0, t.y + 0.8), reach))
	_nodes.shadow.mesh = _join(list)


## The trodden pad under every machine gun, and the burnt earth where one has
## been destroyed, as far as we know of it.
func _pads() -> void:
	var pads: Array = []
	var burnt: Array = []
	for t in Config.XS.size():
		for gun in Game.combat.guns(t):
			var d: float = Game.combat.gun_position(t, gun.index).direction
			var p := MachineGuns.stand_point(t, gun.index)
			pads.append(_drape(p + Vector2(4.0 * d, 1.0), _reach("pad")))
			if gun.mgDestroyed and (Game.owner(t) == 0 or gun.get("mgObserved", false)):
				burnt.append(_drape(p + Vector2(2, 1), _reach("scorch")))
	_nodes.pad.mesh = _join(pads)
	_nodes.scorch.mesh = _join(burnt)


## Small holes in the floor or wall of a trench: grenades', gas and smoke shells'.
func _pits() -> void:
	var list: Array = []
	var sites := TrenchTerrain.link_sites()
	for c in Game.G.craters:
		var at := Vector2(c.x, c.y)
		if c.get("old", false) or TrenchTerrain.breaks_works(c) or TrenchTerrain.surface_at(at) >= 0.5 or TrenchTerrain.in_link_site(at, sites):
			continue
		list.append(_drape(at, Vector2.ONE * minf(float(c.radius), 7.0) * 1.1 * (1.0 - 0.6 * TrenchTerrain.mend_stage(c))))
	_nodes.pit.mesh = _join(list)


# ---------- ribbons ----------

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


## Every line of trench, run on to the edges of the field.
static func trench_lines() -> Array:
	return Config.TRENCH_PATHS.map(func(d):
		var p := MapArt.pts(d)
		p.push_front(Vector2(p[0].x, TrenchTerrain.REGION.position.y))
		p.push_back(Vector2(p[-1].x, TrenchTerrain.REGION.end.y))
		return p)


## Duckboards down the middle of every trench and connection, with here and
## there a run of them gone and water in its place.
func _boards() -> void:
	var tool := _tool()
	var lines: Array = []
	for d in MapArt.connection_paths():
		var p := MapArt.pts(d)
		p.pop_back()
		p[-1] = Vector2(Game.trench_x_at(2 if p[-1].x < 500.0 else 3, p[-1].y), p[-1].y)
		lines.append(p)
	if Game.central_sap_built():
		lines.append_array(MapArt.link_paths(2).map(func(r): return r.pts))
	for ramp in TrenchTerrain.RAMPS:
		lines.append(MapArt.sample_points(MapArt.sample(MapArt.pts(ramp), 3, 0, STAIRS_FROM)))
	var repeat := GroundStyle.texture("boards").get_height() * PIXEL
	for line in lines:
		_ribbon(tool, line, BOARDS_WIDTH, repeat, 0.25, true)
	var puddles: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = 90211
	for line in trench_lines():
		var gaps: Array = []
		var y := random.randf_range(20, 160)
		while y < 500.0:
			if not TrenchTerrain.is_open(y):
				gaps.append(y)
				puddles.append(_drape(Vector2(_line_x(line, y), y), _reach("puddle")))
			y += random.randf_range(130, 260)
		_ribbon(tool, line, BOARDS_WIDTH, repeat, 0.35, true, gaps)
	_nodes.boards.mesh = tool.commit()
	_nodes.puddle.mesh = _join(puddles)


## Where a line of trench runs at row y.
static func _line_x(line: Array, y: float) -> float:
	for i in range(1, line.size()):
		if y <= line[i].y:
			return lerpf(line[i - 1].x, line[i].x, inverse_lerp(line[i - 1].y, line[i].y, y))
	return line[-1].x


## The steps up out of the supply trench, and the camp's paths.
func _ways() -> void:
	var steps := _tool()
	var walk := _tool()
	var repeat := GroundStyle.texture("duckwalk").get_height() * PIXEL
	for d in MapArt.RAMP_PATHS:
		var p := MapArt.pts(d)
		_ribbon(steps, MapArt.sample_points(MapArt.sample(p, 3, STAIRS_FROM, STAIRS_TO + 0.1)), STAIRS_WIDTH, STAIRS_TO - STAIRS_FROM, 0.3, false)
		_ribbon(walk, MapArt.sample_points(MapArt.sample(p, 4, STAIRS_TO)), DUCKWALK_WIDTH, repeat, 0.2, false)
	for spur in SPURS:
		_ribbon(walk, [Vector2(WALK_X, spur[0]), Vector2(spur[1] + 6.0, spur[0])], DUCKWALK_WIDTH, repeat, 0.2, false)
	_nodes.stairs.mesh = steps.commit()
	_nodes.duckwalk.mesh = walk.commit()


## Lays a ribbon along a line, level across it, none where shells have broken
## the ground nor within a puddle's length of the rows in `gaps`.
static func _ribbon(tool: SurfaceTool, line: Array, width: float, repeat: float, up: float, wet: bool, gaps: Array = []) -> void:
	if line.size() < 2:
		return
	var out := GroundStyle.facing().z * GroundStyle.NEARER_BOARDS
	var colour := Color(0.5, 1.0 if wet else 0.0, 0.0)
	var s := 0.0
	var last: Array = []
	for i in line.size():
		var here: Vector2 = line[i]
		var before: Vector2 = (here - line[i - 1]).normalized() if i > 0 else (line[1] - here).normalized()
		var after: Vector2 = (line[i + 1] - here).normalized() if i + 1 < line.size() else before
		var across := (before + after).normalized().orthogonal()
		across /= maxf(0.5, across.dot(before.orthogonal()))
		if i == 0:
			last = [here, across, s]
			continue
		var long := here.distance_to(line[i - 1])
		var n := maxi(1, ceili(long / 4.0))
		var from: Array = []
		for k in n + 1:
			var f := float(k) / n
			var mid: Vector2 = (last[0] as Vector2).lerp(here, f)
			var side: Vector2 = (last[1] as Vector2).lerp(across, f) * width / 2.0
			var h := TrenchTerrain.height_at(mid) + up * TrenchTerrain.LIFT
			var now := [TrenchTerrain.world(mid.x - side.x, mid.y - side.y, h) + out, TrenchTerrain.world(mid.x + side.x, mid.y + side.y, h) + out,
				(s + long * f) / repeat, mid]
			if k > 0:
				var middle: Vector2 = (from[3] + mid) / 2.0
				if not TrenchTerrain.in_breach(middle, 0.7) and not gaps.any(func(y): return absf(middle.y - y) < 6.5):
					for c: Array in [[from, 0], [from, 1], [now, 0], [from, 1], [now, 1], [now, 0]]:
						tool.set_color(colour)
						tool.set_uv(Vector2(c[1], c[0][2]))
						tool.add_vertex(c[0][c[1]])
			from = now
		s += long
		last = [here, across, s]


# ---------- standing up from it ----------

## One frame of a sheet standing at p, `size` texels large, its foot in the
## middle of the bottom edge and its pixels in line with the ground's.
static func _stand(tool: SurfaceTool, p: Vector2, frame: int, frames: int, size: Vector2, flip := false) -> void:
	var view := GroundStyle.facing()
	var cell := PIXEL * S
	# On the highest ground under it, so that no lip of a hole cuts it off.
	var high := -INF
	for k in ([-2, -1, 0, 1, 2] if size.x > 30.0 else [0]):
		high = maxf(high, TrenchTerrain.height_at(p + Vector2(k * size.x * PIXEL * 0.24, 0.0)))
	var foot := TrenchTerrain.world(p.x, p.y, high)
	var u := snappedf(foot.dot(view.x) - size.x * cell / 2.0, cell)
	var v := snappedf(foot.dot(view.y), cell)
	var corner := view.x * u + view.y * v + view.z * (foot.dot(view.z) + GroundStyle.NEARER_STANDING)
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_uv(Vector2((frame + (1.0 - c.x if flip else c.x)) / frames, 1.0 - c.y))
		tool.add_vertex(corner + view.x * c.x * size.x * cell + view.y * c.y * size.y * cell)


static func _frame(name: String, frames: int) -> Vector2:
	var sheet := GroundStyle.texture(name).get_size()
	return Vector2(sheet.x / frames, sheet.y)


## The ruined houses, each in two: the near wall, and all the rest behind the
## men inside. Both are pictures of the same size with the same middle. What
## is below the foot of its wall lies forward along the ground, and the rest
## stands on it, as with the tents (_camp_mesh).
func _houses() -> void:
	var view := GroundStyle.facing()
	var cell := PIXEL * S
	var all: Array = Game.ruins.houses().duplicate()
	all.sort_custom(func(a, b): return a.y < b.y)
	for kind in HOUSE_WALLS:
		var tool := _tool()
		var size := _frame(kind, HOUSE_FRAMES)
		for h in all:
			var p := Vector2(h.x, h.y)
			var foot := TrenchTerrain.world(p.x, p.y, TrenchTerrain.height_at(p))
			var middle := view.x * snappedf(foot.dot(view.x), cell) + view.y * snappedf(foot.dot(view.y), cell) \
				+ view.z * (foot.dot(view.z) + GroundStyle.NEARER_HOUSE)
			var frame: int = int(h.kind) * 3 + Ruins.state(h)
			var foot_row: float = HOUSE_WALLS[kind]
			for rows in [Vector2(-HOUSE_BELOW, foot_row), Vector2(foot_row, size.y - HOUSE_BELOW)]:
				for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
					var row := lerpf(rows.x, rows.y, c.y)
					tool.set_uv(Vector2((frame + c.x) / HOUSE_FRAMES, 1.0 - (row + HOUSE_BELOW) / size.y))
					tool.add_vertex(middle + view.x * (c.x - 0.5) * size.x * cell + view.y * row * cell \
						- view.z * minf(row, foot_row) * cell / tan(CameraRig.ELEVATION))
		_nodes[kind].mesh = tool.commit() if not all.is_empty() else null


func _wire() -> void:
	var tool := _tool()
	var size := _frame("wire", WIRE_FRAMES)
	for t in Config.XS.size():
		var sections: Array = Game.G.trenches[t].wireSections
		var x := Game.combat.wire_x(t)
		var aside := WIRE_ASIDE if MapArt.wire_off(t) > 60.0 else 0.0
		var gaps := MapArt.wire_gaps(x, t)
		for row in ceili((WIRE_SPAN.y - WIRE_SPAN.x) / WIRE_ROW):
			var y := WIRE_SPAN.x + row * WIRE_ROW
			var n := absi(hash([t, row]))
			var p := Vector2(x + Config.map.bent(t, y) + (aside if row % 2 else -aside) + float(n % 9) - 4.0, y)
			var strength: float = sections[clampi(int(y / 520.0 * sections.size()), 0, sections.size() - 1)]
			if strength < 6.0 or gaps.any(func(g): return y > g.x and y < g.y):
				continue
			# The weaker the wire here, the more of its rows are cut.
			var whole := float(n / 11 % 100) < strength
			_stand(tool, p, n % WIRE_WHOLE if whole else WIRE_WHOLE + n % (WIRE_FRAMES - WIRE_WHOLE), WIRE_FRAMES, size)
	_nodes.wire.mesh = tool.commit()


## Tufts of grass: thick in our rear, a few dead ones near the lines.
func _grass() -> void:
	var tool := _tool()
	var size := _frame("grass", GRASS_FRAMES)
	for g in grass_spots():
		if absf(TrenchTerrain.hole_dip(g[0])) < 0.4 and not Ruins.on_ground(g[0], Vector2(6, 6)):
			_stand(tool, g[0], g[1], GRASS_FRAMES, size)
	_nodes.grass.mesh = tool.commit()


## What only some battlefields have: paved streets.
func _own() -> void:
	var map := Config.map
	_nodes.cobbles.mesh = _join(map.cobbles.map(func(at): return _drape(at, _reach("cobbles"), fposmod(at.x + at.y, 3.0) * 0.04 - 0.04)))


var _stalks := []
var _stalks_of := ""
## The same with what has been cleared taken out; which clumps those are; and
## the ground and the holes it was done for.
var _stubble := []
var _bare := PackedByteArray()
var _wheat_ground := -1
var _wheat_holes := {}


## The wheat. Shell holes and whatever is dug stand bare; open ground does not
## change otherwise, so each clump is worked out once for a map and then only picked.
func _wheat() -> void:
	var spots := wheat_spots()
	if spots.is_empty():
		_nodes.wheat.mesh = null
		return
	if _stalks_of != Config.map.id:
		_stalks_of = Config.map.id
		var tool := _tool()
		var size := _frame("wheat", WHEAT_FRAMES)
		for w in spots:
			_stand(tool, w[0], w[1], WHEAT_FRAMES, size)
		_stalks = tool.commit_to_arrays()
		_bare = PackedByteArray()
	# Whatever was dug or filled in changes more than one place: look again at
	# them all. A new shell hole clears only what stands in it.
	var fresh: Array = Array(TrenchTerrain.holes).filter(func(h): return not _wheat_holes.has(h))
	var again := _bare.size() != spots.size() or _wheat_ground != TrenchTerrain.version \
		or TrenchTerrain.holes.size() != _wheat_holes.size() + fresh.size()
	if again:
		_bare.resize(spots.size())
		_stubble = _stalks.duplicate()
		_wheat_ground = TrenchTerrain.version
	_wheat_holes.clear()
	for h in TrenchTerrain.holes:
		_wheat_holes[h] = true
	var v: PackedVector3Array = _stubble[Mesh.ARRAY_VERTEX]
	for i in spots.size():
		var p: Vector2 = spots[i][0]
		var gone := false
		if again:
			gone = TrenchTerrain.in_hole(p) or TrenchTerrain.surface_at(p) < 0.8
			_bare[i] = int(gone)
		elif _bare[i] == 0:
			for h: Vector4 in fresh:
				if absf(p.x - h.x) < h.z * 1.25 and absf(p.y - h.y) < h.w * 1.25:
					gone = true
					_bare[i] = 1
					break
		if gone:
			# Drawn as nothing.
			for k in 6:
				v[i * 6 + k] = Vector3.ZERO
	_stubble[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _stubble)
	_nodes.wheat.mesh = mesh


static var _wheat_spots: Array = []
static var _wheat_of := ""


## Where the wheat of the map in play grows, [point, frame], back to front.
static func wheat_spots() -> Array:
	if _wheat_of == Config.map.id:
		return _wheat_spots
	_wheat_of = Config.map.id
	_wheat_spots = []
	var random := RandomNumberGenerator.new()
	random.seed = 1918
	var thin := FastNoiseLite.new()
	thin.seed = 6
	thin.frequency = 0.017
	for field: Rect2 in Config.map.wheat:
		for j in int(field.size.y / WHEAT_STEP.y):
			for i in int(field.size.x / WHEAT_STEP.x):
				var p := field.position + (Vector2(i, j) + Vector2(random.randf_range(0.1, 0.9), random.randf_range(0.2, 0.8))) * WHEAT_STEP
				var thick := thin.get_noise_2dv(p)
				# Trodden down in places, and thinning out toward the edges.
				var edge := minf(minf(p.x - field.position.x, field.end.x - p.x), minf(p.y - field.position.y, field.end.y - p.y) * 1.5)
				if thick < -0.3 or random.randf() > 0.5 + edge / 14.0 or Landscape._near_works(p, 24.0) \
						or Config.map.remains.any(func(r): return r.distance_squared_to(p) < 700.0):
					continue
				_wheat_spots.append([p, random.randi() % 4 if thick > -0.17 else 4 + random.randi() % 2])
	_wheat_spots.sort_custom(func(a, b): return a[0].y < b[0].y)
	return _wheat_spots


static var _grass_spots: Array = []
static var _grass_of := ""


## Where the grass grows, [point, frame]: always the same on one map.
static func grass_spots() -> Array:
	if _grass_of == Config.map.id:
		return _grass_spots
	_grass_of = Config.map.id
	_grass_spots = []
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	for rear in [true, false]:
		var left := 620 if rear else 170
		for i in left * 6:
			if left == 0:
				break
			var p := Vector2(random.randf_range(-480, 40), random.randf_range(-300, 820)) if rear \
				else Vector2(random.randf_range(40, Config.XS[5] + 25), random.randf_range(-220, 740))
			if MapArt.CAMP.any(func(c): return p.distance_to(c) < 54.0) or _on_walk(p):
				continue
			if not rear and p.x > Config.XS[2] + 30 and p.x < Config.XS[3] - 30 and random.randf() < 0.75:
				continue
			if Landscape._near_works(p, 26.0):
				continue
			left -= 1
			_grass_spots.append([p, random.randi() % 4 + (0 if rear else 4)])
	# Back to front, so the nearer tuft covers the farther.
	_grass_spots.sort_custom(func(a, b): return a[0].y < b[0].y)
	return _grass_spots


static func _on_walk(p: Vector2) -> bool:
	for d in MapArt.RAMP_PATHS:
		var line := MapArt.pts(d)
		for i in line.size() - 1:
			if MapArt.seg_dist(p, line[i], line[i + 1]) < 13.0:
				return true
	return false


## A few things left lying: tools and tins at the foot of the rear walls,
## splintered wood in no man's land.
func _litter() -> void:
	var tool := _tool()
	var size := _frame("litter", LITTER_FRAMES)
	var random := RandomNumberGenerator.new()
	random.seed = 1915
	for t in Config.XS.size():
		for k in 3:
			var y := random.randf_range(40, 480)
			var what := random.randi() % 3
			var p: Vector2 = TrenchTerrain.across(t, y, -6.0).p
			if not TrenchTerrain.is_open(y, t) and not TrenchTerrain.in_breach(p, 1.0):
				_stand(tool, p, what, LITTER_FRAMES, size, k == 1)
	for w in [[537, 96], [613, 270], [450, 447], [392, 67], [574, 493]]:
		if Ruins.on_ground(Vector2(w[0], w[1]), Vector2(14, 8)):
			continue
		_stand(tool, Vector2(w[0], w[1]), 3 if w[0] in [537, 613, 450] else 4, LITTER_FRAMES, size, w[1] > 200)
	_nodes.litter.mesh = tool.commit()


## The sandbags thrown up in a captured trench as it is made ours, and the
## block of bags and wire in each way on to the enemy.
func _bags() -> void:
	var G := Game.G
	var tool := _tool()
	var size := _frame("bags", BAG_FRAMES)
	var places: Array = []
	for t in range(3, 6):
		var trench: Dictionary = G.trenches[t]
		if not trench.get("captured", false) or t > G.F:
			continue
		var rows := [153, 188, 223, 298, 333, 368, 403]
		for y in rows.slice(0, floori(rows.size() * minf(1.0, trench.consol / 100.0))):
			for along in [-6.6, 0.0, 6.6]:
				places.append([TrenchTerrain.across(t, y + along, 20.0).p, places.size()])
		if t != G.F or t >= 5:
			continue
		for route in MapArt.link_paths(t):
			for q in MapArt.sample(route.pts, 4.8, 23, 28.5):
				for side in [-9.0, -3.0, 3.0, 9.0]:
					places.append([Vector2(q.x - q.ty * side, q.y + q.tx * side), places.size()])
	# Back to front, so the nearer bag covers the farther.
	places.sort_custom(func(a, b): return a[0].y < b[0].y)
	for place in places:
		_stand(tool, place[0], (place[1] + 1) % BAG_FRAMES, BAG_FRAMES, size)
	_nodes.bags.mesh = tool.commit()
