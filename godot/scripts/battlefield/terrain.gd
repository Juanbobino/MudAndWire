class_name TrenchTerrain
extends RefCounted
## The battlefield ground, as the original's 2.5D view draws it
## (battlefield-depth.js): a relief, laid with pixel art earth (GroundStyle).
##
## The relief comes from the same recipe: the trench network is stroked in
## five nested widths, each colour standing for a height (raised lips, a
## sloping earthen face, a level floor fifteen units down), the rear ramps are
## painted in climbing circles, and the picture is sampled on a 5-unit grid.
## Each vertex keeps the original's relief light. The original lifts heights
## straight up the screen; under this camera's 52° elevation a height shows at
## cos 52° of its length, so heights are stretched by 1 / cos 52°.

## World units per map unit. The map is about 1000 x 520 units.
const S := 0.05
const REGION := MapArt.REGION
## The outermost grid squares are drawn out this much further on every side, so
## that the ground runs on under any window; the earth on it repeats.
const APRON := 3000.0
## Grid spacing, in map units.
const STEP := 5.0
## The relief picture's pixels to each grid step, a power of two: each grid
## point is the middle of its own square of them.
const RELIEF_PIXELS := 4
## Map-unit heights to world heights (see above).
const LIFT := S / 0.6156615
const RAMPS: Array[String] = ["M65 470L22 470 0 480 -36 480", "M65 80L22 80 0 90 -36 90"]

## How far the sun's shadow of a bank reaches (map units), and how steeply the
## light falls: a scarp of 100 lays a shadow some 115 long at its foot.
const SHADOW_REACH := 150.0
const SHADOW_FALL := 0.85

## The ground's shape and light, for the ground itself and for everything that
## lies on it (GroundPieces): both put the same grid points (grid_vertices,
## grid_colours) through the same sums, so what lies on the ground follows it
## exactly, into every shell hole.
const SHAPE := GroundStyle.SNAP + "
uniform float map_scale = 0.05;
// How far this layer is brought toward the camera (GroundStyle.NEARER_...).
uniform float nearer = 0.0;
// Shell holes sunk into open ground (TrenchTerrain.set_holes, hole_dip).
uniform vec4 holes[240];
uniform int hole_count = 0;
uniform float lift = 0.0812;
// Where shells have broken the works (TrenchTerrain.breaches): x, y, radius;
// then the bowl's depth, how high the floor is filled, and a seed.
uniform vec4 breach_at[64];
uniform vec4 breach_how[64];
uniform int breach_count = 0;
// Water standing in the trenches, 0-1 for each line, and where the lines run;
// the connections between two lines stand as deep as their neighbours.
uniform float water[6];
uniform float line_x[6];
// The land the works are dug in (TrenchTerrain.hills): at every grid point its
// height, then its slope down each axis of the map.
uniform bool hilly = false;
uniform sampler2D hill_map : filter_nearest, repeat_disable;
uniform vec2 hill_from;
uniform float hill_step = 5.0;
// The water is a flat sheet of its own through the trenches (COLOR.r = 0,
// build): its edge falls where it meets the walls. How deep it is here.
varying float depth;
// How high the water stands over the trench floor here.
varying float stand;
varying float wet_sheet;
// How strongly slopes catch the light or fall into shadow.
uniform float shade_gain = 1.9;
varying vec2 map;
varying float shade;
// How high the works stand here before shell holes, how open the ground is,
// which way it slopes, and how thoroughly shells have broken it (over 0.13).
varying float works_h;
varying float open_k;
varying vec2 slope_v;
// How steep the land itself is.
varying float steep;
// How high it lies, and which way it rises.
varying vec3 lies;
// How deep it lies in the shadow of a bank.
varying float dusk;
varying float loose;
void vertex() {
	map = VERTEX.xz / map_scale;
	loose = 0.0;
	// The ground's slope (rise per map unit), from the relief (COLOR.gb)...
	vec2 slope = (COLOR.gb - 0.5) * 4.0;
	open_k = COLOR.a;
	works_h = VERTEX.y / lift;
	if (COLOR.a > 0.0) {
		float dip = 0.0;
		vec2 grad = vec2(0.0);
		for (int i = 0; i < hole_count; i++) {
			vec4 v = holes[i];
			vec2 q = (map - v.xy) / v.zw;
			float r = length(q);
			if (r < 1.45) {
				float d = 0.3 * v.z;
				float rim = exp(-pow((r - 1.08) / 0.17, 2.0));
				dip += -d * (1.0 - smoothstep(0.0, 1.0, r)) + 0.22 * d * rim;
				// ...and the shell holes' bowls and lips.
				float dr = (r < 1.0 ? d * 6.0 * r * (1.0 - r) : 0.0) + 0.22 * d * rim * (-2.0 * (r - 1.08) / 0.0289);
				grad += dr * q / max(r, 0.001) / v.zw;
			}
		}
		VERTEX.y += clamp(dip, -9.0, 3.0) * COLOR.a * lift;
		slope += grad * COLOR.a;
	}
	// Walls and banks blown out to a bowl, their earth thrown down on the floor
	// (the same sums as TrenchTerrain.broken).
	float h = VERTEX.y / lift;
	float low = 1000.0;
	float high = -1000.0;
	vec2 low_grad = vec2(0.0);
	vec2 high_grad = vec2(0.0);
	for (int i = 0; i < breach_count; i++) {
		vec2 q = map - breach_at[i].xy;
		float len = length(q);
		if (len > breach_at[i].z * 1.2) {
			continue;
		}
		vec3 how = breach_how[i].xyz;
		float a = len < 0.01 ? 0.0 : atan(q.y, q.x);
		float size = breach_at[i].z * (1.0 + 0.1 * sin(3.0 * a + how.z) + 0.06 * sin(5.0 * a + 2.0 * how.z));
		float r = len / size;
		loose = max(loose, 1.15 - r);
		if (r >= 1.02) {
			continue;
		}
		vec2 out_dir = q / max(len, 0.01) / size;
		float t = clamp((r - 0.1) / 0.9, 0.0, 1.0);
		float u = clamp((r - 0.62) / 0.4, 0.0, 1.0);
		float bowl = -how.x * (1.0 - t * t * (3.0 - 2.0 * t)) + 4.0 * u * u * (3.0 - 2.0 * u);
		if (bowl < low) {
			low = bowl;
			low_grad = out_dir * (how.x * 6.0 * t * (1.0 - t) / 0.9 + 4.0 * 6.0 * u * (1.0 - u) / 0.4);
		}
		float f = clamp((r - 0.3) / 0.7, 0.0, 1.0);
		float fill = -15.0 + how.y * (1.0 - f * f * (3.0 - 2.0 * f));
		if (fill > high) {
			high = fill;
			high_grad = out_dir * (-how.y * 6.0 * f * (1.0 - f) / 0.7);
		}
	}
	if (low < h) {
		works_h = min(works_h, low);
		h = low;
		slope = low_grad;
	}
	if (high > h) {
		works_h = high;
		h = high;
		slope = high_grad;
	}
	depth = -1.0;
	stand = 0.0;
	wet_sheet = 1.0 - COLOR.r;
	if (COLOR.r < 0.5) {
		float w = water[0];
		for (int i = 0; i < 5; i++) {
			w = mix(w, water[i + 1], smoothstep(0.35, 0.65, (map.x - line_x[i]) / (line_x[i + 1] - line_x[i])));
		}
		float level = -15.0 + (w - 0.15) * 6.5;
		depth = level - h;
		stand = level + 15.0;
		h = level;
		slope = vec2(0.0);
	}
	// Everything above was worked out as on level ground: what the earth is made
	// of goes by the works. Now all of it is set on the land.
	vec4 land = vec4(0.0);
	if (hilly) {
		ivec2 at = clamp(ivec2(round((map - hill_from) / hill_step)), ivec2(0), textureSize(hill_map, 0) - 1);
		land = texelFetch(hill_map, at, 0);
	}
	VERTEX.y = (h + land.r) * lift;
	slope_v = slope;
	steep = length(land.gb);
	lies = land.rgb;
	dusk = land.a;
	cam = vec2(dot(VERTEX, cam_right), dot(VERTEX, cam_up));
	VERTEX += cam_out * nearer;
	// Light from the upper left of the field, as the original's relief.
	vec2 g = (slope + land.gb) * shade_gain;
	shade = clamp(0.45 + 0.55 * (0.45 * g.x + 0.55 * g.y + 0.7) / (0.7 * length(vec3(g, 1.0))), 0.66, 1.12);
}
"

