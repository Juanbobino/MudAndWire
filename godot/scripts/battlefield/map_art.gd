class_name MapArt
extends RefCounted
## Where things run and lie on the map, by the original's own numbers
## (terrain-art.js, trench-and-map-rendering.js, friendly-raids.js): the
## connections, saps, shell holes, damage and gaps in the wire. Also the tents
## and the field guns, which are drawn here as the original's SVG and shown by
## GroundPieces. The look of the ground itself is GroundStyle's.

## The field, in map units (depthRegion in battlefield-depth.js).
const REGION := Rect2(-500, -700, 1900, 1950)
const RAMP_PATHS: Array[String] = [
	"M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95",
	"M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95",
]

static var _cache := {}


# ---------- numbers as the original writes them ----------

## toFixed(1).
static func f1(v: float) -> String:
	return "%.1f" % v


static func f2(v: float) -> String:
	return "%.2f" % v


## A number in a template literal: integers without a decimal point.
static func n(v: float) -> String:
	if v == floorf(v) and absf(v) < 1e9:
		return str(int(v))
	return str(v)


## Math.round: halves round up.
static func jr(v: float) -> int:
	return floori(v + 0.5)


static func deg(rad: float) -> float:
	return rad * 180.0 / PI


# ---------- random numbers ----------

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


static func path_d(p: Array) -> String:
	var parts := PackedStringArray()
	for q in p:
		parts.append("%s %s" % [f1(q.x), f1(q.y)])
	return "M" + "L".join(parts)


static func sample_points(samples: Array) -> Array:
	return samples.map(func(q): return Vector2(q.x, q.y))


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


# ---------- no man's land (fieldArt, shellHoleArt) ----------

## The old shell holes of no man's land, [x, y, rx, ry], where they lie on
## the map (Landscape cover, TrenchTerrain dips): the original's, twice over in
## a tile that repeats every 1040.
static func field_holes() -> Array:
	if _cache.has("fieldHoles"):
		return _cache.fieldHoles
	var random := FieldRandom.new(191706)
	# The original draws other marks first, from the same numbers.
	for i in 105 * 26:
		random.next()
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
			random.next()
	var all: Array = []
	for k in [-1, 0, 1]:
		for h in placed:
			all.append([h[0], h[1] + k * 1040.0, h[2], h[3]])
	_cache.fieldHoles = all
	return all


# ---------- what changes during the battle ----------

## mwDugoutTransform(t).
static func dugout_transform(t: int) -> String:
	var y := 333.0
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
	return "translate(%s %s) rotate(%s) scale(%d 1) translate(-23 0)" % [f2(x), n(y), f2(-deg(atan(slope))), 1 if t < 3 else -1]


# ---------- communication trenches: saps, damage and consolidation ----------

## communicationDamageSites(i): where shellfire breaks each route.
static func damage_sites(i: int) -> Array:
	return link_paths(i).map(func(route):
		var centre := Combat.route_point(route.pts, 0.53)
		var tangent := Combat.route_point(route.pts, 0.55)
		return {"kind": route.kind, "pts": route.pts, "x": centre.x, "y": centre.y, "angle": deg(atan2(tangent.y - centre.y, tangent.x - centre.x))})


static func damage_shown(i: int, hp: float) -> bool:
	if hp >= 70:
		return false
	# The ways across no man's land are not broken but still to be dug.
	return i != Raids.SAP_FROM or Game.central_sap_built() and not (captured_link_progress(i) != null and hp >= Game.G.trenches[i + 1].consol - 0.5)


