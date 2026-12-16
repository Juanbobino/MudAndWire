class_name MapArt
extends RefCounted
## The original's battlefield ground art, as SVG (terrain-art.js,
## trench-and-map-rendering.js, sprite-definitions.js groundTexture,
## emplacements-and-wire.js, friendly-raids.js waterSvg).
##
## The original draws the ground of its 2.5D view as one SVG picture and lays
## it over a sunken relief (battlefield-depth.js). These functions build the
## same SVG markup from the same seeds, so the picture matches it line for
## line; Godot's SVG renderer turns it into the ground texture.

## The painted area, in map units (depthRegion in battlefield-depth.js).
const REGION := Rect2(-500, -700, 1900, 1950)
## The original's paint bounds for the ground layers (battlefieldBounds).
const BOUNDS := Rect2(-265, -334, 1382, 1177)
## Rows of the static trench picture (trenchArtImage).
const ART_TOP := -512.0
const ART_BOTTOM := 1024.0
const RAMP_PATHS: Array[String] = [
	"M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95",
	"M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95",
]

const TB_DEF := "<g id=\"tb\"><rect x=\"-3.7\" y=\"-2.4\" width=\"7.4\" height=\"4.8\" rx=\"1.9\" fill=\"#2b2119\" transform=\"translate(.6 .8)\" opacity=\".7\"/><rect x=\"-3.7\" y=\"-2.4\" width=\"7.4\" height=\"4.8\" rx=\"1.9\" fill=\"currentColor\" stroke=\"#3d3024\" stroke-width=\".7\"/><path d=\"M-2.4 -1.25H2.3\" stroke=\"#e0cca0\" stroke-opacity=\".5\" stroke-width=\".8\" stroke-linecap=\"round\"/><path d=\"M-2.6 1.4H2.5\" stroke=\"#4d3d2b\" stroke-opacity=\".55\" stroke-width=\".8\" stroke-linecap=\"round\"/><path d=\"M-3.1 -1.6V1.6\" stroke=\"#4d3d2b\" stroke-opacity=\".5\" stroke-width=\".6\"/></g>"
const EARTH_PATTERN := "<pattern id=\"earth\" width=\"32\" height=\"32\" patternUnits=\"userSpaceOnUse\"><rect width=\"32\" height=\"32\" fill=\"#493c32\"/><rect x=\"3\" y=\"5\" width=\"5\" height=\"3\" fill=\"#57473b\"/><rect x=\"18\" y=\"3\" width=\"4\" height=\"4\" fill=\"#40352d\"/><rect x=\"11\" y=\"16\" width=\"7\" height=\"3\" fill=\"#514238\"/><rect x=\"25\" y=\"23\" width=\"4\" height=\"5\" fill=\"#40352d\"/><rect x=\"2\" y=\"25\" width=\"3\" height=\"3\" fill=\"#604d3e\"/><rect x=\"22\" y=\"12\" width=\"5\" height=\"3\" fill=\"#40352d\"/></pattern>"

static var _cache := {}


# ---------- numbers as the original writes them ----------

## toFixed(1).
static func f1(v: float) -> String:
	return "%.1f" % v


static func f2(v: float) -> String:
	return "%.2f" % v


static func f0(v: float) -> String:
	return "%.0f" % v


## A number in a template literal: integers without a decimal point.
static func n(v: float) -> String:
	if v == floorf(v) and absf(v) < 1e9:
		return str(int(v))
	return str(v)


## Math.round: halves round up.
static func jr(v: float) -> int:
	return floori(v + 0.5)


## Math.imul: the low 32 bits of a product, signed.
static func imul(a: int, b: int) -> int:
	var r := (a * b) & 0xFFFFFFFF
	return r - 0x100000000 if r >= 0x80000000 else r


static func deg(rad: float) -> float:
	return rad * 180.0 / PI


# ---------- random numbers ----------

## The Park–Miller generator used by the trench art and the ground texture.
class Lehmer:
	var seed: int
	func _init(s: int) -> void:
		seed = s
	func next() -> float:
		seed = seed * 16807 % 2147483647
		return seed / 2147483647.0


## fieldRandom(): a private linear congruential generator.
class FieldRandom:
	var state: int
	func _init(s: int) -> void:
		state = s & 0xFFFFFFFF
	func next() -> float:
		state = (1664525 * state + 1013904223) & 0xFFFFFFFF
		return state / 4294967296.0


# ---------- polylines (tPts, tSample, tLen, tSegDist, tNearFloor, tOffsetLine) ----------

static func pts(d: String) -> Array:
	var out: Array = []
	var re := RegEx.new()
	re.compile("(-?[\\d.]+) (-?[\\d.]+)")
	for m in re.search_all(d):
		out.append(Vector2(float(m.get_string(1)), float(m.get_string(2))))
	return out


## Samples along a polyline: {x, y, tx, ty, s}.
static func sample(p: Array, step: float, start := 0.0, end := INF) -> Array:
	var out: Array = []
	var acc := 0.0
	var next := start
	for i in range(1, p.size()):
		var a: Vector2 = p[i - 1]
		var b: Vector2 = p[i]
		var length := a.distance_to(b)
		if length == 0.0:
			continue
		var tx := (b.x - a.x) / length
		var ty := (b.y - a.y) / length
		while next <= acc + length and next <= end:
			var u := (next - acc) / length
			out.append({"x": a.x + (b.x - a.x) * u, "y": a.y + (b.y - a.y) * u, "tx": tx, "ty": ty, "s": next})
			next += step
		acc += length
	return out


static func length(p: Array) -> float:
	var total := 0.0
	for i in range(1, p.size()):
		total += p[i].distance_to(p[i - 1])
	return total


static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var dx := b.x - a.x
	var dy := b.y - a.y
	var l := dx * dx + dy * dy
	if l == 0.0:
		l = 1.0
	var u := clampf(((p.x - a.x) * dx + (p.y - a.y) * dy) / l, 0.0, 1.0)
	return Vector2(p.x - a.x - u * dx, p.y - a.y - u * dy).length()


static func near_floor(p: Vector2, floors: Array, r: float) -> bool:
	for f in floors:
		for i in range(1, f.size()):
			if seg_dist(p, f[i - 1], f[i]) < r:
				return true
	return false


static func offset_line(samples: Array, d: float, side: float) -> String:
	var parts := PackedStringArray()
	for q in samples:
		var nx: float = -q.ty * side
		var ny: float = q.tx * side
		parts.append("%s %s" % [f1(q.x + nx * d), f1(q.y + ny * d)])
	return "M" + "L".join(parts)


static func path_d(p: Array) -> String:
	var parts := PackedStringArray()
	for q in p:
		parts.append("%s %s" % [f1(q.x), f1(q.y)])
	return "M" + "L".join(parts)


static func sample_points(samples: Array) -> Array:
	return samples.map(func(q): return Vector2(q.x, q.y))


static func angle_of(q: Dictionary) -> float:
	return deg(atan2(q.ty, q.tx))


# ---------- the map's own geometry ----------

## cleanConnectionPaths(): the four communication trenches as drawn.
static func connection_paths() -> Array[String]:
	return Config.CONNECTION_PATHS


## communicationLinkPaths(i): the top and bottom routes between two lines.
static func link_paths(i: int) -> Array:
	return ["top", "bottom"].map(func(kind): return {"kind": kind, "pts": Game.connection_travel_points(i, i + 1, kind)})


## capturedLinkProgress(i): building the sap to a captured line, or null.
static func captured_link_progress(i: int) -> Variant:
	var G := Game.G
	if i + 1 >= G.trenches.size():
		return null
	var trench: Dictionary = G.trenches[i + 1]
	if not trench.get("captured", false) or i >= G.F or trench.consol >= 100:
		return null
	return clampf(minf(trench.consol, G.links[i].hp), 0.0, 100.0) / 100.0


static func central_sap_built() -> bool:
	return Game.central_sap_built()


static func route_hp(i: int, kind: String) -> float:
	return Game.G.links[i].routes[kind].hp


# ---------- the ground texture (groundTexture in sprite-definitions.js) ----------

static func ground_texture() -> String:
	if _cache.has("ground"):
		return _cache.ground
	var r := Lehmer.new(54113)
	var colors := ["#4d4135", "#504337", "#4a3e33", "#53463a", "#56493c", "#4f4236", "#463b31", "#594b3d"]
	var out := PackedStringArray()
	for i in 300:
		var x := floori(r.next() * 996)
		var y := floori(r.next() * 516)
		var w := 2 + floori(r.next() * 10)
		var h := 2 + floori(r.next() * 7)
		var c: String = colors[floori(r.next() * colors.size())]
		var o := f2(0.2 + r.next() * 0.25)
		out.append("<rect x=\"%d\" y=\"%d\" width=\"%d\" height=\"%d\" fill=\"%s\" opacity=\"%s\"/>" % [x, y, w, h, c, o])
	for i in 90:
		var x := floori(r.next() * 990)
		var y := floori(r.next() * 515)
		var w := 4 + floori(r.next() * 17)
		var c := "#3a3129" if r.next() > 0.5 else "#66563f"
		out.append("<path d=\"M%d %dh%dl%d 2\" fill=\"none\" stroke=\"%s\" stroke-width=\"%d\" opacity=\".3\"/>" % [x, y, w, floori(w / 3.0), c, 1 + floori(r.next() * 2)])
	_cache.ground = "<g class=\"ground-texture\" shape-rendering=\"crispEdges\">%s</g>" % "".join(out)
	return _cache.ground


static func ground_texture_uses(bounds: Rect2) -> String:
	var out := PackedStringArray()
	for y in range(floori(bounds.position.y / 520.0), ceili(bounds.end.y / 520.0)):
		for x in range(floori(bounds.position.x / 1000.0), ceili(bounds.end.x / 1000.0)):
			out.append("<use href=\"#ground-detail-tile\" transform=\"translate(%d %d)\"/>" % [x * 1000, y * 520])
	return "<g class=\"ground-texture-tiles\">%s</g>" % "".join(out)


# ---------- no man's land (fieldArt, shellHoleArt) ----------

static func shell_hole_art(x: float, y: float, radius: float, depth: float, kind: String, seed: int) -> String:
	var random := FieldRandom.new(seed)
	var points: Array = []
	for i in 13:
		var angle := (i + random.next() * 0.35) * 2.0 * PI / 13.0
		var rough := 0.79 + random.next() * 0.30
		points.append(Vector2(cos(angle) * radius * rough, sin(angle) * depth * rough))
	var ring := func(scale: float, dx: float, dy: float, ragged: bool) -> Array:
		var out: Array = []
		for p in points:
			var k := scale * (0.85 + random.next() * 0.30 if ragged else 1.0)
			out.append("%d %d" % [jr(p.x * k + dx), jr(p.y * k + dy)])
		return out
	var slump := floori(random.next() * 4)
	var rim: Array = ring.call(1.0, 0.0, 0.0, false)
	var lip: Array = ring.call(1.10, -1.0, -1.0, true)
	var slope: Array = ring.call(0.77, 0.0, 0.0, true)
	var bottom: Array = ring.call(0.42 + random.next() * 0.19, 2.0, 1.0, true)
	var damp := kind == "water" or kind == "mud"
	var shallow := radius < 14
	var crown := 6 + slump
	var lip_part: Array = lip.slice(crown, crown + 3)
	var rim_part: Array = rim.slice(crown, crown + 3)
	rim_part.reverse()
	var floor_part: Array = bottom.slice(5 + slump, 12)
	floor_part.reverse()
	var art := "<path fill=\"%s\" d=\"M%sZ\"/><path fill=\"#6b5742\" d=\"M%sZ\"/><path fill=\"%s\" d=\"M%sZ\"/><path fill=\"%s\" d=\"M%sZ\"/>" % [
		"#4b4034" if damp else ("#514436" if shallow else "#594937"), "L".join(rim),
		"L".join(lip_part + rim_part), "#3e382e" if damp else "#44392e", "L".join(slope),
		"#36332b" if damp else "#393229", "L".join(slope.slice(5 + slump, 12) + floor_part)]
	if kind == "water":
		var pool: Array = ring.call(0.64, 1.0, 1.0, true)
		art += "<path fill=\"#535750\" d=\"M%sZ\"/><path d=\"M%d 2l3 -1h%dm2 2h3\" fill=\"none\" stroke=\"#787b70\"/>" % ["L".join(pool), -jr(radius * 0.30), jr(radius * 0.22)]
	else:
		art += "<path fill=\"%s\" d=\"M%sZ\"/><path d=\"M%sL%sm4 -1 3 -2M%sl3 2\" stroke=\"#69543f\" opacity=\".65\" fill=\"none\"/>" % [
			"#494135" if damp else "#504131", "L".join(bottom.slice(1, 8 + slump)), slope[4], bottom[4], slope[9]]
	for i in [2, 5, 8, 10, 12]:
		var p: Vector2 = points[i]
		var w := 1 + jr(random.next() * 3)
		art += "<path d=\"M%d %dh%dl-1 2h-%dZ\" fill=\"%s\"/>" % [jr(p.x * 1.18), jr(p.y * 1.18), w, w, "#65513e" if i % 2 else "#584736"]
	return "<g transform=\"translate(%d %d)\">%s</g>" % [jr(x), jr(y), art]