const GROUND_SHADER := "
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tint = vec3(1.0);
" + SHAPE + "
// The pictures of GroundStyle.MATERIALS. The ground's own shape says which is
// laid where.
uniform sampler2D tex_dirt : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_mud : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_bank : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_floor : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_wall : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_wall_side : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_spoil : filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_chalk : filter_nearest_mipmap, repeat_enable;
// How white the earth is under the turf (FieldMap.chalk), and how high the land
// lies from its foot to its top.
uniform float chalk = 0.0;
uniform vec2 land_span = vec2(0.0, 1.0);
uniform float pixel = 0.55;
vec3 lay(sampler2D tex, vec2 at, float lod) {
	return textureLod(tex, at / pixel / vec2(textureSize(tex, 0)), lod).rgb;
}
// The earth at a spot on the map: its height, how open, slope, light and how
// broken it is there; `set` how high the land lies, which way it rises and how
// deep in shadow; `lie` is where the broad patches fall, `wet_k` the mud.
vec3 pixel_ground(vec2 m, float h, float o, vec2 g, float l, float torn, float bare, float lie, float wet_k, vec4 set, float lod) {
	vec2 spot = floor(m / pixel);
	// Edges between one earth and another are ragged, in clods.
	float rag = soft(m / 3.1) - 0.5;
	vec3 c;
	if (torn + rag * 0.16 > 0.2) {
		// Works blown in: loose earth, darker the deeper it set.
		c = lay(tex_spoil, m, lod) * (h < -9.0 + rag * 5.0 ? 0.72 : (h < -4.0 + rag * 5.0 ? 0.86 : 1.0));
	} else if (o + rag * 0.4 > 0.8 && bare + rag * 0.2 > 0.34) {
		// A bank in the land: its face stands bare and dark as a trench's wall
		// does, with loose earth along its crest and its foot.
		if (bare + rag * 0.3 > 0.56) {
			c = abs(set.y) > abs(set.z) * 1.2 ? lay(tex_wall_side, vec2(m.y, -set.x), lod) : lay(tex_wall, vec2(m.x, -set.x), lod);
			c = mix(c, lay(tex_spoil, m, lod), 0.45);
			if (chalk > 0.0) {
				// Limestone: its beds lie level, so they run along the scarp.
				// Each stands out as a ledge, its top in the light, its foot dark.
				float along = (abs(set.y) > abs(set.z) ? m.y : m.x);
				float up = set.x / 17.0 + (soft(vec2(along / 23.0, floor(set.x / 17.0) * 3.7)) - 0.5) * 0.9 + rag * 0.12;
				float bed = fract(up);
				vec3 beds = lay(tex_chalk, vec2(along * 0.8, floor(up) * 11.0 - bed * 7.0), lod);
				float lit = step(0.0, set.y);
				beds *= bed > 0.8 ? 1.16 : (bed < 0.2 ? 0.52 : (bed < 0.36 ? 0.76 : 0.96));
				// Cracks down through a bed.
				beds *= abs(fract(along / 19.0 + hash(vec2(floor(up), 3.0)) + rag * 0.05) - 0.5) < 0.025 ? 0.62 : 1.0;
				c = mix(c, beds * mix(1.02, 1.06, lit), chalk * 0.94);
			}
		} else {
			c = lay(tex_bank, m, lod);
			c = mix(c, lay(tex_chalk, m, lod), chalk * step(0.35, soft(m / 9.0) + rag * 0.3) * 0.6);
			// The lip of a scarp, where the rock breaks out of the turf.
			c = mix(c, lay(tex_chalk, m, lod) * 1.2, chalk * step(0.42, bare + rag * 0.15) * 0.8 * smoothstep(0.55, 0.75, (set.x - land_span.x) / (land_span.y - land_span.x)));
		}
	} else if (o + rag * 0.4 > 0.8) {
		// Open ground: two lays of the same dirt, neither in step with the
		// other, and mud where it lies wet. None shows its repeat.
		float patch_k = lie + rag * 0.35;
		c = patch_k > 0.5 ? lay(tex_dirt, m, lod) : lay(tex_dirt, m.yx + vec2(37.3, 71.9), lod);
		if (wet_k + rag * 0.4 > 0.72) {
			c = lay(tex_mud, m, lod);
		}
	} else if (h > -0.8 + rag * 1.6) {
		c = lay(tex_bank, m, lod);
		// Chalk thrown up with the earth when the trench was dug.
		c = mix(c, lay(tex_chalk, m, lod), chalk * step(0.52, soft(m / 7.0) + rag * 0.4) * 0.6);
	} else if (h < -13.2) {
		c = lay(tex_floor, m, lod);
	} else {
		c = abs(g.x) > abs(g.y) * 1.2 ? lay(tex_wall_side, vec2(m.y, -h), lod) : lay(tex_wall, vec2(m.x, -h), lod);
	}
	if (hilly) {
		// The valley damp and dark, the heights dry and pale; and what lies in
		// the shadow of a bank.
		c *= mix(0.78, 1.07, smoothstep(land_span.x, land_span.y, set.x));
		// Rock throws back the light: the face itself stays pale.
		c *= 1.0 - 0.5 * (1.0 - 0.95 * chalk * smoothstep(0.3, 0.6, bare)) * floor(clamp(set.w + rag * 0.25, 0.0, 1.0) * 4.0 + 0.5) / 4.0;
	}
	// The light on slopes in few tones, their edges broken up pixel by pixel.
	l = mix(l, max(l, 0.9), chalk * smoothstep(0.4, 0.7, bare) * 0.9);
	float tone = floor(l * 9.0 + 0.5 + (hash(spot) - 0.5) * 0.35) / 9.0;
	return c * tone;
}
// The browser blends and shades in display colours; with the linear tone
// mapper this renderer passes colours straight through, so do the same.
void fragment() {
	bool sheet = wet_sheet > 0.5;
	vec2 off[4];
	float share[4];
	float lod;
	cells(off, share, lod);
	vec2 mx = dFdx(map);
	vec2 my = dFdy(map);
	vec4 kx = dFdx(vec4(works_h, open_k, shade, loose));
	vec4 ky = dFdy(vec4(works_h, open_k, shade, loose));
	vec4 set = vec4(lies, dusk);
	vec4 sx = dFdx(set);
	vec4 sy = dFdy(set);
	vec2 sb = vec2(dFdx(steep), dFdy(steep));
	vec2 gx = dFdx(slope_v);
	vec2 gy = dFdy(slope_v);
	float lie = soft(map / 47.0);
	float wet_k = soft(map / 61.0 + 9.0);
	if (sheet && stand < 0.05) {
		discard;
	}
	vec3 c = vec3(0.0);
	float whole = 0.0;
	for (int i = 0; i < 4; i++) {
		if (share[i] > 0.02) {
			vec4 k = vec4(works_h, open_k, shade, loose) + kx * off[i].x + ky * off[i].y;
			c += share[i] * pixel_ground(map + mx * off[i].x + my * off[i].y, k.x, k.y, slope_v + gx * off[i].x + gy * off[i].y, k.z, k.w, steep + dot(sb, off[i]), lie, wet_k, set + sx * off[i].x + sy * off[i].y, lod);
			whole += share[i];
		}
	}
	c /= whole;
	if (sheet) {
		// Shallow it is mud with the boards showing through; deeper, grey water
		// with a few slow glints.
		vec3 wet = mix(vec3(0.20, 0.155, 0.11), vec3(0.235, 0.225, 0.185), smoothstep(1.2, 3.2, stand));
		float swell = sin(map.y * 0.13 + map.x * 0.31 + TIME * 0.35) + sin(map.y * 0.047 - map.x * 0.22 - TIME * 0.21)
			+ sin(map.y * 0.71 - map.x * 0.08 + TIME * 0.5);
		wet += (step(2.1, swell) * 0.09 + step(1.0, swell) * 0.03) * smoothstep(0.8, 2.6, depth);
		c = mix(c, wet, clamp(0.35 + stand * 0.2, 0.0, 0.95));
	}
	ALBEDO = c * tint;
}
"