## The broken ground of a damaged connection (TrenchTerrain.breaches): one wall
## slid in when damaged, more when badly so, and when cut the whole trench
## choked with earth for a good stretch.
static func link_breaches(site: Dictionary, hp: float, index: int) -> Array:
	var seed := 1.7 * index + (0.6 if site.kind == "top" else 2.9)
	var along := Vector2.RIGHT.rotated(deg_to_rad(site.angle))
	var side := along.orthogonal()
	var at := Vector2(site.x, site.y)
	var spots: Array = []
	if hp < 30:
		spots = [[at - along * 15.0 + side * 3.0, 28.0, 6.5, 10.5], [at + along * 14.0 - side * 3.0, 30.0, 7.5, 9.0]]
	elif hp < 45:
		spots = [[at + side * 7.0, 28.0, 8.0, 6.5]]
	else:
		spots = [[at + side * 10.0, 22.0, 8.5, 4.5]]
	return spots.map(func(v): return {"x": v[0].x, "y": v[0].y, "radius": v[1], "bowl": v[2], "fill": v[3],
		"seed": seed + v[1]})


# ---------- barbed wire (organicWire and the wire sectors) ----------

static func wire_off(t: int) -> float:
	return 75.0 if (Game.owner(t) == 0 and t == 2) or (Game.owner(t) == 1 and t == 3) else 50.0


## The rows at which a belt of wire at x is taken up, because a trench, a sap or
## its digging runs through there: none hangs over the hole. Each [from, to].
static func wire_gaps(x: float) -> Array:
	var courses: Array = Game.raids.link_diggings()
	var dig := Game.raids.sap_drawn()
	if dig > 0.0:
		courses.append(Raids.sap_points(dig))
	if central_sap_built():
		for route in link_paths(2):
			courses.append(route.pts)
	for d in connection_paths():
		courses.append(pts(d))
	var out: Array = []
	for course in courses:
		var low := INF
		var high := -INF
		for p in sample(course, 5, 0, length(course)) + [{"x": course[-1].x, "y": course[-1].y}]:
			# As wide as the belt strays, and room for the face to be dug on.
			if absf(p.x - x) < WIRE_REACH:
				low = minf(low, p.y)
				high = maxf(high, p.y)
		if high >= low:
			out.append(Vector2(low - WIRE_CLEAR, high + WIRE_CLEAR))
	# A scrap of wire left standing between two holes is taken up as well.
	out.sort_custom(func(a, b): return a.x < b.x)
	var merged: Array = []
	for g in out:
		if not merged.is_empty() and g.x - merged[-1].y < WIRE_SCRAP:
			merged[-1].y = maxf(merged[-1].y, g.y)
		else:
			merged.append(g)
	return merged


const WIRE_REACH := 34.0
## Half the width of a trench with its banks, and a little over.
const WIRE_CLEAR := 29.0
const WIRE_SCRAP := 60.0


# ---------- raised objects (battlefield-camera.js, rearAssets) ----------
# The original draws these flat on the tilted ground and fakes their height:
# a point raised by h is moved by cameraUnproject(0, -h), which this port's
# camera, with the same yaw and elevation, shows exactly as the original does.

const CAM_YAW := -10.0 * PI / 180.0
const CAM_PITCH := 0.7880108


static func camera_unproject(x: float, y: float) -> Vector2:
	return Vector2(cos(CAM_YAW) * x + sin(CAM_YAW) * y / CAM_PITCH, -sin(CAM_YAW) * x + cos(CAM_YAW) * y / CAM_PITCH)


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


# ---------- trees, bushes and grass (Landscape) ----------

## A map point `up` units above (x, y) in a figure drawn upright there.
static func upright_point(x: float, y: float, up: float) -> Vector2:
	return Vector2(x - up * sin(CAM_YAW) / CAM_PITCH, y - up * cos(CAM_YAW) / CAM_PITCH)


## The camp's tents and guns: no tree crown may hang over them.
const CAMP := [Vector2(-82, 95), Vector2(-88, 260), Vector2(-82, 425)]


## False for a tree whose crown, standing to the camera, would cover the camp.
static func tree_shown(t: Dictionary) -> bool:
	if t.kind != "tree":
		return true
	var top := upright_point(t.x, t.y, float(t.h) * 0.75)
	return not CAMP.any(func(c): return top.distance_to(c) < 75.0 or Vector2(t.x, t.y).distance_to(c) < 75.0)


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
