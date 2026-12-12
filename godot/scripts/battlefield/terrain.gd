class_name TrenchTerrain
extends RefCounted
## Builds the battlefield ground as a height-field mesh with the trenches dug in.
##
## Trench centre-lines come from the original map data, so soldiers, routes and
## billets line up exactly. Trenches are real recesses: a duckboard floor, earth
## walls and a raised parapet, lit by the scene's sun.

## World units per map unit. The map is about 1000 x 520 units.
const S := 0.05
## Grid spacing in map units.
const STEP := 4.0
const X_MIN := -340.0
const X_MAX := 1340.0
const Y_MIN := -420.0
const Y_MAX := 940.0

## Trench profile, in map units from the centre-line.
const FLOOR_HALF := 8.0
const WALL_OUTER := 13.0
const PARAPET_OUTER := 22.0
## Trench depth and parapet height, in world units.
const DEPTH := 0.85
const PARAPET := 0.14

const C_FLOOR := Color("#4a3a2a")
const C_WALL := Color("#2f261e")
const C_PARAPET := Color("#6d5a43")
const C_GROUND := Color("#4f4236")
const C_GROUND_DARK := Color("#43382d")
const C_MUD := Color("#3e352b")


## Map point (x, y) to a world position at height h.
static func world(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3(x * S, h, y * S)


## World position back to map coordinates.
static func map_point(p: Vector3) -> Vector2:
	return Vector2(p.x / S, p.z / S)


## Unclamped trench x at depth y, continuing the zigzag beyond the map's ends.
static func trench_x_full(pts: PackedVector2Array, y: float) -> float:
	var v := y
	if v < 0.0 or v > 520.0:
		v = fposmod(v - 70.0, 420.0) + 70.0
	for i in range(1, pts.size()):
		if v <= pts[i].y:
			var a := pts[i - 1]
			var b := pts[i]
			return a.x + (b.x - a.x) * (v - a.y) / maxf(b.y - a.y, 0.001)
	return pts[pts.size() - 1].x


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Distance from a map point to the nearest dug trench centre-line.
static func trench_distance(p: Vector2, fire: Array, links: Array) -> float:
	var d := INF
	for pts in fire:
		d = minf(d, absf(p.x - trench_x_full(pts, p.y)))
	for seg in links:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		if p.x < minf(a.x, b.x) - PARAPET_OUTER or p.x > maxf(a.x, b.x) + PARAPET_OUTER:
			continue
		if p.y < minf(a.y, b.y) - PARAPET_OUTER or p.y > maxf(a.y, b.y) + PARAPET_OUTER:
			continue
		d = minf(d, _segment_distance(p, a, b))
	return d


## Height of the ground for a given distance from a trench.
static func profile(d: float) -> float:
	if d <= FLOOR_HALF:
		return -DEPTH
	if d <= WALL_OUTER:
		var w := (d - FLOOR_HALF) / (WALL_OUTER - FLOOR_HALF)
		return lerpf(-DEPTH, PARAPET, smoothstep(0.0, 1.0, w))
	if d <= PARAPET_OUTER:
		var q := (d - WALL_OUTER) / (PARAPET_OUTER - WALL_OUTER)
		return PARAPET * (1.0 - smoothstep(0.0, 1.0, q))
	return 0.0


static func _colour(d: float, x: float, noise: float) -> Color:
	if d <= FLOOR_HALF:
		return C_FLOOR.lerp(C_MUD, noise * 0.5)
	if d <= WALL_OUTER:
		return C_WALL.lerp(C_FLOOR, (WALL_OUTER - d) / (WALL_OUTER - FLOOR_HALF) * 0.35)
	if d <= PARAPET_OUTER:
		return C_PARAPET.lerp(C_GROUND, (d - WALL_OUTER) / (PARAPET_OUTER - WALL_OUTER))
	var no_mans_land := smoothstep(330.0, 420.0, x) * (1.0 - smoothstep(580.0, 670.0, x))
	var base := C_GROUND.lerp(C_GROUND_DARK, noise)
	return base.lerp(C_MUD, no_mans_land * 0.6)


## Builds the terrain mesh. `dug_links` lists which communication trenches exist:
## indices into Config.CONNECTION_PATHS, plus "sap" for the central sap.
static func build(fire_trenches: Array[PackedVector2Array], dug_links: Array) -> ArrayMesh:
	var link_segments := []
	var paths := []
	for i in dug_links:
		paths.append(Config.SAP_PATH if i is String else Config.CONNECTION_PATHS[i])
	for d in paths:
		var pts := Config.parse_path(d)
		for i in range(1, pts.size()):
			link_segments.append([pts[i - 1], pts[i]])

	var noise := FastNoiseLite.new()
	noise.seed = 54113
	noise.frequency = 0.02
	var craters := FastNoiseLite.new()
	craters.seed = 9127
	craters.noise_type = FastNoiseLite.TYPE_CELLULAR
	craters.frequency = 0.012

	var cols := int((X_MAX - X_MIN) / STEP) + 1
	var rows := int((Y_MAX - Y_MIN) / STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(cols * rows)
	var colours := PackedColorArray()
	colours.resize(cols * rows)
	for r in rows:
		var y := Y_MIN + r * STEP
		for c in cols:
			var x := X_MIN + c * STEP
			var p := Vector2(x, y)
			var d := trench_distance(p, fire_trenches, link_segments)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var h := profile(d)
			if d > PARAPET_OUTER:
				h += (n - 0.5) * 0.12
				# Shell holes, deepest in no man's land.
				var field := 0.35 + 0.65 * smoothstep(330.0, 420.0, x) * (1.0 - smoothstep(580.0, 670.0, x))
				var cell := craters.get_noise_2d(x, y)
				if cell < -0.82:
					h -= (-0.82 - cell) * 2.2 * field
			heights[r * cols + c] = h
			colours[r * cols + c] = _colour(d, x, n)

	var vertices := PackedVector3Array()
	vertices.resize(cols * rows)
	var normals := PackedVector3Array()
	normals.resize(cols * rows)
	for r in rows:
		for c in cols:
			var i := r * cols + c
			vertices[i] = world(X_MIN + c * STEP, Y_MIN + r * STEP, heights[i])
			var hl := heights[i - 1] if c > 0 else heights[i]
			var hr := heights[i + 1] if c < cols - 1 else heights[i]
			var hu := heights[i - cols] if r > 0 else heights[i]
			var hd := heights[i + cols] if r < rows - 1 else heights[i]
			normals[i] = Vector3(hl - hr, 2.0 * STEP * S, hu - hd).normalized()

	var indices := PackedInt32Array()
	indices.resize((cols - 1) * (rows - 1) * 6)
	var k := 0
	for r in rows - 1:
		for c in cols - 1:
			var i := r * cols + c
			indices[k] = i
			indices[k + 1] = i + 1
			indices[k + 2] = i + cols
			indices[k + 3] = i + 1
			indices[k + 4] = i + cols + 1
			indices[k + 5] = i + cols
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.surface_set_material(0, material)
	return mesh


## Height of the ground at a map point (for placing soldiers and props).
static func height_at(p: Vector2, fire_trenches: Array, dug_links: Array) -> float:
	var segments := []
	for i in dug_links:
		var pts := Config.parse_path(Config.SAP_PATH if i is String else Config.CONNECTION_PATHS[i])
		for j in range(1, pts.size()):
			segments.append([pts[j - 1], pts[j]])
	return profile(trench_distance(p, fire_trenches, segments))