## No water stands higher than this (the shader's level at its fullest).
const WATER_TOP := -9.4

## The fire step (a firing ledge along the enemy-facing wall): its centre lies
## STEP_OFFSET units from the trench line, STEP_WIDTH wide, STEP_HEIGHT high.
const STEP_OFFSET := 12.5
const STEP_WIDTH := 8.0
const STEP_HEIGHT := -8.0
## Stretches of each trench left open: the connections meet the lines here.
const OPENINGS := [[48.0, 102.0], [438.0, 492.0]]
## The rows of the ammunition crates (rifleCratePositions).
const CRATE_ROWS := [140.0, 420.0]


## The enemy side of trench t: +1 (east) while we hold it, -1 while the enemy
## does. A captured trench turns round: its new holders dig the fire step and
## set the ladders against the other wall.
static func facing(t: int) -> float:
	return 1.0 if t <= front() else -1.0


## Our foremost held trench (G.F); the opening line before a battle.
static func front() -> int:
	return int(Game.G.get("F", 2)) if not Game.G.is_empty() else 2


## The front the relief was last built for.
static var built_front := 2


static func is_open(y: float, t := -1) -> bool:
	for o in OPENINGS:
		if y > o[0] and y < o[1]:
			return true
	# The ways through to a captured line, dug or being dug.
	if (with_sap or built_link > 0.0) and (t == Raids.SAP_FROM or t == Raids.SAP_FROM + 1):
		for row in Raids.LINK_ROWS.values():
			if absf(y - row) < 13.0:
				return true
	return false