static func field_art() -> String:
	if _cache.has("field"):
		return _cache.field
	var random := FieldRandom.new(191706)
	var marks := PackedStringArray()
	for i in 105:
		var x := 359 + random.next() * 281
		var y := random.next() * 1040
		var w := 7 + random.next() * 25
		var h := 3 + random.next() * 9
		var path := PackedStringArray()
		for k in 10:
			var a := k * PI / 5.0
			var r := 0.55 + random.next() * 0.5
			path.append("%d %d" % [jr(x + w * r * cos(a)), jr(y + h * r * sin(a))])
		marks.append("<path d=\"M%sZ\" fill=\"%s\" opacity=\".38\"/>" % ["L".join(path), ["#352e25", "#5f4b39", "#534434"][i % 3]])
		for k in 4:
			var dx := jr(x + (random.next() - 0.5) * w * 1.7)
			var dy := jr(y + (random.next() - 0.5) * h * 1.7)
			var len := 3 + jr(random.next() * 6)
			marks.append("<path d=\"M%d %dl%d -2m-3 3h3\" fill=\"none\" stroke=\"%s\" opacity=\".48\"/>" % [dx, dy, len, "#72604a" if k % 2 else "#3c3228"])
	var holes := [[384, 32, 13, 10], [470, 50, 24, 19, "mud"], [494, 36, 10, 8], [586, 76, 18, 13], [604, 98, 10, 8], [427, 112, 16, 10],
		[548, 149, 23, 17, "water"], [564, 171, 8, 6], [383, 189, 11, 9], [457, 217, 23, 16], [479, 231, 12, 10, "mud"], [622, 244, 16, 12],
		[525, 274, 11, 8], [401, 317, 21, 15, "water"], [425, 311, 9, 7], [578, 343, 24, 18, "mud"], [558, 367, 13, 10], [477, 401, 20, 14],
		[608, 418, 11, 9], [379, 475, 10, 7], [531, 486, 19, 14, "mud"], [592, 513, 16, 11]]
	var placed: Array = []
	for half in 2:
		for hole in holes:
			var x: float = hole[0]
			var y: float = hole[1]
			var cx := 1000 - x + (random.next() - 0.5) * 10 if half else x
			var cy := 520 + y + (random.next() - 0.5) * 12 if half else y
			placed.append([float(jr(cx)), float(jr(cy)), float(hole[2]), float(hole[3])])
			marks.append(shell_hole_art(cx, cy, hole[2], hole[3], hole[4] if hole.size() > 4 else "", floori(random.next() * 1e7)))
	for i in 27:
		var x := jr(368 + random.next() * 264)
		var y := jr(random.next() * 1040)
		marks.append("<path d=\"M%d %dl-3 -2m4 2v-3m2 4 3 -2m3 1 1 -2\" fill=\"none\" stroke=\"#6e6850\" stroke-width=\"1.3\"/>" % [x, y])
	for w in [[392, 67, -20], [574, 493, 34], [449, 607, 19], [620, 934, -13]]:
		marks.append("<g transform=\"translate(%d %d) rotate(%d)\"><path d=\"M-8 2l6 -3 10 5 -3 2Z\" fill=\"#372e25\"/><path d=\"M-5 3l3 -5 -1 -9 2 2 2 -5 1 11 4 -4 -2 6 -3 2 1 4 -3 -2Z\" fill=\"#483a2d\" stroke=\"#322b24\" stroke-width=\"1.2\"/><path d=\"M-1 -2v-7l2 -3M2 -2l3 -3\" fill=\"none\" stroke=\"#917356\"/></g>" % w)
	for w in [[537, 96, -17], [613, 270, 27], [450, 447, -34], [383, 708, 14], [560, 875, 31]]:
		marks.append("<g transform=\"translate(%d %d) rotate(%d)\"><path d=\"M-8 1l3 -2h12l-2 1 3 1H-7Z\" fill=\"#7b6045\" stroke=\"#413529\"/><path d=\"M-4 5l7 -1 -1 2h-6Z\" fill=\"#69533e\"/></g>" % w)
	# The original fills no man's land with this as an SVG pattern; Godot's SVG
	# renderer has no patterns, so field_scars() lays out the tiles itself.
	_cache.field = "<g id=\"field-scars-tile\">%s</g>" % "".join(marks)
	# The tile repeats every 1040 down no man's land (field_scars).
	var all: Array = []
	for k in [-1, 0, 1]:
		for h in placed:
			all.append([h[0], h[1] + k * 1040.0, h[2], h[3]])
	_cache.fieldHoles = all
	return _cache.field


## The shell holes painted into no man's land, [x, y, rx, ry], where they
## lie on the map (Landscape cover, TrenchTerrain dips).
static func field_holes() -> Array:
	if not _cache.has("fieldHoles"):
		field_art()
	return _cache.fieldHoles


## The field-scars pattern tiled down no man's land, each tile clipped to its cell.
static func field_scars(area: Rect2) -> String:
	var defs := PackedStringArray()
	var uses := PackedStringArray()
	for k in range(floori(area.position.y / 1040.0), ceili(area.end.y / 1040.0)):
		defs.append("<clipPath id=\"field-cell-%d\"><rect x=\"350\" y=\"%d\" width=\"300\" height=\"1040\"/></clipPath>" % [k + 10, k * 1040])
		uses.append("<g clip-path=\"url(#field-cell-%d)\"><use href=\"#field-scars-tile\" transform=\"translate(0 %d)\"/></g>" % [k + 10, k * 1040])
	return "<defs>%s</defs>%s" % ["".join(defs), "".join(uses)]


## One 32-unit tile of the earth pattern, drawn under the whole ground.
static func earth_tile_document(scale: float) -> String:
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\" width=\"%d\" height=\"%d\">%s</svg>" % [
		roundi(32 * scale), roundi(32 * scale), EARTH_PATTERN.replace("<pattern id=\"earth\" width=\"32\" height=\"32\" patternUnits=\"userSpaceOnUse\">", "").replace("</pattern>", "")]


# ---------- the trench network (trenchArtSvg) ----------

## The static trench picture and its sandbag courses, keyed by trench index
## (or "sap"): {svg, bags, x, y, w, h}. Built once for each sap state.
static func trench_art(with_sap: bool) -> Dictionary:
	var key := "trench-" + ("joined" if with_sap else "original")
	if not _cache.has(key):
		_cache[key] = _trench_art(ART_TOP, ART_BOTTOM, with_sap)
	return _cache[key]