## A point across trench t at row y: offset along the normal to its line,
## toward the enemy for a positive offset. Returns the point and line angle.
static func across(t: int, y: float, offset: float) -> Dictionary:
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1.0) - Game.trench_x_at(t, y - 1.0)) / 2.0
	var normal := Vector2(1.0, -slope).normalized() * facing(t)
	return {"p": Vector2(x, y) + normal * offset, "angle": atan(slope)}


## The fire steps as polylines, broken where connections join the trench.
static func fire_step_lines() -> Array:
	var lines := []
	for t in Config.XS.size():
		var line := []
		var y := 0.0
		while y <= 520.0:
			if is_open(y, t):
				if line.size() > 1:
					lines.append(line)
				line = []
			else:
				line.append(across(t, y, STEP_OFFSET).p)
			y += 5.0
		if line.size() > 1:
			lines.append(line)
	return lines


## The relief grid: heights in map units (negative is down), nx by ny.
static var heights := PackedFloat32Array()
static var nx := 0
static var ny := 0
static var with_sap := false
## How far our night sap is dug (share of no man's land) in the built relief.
static var built_dig := 0.0
## The same for the ways through to a captured line (Raids.link_dug), and the
## trenches with dugouts.
static var built_link := 0.0
static var built_dugouts := ""
## How far each grid point is open ground (1) rather than trench, bank or
## parapet (0): only open ground takes lumps and shell holes.
static var surface := PackedFloat32Array()
## Shell holes sunk into the ground, [x, y, rx, ry] (set_holes), and the
## same bucketed by BUCKET-unit cells for height lookups.
static var holes := PackedVector4Array()
static var _buckets := {}
const BUCKET := 48.0
## Most holes the ground shader takes.
const MAX_HOLES := 240
## A hole's depth for its radius, and its raised lip (map height units).
const HOLE_DEPTH := 0.3
const HOLE_RIM := 0.22
## The rise and fall of open ground (map height units), and stronger in no
## man's land, churned by years of shelling.
const LUMPS := 1.3
const LUMPS_FIELD := 2.6
## Old shell holes grassed over, pocking all the open ground (as at Verdun):
## how many, and their radius range in map units. None in the camp.
const POCKS := 560
const POCK_RADIUS := Vector2(7.0, 21.0)


## The height of the land at every grid point (FieldMap.height_at), in map
## units; empty where it is level. `heights` and all that is worked out from it
## are the works alone, as if dug in level ground: world() sets them on the land.
static var hills := PackedFloat32Array()
static var hill_picture: ImageTexture
static var built_map := ""


## Map point (x, y) to a world position at height h above the land.
static func world(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3(x * S, h if hills.is_empty() else h + hill_at(Vector2(x, y)) * LIFT, y * S)


## The same over the level plane the camera moves on: for distances and
## directions, and for whatever is set on the land later.
static func level(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3(x * S, h, y * S)


## Where on that plane the camera must look to have map point p in the middle.
static func sighted(p: Vector2) -> Vector3:
	var at := world(p.x, p.y)
	var out := GroundStyle.facing().z
	return at - out * (at.y / out.y)


## The height of the land at p, in map units.
static func hill_at(p: Vector2) -> float:
	if hills.is_empty():
		return 0.0
	var fx := clampf((p.x - REGION.position.x) / STEP, 0.0, nx - 1.001)
	var fy := clampf((p.y - REGION.position.y) / STEP, 0.0, ny - 1.001)
	var i := int(fx)
	var j := int(fy)
	var tx := fx - i
	var k := j * nx + i
	return lerpf(lerpf(hills[k], hills[k + 1], tx), lerpf(hills[k + nx], hills[k + nx + 1], tx), fy - j)


## How the land slopes round p, taken `reach` out from it: its rise for each map
## unit along x and along y.
static func hill_slope(p: Vector2, reach: float) -> Vector2:
	if hills.is_empty():
		return Vector2.ZERO
	var x := Vector2(reach, 0)
	var y := Vector2(0, reach)
	return Vector2(hill_at(p + x) - hill_at(p - x), hill_at(p + y) - hill_at(p - y)) / (2.0 * reach)


## Lays the land of the map in play.
static func _build_hills() -> void:
	if built_map == Config.map.id:
		return
	built_map = Config.map.id
	hills = PackedFloat32Array()
	hill_picture = null
	_sheet = null
	if not Config.map.hilly():
		return
	hills.resize(nx * ny)
	for j in ny:
		for i in nx:
			hills[j * nx + i] = Config.map.height_at(REGION.position + Vector2(i, j) * STEP)
	var data := PackedFloat32Array()
	data.resize(nx * ny * 4)
	for j in ny:
		for i in nx:
			var k := j * nx + i
			data[k * 4] = hills[k]
			data[k * 4 + 1] = (hills[j * nx + mini(nx - 1, i + 1)] - hills[j * nx + maxi(0, i - 1)]) / (STEP * 2)
			data[k * 4 + 2] = (hills[mini(ny - 1, j + 1) * nx + i] - hills[maxi(0, j - 1) * nx + i]) / (STEP * 2)
			# Whether the land to the left, where the light comes from, stands in it.
			var over := 0.0
			for d in range(2, int(SHADOW_REACH / STEP), 2):
				over = maxf(over, hills[maxi(0, j - d / 3) * nx + maxi(0, i - d)] - hills[k] - d * STEP * SHADOW_FALL)
			data[k * 4 + 3] = clampf(over / 14.0, 0.0, 1.0)
	hill_picture = ImageTexture.create_from_image(Image.create_from_data(nx, ny, false, Image.FORMAT_RGBAF, data.to_byte_array()))


## A sheet over the whole field that follows the land, for mist and fog.
static var _sheet: ArrayMesh
## Every so many grid points; and once more out to the ground's own edges.
const SHEET_STEP := 5


## Lays a flat unit plane (`plane`) `up` above the ground over `area`: on hills
## a sheet that follows the land over all the field instead.
static func lay_sheet(node: MeshInstance3D, plane: Mesh, area: Rect2, up: float) -> void:
	if hills.is_empty():
		node.mesh = plane
		var c := area.get_center()
		node.position = level(c.x, c.y, up)
		node.scale = Vector3(area.size.x * S, 1.0, area.size.y * S)
		return
	if _sheet == null:
		_sheet = _make_sheet()
	node.mesh = _sheet
	node.position = Vector3(0.0, up, 0.0)
	node.scale = Vector3.ONE


static func _make_sheet() -> ArrayMesh:
	var xs: Array[float] = [REGION.position.x - APRON]
	var ys: Array[float] = [REGION.position.y - APRON]
	for i in range(0, nx, SHEET_STEP):
		xs.append(REGION.position.x + i * STEP)
	for j in range(0, ny, SHEET_STEP):
		ys.append(REGION.position.y + j * STEP)
	xs.append(REGION.end.x + APRON)
	ys.append(REGION.end.y + APRON)
	var v := PackedVector3Array()
	var index := PackedInt32Array()
	for y in ys:
		for x in xs:
			v.append(world(x, y))
	var w := xs.size()
	for j in ys.size() - 1:
		for i in w - 1:
			var k := j * w + i
			index.append_array(PackedInt32Array([k, k + 1, k + w, k + 1, k + w + 1, k + w]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## World position back to map coordinates.
static func map_point(p: Vector3) -> Vector2:
	return Vector2(p.x / S, p.z / S)


## The relief strokes as an SVG document (depthRelief's canvas).
static func relief_document(sap: bool) -> String:
	# One square of pixels round every grid point, the outermost included.
	var R := Rect2(REGION.position - Vector2.ONE * STEP / 2.0, REGION.size + Vector2.ONE * STEP)
	var lines: Array = []
	for d in Config.TRENCH_PATHS:
		var p := MapArt.pts(d)
		lines.append([Vector2(p[0].x, R.position.y - 50)] + p + [Vector2(p[-1].x, R.end.y + 50)])
	var cp := MapArt.connection_paths()
	for i in cp.size():
		var p := MapArt.pts(cp[i])
		if sap:
			p.pop_back()
			p[-1] = Vector2(Game.trench_x_at(2 if i % 2 == 0 else 3, p[-1].y), p[-1].y)
		lines.append(p)
	if sap:
		for route in MapArt.link_paths(2):
			lines.append(route.pts)
	var dig := Game.raids.sap_drawn()
	if dig > 0.0 and Game.raids.link_dug() <= 0.0:
		lines.append(Raids.sap_points(dig))
	lines.append_array(Game.raids.link_diggings())
	var d := PackedStringArray()
	for line in lines:
		d.append(MapArt.path_d(line))
	var path := "".join(d)
	var strokes := PackedStringArray()
	# The earth heaped over each dugout, behind the trench it opens on.
	for t in Game.G.trenches.size():
		if Game.G.trenches[t].dugout:
			strokes.append("<g transform=\"%s\" stroke=\"none\"><ellipse cx=\"-9\" cy=\"0\" rx=\"25\" ry=\"24\" fill=\"rgb(0,70,0)\"/><ellipse cx=\"-9\" cy=\"0\" rx=\"20\" ry=\"19\" fill=\"rgb(0,170,0)\"/><ellipse cx=\"-9\" cy=\"0\" rx=\"14\" ry=\"14\" fill=\"rgb(0,255,0)\"/></g>" % MapArt.dugout_transform(t))
	for course in [[48, "rgb(0,65,0)"], [38, "rgb(0,160,0)"], [30, "rgb(40,0,0)"], [24, "rgb(180,0,0)"], [18, "rgb(255,0,0)"]]:
		strokes.append("<path d=\"%s\" stroke=\"%s\" stroke-width=\"%d\"/>" % [path, course[1], course[0]])
	# The fire step: a ledge cut along the enemy-facing wall, half way up.
	for line in fire_step_lines():
		strokes.append("<path d=\"%s\" stroke=\"rgb(%d,0,0)\" stroke-width=\"%s\" stroke-linecap=\"butt\"/>" % [
			MapArt.path_d(line), roundi(-STEP_HEIGHT / 15.0 * 255.0), MapArt.n(STEP_WIDTH)])
	# Connections keep a level floor where they meet a trench.
	var joins := PackedStringArray()
	for i in range(Config.XS.size(), lines.size()):
		joins.append(MapArt.path_d(lines[i]))
	strokes.append("<path d=\"%s\" stroke=\"rgb(255,0,0)\" stroke-width=\"18\"/>" % "".join(joins))
	# The way down into each dugout, cut back through the rear wall.
	for t in Game.G.trenches.size():
		if Game.G.trenches[t].dugout:
			strokes.append("<path transform=\"%s\" d=\"M16 -7H-3V7H16Z\" fill=\"rgb(255,0,0)\" stroke=\"none\"/>" % MapArt.dugout_transform(t))
	# The ammunition alcoves dug into the rear wall of the support lines.
	for t in [0, 1]:
		for y in CRATE_ROWS:
			strokes.append("<path transform=\"translate(%s %s)\" d=\"M-4 -12H-27L-33 -6V8L-27 14H-4Z\" fill=\"rgb(150,0,0)\" stroke=\"none\"/>" % [MapArt.f2(Game.trench_x_at(t, y)), MapArt.n(y)])
	# Both rear connections gradually climb to the surface duckwalk.
	var circles := PackedStringArray()
	for ramp in RAMPS:
		for q in MapArt.sample(MapArt.pts(ramp), 2, 0, 62):
			var amount := maxf(0.0, 1.0 - maxf(0.0, q.s - 22) / 40.0)
			circles.append("<circle cx=\"%s\" cy=\"%s\" r=\"12\" fill=\"rgb(%d,0,0)\"/>" % [MapArt.f1(q.x), MapArt.f1(q.y), roundi(255 * amount)])
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s %s %s %s\" width=\"%d\" height=\"%d\"><rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" fill=\"#000\"/><g fill=\"none\" stroke-linejoin=\"round\" stroke-linecap=\"round\">%s</g>%s</svg>" % [
		MapArt.n(R.position.x), MapArt.n(R.position.y), MapArt.n(R.size.x), MapArt.n(R.size.y),
		roundi(R.size.x / STEP) * RELIEF_PIXELS, roundi(R.size.y / STEP) * RELIEF_PIXELS,
		MapArt.n(R.position.x), MapArt.n(R.position.y), MapArt.n(R.size.x), MapArt.n(R.size.y), "".join(strokes), "".join(circles)]


static func dugouts() -> String:
	return str(Game.G.trenches.map(func(T): return bool(T.dugout)))


## Whether the works have changed since the relief was built.
static func out_of_date() -> bool:
	return Config.map.id != built_map or Game.central_sap_built() != with_sap or front() != built_front or Game.raids.sap_drawn() != built_dig \
		or Game.raids.link_dug() != built_link or dugouts() != built_dugouts


## Samples the relief strokes into the height grid.
static func build_relief(sap: bool) -> void:
	with_sap = sap
	built_front = front()
	built_dig = Game.raids.sap_drawn()
	built_link = Game.raids.link_dug()
	built_dugouts = dugouts()
	var image := Image.new()
	image.load_svg_from_string(relief_document(sap), 1.0)
	# Each grid point takes the mean of the ground around it, so that slanting
	# walls run straight instead of in steps from point to point.
	image.convert(Image.FORMAT_RGBA8)
	image.clear_mipmaps()
	for i in int(log(RELIEF_PIXELS) / log(2.0)):
		image.shrink_x2()
	nx = ceili(REGION.size.x / STEP) + 1
	ny = ceili(REGION.size.y / STEP) + 1
	heights.resize(nx * ny)
	_build_hills()
	for j in ny:
		for i in nx:
			var c := image.get_pixel(i, j)
			heights[j * nx + i] = -c.r * 15.0 + c.g * 4.5
	_add_lumps()


## The ground is not flat: low swells and hollows over all the open ground.
static func _add_lumps() -> void:
	surface.resize(nx * ny)
	var noise := FastNoiseLite.new()
	noise.seed = 1916
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	var fine := FastNoiseLite.new()
	fine.seed = 1418
	fine.frequency = 0.07
	for j in ny:
		for i in nx:
			var k := j * nx + i
			var h := heights[k]
			var open := 1.0 - smoothstep(0.25, 1.2, absf(h))
			surface[k] = open
			if open <= 0.0:
				continue
			var x := REGION.position.x + i * STEP
			var y := REGION.position.y + j * STEP
			var field := 1.0 - smoothstep(0.0, 60.0, maxf(Config.XS[2] + 30.0 - x, x - (Config.XS[3] - 30.0)))
			var amount := lerpf(LUMPS, LUMPS_FIELD, field) * _camp_calm(x)
			heights[k] = h + open * (noise.get_noise_2d(x, y) * amount + fine.get_noise_2d(x, y) * amount * 0.35)
	_add_pocks()


## 0 over the camp (its tents and guns stand level), 1 from the reserve
## line's rear on.
static func _camp_calm(x: float) -> float:
	return smoothstep(-40.0, Config.XS[0] - 25.0, x)


## Old shell holes everywhere: overlapping bowls with raised lips, thickest
## in no man's land, thinning behind the lines, none in the camp.
static func _add_pocks() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1917
	var placed := 0
	var tries := 0
	while placed < POCKS and tries < POCKS * 6:
		tries += 1
		var at := Vector2(random.randf_range(REGION.position.x, REGION.end.x), random.randf_range(REGION.position.y, REGION.end.y))
		var field := 1.0 - smoothstep(0.0, 80.0, maxf(Config.XS[2] - at.x, at.x - Config.XS[3]))
		if random.randf() > lerpf(0.4, 1.0, field) * _camp_calm(at.x):
			continue
		placed += 1
		var radius := lerpf(POCK_RADIUS.x, POCK_RADIUS.y, pow(random.randf(), 1.6))
		var depth := radius * random.randf_range(0.11, 0.17)
		var reach := radius * 1.45
		for j in range(maxi(0, floori((at.y - reach - REGION.position.y) / STEP)), mini(ny, ceili((at.y + reach - REGION.position.y) / STEP) + 1)):
			for i in range(maxi(0, floori((at.x - reach - REGION.position.x) / STEP)), mini(nx, ceili((at.x + reach - REGION.position.x) / STEP) + 1)):
				var k := j * nx + i
				if surface[k] <= 0.0:
					continue
				var p := Vector2(REGION.position.x + i * STEP, REGION.position.y + j * STEP)
				var r := p.distance_to(at) / radius
				if r > 1.45:
					continue
				var dip := -depth * (1.0 - smoothstep(0.0, 1.0, r)) + 0.35 * depth * exp(-pow((r - 1.05) / 0.22, 2.0))
				heights[k] += dip * surface[k]


## The shell holes to sink into the ground (the field's painted holes and
## the craters), largest kept when there are more than the shader takes.
static func set_holes(list: Array) -> void:
	var chosen := list
	if chosen.size() > MAX_HOLES:
		chosen = list.duplicate()
		chosen.sort_custom(func(a, b): return a[2] > b[2])
		chosen = chosen.slice(0, MAX_HOLES)
	holes = PackedVector4Array()
	_buckets = {}
	for h in chosen:
		var v := Vector4(h[0], h[1], h[2], h[3])
		holes.append(v)
		var reach := v.z * 1.4
		for bx in range(floori((v.x - reach) / BUCKET), floori((v.x + reach) / BUCKET) + 1):
			for by in range(floori((v.y - reach) / BUCKET), floori((v.y + reach) / BUCKET) + 1):
				var key := Vector2i(bx, by)
				if not _buckets.has(key):
					_buckets[key] = []
				_buckets[key].append(v)


## How far the ground at p is sunk (or raised, on a lip) by shell holes, in
## map height units, before the open-ground mask (same as the shader).
static func hole_dip(p: Vector2) -> float:
	var list: Array = _buckets.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), [])
	var dip := 0.0
	for v in list:
		var q := Vector2((p.x - v.x) / v.z, (p.y - v.y) / v.w)
		var r := q.length()
		if r > 1.45:
			continue
		var d: float = HOLE_DEPTH * v.z
		dip += -d * (1.0 - smoothstep(0.0, 1.0, r)) + HOLE_RIM * d * exp(-pow((r - 1.08) / 0.17, 2.0))
	return clampf(dip, -9.0, 3.0)


## Where shells have broken trenches, banks and connections: each
## {x, y, radius, bowl, fill, seed}. The walls there are blown out to a bowl
## and their earth lies on the floor, `fill` units deep in the middle.
static var breaches: Array = []
static var _breach_buckets := {}
## Counts up whenever `breaches` changes.
static var breach_version := 0
const MAX_BREACHES := 64
## Shell holes this near the middle of a connection's break are part of it.
const SITE_REACH := 38.0


## How far a hole is filled, in steps coarse enough to repaint for.
static func mend_stage(c: Dictionary) -> float:
	return floorf(clampf(float(c.get("mend", 0.0)), 0.0, 1.0) * 6.0) / 6.0


## Whether a shell hole broke into the works rather than open ground.
static func breaks_works(c: Dictionary) -> bool:
	if c.get("old", false) or float(c.radius) < 9.0:
		return false
	for k in 9:
		var p := Vector2(c.x, c.y)
		if k > 0:
			p += Vector2(float(c.radius) * 0.75, 0.0).rotated(k * PI / 4.0)
		if surface_at(p) < 0.35:
			return true
	return false


## Whether a shell hole lies in the break of a connection, which is drawn (and
## cleared, once repaired) with the connection itself.
static func in_link_site(p: Vector2, sites: Array) -> bool:
	for s in sites:
		if p.distance_to(s) < SITE_REACH:
			return true
	return false


static func link_sites() -> Array:
	var out: Array = []
	for i in Game.G.links.size():
		if i != Game.G.F:
			for site in MapArt.damage_sites(i):
				out.append(Vector2(site.x, site.y))
	return out


## Works out the breaches from the shell holes and the connections' damage.
static func find_breaches() -> void:
	var list: Array = []
	for i in Game.G.links.size():
		if i == Game.G.F:
			continue
		for site in MapArt.damage_sites(i):
			var hp := MapArt.route_hp(i, site.kind)
			if MapArt.damage_shown(i, hp):
				list.append_array(MapArt.link_breaches(site, hp, i))
	var sites := link_sites()
	for k in range(Game.G.craters.size() - 1, -1, -1):
		if list.size() >= MAX_BREACHES:
			break
		var c: Dictionary = Game.G.craters[k]
		if breaks_works(c) and not in_link_site(Vector2(c.x, c.y), sites):
			# As men fill it the hole closes in and its walls come up, by stages.
			var open := 1.0 - mend_stage(c)
			list.append({"x": float(c.x), "y": float(c.y), "radius": float(c.radius) * 1.3 * (0.45 + 0.55 * open),
				"bowl": float(c.radius) * 0.68 * open, "fill": 2.6 * open, "seed": float(int(c.seed) % 628) / 100.0})
	if list == breaches:
		return
	breaches = list
	breach_version += 1
	_breach_buckets = {}
	for b in breaches:
		var reach: float = b.radius * 1.2
		for bx in range(floori((b.x - reach) / BUCKET), floori((b.x + reach) / BUCKET) + 1):
			for by in range(floori((b.y - reach) / BUCKET), floori((b.y + reach) / BUCKET) + 1):
				var key := Vector2i(bx, by)
				if not _breach_buckets.has(key):
					_breach_buckets[key] = []
				_breach_buckets[key].append(b)


## How far out from a breach's middle p is, 1 at its ragged edge.
static func breach_radius(b: Dictionary, p: Vector2) -> float:
	var q := Vector2(p.x - b.x, p.y - b.y)
	var a := 0.0 if q.length() < 0.01 else q.angle()
	return q.length() / (float(b.radius) * (1.0 + 0.1 * sin(3.0 * a + b.seed) + 0.06 * sin(5.0 * a + 2.0 * b.seed)))


## Whether p lies in a breach, within `edge` of its radius.
static func in_breach(p: Vector2, edge := 0.85) -> bool:
	for b in _breach_buckets.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		if breach_radius(b, p) < edge:
			return true
	return false


## The ground at p, `h` high when whole, as the breaches leave it (the same
## sums as the shader).
static func broken(p: Vector2, h: float) -> float:
	var low := INF
	var high := -INF
	for b in _breach_buckets.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		var r := breach_radius(b, p)
		if r >= 1.02:
			continue
		low = minf(low, -b.bowl * (1.0 - smoothstep(0.1, 1.0, r)) + 4.0 * smoothstep(0.62, 1.02, r))
		high = maxf(high, -15.0 + b.fill * (1.0 - smoothstep(0.3, 1.0, r)))
	return maxf(minf(h, low), high)


## How open the ground is at p (0 in trenches).
static func surface_at(p: Vector2) -> float:
	if surface.is_empty():
		return 0.0
	var fx := clampf((p.x - REGION.position.x) / STEP, 0.0, nx - 1.001)
	var fy := clampf((p.y - REGION.position.y) / STEP, 0.0, ny - 1.001)
	var i := floori(fx)
	var j := floori(fy)
	var tx := fx - i
	var ty := fy - j
	var M := surface
	return (M[j * nx + i] * (1 - tx) + M[j * nx + i + 1] * tx) * (1 - ty) + (M[(j + 1) * nx + i] * (1 - tx) + M[(j + 1) * nx + i + 1] * tx) * ty


## The ground's grid points as the shader takes them (SHAPE), and how many
## times they have been laid out.
static var grid_vertices := PackedVector3Array()
static var grid_colours := PackedColorArray()
static var version := 0


## The relief mesh with the original's light at each vertex.
static func build() -> ArrayMesh:
	var count := nx * ny
	var vertices := PackedVector3Array()
	vertices.resize(count)
	var uvs := PackedVector2Array()
	uvs.resize(count)
	var colours := PackedColorArray()
	colours.resize(count)
	var H := heights
	for j in ny:
		for i in nx:
			var k := j * nx + i
			var x := REGION.position.x + i * STEP
			var y := REGION.position.y + j * STEP
			vertices[k] = level(x, y, H[k] * LIFT)
			uvs[k] = Vector2((x - REGION.position.x) / REGION.size.x, (y - REGION.position.y) / REGION.size.y)
			var dx := (H[j * nx + mini(nx - 1, i + 1)] - H[j * nx + maxi(0, i - 1)]) / (STEP * 2)
			var dy := (H[mini(ny - 1, j + 1) * nx + i] - H[maxi(0, j - 1) * nx + i]) / (STEP * 2)
			# The slope for the shader's light (G, B: rise per map unit, +-2), and
			# in alpha how open the ground is, which the shader sinks into shell holes.
			colours[k] = Color(1.0, clampf(dx * 0.25 + 0.5, 0.0, 1.0), clampf(dy * 0.25 + 0.5, 0.0, 1.0), surface[k] if surface.size() == count else 0.0)
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (ny - 1) * 6)
	var n := 0
	for j in ny - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			indices[n] = a
			indices[n + 1] = b
			indices[n + 2] = c
			indices[n + 3] = b
			indices[n + 4] = d
			indices[n + 5] = c
			n += 6
	grid_vertices = vertices.duplicate()
	grid_colours = colours.duplicate()
	version += 1
	for j in ny:
		for i: int in ([0, nx - 1] if j > 0 and j < ny - 1 else range(nx)):
			var out := Vector2(int(i == nx - 1) - int(i == 0), int(j == ny - 1) - int(j == 0)) * APRON
			vertices[j * nx + i] += level(out.x, out.y)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	_add_water_sheet(vertices, uvs, colours, indices)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The sheet of water: the trenches' own grid squares over again, marked for
## the shader (COLOR.r = 0), which lays them flat at the water's level.
static func _add_water_sheet(vertices: PackedVector3Array, uvs: PackedVector2Array, colours: PackedColorArray, indices: PackedInt32Array) -> void:
	var H := heights
	var copy := {}
	for j in ny - 1:
		for i in nx - 1:
			var a := j * nx + i
			if minf(minf(H[a], H[a + 1]), minf(H[a + nx], H[a + nx + 1])) > WATER_TOP:
				continue
			for k: int in [a, a + 1, a + nx, a + 1, a + nx + 1, a + nx]:
				if not copy.has(k):
					copy[k] = vertices.size()
					vertices.append(vertices[k])
					uvs.append(uvs[k])
					colours.append(Color(0.0, 0.5, 0.5, 0.0))
				indices.append(copy[k])


static func make_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	GroundStyle.set_camera(material)
	material.set_shader_parameter("pixel", GroundStyle.PIXEL)
	for name in GroundStyle.MATERIALS:
		material.set_shader_parameter("tex_" + name, GroundStyle.texture(name))
	return material


## Ground height at a map point above the land, in map units (battlefieldGroundHeight), with
## the works as the shells have left them.
static func relief_at(p: Vector2) -> float:
	return broken(p, whole_relief_at(p)) if not breaches.is_empty() else whole_relief_at(p)


static func whole_relief_at(p: Vector2) -> float:
	if heights.is_empty():
		return 0.0
	var fx := (p.x - REGION.position.x) / STEP
	var fy := (p.y - REGION.position.y) / STEP
	if fx < 0 or fy < 0 or fx > nx - 1 or fy > ny - 1:
		return 0.0
	var i := mini(nx - 2, floori(fx))
	var j := mini(ny - 2, floori(fy))
	var tx := fx - i
	var ty := fy - j
	var H := heights
	return (H[j * nx + i] * (1 - tx) + H[j * nx + i + 1] * tx) * (1 - ty) + (H[(j + 1) * nx + i] * (1 - tx) + H[(j + 1) * nx + i + 1] * tx) * ty


## World height of the ground at a map point above the land (for placing soldiers and props).
static func height_at(p: Vector2, _fire: Array = [], _links: Array = []) -> float:
	var h := whole_relief_at(p)
	if not holes.is_empty():
		h += hole_dip(p) * surface_at(p)
	if not breaches.is_empty():
		h = broken(p, h)
	return h * LIFT