static func _trench_art(top: float, bottom: float, with_sap: bool) -> Dictionary:
	var R := Lehmer.new(90211)
	var lines: Array = []
	for t in Config.TRENCH_PATHS.size():
		var p := pts(Config.TRENCH_PATHS[t])
		p.push_front(Vector2(p[0].x, top))
		p.push_back(Vector2(p[-1].x, bottom))
		lines.append({"pts": p, "t": t, "main": true, "sap": false})
	var conns: Array = []
	var cp := connection_paths()
	for i in cp.size():
		var p := pts(cp[i])
		var front := 2 if i % 2 == 0 else 3
		if with_sap:
			p.pop_back()
			p[-1] = Vector2(Game.trench_x_at(front, p[-1].y), p[-1].y)
		conns.append({"pts": p, "main": false, "front": front, "sap": false})
	if with_sap:
		for route in link_paths(2):
			conns.append({"pts": route.pts, "main": false, "sap": true, "front": -1})
	var exit_paths: Array = RAMP_PATHS.map(func(d): return pts(d))
	var EXIT := 62.0
	var exit_floors: Array = exit_paths.map(func(p): return sample_points(sample(p, 3, 0, EXIT)))
	var floors: Array = []
	for l in lines:
		floors.append(l.pts)
	for c in conns:
		floors.append(c.pts)
	floors.append_array(exit_floors)
	var all: Array = lines + conns
	var side_of := func(l: Dictionary, q: Dictionary) -> float:
		if not l.main:
			return 1.0
		var nx: float = -q.ty
		return 1.0 if (nx > 0) == (l.t < 3) else -1.0
	var out := {}
	for k in ["parapet", "parados", "bank", "shadow", "floor", "step", "rev", "rails", "boards", "puddles", "ladders", "props", "edge"]:
		out[k] = PackedStringArray()
	var bags_by := {}
	var bag_key: Variant = 0
	var near_t := func(x: float) -> int:
		var best := 0
		for i in Config.XS.size():
			if absf(Config.XS[i] - x) < absf(Config.XS[best] - x):
				best = i
		return best
	var BAGC := ["#a8916a", "#9d8762", "#b29b72", "#a08a63", "#958060"]
	var bag := func(x: float, y: float, ang: float, color: String, sc: float) -> void:
		if not bags_by.has(bag_key):
			bags_by[bag_key] = PackedStringArray()
		bags_by[bag_key].append("<use href=\"#tb\" transform=\"translate(%s %s) rotate(%s) scale(%s)\" color=\"%s\"/>" % [f1(x), f1(y), f0(ang), f2(sc), color])
	var junction_masks := PackedStringArray()
	var mask_junctions := func(id: String, paths: Array, width: float) -> String:
		if paths.is_empty():
			return ""
		var strokes := PackedStringArray()
		for p in paths:
			strokes.append("<path d=\"%s\"/>" % path_d(p))
		junction_masks.append("<mask id=\"%s\" maskUnits=\"userSpaceOnUse\" x=\"-200\" y=\"%s\" width=\"1400\" height=\"%s\"><rect x=\"-200\" y=\"%s\" width=\"1400\" height=\"%s\" fill=\"white\"/><g fill=\"none\" stroke=\"black\" stroke-width=\"%s\" stroke-linecap=\"round\" stroke-linejoin=\"round\">%s</g></mask>" % [
			id, n(top), n(bottom - top), n(top), n(bottom - top), n(width), "".join(strokes)])
		return " mask=\"url(#%s)\"" % id
	for index in all.size():
		var l: Dictionary = all[index]
		var d := path_d(l.pts)
		var L := length(l.pts)
		bag_key = "sap" if l.sap else (l.t if l.main else near_t.call(l.pts[0].x))
		var joining: Array = []
		if with_sap:
			if l.main and (l.t == 2 or l.t == 3):
				for c in conns:
					if c.sap or c.front == l.t:
						joining.append(c.pts)
			elif l.sap:
				joining = [lines[2].pts, lines[3].pts]
			elif not l.main:
				joining = [lines[l.front].pts]
		var wall_mask: String = mask_junctions.call("wall-mouth-%d" % index, joining, 28.0)
		var rail_mask: String = "" if l.main else mask_junctions.call("board-mouth-%d" % index, joining, 12.0)
		out.bank.append("<path d=\"%s\"/>" % d)
		out.floor.append("<path d=\"%s\"/>" % d)
		var S := sample(l.pts, 2)
		var others: Array = floors.filter(func(f): return not is_same(f, l.pts))
		# Walls: dark edges, and revetment panels in places.
		for sgn in [1.0, -1.0]:
			out.edge.append("<path d=\"%s\"%s/>" % [offset_line(S, 12.6, sgn), wall_mask])
			var s := R.next() * 30
			while s < L:
				var len := 18 + R.next() * 34
				var kind := R.next()
				var seg := sample(l.pts, 2, s, s + len)
				var clear := seg.size() > 2
				if clear:
					for q in seg:
						if near_floor(Vector2(q.x - q.ty * sgn * 12, q.y + q.tx * sgn * 12), others, 12.5):
							clear = false
							break
				if clear:
					var dd := offset_line(seg, 11.4, sgn)
					if kind < 0.45:
						out.rev.append("<path d=\"%s\" stroke=\"#6b5236\" stroke-width=\"2.6\"/><path d=\"%s\" stroke=\"#2a1f15\" stroke-width=\"2.6\" stroke-dasharray=\".7 4.3\"/>" % [dd, dd])
					elif kind < 0.8:
						out.rev.append("<path d=\"%s\" stroke=\"#7a6444\" stroke-width=\"2.4\"/><path d=\"%s\" stroke=\"#4b3b28\" stroke-width=\"2.4\" stroke-dasharray=\"1.2 1.2\"/>" % [dd, dd])
					else:
						out.rev.append("<path d=\"%s\" stroke=\"#6c716e\" stroke-width=\"2.4\"/><path d=\"%s\" stroke=\"#3f4442\" stroke-width=\"2.4\" stroke-dasharray=\"1 1.6\"/>" % [dd, dd])
				s += len + 8 + R.next() * 40
		# The fire-step, on the parapet side of the fire trenches.
		if l.main:
			var side: float = side_of.call(l, S[S.size() / 2])
			out.parapet.append("<path d=\"%s\"/>" % offset_line(S, 20.5, side))
			out.parados.append("<path d=\"%s\"/>" % offset_line(S, 19, -side))
			out.step.append("<path d=\"%s\"%s/>" % [offset_line(S, 8, side), wall_mask])
			out.shadow.append("<path d=\"%s\"%s/>" % [offset_line(S, 10, side), wall_mask])
		# Duckboards with missing runs and puddles.
		var B := sample(l.pts, 3.2)
		var miss := 0.0
		out.rails.append("<path d=\"%s\"%s/><path d=\"%s\"%s/>" % [offset_line(S, 3, 1), rail_mask, offset_line(S, 3, -1), rail_mask])
		for q in B:
			if miss <= 0 and R.next() < 0.01 and not near_floor(Vector2(q.x, q.y), others, 24):
				miss = 3 + R.next() * 3
				var cx: float = q.x + q.tx * miss / 2.0 * 3.2
				var cy: float = q.y + q.ty * miss / 2.0 * 3.2
				out.puddles.append("<ellipse cx=\"%s\" cy=\"%s\" rx=\"%s\" ry=\"%s\" transform=\"rotate(%s %s %s)\"/>" % [
					f1(cx), f1(cy), f1(4.5 + R.next() * 2), f1(miss * 2 + 2), f0(angle_of(q) - 90), f1(cx), f1(cy)])
			if miss > 0:
				miss -= 1
				continue
			var rotation := f0(angle_of(q) + (R.next() - 0.5) * 6)
			var colour := "#7d6547" if R.next() < 0.5 else "#73603f"
			if not l.main and near_floor(Vector2(q.x, q.y), joining, 6.8):
				continue
			out.boards.append("<rect x=\"-1\" y=\"-4.3\" width=\"2.1\" height=\"8.6\" transform=\"translate(%s %s) rotate(%s)\" fill=\"%s\"/>" % [f1(q.x), f1(q.y), rotation, colour])
		# Sandbags.
		var courses: Array = [[15.8, 6.5, 0.0, 1, 0.985, 0], [20.3, 6.5, 3.25, 1, 0.985, 0], [24.8, 6.9, 1.6, 1, 0.8, 0], [-15.8, 6.6, 0.0, -1, 1.0, 1]] if l.main \
			else [[15.8, 6.6, 0.0, 1, 1.0, 1], [-15.8, 6.6, 3.3, -1, 1.0, 1]]
		for course in courses:
			var run := 0
			for q in sample(l.pts, course[1], course[2]):
				if course[5]:
					if run <= 0:
						if R.next() < 0.16:
							run = 3 + floori(R.next() * 5)
						else:
							continue
					run -= 1
				if R.next() > course[4]:
					continue
				var side: float = (side_of.call(l, q) if l.main else 1.0) * course[3]
				var nx: float = -q.ty * side
				var ny: float = q.tx * side
				var dd: float = absf(course[0]) + (R.next() - 0.5) * 0.9
				var x: float = q.x + nx * dd
				var y: float = q.y + ny * dd
				if near_floor(Vector2(x, y), floors, 14.5) or near_floor(Vector2(x, y), joining, 18):
					continue
				if y < top + 5 or y > bottom - 5:
					continue
				bag.call(x, y, angle_of(q) + (R.next() - 0.5) * 9, BAGC[floori(R.next() * BAGC.size())], 0.94 + R.next() * 0.14)
		# Ladders and small props on the fire trenches.
		if l.main:
			for k in 2:
				var found := sample(l.pts, 1, 60 + (k + 0.3 + R.next() * 0.4) * (L - 120) / 2.0)
				if found.is_empty():
					continue
				var q: Dictionary = found[0]
				var side: float = side_of.call(l, q)
				out.ladders.append("<g transform=\"translate(%s %s) rotate(%s) scale(1 %s)\"><path d=\"M-2.6 -6V7M2.6 -6V7\" stroke=\"#2a1f15\" stroke-width=\"2.2\"/><path d=\"M-2.6 -6V7M2.6 -6V7\" stroke=\"#8a6e4b\" stroke-width=\"1.2\"/><path d=\"M-2.6 -3H2.6M-2.6 0H2.6M-2.6 3H2.6M-2.6 6H2.6\" stroke=\"#9a7c55\" stroke-width=\"1\"/></g>" % [
					f1(q.x - q.ty * side * 11), f1(q.y + q.tx * side * 11), f0(angle_of(q)), n(side)])
			for k in 3:
				var found := sample(l.pts, 1, 40 + R.next() * (L - 80))
				if found.is_empty():
					continue
				var q: Dictionary = found[0]
				var side: float = -side_of.call(l, q)
				var x: float = q.x - q.ty * side * 8.5
				var y: float = q.y + q.tx * side * 8.5
				var kind := floori(R.next() * 3)
				var rot := jr(R.next() * 360)
				if kind == 0:
					out.props.append("<g transform=\"translate(%s %s) rotate(%d)\"><path d=\"M-5 0H3\" stroke=\"#6b4e30\" stroke-width=\"1.2\"/><path d=\"M3 -1.6H6.2V1.6H3Z\" fill=\"#5d625f\" stroke=\"#2b2d2b\" stroke-width=\".5\"/></g>" % [f1(x), f1(y), rot])
				elif kind == 1:
					out.props.append("<g transform=\"translate(%s %s) rotate(%d)\"><rect x=\"-3.2\" y=\"-2.2\" width=\"6.4\" height=\"4.4\" fill=\"#5f6036\" stroke=\"#262719\" stroke-width=\".7\"/><path d=\"M-3.2 -.6H3.2\" stroke=\"#8a8b55\" stroke-width=\".7\"/></g>" % [f1(x), f1(y), rot])
				else:
					out.props.append("<g transform=\"translate(%s %s)\" fill=\"none\" stroke=\"#7e8785\" stroke-width=\".7\"><circle r=\"3\"/><circle r=\"2.2\" cx=\".5\"/><circle r=\"2.6\" cx=\"-.3\" cy=\".4\"/></g>" % [f1(x), f1(y)])

	# The way out: the supply trench shallows, steps up, and becomes a duckwalk.
	var ex := {}
	for k in ["bank", "floor", "stairs", "walkBand", "walkRails", "walkBoards"]:
		ex[k] = PackedStringArray()
	bag_key = 0
	var main_floors: Array = lines.map(func(l): return l.pts)
	for p in exit_paths:
		for q in sample(p, 1.5, 0, EXIT):
			var u := maxf(0.0, (q.s - 22) / (EXIT - 22))
			ex.bank.append("<circle cx=\"%s\" cy=\"%s\" r=\"%s\"/>" % [f1(q.x), f1(q.y), f1(29 * (1 - 0.75 * u))])
		var F := sample(p, 1, 0, 38.6)
		var fp := PackedStringArray()
		for q in F:
			fp.append("%s %s" % [f1(q.x), f1(q.y)])
		ex.floor.append("<path d=\"M%s\" fill=\"none\" stroke=\"#3d3127\" stroke-width=\"24.8\" stroke-linecap=\"butt\" stroke-linejoin=\"round\"/>" % "L".join(fp))
		for course in [[15.8, 6.5, 0.0, 40.0], [20.3, 6.5, 3.25, 30.0], [24.8, 6.9, 1.6, 22.0]]:
			for side in [1.0, -1.0]:
				for q in sample(p, course[1], 13 + course[2], course[3]):
					var x: float = q.x - q.ty * side * course[0]
					var y: float = q.y + q.tx * side * course[0]
					if near_floor(Vector2(x, y), main_floors, 14.5):
						continue
					bag.call(x, y, angle_of(q) + (R.next() - 0.5) * 9, BAGC[floori(R.next() * BAGC.size())], 0.94 + R.next() * 0.14)
		var tones := ["#5e4b35", "#6c573e", "#7a6447", "#887050"]
		for k in 4:
			var q: Dictionary = sample(p, 1, 25 + k * 4.2)[0]
			ex.stairs.append("<g transform=\"translate(%s %s) rotate(%s)\"><rect x=\"-2.2\" y=\"-12.4\" width=\"4.6\" height=\"24.8\" fill=\"#1f1812\" opacity=\".6\"/><rect x=\"-2.2\" y=\"-12\" width=\"3.8\" height=\"24\" fill=\"%s\" stroke=\"#33271c\" stroke-width=\".6\"/><path d=\"M-1.8 -11V11\" stroke=\"#a88a62\" stroke-opacity=\".6\" stroke-width=\".7\"/></g>" % [f1(q.x), f1(q.y), f0(angle_of(q)), tones[k]])
		var W := sample(p, 2, 40)
		var WB := sample(p, 3.4, 42)
		var wp := PackedStringArray()
		for q in W:
			wp.append("%s %s" % [f1(q.x), f1(q.y)])
		ex.walkBand.append("<path d=\"M%s\"/>" % "L".join(wp))
		ex.walkRails.append("<path d=\"%s\"/><path d=\"%s\"/>" % [offset_line(W, 3.4, 1), offset_line(W, 3.4, -1)])
		for q in WB:
			if R.next() < 0.04:
				continue
			ex.walkBoards.append("<rect x=\"-1\" y=\"-4.6\" width=\"2.2\" height=\"9.2\" transform=\"translate(%s %s) rotate(%s)\" fill=\"%s\"/>" % [
				f1(q.x), f1(q.y), f0(angle_of(q) + (R.next() - 0.5) * 7), "#86704f" if R.next() < 0.5 else "#7a6446"])
	# Spurs from the duckwalk to the tents and guns.
	for spur in [[260, -88], [95, -82], [425, -82]]:
		var sp := [Vector2(-105, spur[0]), Vector2(spur[1] + 6, spur[0])]
		var W := sample(sp, 2)
		var WB := sample(sp, 3.4)
		ex.walkBand.append("<path d=\"M-105 %dL%d %d\"/>" % [spur[0], spur[1] + 6, spur[0]])
		ex.walkRails.append("<path d=\"%s\"/><path d=\"%s\"/>" % [offset_line(W, 3.4, 1), offset_line(W, 3.4, -1)])
		for q in WB:
			ex.walkBoards.append("<rect x=\"-1\" y=\"-4.6\" width=\"2.2\" height=\"9.2\" transform=\"translate(%s %s)\" fill=\"%s\"/>" % [f1(q.x), f1(q.y), "#86704f" if R.next() < 0.5 else "#7a6446"])
	var camp := PackedStringArray()
	for c in [[-82, 95], [-88, 260], [-82, 425]]:
		camp.append("<g transform=\"translate(%d %d)\"><path d=\"M-58 -36C-20 -40 30 -39 56 -33C64 -10 63 18 54 42C20 47 -24 46 -58 41C-66 16 -66 -12 -58 -36Z\" fill=\"#665541\" stroke=\"#54453a\" stroke-width=\"2\"/><path d=\"M-30 -24H40V30H-30Z\" fill=\"#1e1812\" opacity=\".28\" transform=\"translate(-14 5)\"/></g>" % c)
	var exit_floor_under := PackedStringArray()
	for c in ex.floor:
		exit_floor_under.append(c.replace("stroke=\"#3d3127\" stroke-width=\"24.8\"", "stroke=\"#241b14\" stroke-width=\"27.6\""))
	var body := "".join([
		"".join(camp),
		"<g fill=\"none\" stroke-linejoin=\"round\" stroke-linecap=\"round\">",
		"<g stroke=\"#4d3f33\" stroke-width=\"66\" stroke-opacity=\".5\">", "".join(out.bank), "</g>",
		"<g stroke=\"#5a4a3b\" stroke-width=\"58\">", "".join(out.bank), "</g>",
		"<g stroke=\"#665440\" stroke-width=\"15\">", "".join(out.parapet), "</g><g stroke=\"#614f3d\" stroke-width=\"12\">", "".join(out.parados), "</g>",
		"</g>",
		"<g fill=\"#5a4a3b\">", "".join(ex.bank), "</g>",
		"<g fill=\"none\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><g stroke=\"#5f4f3c\" stroke-width=\"15\" stroke-opacity=\".8\">", "".join(ex.walkBand), "</g><g stroke=\"#2e241b\" stroke-width=\"1.3\">", "".join(ex.walkRails), "</g></g>", "".join(ex.walkBoards),
		"<g fill=\"none\" stroke-linejoin=\"round\" stroke-linecap=\"round\">",
		"<g stroke=\"#241b14\" stroke-width=\"27.5\">", "".join(out.floor), "</g>",
		"<g stroke=\"#3d3127\" stroke-width=\"24\">", "".join(out.floor), "</g>",
		"</g>",
		"".join(exit_floor_under), "".join(ex.floor),
		"<g fill=\"none\" stroke-linejoin=\"round\"><g stroke=\"#2b221a\" stroke-width=\"5\" stroke-opacity=\".7\">", "".join(out.shadow), "</g><g stroke=\"#54443a\" stroke-width=\"5\">", "".join(out.step), "</g><g stroke=\"#1d1611\" stroke-width=\"1.6\">", "".join(out.edge), "</g>", "".join(out.rev), "<g stroke=\"#2a2018\" stroke-width=\"1.3\">", "".join(out.rails), "</g></g>",
		"<g fill=\"#343833\" stroke=\"#4e5650\" stroke-width=\".6\">", "".join(out.puddles), "</g>",
		"".join(out.boards), "".join(ex.stairs), "".join(out.props), "".join(out.ladders),
	])
	var bags := {}
	for k in bags_by:
		bags[k] = "".join(bags_by[k])
	return {"defs": "".join(junction_masks), "body": body, "bags": bags,
		"x": -200.0, "y": top, "w": 1400.0, "h": bottom - top}


## The whole trench picture as a standalone SVG document, for checking.
static func trench_art_document(with_sap: bool) -> String:
	var a := trench_art(with_sap)
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-200 %s 1400 %s\" width=\"1400\" height=\"%s\" shape-rendering=\"geometricPrecision\"><defs>%s%s</defs>%s</svg>" % [
		n(a.y), n(a.h), n(a.h), TB_DEF, a.defs, a.body]


# ---------- what changes during the battle ----------

## Sandbag courses: a trench shows its bags once sandbagged (upgrade 1).
static func trench_bags(with_sap: bool) -> String:
	var G := Game.G
	var a := trench_art(with_sap)
	var out := PackedStringArray()
	for k in a.bags:
		var show := false
		if k is String:
			show = G.trenches[2].upgrade >= 1 and G.trenches[3].upgrade >= 1
		elif k < G.trenches.size():
			show = G.trenches[k].upgrade >= 1
		if show:
			out.append(a.bags[k])
	return "".join(out)


static func trench_upgrade_art() -> String:
	var G := Game.G
	if not G.trenches.any(func(T): return T.upgrade or T.dugout):
		return ""
	var details := PackedStringArray()
	for t in G.trenches.size():
		var T: Dictionary = G.trenches[t]
		var level: int = T.upgrade
		var pieces := PackedStringArray()
		# The sandbags, revetments and landings themselves stand in the scene
		# as models (TrenchProps); the ground picture keeps only the dugouts.
		if T.dugout:
			pieces.append("<use href=\"#trench-dugout\" transform=\"%s\"/>" % dugout_transform(t))
		details.append("<g class=\"trench-upgrade trench-upgrade-%d\">%s</g>" % [level, "".join(pieces)])
	return "<g><defs><g id=\"trench-sandbag\"><path d=\"M-2 -4.5H2L3.5 -3V2.8L2 4.5H-2L-3.5 3V-3Z\" fill=\"#ae9671\" stroke=\"#4d3c2d\"/><path d=\"M-2 -2.8L-1 -3.4H1.5\" fill=\"none\" stroke=\"#cfb78e\"/><path d=\"M1.8 1V2.8H-.5\" fill=\"none\" stroke=\"#887154\"/></g><g id=\"sandbag-bay\"><use href=\"#trench-sandbag\" y=\"-11\"/><use href=\"#trench-sandbag\"/><use href=\"#trench-sandbag\" y=\"11\"/></g><g id=\"timber-bay\"><path d=\"M-3.5 -13H3.5V13H-3.5Z\" fill=\"#795b40\" stroke=\"#392c21\"/><path d=\"M0 -12V12\" stroke=\"#493726\"/><path d=\"M2 -11V11\" stroke=\"#9c7a55\"/><path d=\"M-4 -9H4M-4 9H4\" stroke=\"#433325\" stroke-width=\"4\"/><path d=\"M-4 -9.5H4M-4 8.5H4\" stroke=\"#a18059\" stroke-width=\"2\"/></g><g id=\"board-landing\"><path d=\"M-3 -12V12M3 -12V12\" stroke=\"#46392b\" stroke-width=\"2\"/><path d=\"M-4 -10H4M-4 -5H4M-4 0H4M-4 5H4M-4 10H4\" stroke=\"#997a55\" stroke-width=\"3.5\"/></g><g id=\"trench-dugout\"><path d=\"M-13 -13H5L10 -8V10L5 13H-13Z\" fill=\"#40392d\" stroke=\"#28251e\" stroke-width=\"2\"/><path d=\"M-10 10H5V14H-10Z\" fill=\"#49473a\"/><path d=\"M-8 -8H6V8H-8Z\" fill=\"#231e19\"/><path d=\"M-8 9V-9H6M-8 9H6\" fill=\"none\" stroke=\"#967552\" stroke-width=\"3\"/><path d=\"M-6 6H3M-6 2H3M-6 -2H3\" stroke=\"#5d503a\" stroke-width=\"1.7\"/><path d=\"M5 -7V6\" stroke=\"#48503b\" stroke-width=\"2\"/></g></defs>%s</g>" % "".join(details)


## mwDugoutTransform(t).
static func dugout_transform(t: int) -> String:
	var y := 333.0
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
	return "translate(%s %s) rotate(%s) scale(%d 1) translate(-23 0)" % [f2(x), n(y), f2(-deg(atan(slope))), 1 if t < 3 else -1]


static func rifle_crate_alcoves() -> String:
	var out := PackedStringArray()
	for t in [0, 1]:
		for crate in Game.rifle_crate_positions(t):
			var x := Game.trench_x_at(t, crate.y)
			out.append("<g transform=\"translate(%s %s)\"><path d=\"M-6 -12H-27L-33 -6V8L-27 14H-6\" fill=\"#433629\" stroke=\"#5c4b3c\" stroke-width=\"6\" stroke-linejoin=\"round\"/><path d=\"M-6 -9H-25L-30 -4V6L-25 10H-6\" fill=\"#433629\"/><path d=\"M-31 -3V6\" stroke=\"#241f1b\" stroke-width=\"2\"/></g>" % [n(x), n(crate.y)])
	return "".join(out)


static func mg_emplacement() -> String:
	if _cache.has("mg"):
		return _cache.mg
	# The trodden pad; the sandbag horseshoe round the gun is a model (TrenchProps).
	_cache.mg = "<g class=\"mg-emplacement\"><ellipse cx=\"6\" cy=\"1\" rx=\"18\" ry=\"13\" fill=\"#6a5841\" opacity=\".7\"/></g>"
	return _cache.mg


static func mg_emplacements() -> String:
	var out := PackedStringArray()
	for t in Config.XS.size():
		for gun in Game.combat.guns(t):
			# The trodden pad under the tripod, where the gun stands in the scene.
			var d: float = Game.combat.gun_position(t, gun.index).direction
			var p := MachineGuns.stand_point(t, gun.index)
			out.append("<g transform=\"translate(%s %s) scale(%s 1)\">%s</g>" % [n(p.x - 2.0 * d), n(p.y), n(d), mg_emplacement()])
	return "".join(out)


static func water_svg() -> String:
	var out := PackedStringArray()
	for t in Game.G.trenches.size():
		var w: float = Game.G.trenches[t].get("water", 0.0)
		if w < 30:
			continue
		var flooded := w >= 65
		var d: String = Config.TRENCH_PATHS[t]
		out.append("<g opacity=\"%s\"><path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"21\" stroke-linejoin=\"bevel\"/>%s</g>" % [
			f2(minf(0.85, (w - 15) / 100.0)), d, "#4a6470" if flooded else "#5a4a38",
			"<path d=\"%s\" fill=\"none\" stroke=\"#9dbcc7\" stroke-width=\"2\" stroke-dasharray=\"6 22\" stroke-linejoin=\"bevel\"/>" % d if flooded else ""])
	return "".join(out)


# ---------- communication trenches: saps, damage and consolidation ----------

static func sap_bag(x: float, y: float, rotation := 0.0, tone := "#a8916a") -> String:
	return "<g transform=\"translate(%s %s) rotate(%s)\"><rect x=\"-3.7\" y=\"-2.4\" width=\"7.4\" height=\"4.8\" rx=\"1.9\" fill=\"%s\" stroke=\"#3d3024\" stroke-width=\".7\"/><path d=\"M-2.4 -1.25H2.3\" stroke=\"#e0cca0\" stroke-opacity=\".5\" stroke-width=\".8\" stroke-linecap=\"round\"/><path d=\"M-2.6 1.4H2.5\" stroke=\"#4d3d2b\" stroke-opacity=\".55\" stroke-width=\".8\" stroke-linecap=\"round\"/></g>" % [f1(x), f1(y), f1(rotation), tone]


static func _sap_tape(points: Array) -> String:
	var pieces := PackedStringArray(["<path d=\"%s\" fill=\"none\" stroke=\"#9f966b\" stroke-width=\".9\" stroke-dasharray=\"7 3\" opacity=\".75\"/>" % path_d(points)])
	for p in sample(points, 27, 20, length(points) - 20):
		pieces.append("<path d=\"M%s %sl%s %s\" stroke=\"#8a6e4b\" stroke-width=\"1.6\"/>" % [f1(p.x - p.ty * 3), f1(p.y + p.tx * 3), f1(p.ty * 6), f1(-p.tx * 6)])
	return "".join(pieces)


static func _sap_holes(points: Array) -> String:
	var pieces := PackedStringArray([_sap_tape(points)])
	pieces.append("<path d=\"%s\" fill=\"none\" stroke=\"#54443a\" stroke-width=\"5\" stroke-linejoin=\"round\" opacity=\".7\"/>" % path_d(points))
	for p in sample(points, 18, 24, length(points) - 24):
		pieces.append("<g transform=\"translate(%s %s)\"><path d=\"M-12 -3L-7 -10 4 -11 12 -5 11 4 4 10-7 8-12 2Z\" fill=\"#5a4a3b\"/><path d=\"M-9 -3L-5 -7 3 -8 9 -4 8 3 3 7-5 5Z\" fill=\"#241b14\"/><path d=\"M-7 -1L-3 -4 3 -4 6 -1 4 4-3 3Z\" fill=\"#3d3127\"/></g>" % [f1(p.x), f1(p.y)])
	return "".join(pieces)


static func _sap_shallow(points: Array) -> String:
	var d := path_d(points)
	var pieces := PackedStringArray(["<g fill=\"none\" stroke-linejoin=\"round\" stroke-linecap=\"round\"><path d=\"%s\" stroke=\"#5a4a3b\" stroke-width=\"35\"/><path d=\"%s\" stroke=\"#54443a\" stroke-width=\"22\"/><path d=\"%s\" stroke=\"#3d3127\" stroke-width=\"14\"/></g>" % [d, d, d]])
	for p in sample(points, 17, 24, length(points) - 24):
		pieces.append("<g transform=\"translate(%s %s) rotate(%s)\"><rect x=\"-2\" y=\"-11\" width=\"4\" height=\"3\" fill=\"#7a6444\"/><rect x=\"-2\" y=\"8\" width=\"4\" height=\"3\" fill=\"#6b5236\"/></g>" % [f1(p.x), f1(p.y), f1(angle_of(p))])
	return "".join(pieces)


static func captured_link_mask() -> String:
	var shapes := PackedStringArray()
	for i in 5:
		var progress = captured_link_progress(i)
		if i == 2 or progress == null or progress >= 0.75:
			continue
		for route in link_paths(i):
			var samples := sample(route.pts, 2, 24, length(route.pts) - 24)
			if samples.size() > 1:
				shapes.append("<path d=\"%s\" fill=\"none\" stroke=\"black\" stroke-width=\"72\" stroke-linejoin=\"round\" stroke-linecap=\"butt\"/>" % path_d(sample_points(samples)))
	return "".join(shapes)


static func captured_link_art() -> String:
	var out := PackedStringArray()
	for i in 5:
		var progress = captured_link_progress(i)
		if progress == null or progress >= 0.75:
			continue
		for route in link_paths(i):
			var points: Array = sample_points(sample(route.pts, 2, 30, length(route.pts) - 30)) if i == 2 else route.pts
			var art := _sap_shallow(points) if progress >= 0.45 else (_sap_holes(points) if progress >= 0.2 else _sap_tape(points))
			out.append("<g shape-rendering=\"geometricPrecision\">%s</g>" % art)
	return "".join(out)


static func consolidation_art() -> String:
	var G := Game.G
	var out := PackedStringArray()
	for t in range(3, 6):
		var trench: Dictionary = G.trenches[t]
		if not trench.get("captured", false) or t > G.F:
			continue
		var stations := [153, 188, 223, 298, 333, 368, 403]
		var shown := floori(stations.size() * minf(1.0, trench.consol / 100.0))
		for y in stations.slice(0, shown):
			var x := Game.trench_x_at(t, y)
			var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
			var normal := 1.0 / sqrt(1 + slope * slope)
			for offset in [-6.6, 0.0, 6.6]:
				out.append(sap_bag(x + 20 * normal + slope * offset * normal, y - 20 * slope * normal + offset * normal, 90 - deg(atan(slope))))
		if t != G.F or t >= 5:
			continue
		for route in link_paths(t):
			var found := sample(route.pts, 1, 23, 24)
			if found.is_empty():
				continue
			var p: Dictionary = found[0]
			var bags := PackedStringArray()
			for depth in [0.0, 4.8]:
				for cross in [-9.9, -3.3, 3.3, 9.9]:
					bags.append(sap_bag(depth, cross, 90))
			out.append("<g transform=\"translate(%s %s) rotate(%s)\"><g opacity=\"%s\">%s</g><path d=\"M7 -14L12 -10 7 -6 12 -2 7 2 12 6 7 10 12 14M8 -12L13 -8M8 -4L13 0M8 4L13 8\" fill=\"none\" stroke=\"#7e8785\" stroke-width=\".8\"/></g>" % [
				f1(p.x), f1(p.y), f1(angle_of(p)), f2(0.5 + 0.5 * minf(1.0, trench.consol / 100.0)), "".join(bags)])
	return "<g shape-rendering=\"geometricPrecision\">%s</g>" % "".join(out)


## communicationDamageSites(i): where shellfire breaks each route.
static func damage_sites(i: int) -> Array:
	return link_paths(i).map(func(route):
		var centre := Combat.route_point(route.pts, 0.53)
		var tangent := Combat.route_point(route.pts, 0.55)
		return {"kind": route.kind, "pts": route.pts, "x": centre.x, "y": centre.y, "angle": deg(atan2(tangent.y - centre.y, tangent.x - centre.x))})


static func _damage_shown(i: int, hp: float) -> bool:
	if hp >= 70:
		return false
	return not (captured_link_progress(i) != null and hp >= Game.G.trenches[i + 1].consol - 0.5)


static func damage_mask() -> String:
	var out := PackedStringArray()
	for i in Game.G.links.size():
		if i == Game.G.F:
			continue
		for site in damage_sites(i):
			var hp := route_hp(i, site.kind)
			if not _damage_shown(i, hp):
				continue
			var shape := "<ellipse rx=\"40\" ry=\"30\"/>" if hp < 30 else ("<ellipse cx=\"7\" cy=\"-9\" rx=\"26\" ry=\"24\"/>" if hp < 45 else "<ellipse cx=\"5\" cy=\"-16\" rx=\"20\" ry=\"11\"/>")
			out.append("<g transform=\"translate(%s %s) rotate(%s)\" fill=\"black\">%s</g>" % [n(site.x), n(site.y), n(site.angle), shape])
	return "".join(out)


static func _rubble(site: Dictionary, hp: float, index: int) -> String:
	var cut := hp < 30
	var bad := hp < 45
	var seed := 7001 + index * 139 + (29 if site.kind == "top" else 71)
	var random := FieldRandom.new(seed)
	var parts := PackedStringArray()
	var soil := "#5a4a3b"
	var edge := "#665440"
	if cut:
		parts.append(shell_hole_art(-17, -3, 23, 19, "mud", seed))
		parts.append(shell_hole_art(16, 4, 25, 20, "water", seed + 11))
		parts.append(shell_hole_art(0, -14, 17, 15, "dry", seed + 39))
		parts.append("<path d=\"M-31 1l10 -7 12 4 8 -6 13 7 19 -3-5 10-13 5-13-3-14 4-13-5Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"/>" % [soil, edge])
	elif bad:
		parts.append(shell_hole_art(7, -10, 24, 20, "water", seed))
		parts.append("<path d=\"M-21 -18L-5 -22 10 -13 22 -15 17 -3 4 2-10 -3-21 -7Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"/><path d=\"M-20 9L-10 6-3 9 6 6 20 10\" stroke=\"#241b14\" stroke-width=\"4\" fill=\"none\"/>" % [soil, edge])
	else:
		parts.append("<path d=\"M-23 -22L-13 -26-1 -20 9 -23 22 -15 13 -7 2 -9-9 -5-21 -12Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"2\"/><path d=\"M-12 -20L-5 -14 6 -17 14 -12\" stroke=\"#3d3127\" stroke-width=\"2\" fill=\"none\"/>" % [soil, edge])
	var amount := 11 if cut else (7 if bad else 4)
	for k in amount:
		var x := (random.next() - 0.5) * (67 if cut else 43)
		var y := (random.next() - 0.5) * (37 if cut else 24) - (0 if cut else 10)
		var rotation := random.next() * 140 - 70
		if k % 2 == 0:
			parts.append("<g transform=\"translate(%s %s) rotate(%s)\"><path d=\"M-8 -1L3 -1 7 0 2 1-7 1Z\" fill=\"#7a6447\" stroke=\"#33271c\" stroke-width=\".8\"/><path d=\"M-3 -1L0 0-3 1\" stroke=\"#b29b72\" stroke-width=\".6\"/></g>" % [f1(x), f1(y), f0(rotation)])
		else:
			parts.append("<g transform=\"translate(%s %s) rotate(%s)\"><path d=\"M-4 -2L0 -3 5 -1 3 2-2 2-5 0Z\" fill=\"#9d8762\" stroke=\"#3d3024\" stroke-width=\".8\"/><path d=\"M2 -1l3 -2m-3 2l3 1\" stroke=\"#e0cca0\" stroke-width=\".6\"/></g>" % [f1(x), f1(y), f0(rotation)])
	return "<g transform=\"translate(%s %s) rotate(%s)\">%s</g>" % [f1(site.x), f1(site.y), f1(site.angle), "".join(parts)]


static func damage_art() -> String:
	var out := PackedStringArray()
	for i in Game.G.links.size():
		if i == Game.G.F:
			continue
		for site in damage_sites(i):
			var hp := route_hp(i, site.kind)
			if _damage_shown(i, hp):
				out.append(_rubble(site, hp, i))
	return "".join(out)


## The trench-condition and damage-only masks (communicationConditionDefs).
static func condition_defs() -> String:
	var b := BOUNDS.grow(100)
	var box := "x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\"" % [n(b.position.x), n(b.position.y), n(b.size.x), n(b.size.y)]
	var white := "<rect %s fill=\"white\"/>" % box
	var damage := damage_mask()
	return "<mask id=\"trench-condition-mask\" maskUnits=\"userSpaceOnUse\" %s>%s%s%s</mask><mask id=\"communication-damage-only-mask\" maskUnits=\"userSpaceOnUse\" %s>%s%s</mask>" % [
		box, white, captured_link_mask(), damage, box, white, damage]


static func link_svg() -> String:
	return "<g mask=\"url(#communication-damage-only-mask)\">%s</g>%s%s" % [captured_link_art(), damage_art(), consolidation_art()]


# ---------- shell craters (shellCraterArt) ----------

static func crater_art(c: Dictionary) -> String:
	if c.has("art"):
		return c.art
	var seed: int = c.seed if c.has("seed") else (imul(jr(c.x), 277) ^ jr(c.y))
	var radius: float = c.radius if c.has("radius") else 12.0 + absi(seed) % 6
	var depth: float = c.depth if c.has("depth") else radius * 0.72
	var random := FieldRandom.new(seed ^ 0x51ed)
	var ejecta := PackedStringArray()
	if c.get("payload", "he") == "he":
		for i in 7:
			var angle := random.next() * PI * 2
			var d := 1.15 + random.next() * 0.35
			ejecta.append("<path d=\"M%d %dh%dl-1 2h-3Z\" fill=\"%s\" opacity=\".8\"/>" % [jr(c.x + cos(angle) * radius * d), jr(c.y + sin(angle) * depth * d), 2 + floori(random.next() * 3), "#665440" if i % 2 else "#3d3127"])
	var art := "<g>%s%s</g>" % ["".join(ejecta), shell_hole_art(c.x, c.y, radius, depth, c.get("kind", "mud"), seed)]
	c["art"] = art
	return art


static func craters(field: bool) -> String:
	var out := PackedStringArray()
	for c in Game.G.craters:
		if (c.x >= 364 and c.x <= 636) == field:
			out.append(crater_art(c))
	return "".join(out)


# ---------- barbed wire (organicWire and the wire sectors) ----------

static func organic_wire(x: float, ya: float, yb: float, strength: float, seed: int, skip: Callable) -> String:
	var R := FieldRandom.new(seed)
	var out := PackedStringArray()
	var posts: Array = []
	var ph := (seed % 97) / 9.0
	var wob := func(v: float) -> float: return 4 * sin(v / 53.0 + ph) + 2.2 * sin(v / 19.0 + ph * 2)
	var y := ya + R.next() * 10
	while y < yb:
		if not (skip.is_valid() and skip.call(y)):
			var side := 1.0 if posts.size() % 2 else -1.0
			posts.append({"x": x + wob.call(y) * 0.6 + side * (5 + R.next() * 3.5), "y": y, "lean": (R.next() - 0.5) * 50, "fall": R.next() < 0.07})
		y += 7 + R.next() * 8
	var steel := "#7e8785"
	var gap := -1
	for i in posts.size() - 1:
		var a: Dictionary = posts[i]
		var b: Dictionary = posts[i + 1]
		if b.y - a.y > 40 or (skip.is_valid() and skip.call((a.y + b.y) / 2.0)):
			continue
		if i > gap and i % 3 == 0:
			var r := FieldRandom.new(seed ^ imul(i + 1, 2654435761)).next()
			if r * 100 >= strength:
				gap = i + 1 + floori(r * 4)
		if i <= gap:
			if R.next() < 0.35:
				var s := -1.0 if R.next() < 0.5 else 1.0
				out.append("<path d=\"M%s %sq%s %s %s %s\" stroke=\"%s\" stroke-width=\".8\"/>" % [f1(a.x), f1(a.y), f1(s * 4), f1(3 + R.next() * 3), f1(s * (1 + R.next() * 3)), f1(6 + R.next() * 4), steel])
			continue
		var count := 2 if R.next() < 0.25 else 1
		for k in count:
			var o := (k - (count - 1) / 2.0) * 2.5
			var mx: float = (a.x + b.x) / 2 + o + (R.next() - 0.5) * 7
			var my: float = (a.y + b.y) / 2 + (R.next() - 0.5) * 5
			var ax: float = a.x + o
			var bx: float = b.x + o
			var d := "M%s %sQ%s %s %s %s" % [f1(ax), f1(a.y), f1(mx), f1(my), f1(bx), f1(b.y)]
			out.append("<path d=\"%s\" stroke=\"#15120e\" stroke-opacity=\".32\" stroke-width=\"1.6\" transform=\"translate(1 1.2)\"/><path d=\"%s\" stroke=\"%s\" stroke-width=\"%s\"/>" % [d, d, steel, f2(0.7 + R.next() * 0.4)])
			for q in 2:
				if R.next() < 0.55:
					var t := 0.15 + R.next() * 0.7
					var u := 1 - t
					var px := u * u * ax + 2 * u * t * mx + t * t * bx
					var py: float = u * u * a.y + 2 * u * t * my + t * t * b.y
					out.append("<path d=\"M%s %sl2.2 2.2m0 -2.2l-2.2 2.2\" stroke=\"#9aa29f\" stroke-width=\".6\"/>" % [f1(px - 1.1), f1(py - 1.1)])
		if R.next() < 0.18:
			var cx: float = (a.x + b.x) / 2 + (R.next() - 0.5) * 10
			var cy: float = (a.y + b.y) / 2 + (R.next() - 0.5) * 8
			var sc := f2(0.8 + R.next() * 0.7)
			out.append("<path d=\"M-4 0c2 -6 9 -4 7 1s-9 5 -8 0 7 -6 9 -1\" transform=\"translate(%s %s) scale(%s) rotate(%d)\" stroke=\"%s\" stroke-width=\".75\"/>" % [f1(cx), f1(cy), sc, jr(R.next() * 360), steel])
		if i + 2 < posts.size() and R.next() < 0.8 and posts[i + 2].y - a.y < 40:
			var c: Dictionary = posts[i + 2]
			out.append("<path d=\"M%s %sQ%s %s %s %s\" stroke=\"%s\" stroke-width=\".7\" stroke-opacity=\".85\"/>" % [f1(a.x + 3), f1(a.y), f1((a.x + c.x) / 2 - 6 + R.next() * 12), f1(b.y), f1(c.x - 3), f1(c.y), steel])
	for p in posts:
		if p.fall:
			var angle: float = p.lean * PI / 180 + 1.2
			out.append("<path d=\"M%s %sl%s %s\" stroke=\"#2c241b\" stroke-width=\"2.2\" stroke-linecap=\"round\"/>" % [f1(p.x), f1(p.y), f1(cos(angle) * 7), f1(sin(angle) * 7)])
		else:
			out.append("<g transform=\"translate(%s %s) rotate(%s)\"><rect x=\"-1.8\" y=\"-2.2\" width=\"3.6\" height=\"4.6\" rx=\".8\" fill=\"#2a2219\"/><rect x=\"-1.8\" y=\"-2.2\" width=\"3.6\" height=\"1.3\" rx=\".6\" fill=\"#5a4b3c\"/></g>" % [f1(p.x), f1(p.y), f0(p.lean)])
	return "<g fill=\"none\" shape-rendering=\"geometricPrecision\">%s</g>" % "".join(out)


static func wire_off(t: int) -> float:
	return 75.0 if (Game.owner(t) == 0 and t == 2) or (Game.owner(t) == 1 and t == 3) else 50.0


## The wire belts, in sections that shellfire and raids cut (mwWireSvgUncached).
static func wire_svg(bounds: Rect2) -> String:
	var G := Game.G
	var defs := PackedStringArray()
	var html := PackedStringArray()
	var sap := central_sap_built()
	var skip := func(y: float) -> bool: return sap and ((y > 438 and y < 490) or (y > 48 and y < 94))
	for t in 6:
		var T: Dictionary = G.trenches[t]
		var cx := Game.combat.wire_x(t)
		var xs := [cx - 20, cx + 20] if wire_off(t) == 75 else [cx]
		if T.wireSections.any(func(v): return v > 0):
			T.wireWasBuilt = true
		var sections: int = T.wireSections.size()
		for k in xs.size():
			var x: float = xs[k]
			var seed := (t + 1) * 40503 + (k + 3) * 9157 + jr(x * 13)
			var id := "mw-wire-art-%d-%d" % [t, k]
			var key := "wire-%d-%s-%s-%s" % [seed, n(bounds.position.y), n(bounds.size.y), sap]
			if not _cache.has(key):
				_cache[key] = organic_wire(x, bounds.position.y - 30, bounds.end.y + 30, 100, seed, skip)
			defs.append("<g id=\"%s\">%s</g>" % [id, _cache[key]])
			for s in sections:
				var strength: float = T.wireSections[s]
				var y0 := bounds.position.y - 30 if s == 0 else s * 26.0
				var y1 := bounds.end.y + 30 if s == sections - 1 else (s + 1) * 26.0
				var clip := "mw-wire-clip-%d-%d-%d" % [t, k, s]
				if strength > 12:
					defs.append("<clipPath id=\"%s\"><rect x=\"%s\" y=\"%s\" width=\"64\" height=\"%s\"/></clipPath>" % [clip, n(x - 32), n(y0), n(maxf(0.0, y1 - y0))])
					html.append("<use href=\"#%s\" clip-path=\"url(#%s)\" opacity=\"%s\"/>" % [id, clip, f2(0.45 + 0.55 * strength / 100.0)])
				elif T.get("wireWasBuilt", false):
					html.append("<g transform=\"translate(%s %s)\" opacity=\".7\"><path d=\"M-6 -7l4 5m5 3l4 6M-8 7l5 -2m4 -7l5 -3\" fill=\"none\" stroke=\"#272923\" stroke-width=\"1.4\"/><path d=\"M-6 1l4 -2 2 3 5 -3\" fill=\"none\" stroke=\"#79766b\" stroke-width=\".9\"/></g>" % [n(x), n(s * 26 + 12)])
	return "<g><defs>%s</defs>%s</g>" % ["".join(defs), "".join(html)]


# ---------- the whole ground ----------

## What the ground picture depends on: rebuild it when this changes.
static func ground_key() -> String:
	var G := Game.G
	var parts := [central_sap_built(), G.F, G.craters.size(), TrenchTerrain.built_front, TrenchProps.ladders.size()]
	for T in G.trenches:
		parts.append("%d/%d/%d/%d/%d/%s" % [T.upgrade, int(T.dugout), floori(T.get("water", 0.0) / 5.0), floori(T.consol), int(T.get("captured", false)),
			",".join(T.wireSections.map(func(v): return str(floori(v))))])
	for i in G.links.size():
		parts.append("%d:%d" % [floori(route_hp(i, "top")), floori(route_hp(i, "bottom"))])
	for t in 6:
		for gun in Game.combat.guns(t):
			parts.append("%d%d%d" % [gun.index, int(gun.mgDestroyed), int(gun.get("mgObserved", false))])
	parts.append(Game.stock_line(0))
	parts.append(Game.stock_line(1))
	for t in [0, 1]:
		parts.append(Game.owner(t))
	return str(parts)


# ---------- raised objects (battlefield-camera.js, rearAssets) ----------
# The original draws these flat on the tilted ground and fakes their height:
# a point raised by h is moved by cameraUnproject(0, -h), which this port's
# camera, with the same yaw and elevation, shows exactly as the original does.

const CAM_YAW := -10.0 * PI / 180.0
const CAM_PITCH := 0.7880108


static func camera_unproject(x: float, y: float) -> Vector2:
	return Vector2(cos(CAM_YAW) * x + sin(CAM_YAW) * y / CAM_PITCH, -sin(CAM_YAW) * x + cos(CAM_YAW) * y / CAM_PITCH)


## Keeps an upright sprite's reference pixel fixed on the ground (uprightAt).
static func upright_at(x := 0.0, y := 0.0) -> String:
	var c := cos(CAM_YAW)
	var s := sin(CAM_YAW)
	return " translate(%s %s) matrix(%s %s %s %s 0 0) translate(%s %s)" % [n(x), n(y), str(c), str(-s), str(s / CAM_PITCH), str(c / CAM_PITCH), n(-x), n(-y)]


static func camera_face(points: Array, fill: String, stroke := "#302a20") -> String:
	var coordinates := PackedStringArray()
	for p in points:
		var rise := camera_unproject(0, -(p[2] if p.size() > 2 else 0.0))
		coordinates.append("%s,%s" % [f2(p[0] + rise.x), f2(p[1] + rise.y)])
	return "<polygon points=\"%s\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.25\" stroke-linejoin=\"round\"/>" % [" ".join(coordinates), fill, stroke]


static func angled_tent_art(medical: bool) -> String:
	var w := 32.0
	var d := 19.0
	var h := 30.0
	var left := [-w, -d]
	var right := [w, -d]
	var near_right := [w, d]
	var near_left := [-w, d]
	var ridge := [0.0, -d, h]
	var gable := [0.0, d, h]
	var cloth := ["#a69b7c", "#91866a", "#85795e"] if medical else ["#928565", "#726b52", "#665d46"]
	var roof := camera_face([left, ridge, gable, near_left], cloth[0]) + camera_face([ridge, right, near_right, gable], cloth[1]) + camera_face([near_left, gable, near_right], cloth[2])
	var entrance := camera_face([[-8.0, d], [0.0, d, 17.0], [8.0, d]], "#302b24")
	var ties := ""
	var raised := camera_unproject(0, -h / 2)
	for side in [-1, 1]:
		for end in [-1, 1]:
			ties += "<path d=\"M%s %sL%s %s\" stroke=\"#ad9c78\" fill=\"none\"/>" % [str(side * w / 2 + raised.x), str(end * d + raised.y), n(side * (w + 9)), n(end * (d + 6))]
	var mark := func(x1: float, x2: float, y1: float, y2: float, colour: String) -> String:
		var pts := []
		for q in [[x1, y1], [x2, y1], [x2, y2], [x1, y2]]:
			pts.append([q[0], q[1], h * (1 - q[0] / w) + 0.3])
		return camera_face(pts, colour, colour)
	var emblem := ""
	if medical:
		emblem = mark.call(7, 23, -9, 9, "#ded4b5") + mark.call(13, 17, -7, 7, "#994c3c") + mark.call(9, 21, -2, 2, "#994c3c")
	return "<ellipse cx=\"4\" cy=\"5\" rx=\"43\" ry=\"24\" fill=\"#211c16\" opacity=\".38\"/>%s%s%s%s" % [ties, roof, entrance, emblem]


static func angled_crate_art() -> String:
	var a := [-9.0, -6.0, 9.0]
	var b := [9.0, -6.0, 9.0]
	var c := [9.0, 7.0, 9.0]
	var d := [-9.0, 7.0, 9.0]
	return camera_face([[-9.0, -6.0], a, d, [-9.0, 7.0]], "#765331") + camera_face([[-9.0, 7.0], d, c, [9.0, 7.0]], "#9a683b") + camera_face([a, b, c, d], "#ba8951") + camera_face([[-8.0, 7.0, 1.0], [-8.0, 7.0, 3.0], [8.0, 7.0, 9.0], [8.0, 7.0, 7.0]], "#c3955d")


static func field_gun_art(x: float, y: float) -> String:
	return "<g transform=\"translate(%s %s)%s\" shape-rendering=\"crispEdges\">" % [n(x), n(y), upright_at(51, -6)] + \
		"<path d=\"M-32 16H25L32 20 23 24H-32Z\" fill=\"#211d18\" opacity=\".64\"/>" + \
		"<path d=\"M-30 15L-13 1H12L16 6-24 18H-32Z\" fill=\"#4b4938\" stroke=\"#201f1a\" stroke-width=\"2.8\"/>" + \
		"<path d=\"M-27 14L-10 3H7\" fill=\"none\" stroke=\"#8a7a55\" stroke-width=\"2\"/>" + \
		"<path d=\"M-7 0V-15H-1V-18H16V-14H20V4H14V7H-2V3Z\" fill=\"#63583e\" stroke=\"#201f1a\" stroke-width=\"2.8\"/>" + \
		"<path d=\"M-4 -14H15V-9H-4Z\" fill=\"#8a7a55\"/><path d=\"M16 -12V3\" stroke=\"#4b4938\" stroke-width=\"2\"/>" + \
		"<path d=\"M8 -11H44V-9H51V-3H44V-1H8Z\" fill=\"#676047\" stroke=\"#211f1a\" stroke-width=\"2.8\"/>" + \
		"<path d=\"M10 -10H45V-8H10Z\" fill=\"#948568\"/><path d=\"M12 -4H46V-2H12Z\" fill=\"#403b2d\"/>" + \
		"<path d=\"M46 -10H51V-2H46Z\" fill=\"#7a6a4c\"/><path d=\"M49 -8H52V-4H49Z\" fill=\"#1b1b17\"/>" + \
		"<path d=\"M-4 -5H8V3H-4Z\" fill=\"#303027\"/><path d=\"M-1 -5H7\" stroke=\"#766849\"/>" + \
		"<path d=\"M-11 0H1V3H5V7H8V17H5V22H1V25H-11V22H-15V17H-18V7H-15V3H-11Z\" fill=\"#262720\" stroke=\"#1b1b17\" stroke-width=\"2.8\"/>" + \
		"<path d=\"M-10 3H0V6H4V18H0V21H-10V18H-14V6H-10Z\" fill=\"#8a7a55\"/>" + \
		"<path d=\"M-9 6H-1V9H2V15H-1V18H-9V15H-12V9H-9Z\" fill=\"#403b2d\"/>" + \
		"<path d=\"M-5 6V18M-11 12H1M-9 8L-1 16M-1 8L-9 16\" stroke=\"#9f8b5b\" stroke-width=\"1.5\"/>" + \
		"<rect x=\"-7\" y=\"10\" width=\"4\" height=\"4\" fill=\"#a18a5a\" stroke=\"#403b2d\"/></g>"


## The officers' tent, the gun position and the hospital tent (rearAssets).
## The field guns themselves, crews and labels are RearArea's.
static func rear_art() -> String:
	return "".join([
		"<g transform=\"translate(-82 95)\">", angled_tent_art(false), "</g>",
		"<g transform=\"translate(-88 260)\"><ellipse cx=\"4\" cy=\"13\" rx=\"53\" ry=\"31\" fill=\"#211d18\" opacity=\".42\"/>",
		"<rect x=\"-47\" y=\"24\" width=\"13\" height=\"11\" fill=\"#5d4a32\" stroke=\"#25231c\" stroke-width=\"2\"/><path d=\"M-44 27H-37M-44 31H-37\" stroke=\"#98754d\"/><path d=\"M42 -12h8v-6h-8z M43 -16h6\" fill=\"#4e5149\" stroke=\"#2d322f\"/></g>",
		"<g transform=\"translate(-82 425)\">", angled_tent_art(true), "</g>",
		# The two field guns, painted as the tents are (fieldGunArt).
		field_gun_painted(FIELD_GUNS[0]), field_gun_painted(FIELD_GUNS[1]),
	])


## Destroyed machine-gun emplacements we know of (mwGunWreck).
static func gun_wrecks() -> String:
	var out := PackedStringArray()
	for t in 6:
		for gun in Game.combat.guns(t):
			if not gun.mgDestroyed or not (Game.owner(t) == 0 or gun.get("mgObserved", false)):
				continue
			var p: Dictionary = Game.combat.gun_position(t, gun.index)
			out.append("<g transform=\"translate(%s %s)\"><ellipse rx=\"19\" ry=\"9\" fill=\"#27251f\"/><path d=\"M-14 5L-4 -7 8 3M-7 5L8 -6 17 -3M1 2L5 11M-10 3L-16 -6\" stroke=\"#211f1b\" stroke-width=\"4\"/><path d=\"M-11 2L-4 -4M4 0L13 -4\" stroke=\"#777266\" stroke-width=\"1.5\"/></g>" % [f2(p.x), f2(p.y)])
	return "".join(out)


## Rifle-ammunition crates in the held support trenches (rifleStockCrates).
static func rifle_crates() -> String:
	var out := PackedStringArray()
	for t in [0, 1]:
		if Game.owner(t) != 0 or t >= Game.G.F:
			continue
		for c in Game.rifle_crate_positions(t):
			out.append("<g transform=\"translate(%s %s) scale(.75)\" shape-rendering=\"crispEdges\">%s</g>" % [n(c.x), n(c.y), angled_crate_art()])
	return "".join(out)


## The battlefield-ground group of the original's map, plus the wire, as one
## SVG document covering REGION at `scale` pixels per map unit. Without
## `with_earth` the bare earth stays transparent, for the earth tile beneath.
static func ground_document(scale := 1.0, with_earth := false) -> String:
	var R := REGION
	var b := BOUNDS
	var sap := central_sap_built()
	var a := trench_art(sap)
	var box := "x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\"" % [n(R.position.x), n(R.position.y), n(R.size.x), n(R.size.y)]
	return "".join([
		"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s %s %s %s\" width=\"%d\" height=\"%d\">" % [n(R.position.x), n(R.position.y), n(R.size.x), n(R.size.y), ceili(R.size.x * scale), ceili(R.size.y * scale)],
		"<defs>", "<g id=\"ground-detail-tile\">", ground_texture(), "</g>", field_art(), TB_DEF, condition_defs(), a.defs, "</defs>",
		"<rect %s fill=\"#493c32\"/>" % box if with_earth else "",
		ground_texture_uses(R),
		field_scars(R),
		craters(true),
		"<g mask=\"url(#trench-condition-mask)\"><g>", a.body, "</g></g>",
		trench_upgrade_art(), mg_emplacements(), water_svg(), link_svg(), rifle_crate_alcoves(), craters(false),
		works_art(),
		landscape_art(),
		wire_svg(b),
		rear_art(), gun_wrecks(),
		"</svg>",
	])


# ---------- trees, bushes and grass (Landscape) ----------

## Bark, leaves and splintered wood in the ground art's own muted colours,
## outlined like the tents, drawn flat and upright to the camera.
const BARK := ["#4e4436", "#433a2e", "#56493a"]
const BARK_LIT := "#6f604a"
const BARK_DARK := "#2f2920"
const WOOD := "#a6946f"
const WOOD_DARK := "#7d6c50"
const LEAF := [["#3d4729", "#4f5933", "#66703f"], ["#434a2b", "#565d35", "#6d7442"], ["#3a4328", "#4b5631", "#616b3c"]]
const LINE := "#28231b"
const GRASS := ["#6c6d40", "#7c7a48", "#5c5e38"]
const GRASS_DEAD := ["#7d6c4a", "#8b7a55", "#6a5c40"]


## A map point `up` units above (x, y) in a figure drawn upright there.
static func upright_point(x: float, y: float, up: float) -> Vector2:
	return Vector2(x - up * sin(CAM_YAW) / CAM_PITCH, y - up * cos(CAM_YAW) / CAM_PITCH)


static func _poly(points: Array, fill: String, line := LINE, width := 1.7) -> String:
	var coordinates := PackedStringArray()
	for p in points:
		coordinates.append("%d,%d" % [roundi(p.x), roundi(p.y)])
	var edge := "" if line == "" else " stroke=\"%s\" stroke-width=\"%s\" stroke-linejoin=\"miter\"" % [line, str(width)]
	return "<polygon points=\"%s\" fill=\"%s\"%s/>" % [" ".join(coordinates), fill, edge]


## A ragged round clump of leaves, centre c, radius r.
static func _clump(c: Vector2, r: float, fill: String, random: RandomNumberGenerator, line := LINE) -> String:
	var pts := []
	var sides := 9
	for i in sides:
		var a := i * TAU / sides + random.randf() * 0.3
		var k := 0.78 + random.randf() * 0.3
		pts.append(c + Vector2(cos(a) * r * k, sin(a) * r * 0.86 * k))
	return _poly(pts, fill, line)


## A tapering limb from `a` up to `b`, wide at the bottom.
static func _limb(a: Vector2, b: Vector2, w0: float, w1: float, fill: String) -> String:
	var d := (b - a).normalized()
	var side := Vector2(-d.y, d.x)
	return _poly([a - side * w0, b - side * w1, b + side * w1, a + side * w0], fill)


## A splintered top: pale jagged teeth across the break.
static func _break(top: Vector2, half: float, random: RandomNumberGenerator) -> String:
	var pts := [top + Vector2(-half, 2)]
	var teeth := 3 + random.randi() % 3
	for i in teeth + 1:
		var x := -half + 2.0 * half * i / teeth
		pts.append(top + Vector2(x, -random.randf_range(2.0, 7.0) if i % 2 == 0 else -random.randf_range(0.0, 2.0)))
	pts.append(top + Vector2(half, 2))
	return _poly(pts, WOOD)


## A trunk with a lit and a shaded side, from the ground up `h`, leaning.
static func _trunk(h: float, w: float, lean: float, top_w: float, random: RandomNumberGenerator) -> Dictionary:
	var top := Vector2(lean * h, -h)
	var bark: String = BARK[random.randi() % BARK.size()]
	var art := _poly([Vector2(-w, 1), top + Vector2(-top_w, 0), top + Vector2(top_w, 0), Vector2(w, 1)], bark)
	# The sun's side, and the bark's grain.
	art += _poly([Vector2(-w + 1.2, 0), top + Vector2(-top_w + 1.0, 1), top + Vector2(-top_w * 0.2, 1), Vector2(-w * 0.2, 0)], BARK_LIT, "")
	art += _poly([Vector2(w * 0.45, 0), top + Vector2(top_w * 0.45, 1), top + Vector2(top_w - 0.8, 1), Vector2(w - 1.0, 0)], BARK_DARK, "")
	for i in 2 + random.randi() % 3:
		var f := random.randf_range(0.15, 0.85)
		var p := Vector2(lean * h * f, -h * f)
		art += "<path d=\"M%d %dv%d\" stroke=\"%s\" stroke-width=\"1\"/>" % [roundi(p.x + random.randf_range(0.0, w * 0.6)), roundi(p.y), roundi(random.randf_range(3, 7)), BARK_DARK]
	return {"art": art, "top": top}


## One tree as drawn in its own frame (feet at 0, 0; up is -y), and the
## height of its top for a perching crow.
static func tree_art(t: Dictionary) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = int(t.seed)
	var h: float = t.h
	var lean: float = t.lean
	var art := ""
	var top := 0.0
	match str(t.kind):
		"snag":
			var w := random.randf_range(4.2, 6.0)
			var trunk := _trunk(h, w, lean * 0.5, w * 0.62, random)
			art += "<ellipse cx=\"5\" cy=\"2\" rx=\"%d\" ry=\"%d\" fill=\"#211c16\" opacity=\".34\"/>" % [roundi(w * 2.6), roundi(w * 1.1)]
			# Stubs of branches torn off, before the trunk so it covers their roots.
			var stubs := ""
			for i in random.randi_range(2, 4):
				var f := random.randf_range(0.4, 0.88)
				var at := Vector2(lean * 0.5 * h * f, -h * f)
				var side := -1.0 if random.randf() < 0.5 else 1.0
				var tip := at + Vector2(side * random.randf_range(6, 12), -random.randf_range(3, 9))
				stubs += _limb(at, tip, 2.4, 1.0, BARK[1]) + _poly([tip + Vector2(-1, 0), tip + Vector2(side * 2, -1), tip + Vector2(0, 1.5)], WOOD)
			art += trunk.art + stubs + _break(trunk.top, w * 0.62, random)
			top = h
		"stump":
			var w := random.randf_range(4.5, 6.5)
			art += "<ellipse cx=\"4\" cy=\"2\" rx=\"%d\" ry=\"%d\" fill=\"#211c16\" opacity=\".34\"/>" % [roundi(w * 2.0), roundi(w * 0.9)]
			var trunk := _trunk(h, w, lean * 0.2, w * 0.86, random)
			art += trunk.art + _break(trunk.top, w * 0.86, random)
			# A root or two splayed on the ground.
			for side in [-1.0, 1.0]:
				art += _limb(Vector2(side * w * 0.6, -1), Vector2(side * (w + 4), 1), 1.6, 0.6, BARK[0])
			top = h
		"tree":
			var w := random.randf_range(3.8, 5.0)
			var leaves: Array = LEAF[random.randi() % LEAF.size()]
			var crown := h * random.randf_range(0.34, 0.4)
			art += "<ellipse cx=\"6\" cy=\"2\" rx=\"%d\" ry=\"%d\" fill=\"#211c16\" opacity=\".34\"/>" % [roundi(crown * 1.2), roundi(crown * 0.5)]
			var trunk := _trunk(h * 0.62, w, lean * 0.15, w * 0.55, random)
			art += trunk.art
			var c: Vector2 = trunk.top + Vector2(0, -crown * 0.35)
			# Dark underside first, then the body, then the lit tops, upper left.
			var blobs := []
			for i in random.randi_range(5, 7):
				var a := random.randf() * TAU
				blobs.append({"c": c + Vector2(cos(a) * crown * 0.55, sin(a) * crown * 0.4), "r": crown * random.randf_range(0.42, 0.6)})
			for b in blobs:
				art += _clump(b.c + Vector2(1, 2), b.r, leaves[0], random)
			for b in blobs:
				art += _clump(b.c, b.r * 0.86, leaves[1], random, "")
			for b in blobs:
				if b.c.y < c.y + crown * 0.1:
					art += _clump(b.c + Vector2(-b.r * 0.25, -b.r * 0.3), b.r * 0.42, leaves[2], random, "")
			top = h * 0.62 + crown * 0.9
		"bush":
			var size: float = h
			var leaves: Array = LEAF[random.randi() % LEAF.size()]
			art += "<ellipse cx=\"3\" cy=\"1\" rx=\"%d\" ry=\"%d\" fill=\"#211c16\" opacity=\".3\"/>" % [roundi(size * 1.2), roundi(size * 0.45)]
			var blobs := []
			for i in random.randi_range(2, 4):
				blobs.append({"c": Vector2(random.randf_range(-size * 0.6, size * 0.6), -size * random.randf_range(0.35, 0.6)), "r": size * random.randf_range(0.45, 0.62)})
			for b in blobs:
				art += _clump(b.c + Vector2(0, 1), b.r, leaves[0], random)
			for b in blobs:
				art += _clump(b.c, b.r * 0.82, leaves[1], random, "")
				art += _clump(b.c + Vector2(-b.r * 0.25, -b.r * 0.3), b.r * 0.38, leaves[2], random, "")
			top = size
	return {"art": art, "top": top}


## A fallen trunk lies flat on the ground, so it is drawn in map space.
static func log_art(t: Dictionary) -> String:
	var random := RandomNumberGenerator.new()
	random.seed = int(t.seed)
	var length := random.randf_range(26, 40)
	var r := random.randf_range(2.4, 3.4)
	var a := random.randf() * PI
	var d := Vector2(cos(a), sin(a) * CAM_PITCH)
	var side := Vector2(-d.y, d.x).normalized()
	var p := Vector2(t.x, t.y)
	var e0 := p - d * length * 0.5
	var e1 := p + d * length * 0.5
	var art := _poly([e0 + side * (r + 2) + Vector2(3, 2), e1 + side * (r + 2) + Vector2(3, 2), e1 - side * r + Vector2(3, 2), e0 - side * r + Vector2(3, 2)], "#211c16", "")
	art = art.replace("/>", " opacity=\".34\"/>")
	art += _poly([e0 + side * r, e1 + side * r, e1 - side * r, e0 - side * r], BARK[random.randi() % BARK.size()])
	art += _poly([e0 - side * r * 0.7, e1 - side * r * 0.7, e1 - side * r * 0.1, e0 - side * r * 0.1], BARK_LIT, "")
	# The sawn or splintered ends.
	art += "<ellipse cx=\"%d\" cy=\"%d\" rx=\"%s\" ry=\"%s\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.2\"/>" % [roundi(e1.x), roundi(e1.y), str(r * 0.8), str(r), WOOD, LINE]
	art += "<ellipse cx=\"%d\" cy=\"%d\" rx=\"%s\" ry=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"0.8\"/>" % [roundi(e1.x), roundi(e1.y), str(r * 0.4), str(r * 0.5), WOOD_DARK]
	return art


## Tufts of grass: thick in our rear, a few dead ones near the lines (the
## same places the 3D tufts stood).
static func grass_art() -> String:
	var random := RandomNumberGenerator.new()
	random.seed = 1916
	var out := PackedStringArray()
	for pass_ in 2:
		var rear := pass_ == 0
		var count := 620 if rear else 170
		var made := 0
		var tries := 0
		while made < count and tries < count * 6:
			tries += 1
			var p: Vector2
			if rear:
				p = Vector2(random.randf_range(-480, 40), random.randf_range(-300, 820))
				if p.distance_to(Vector2(-82, 95)) < 44 or p.distance_to(Vector2(-82, 425)) < 44 or p.distance_to(Vector2(-88, 260)) < 54:
					continue
			else:
				p = Vector2(random.randf_range(40, 960), random.randf_range(-220, 740))
				if p.x > Config.XS[2] + 30 and p.x < Config.XS[3] - 30 and random.randf() < 0.75:
					continue
			if Landscape._near_works(p, 16.0):
				continue
			made += 1
			var palette: Array = GRASS if rear else GRASS_DEAD
			var colour: String = palette[random.randi() % palette.size()]
			var tall := random.randf_range(3.0, 6.0)
			var blades := ""
			for b in 3 + random.randi() % 3:
				var x := random.randf_range(-3.0, 3.0)
				blades += "M%d %dl%d -%d" % [roundi(p.x + x), roundi(p.y), roundi(x * 0.6 + random.randf_range(-1, 1)), roundi(tall * random.randf_range(0.6, 1.0))]
			out.append("<path d=\"%s\" stroke=\"%s\" stroke-width=\"1.3\" fill=\"none\"/>" % [blades, colour])
	return "".join(out)


## The camp's tents and guns: no tree crown may hang over them.
const CAMP := [Vector2(-82, 95), Vector2(-88, 260), Vector2(-82, 425)]


## False for a tree whose crown, standing to the camera, would cover the camp.
static func tree_shown(t: Dictionary) -> bool:
	if t.kind != "tree":
		return true
	var top := upright_point(t.x, t.y, float(t.h) * 0.75)
	return not CAMP.any(func(c): return top.distance_to(c) < 75.0 or Vector2(t.x, t.y).distance_to(c) < 75.0)


## Every tree, stump, log and bush, back to front, standing to the camera.
static func landscape_art() -> String:
	if Game.landscape == null:
		return ""
	var trees: Array = Game.landscape.trees().duplicate()
	trees.sort_custom(func(a, b): return a.y < b.y)
	var out := PackedStringArray([grass_art()])
	for t in trees:
		if t.kind == "log":
			out.append(log_art(t))
	for t in trees:
		if t.kind == "log" or not tree_shown(t):
			continue
		var drawn: Dictionary = tree_art(t)
		out.append("<g transform=\"translate(%s %s)%s\" shape-rendering=\"crispEdges\">%s</g>" % [n(t.x), n(t.y), upright_at(0, 0), drawn.art])
	return "".join(out)


# ---------- trench works, painted (TrenchProps' models, flat) ----------

const BAG_TONES := ["#8a7656", "#7d6a4c", "#94805e", "#76643f"]
const BAG_EDGE := "#4d3c2d"
const TIMBER := ["#8a6744", "#7a5a3a", "#9c7a55"]
const TIMBER_EDGE := "#3a2a1a"


static func _deg(v: Vector2) -> int:
	return roundi(rad_to_deg(atan2(v.y, v.x)))


## One sandbag lying along `dir`, as the parapet bags are drawn: a rounded
## pillow, light along its top seam and dark along its foot.
static func _sandbag(p: Vector2, dir: Vector2, random: RandomNumberGenerator, w := 9.0, h := 5.4) -> String:
	var tone: String = BAG_TONES[random.randi() % BAG_TONES.size()]
	var turn := _deg(dir) + random.randi_range(-7, 7)
	return "<g transform=\"translate(%s %s) rotate(%d)\"><rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"1.8\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1\"/><path d=\"M%s %sH%s\" stroke=\"#ad9670\" stroke-width=\".9\"/><path d=\"M%s %sH%s\" stroke=\"#5e4b34\" stroke-width=\".9\"/></g>" % [
		f1(p.x), f1(p.y), turn, f1(-w / 2), f1(-h / 2), f1(w), f1(h), tone, BAG_EDGE,
		f1(-w / 2 + 1.6), f1(-h / 2 + 1.3), f1(w / 2 - 2.2), f1(-w / 2 + 1.6), f1(h / 2 - 1.1), f1(w / 2 - 1.6)]


static func _near_rows(y: float, rows: Array, gap: float) -> bool:
	return rows.any(func(r): return absf(y - r) < gap)


## A parapet of bags along the enemy-side crest: two bags deep, and a
## staggered course raised over them toward the camera.
static func _parapet_art(t: int, random: RandomNumberGenerator) -> String:
	var out := PackedStringArray()
	var rise := camera_unproject(0, -2.6)
	var y := 4.0
	var row := 0
	while y < 516.0:
		if TrenchTerrain.is_open(y) or _near_rows(y, Combat.GUN_POSITIONS, 24.0) or _near_rows(y, Combat.LADDER_ROWS, 7.0):
			y += 9.0
			row += 1
			continue
		var crest := TrenchProps._crest(t, y)
		var line: Dictionary = TrenchTerrain.across(t, y, crest)
		var along := Vector2(sin(line.angle), cos(line.angle))
		# On the level ground just beyond the crest, where the bags lie true.
		out.append(_sandbag(TrenchTerrain.across(t, y, crest + 8.0).p, along, random))
		out.append(_sandbag(TrenchTerrain.across(t, y, crest + 3.0).p, along, random))
		if not TrenchTerrain.is_open(y + 4.5) and row % 2 == 0:
			out.append(_sandbag(TrenchTerrain.across(t, y + 4.5, crest + 5.5).p + rise, along, random))
		y += 9.0
		row += 1
	return "".join(out)


## Planked rear wall: boards from the wall's foot to its top, a post each bay.
static func _revetment_art(t: int, random: RandomNumberGenerator) -> String:
	var out := PackedStringArray()
	var keep := []
	if Game.G.trenches[t].dugout:
		keep.append(333.0)
	for c in Game.rifle_crate_positions(t):
		keep.append(c.y)
	var y := 4.0
	var board := 7.0
	while y < 516.0:
		if TrenchTerrain.is_open(y) or _near_rows(y + board * 0.5, keep, 15.0):
			y += board
			continue
		var wall := TrenchProps._wall(t, y, -1.0)
		var a: Vector2 = TrenchTerrain.across(t, y, -wall.x).p
		var b: Vector2 = TrenchTerrain.across(t, y + board, -wall.x).p
		var c: Vector2 = TrenchTerrain.across(t, y + board, -wall.y).p
		var d: Vector2 = TrenchTerrain.across(t, y, -wall.y).p
		out.append(_poly([a, b, c, d], TIMBER[random.randi() % TIMBER.size()], TIMBER_EDGE, 0.9))
		for k in range(1, 4):
			var f := k / 4.0
			out.append("<path d=\"M%s %sL%s %s\" stroke=\"#4a3622\" stroke-width=\".8\"/>" % [f1(a.lerp(d, f).x), f1(a.lerp(d, f).y), f1(b.lerp(c, f).x), f1(b.lerp(c, f).y)])
		out.append("<path d=\"M%s %sL%s %s\" stroke=\"#2f2116\" stroke-width=\"2.2\"/>" % [f1(a.x), f1(a.y), f1(d.x), f1(d.y)])
		y += board
	return "".join(out)


## Duckboards down the trench floor: slats across two dark runners.
static func _landing_art(t: int) -> String:
	var slats := PackedStringArray()
	var runners := PackedStringArray()
	var y := 3.0
	while y < 517.0:
		if TrenchTerrain.is_open(y):
			y += 2.6
			continue
		var a: Vector2 = TrenchTerrain.across(t, y, -3.6).p
		var b: Vector2 = TrenchTerrain.across(t, y, 3.6).p
		slats.append("M%s %sL%s %s" % [f1(a.x), f1(a.y), f1(b.x), f1(b.y)])
		if not TrenchTerrain.is_open(y + 2.6):
			for o in [-2.4, 2.4]:
				var p: Vector2 = TrenchTerrain.across(t, y, o).p
				var q: Vector2 = TrenchTerrain.across(t, y + 2.6, o).p
				runners.append("M%s %sL%s %s" % [f1(p.x), f1(p.y), f1(q.x), f1(q.y)])
		y += 2.6
	return "<path d=\"%s\" stroke=\"#3a2c1d\" stroke-width=\"1.6\"/><path d=\"%s\" stroke=\"#a6865c\" stroke-width=\"1.6\" stroke-linecap=\"butt\"/>" % [" ".join(runners), " ".join(slats)]


## A scaling ladder against the fire step wall, foot to crest (TrenchProps.ladders).
static func _ladder_art(l: Dictionary) -> String:
	var foot: Vector2 = l.foot
	var head: Vector2 = l.head
	var up := (head - foot).normalized()
	var side := Vector2(-up.y, up.x) * 4.0
	var rails := "M%s %sL%s %sM%s %sL%s %s" % [f1((foot - side).x), f1((foot - side).y), f1((head - side).x), f1((head - side).y),
		f1((foot + side).x), f1((foot + side).y), f1((head + side).x), f1((head + side).y)]
	var rungs := PackedStringArray()
	for k in 7:
		var p := foot.lerp(head, (k + 0.6) / 7.6)
		rungs.append("M%s %sL%s %s" % [f1((p - side).x), f1((p - side).y), f1((p + side).x), f1((p + side).y)])
	var all := " ".join(rungs)
	return "<path d=\"%s\" stroke=\"%s\" stroke-width=\"2.6\"/><path d=\"%s\" stroke=\"%s\" stroke-width=\"3.2\"/><path d=\"%s\" stroke=\"#b8935f\" stroke-width=\"1.3\"/><path d=\"%s\" stroke=\"#9c7b50\" stroke-width=\"1.7\"/>" % [
		all, TIMBER_EDGE, rails, TIMBER_EDGE, all, rails]


## The horseshoe of bags round a machine gun, open toward its own trench:
## a lower course and an upper one raised toward the camera.
static func _nest_art(t: int, index: int, random: RandomNumberGenerator) -> String:
	var out := PackedStringArray()
	var foot := MachineGuns.stand_point(t, index)
	var y := MachineGuns.operator_y(index)
	var line: Dictionary = TrenchTerrain.across(t, y, 0.0)
	var outward: Vector2 = (TrenchTerrain.across(t, y, 1.0).p - line.p).normalized()
	var centre := foot + outward * 5.0
	for course in 2:
		var count := 9 - course
		var spread := deg_to_rad(220.0 - course * 26.0)
		var radius := 13.0 - course * 0.8
		var rise := camera_unproject(0, -2.8 * course)
		for i in count:
			var a := -spread / 2.0 + spread * i / (count - 1)
			var out_dir := outward.rotated(a)
			out.append(_sandbag(centre + out_dir * radius + rise, Vector2(-out_dir.y, out_dir.x), random, 8.0, 5.0))
	return "".join(out)


## Everything built in and along the trenches, drawn flat: parapets, plank
## walls and duckboards by upgrade level, the machine-gun nests and the
## ladders, then the rifle crates in their alcoves.
static func works_art() -> String:
	if TrenchTerrain.heights.is_empty():
		return ""
	var random := RandomNumberGenerator.new()
	random.seed = 0x5a4d
	var out := PackedStringArray()
	for t in Config.XS.size():
		var level: int = Game.G.trenches[t].upgrade
		if level >= 3:
			out.append(_landing_art(t))
		if level >= 2:
			out.append(_revetment_art(t, random))
		if level >= 1:
			out.append(_parapet_art(t, random))
	for key in TrenchProps.ladders:
		out.append(_ladder_art(TrenchProps.ladders[key]))
	for t in Config.XS.size():
		for gun in Game.combat.guns(t):
			out.append(_nest_art(t, gun.index, random))
	for t in [0, 1]:
		if Game.owner(t) != 0 or t >= Game.G.F:
			continue
		for c in Game.rifle_crate_positions(t):
			out.append("<g transform=\"translate(%s %s) scale(1.05)\" shape-rendering=\"crispEdges\">%s</g>" % [n(c.x + 2.5), n(c.y), angled_crate_art()])
	return "".join(out)


# ---------- the field gun, painted from the model's shape ----------

const GUN_INK := "#201f1a"
## The guns' places in the battery (as the models stood).
const FIELD_GUNS := [Vector2(-103, 243), Vector2(-93, 280)]


## A point of the gun (x forward toward the enemy, y across, h up, map
## units from its axle on the ground) as painted on the map.
static func _gun_pt(p: Vector2, x: float, y: float, h: float) -> Vector2:
	return p + Vector2(x, y) + camera_unproject(0, -h)


static func _gun_poly(points: Array, fill: String, edge := GUN_INK, width := 1.3) -> String:
	var coordinates := PackedStringArray()
	for q in points:
		coordinates.append("%s,%s" % [f2(q.x), f2(q.y)])
	var stroke := "" if edge == "" else " stroke=\"%s\" stroke-width=\"%s\" stroke-linejoin=\"round\"" % [edge, str(width)]
	return "<polygon points=\"%s\" fill=\"%s\"%s/>" % [" ".join(coordinates), fill, stroke]


## A disc standing upright across the gun (a wheel face), centre (x, y, h).
static func _gun_disc(p: Vector2, x: float, y: float, h: float, r: float) -> Array:
	var out := []
	for i in 28:
		var a := i * TAU / 28.0
		out.append(_gun_pt(p, x + cos(a) * r, y, h + sin(a) * r))
	return out


## A spoked wheel: dark tyre, light felloe, dark ground, six spokes, a hub.
static func _gun_wheel(p: Vector2, y: float) -> String:
	var h := 10.5
	var art := _gun_poly(_gun_disc(p, 0, y, h, 10.5), "#2e2c24")
	art += _gun_poly(_gun_disc(p, 0, y, h, 8.9), "#9a875c", "")
	art += _gun_poly(_gun_disc(p, 0, y, h, 7.2), "#4a4434", "")
	var spokes := PackedStringArray()
	for k in 6:
		var a := k * PI / 6.0 + 0.2
		var q0 := _gun_pt(p, cos(a) * 7.4, y, h + sin(a) * 7.4)
		var q1 := _gun_pt(p, -cos(a) * 7.4, y, h - sin(a) * 7.4)
		spokes.append("M%s %sL%s %s" % [f2(q0.x), f2(q0.y), f2(q1.x), f2(q1.y)])
	art += "<path d=\"%s\" stroke=\"#b09a66\" stroke-width=\"1.4\" stroke-linecap=\"round\"/>" % " ".join(spokes)
	art += _gun_poly(_gun_disc(p, 0, y, h, 2.6), "#b8a06a")
	return art


## A box between x0..x1, y0..y1, h0..h1: its top and its near side.
static func _gun_box(p: Vector2, x0: float, x1: float, y0: float, y1: float, h0: float, h1: float, top: String, side: String, end := "") -> String:
	var art := _gun_poly([_gun_pt(p, x0, y1, h0), _gun_pt(p, x1, y1, h0), _gun_pt(p, x1, y1, h1), _gun_pt(p, x0, y1, h1)], side)
	art += _gun_poly([_gun_pt(p, x0, y0, h1), _gun_pt(p, x1, y0, h1), _gun_pt(p, x1, y1, h1), _gun_pt(p, x0, y1, h1)], top)
	if end != "":
		art += _gun_poly([_gun_pt(p, x1, y0, h0), _gun_pt(p, x1, y1, h0), _gun_pt(p, x1, y1, h1), _gun_pt(p, x1, y0, h1)], end)
	return art


## A field gun facing the enemy, the model's shape in flat paint: spoked
## wheels either side, a trail running back to the ground, a cradle and
## shield, and a long barrel lit along its top with a ring at the muzzle.
static func field_gun_painted(p: Vector2) -> String:
	var art := "<ellipse cx=\"%s\" cy=\"%s\" rx=\"30\" ry=\"15\" fill=\"#211d18\" opacity=\".4\"/>" % [f2(p.x + 4), f2(p.y + 3)]
	art += _gun_wheel(p, -9.0)
	# The trail, sloping from the axle down to its spade on the ground.
	art += _gun_poly([_gun_pt(p, -34, 2.6, 0), _gun_pt(p, 2, 2.6, 7.5), _gun_pt(p, 2, 2.6, 12), _gun_pt(p, -34, 2.6, 4)], "#4a4836")
	art += _gun_poly([_gun_pt(p, -34, -2.6, 4), _gun_pt(p, 2, -2.6, 12), _gun_pt(p, 2, 2.6, 12), _gun_pt(p, -34, 2.6, 4)], "#5f5c46")
	art += _gun_poly([_gun_pt(p, -30, -2.0, 5.2), _gun_pt(p, 0, -2.0, 11.4), _gun_pt(p, 0, -0.6, 11.4), _gun_pt(p, -30, -0.6, 5.2)], "#7c7858", "")
	# The axle.
	var a0 := _gun_pt(p, 0, -9, 10.5)
	var a1 := _gun_pt(p, 0, 9, 10.5)
	art += "<path d=\"M%s %sL%s %s\" stroke=\"%s\" stroke-width=\"3.4\"/><path d=\"M%s %sL%s %s\" stroke=\"#4b4938\" stroke-width=\"1.8\"/>" % [f2(a0.x), f2(a0.y), f2(a1.x), f2(a1.y), GUN_INK, f2(a0.x), f2(a0.y), f2(a1.x), f2(a1.y)]
	# The cradle under the barrel.
	art += _gun_box(p, -5, 9, -3, 3, 11.5, 17.5, "#4a493c", "#3d3c31", "#353429")
	# The shield, a plate standing across the gun just ahead of the axle.
	# Its face toward the camera, then its rear face and lit top edge.
	art += _gun_box(p, 3, 7, -10, 10, 9.5, 26, "#968a63", "#6f6446", "#5e5540")
	art += _gun_poly([_gun_pt(p, 3.6, 10, 12), _gun_pt(p, 6.4, 10, 12), _gun_pt(p, 6.4, 10, 23.5), _gun_pt(p, 3.6, 10, 23.5)], "#7f7452", "")
	# The barrel: wider at the breech, tapering, raised a touch; lit along its top.
	var lift := 0.03
	var b0 := Vector2(-4, 3.0)
	var b1 := Vector2(44, 2.2)
	var hb := 17.2
	var top_line := [_gun_pt(p, b0.x, 0, hb + b0.y), _gun_pt(p, b1.x, 0, hb + b1.x * lift + b1.y)]
	var low_line := [_gun_pt(p, b1.x, 0, hb + b1.x * lift - b1.y), _gun_pt(p, b0.x, 0, hb - b0.y)]
	art += _gun_poly(top_line + low_line, "#7a7253")
	art += _gun_poly([_gun_pt(p, b0.x + 1, 0, hb + b0.y * 0.7), _gun_pt(p, b1.x - 1, 0, hb + b1.x * lift + b1.y * 0.7),
		_gun_pt(p, b1.x - 1, 0, hb + b1.x * lift + b1.y * 0.15), _gun_pt(p, b0.x + 1, 0, hb + b0.y * 0.15)], "#9c9270", "")
	art += _gun_poly([_gun_pt(p, b0.x + 1, 0, hb - b0.y * 0.45), _gun_pt(p, b1.x - 1, 0, hb + b1.x * lift - b1.y * 0.45),
		_gun_pt(p, b1.x - 1, 0, hb + b1.x * lift - b1.y * 0.9), _gun_pt(p, b0.x + 1, 0, hb - b0.y * 0.9)], "#5c5640", "")
	var m := hb + 42.0 * lift
	art += _gun_poly([_gun_pt(p, 41, 0, m + 3.0), _gun_pt(p, 45, 0, m + 3.3), _gun_pt(p, 45, 0, m - 2.7), _gun_pt(p, 41, 0, m - 3.0)], "#8f8461")
	art += _gun_poly(_gun_disc(p, 45.3, 0, m + 0.3, 1.4), "#1b1a16", "")
	art += _gun_wheel(p, 9.0)
	return art


## The painted gun's extent on the map, for the yellow line round the battery.
static func field_gun_points(p: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in [[-36, -10, 0], [-36, 10, 0], [47, -4, 25], [47, 4, 25], [6, -11, 28], [6, 11, 28], [0, -10, -1], [0, 11, -1], [-11, 9, 10], [-11, -9, 22]]:
		out.append(_gun_pt(p, q[0], q[1], q[2]))
	return out
