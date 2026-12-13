class_name SoldierView
extends Node3D
## One soldier on the battlefield: his sprite, ground shadow and selection ring,
## and the cigarette and smoke of a man having a smoke in a quiet trench.
## The sprite always faces the camera, like the original's upright figures.

const S := TrenchTerrain.S
## The smoke cue (activitySvg): puffs rise from the cigarette in five steps over
## 2.8 s, staggered. Positions in map units from the soldier's centre, up negative.
const PUFFS := [[6.0, -15.0, 2.2, 0.0], [9.0, -20.0, 2.8, 0.8], [12.0, -26.0, 3.2, 1.6]]
const PUFF_CYCLE := 2.8

static var _frames: Dictionary = {}
static var _sheet_images: Dictionary = {}

## The original's walker (soldier-rendering.js, walkerGeometry): the legs are
## drawn from the distance walked, so the planted foot stays put on the ground
## while the other swings through, and the body bobs. One stride is 22 units.
const STRIDE := 22.0
const WALK_PHASES := 12
## Leaning of the stride for travel up or down the map (gait.dy), in steps.
const WALK_SLANTS := [-1.0, -0.5, 0.0, 0.5, 1.0]
const WALK_ART := {
	"blue": {"torso": [566, 75, 239, 189], "scale": 334.0, "x": -7.846, "hip": -1.3,
		"cloth": "#494523", "shade": "#333116", "outline": "#25230e", "boot": "#25230e"},
	"red": {"torso": [576, 55, 209, 213], "scale": 366.0, "x": -6.231, "hip": -0.7,
		"cloth": "#5b5957", "shade": "#464441", "outline": "#292827", "boot": "#292827"},
}
static var _outlined: Dictionary = {}
## The selection glow by colour mode (--mw-select).
const SELECT_COLOURS := {"off": Color("#f1d77a"), "deuteranopia": Color("#f2edb6"), "protanopia": Color("#f2edb6"), "tritanopia": Color("#f7e3bd")}
## Texels added round each frame for the outline and glow.
const PAD := 6
const INK := Color("#171914")
static var _shadow_mesh: Mesh
static var _shadow_material: StandardMaterial3D
static var _ring_mesh: Mesh
static var _ring_material: StandardMaterial3D
static var _dot: Texture2D

var soldier_id := 0
var sprite: Sprite3D
var shadow: MeshInstance3D
var ring: MeshInstance3D
var _frame_key := ""
var _flip := false
## Distance walked into the current stride, and the smoothed travel direction (soldierGait).
var _gait_distance := 0.0
var _gait_dir := Vector2(1, 0)
var _gait_last := Vector2.INF
var _smoke: Node3D
var _selected := false
var _shown_selected := false
## The selected soldier's rounds and morale, under his feet (troopSvg).
var _status: Label3D
var _smoke_clock := 0.0


## Texture and placement for one sprite frame.
static func frame(key: String) -> Dictionary:
	if _frames.has(key):
		return _frames[key]
	var sheet_key := "gunner" if key.ends_with("gunner") else ("march" if key.contains("march") else key.get_slice("-", 0))
	var sheet: String = Config.SOLDIER_SHEETS[sheet_key]
	var vb: Array = Config.FRAME_VIEWBOX[key]
	var m: Array = Config.FRAME_METRICS[key]
	var atlas := AtlasTexture.new()
	atlas.atlas = load(sheet)
	atlas.region = Rect2(vb[0] / Config.SHEET_SCALE, vb[1] / Config.SHEET_SCALE, vb[2] / Config.SHEET_SCALE, vb[3] / Config.SHEET_SCALE)
	var map_per_pixel: float = m[3] / (vb[3] / Config.SHEET_SCALE)
	# Centre of the frame relative to the feet, in sprite pixels (y up).
	var centre := Vector2(m[0] + m[2] * 0.5, -(m[1] + m[3] * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {
		"texture": atlas,
		"pixel_size": S * map_per_pixel,
		"offset": centre / map_per_pixel,
	}
	return _frames[key]


## An enemy rifleman firing from his fire step, as the player sees him over
## the parapet: only his helmet, shoulders and rifle. The frame's anchor is
## the bottom of the cut, which stands on the parapet's top.
const PEEK_HEIGHT := 13.0


static func peek_frame(team: String) -> Dictionary:
	var key := team + "-peek"
	if _frames.has(key):
		return _frames[key]
	var vb: Array = Config.FRAME_VIEWBOX[team + "-ready"]
	var m: Array = Config.FRAME_METRICS[team + "-ready"]
	var sheet := _sheet_image(Config.SOLDIER_SHEETS[team])
	var region := Rect2i(roundi(vb[0] / Config.SHEET_SCALE), roundi(vb[1] / Config.SHEET_SCALE), roundi(vb[2] / Config.SHEET_SCALE), roundi(vb[3] / Config.SHEET_SCALE))
	var map_per_pixel: float = m[3] / region.size.y
	region.size.y = roundi(PEEK_HEIGHT / map_per_pixel)
	var image := sheet.get_region(region)
	_frames[key] = {
		"texture": ImageTexture.create_from_image(image),
		"pixel_size": S * map_per_pixel,
		"offset": Vector2((m[0] + m[2] * 0.5) / map_per_pixel, region.size.y * 0.5),
	}
	return _frames[key]


static func _sheet_image(path: String) -> Image:
	if not _sheet_images.has(path):
		var image: Image = load(path).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		_sheet_images[path] = image
	return _sheet_images[path]


## Leg geometry for one phase of the stride (walkerGeometry), in map units.
static func _walker_legs(art: Dictionary, phase: float, horizontal: float, vertical: float) -> Dictionary:
	var bob := -0.6 * absf(sin(phase * TAU))
	var legs := {}
	for near in [false, true]:
		var step := fmod(phase + (0.0 if near else 0.5), 1.0)
		var swing := step >= 0.5
		var t := (step - 0.5) * 2.0 if swing else step * 2.0
		var along := -5.5 + 11.0 * t * t * (3.0 - 2.0 * t) if swing else 5.5 - 11.0 * t
		var lift := 2.9 * sin(t * PI) if swing else 0.0
		var hip: float = art.hip
		var foot_x := hip + (1.4 if near else -1.4) + along * horizontal
		var floor_y := 15.3 + along * vertical * 0.67 - lift
		var knee_x := hip + (foot_x - hip) * 0.54 + (1.65 if swing else 0.45)
		legs["near" if near else "far"] = {
			"seam": "M%.2f %.2fL%.2f %.2f %.2f %.2f" % [hip + (0.8 if near else -0.8), 1.0 + bob, knee_x, (1.0 + floor_y) / 2.0, foot_x, floor_y - 0.6],
			"boot": "M%.2f %.2fh3.6" % [foot_x - 1.2, floor_y],
		}
	legs.bob = bob
	return legs


## One walking frame: the original's legs for this phase and slant, with the
## upper body of the walk (rifle ready) or of the march (rifle at the slope).
static func walker_frame(team: String, gait: String, phase_index: int, slant_index: int) -> Dictionary:
	var key := "walker/%s/%s/%d/%d" % [team, gait, phase_index, slant_index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var k: float = art.scale / Config.SHEET_SCALE / 34.0
	var vertical: float = WALK_SLANTS[slant_index]
	var horizontal := sqrt(maxf(0.0, 1.0 - vertical * vertical))
	var legs := _walker_legs(art, float(phase_index) / WALK_PHASES, horizontal, vertical)
	# The upper body, cut off at the hips.
	var torso: Image
	var torso_at: Vector2
	if gait == "march":
		var vb: Array = Config.FRAME_VIEWBOX[team + "-march1"]
		var m: Array = Config.FRAME_METRICS[team + "-march1"]
		var hip_y: float = -17.0 + art.torso[3] * 34.0 / art.scale
		var sheet := _sheet_image(Config.SOLDIER_SHEETS.march)
		var rows := roundi((hip_y - m[1]) * k)
		torso = sheet.get_region(Rect2i(roundi(vb[0] / 4.0), roundi(vb[1] / 4.0), roundi(vb[2] / 4.0), rows))
		torso_at = Vector2(m[0], m[1])
	else:
		var tb: Array = art.torso
		var sheet := _sheet_image(Config.SOLDIER_SHEETS[team])
		torso = sheet.get_region(Rect2i(roundi(tb[0] / 4.0), roundi(tb[1] / 4.0), roundi(tb[2] / 4.0), roundi(tb[3] / 4.0)))
		torso_at = Vector2(art.x, -17.0)
	var torso_size := Vector2(torso.get_width(), torso.get_height()) / k
	var left := minf(torso_at.x, art.hip - 10.0)
	var right := maxf(torso_at.x + torso_size.x, art.hip + 10.0)
	var top := torso_at.y - 1.0
	var rect := Rect2(left, top, right - left, 17.6 - top)
	var w := ceili(rect.size.x * k)
	var h := ceili(rect.size.y * k)
	var paths := ""
	for side in ["far", "near"]:
		var leg: Dictionary = legs[side]
		paths += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"3.55\"/>" % [leg.seam, art.outline]
		paths += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"2\"/>" % [leg.seam, art.shade if side == "far" else art.cloth]
		paths += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"2.2\"/>" % [leg.boot, art.boot]
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%.3f %.3f %.3f %.3f\" width=\"%d\" height=\"%d\"><g fill=\"none\" stroke-linejoin=\"round\">%s</g></svg>" % [
		rect.position.x, rect.position.y, rect.size.x, rect.size.y, w, h, paths]
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	image.convert(Image.FORMAT_RGBA8)
	var at := Vector2i(roundi((torso_at.x - rect.position.x) * k), roundi((torso_at.y + legs.bob - rect.position.y) * k))
	image.blend_rect(torso, Rect2i(Vector2i.ZERO, torso.get_size()), at)
	var map_per_pixel := 1.0 / k
	var centre := Vector2(rect.position.x + rect.size.x * 0.5, -(rect.position.y + rect.size.y * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {
		"texture": ImageTexture.create_from_image(image),
		"pixel_size": S * map_per_pixel,
		"offset": centre / map_per_pixel,
	}
	return _frames[key]


## Climbing a trench ladder, seen side-on: hands and feet go up the rungs
## in turn (near hand with far foot), the rifle slung across the back. Eight
## phases make one full cycle of two rungs. In walker units, y down, the
## ladder leaning away toward the enemy on the right.
const CLIMB_PHASES := 8
const CLIMB_SKIN := "#c9a27e"
const CLIMB_HELMET := {"blue": "#66643c", "red": "#6c6e68"}


## The joint between a and b for limbs of length l1 and l2, bent to `bend`.
static func _joint(a: Vector2, b: Vector2, l1: float, l2: float, bend: float) -> Vector2:
	var d := clampf(a.distance_to(b), 0.01, l1 + l2 - 0.01)
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var high := sqrt(maxf(0.0, l1 * l1 - along * along))
	var dir := (b - a) / maxf(0.01, a.distance_to(b))
	return a + dir * along + Vector2(-dir.y, dir.x) * high * bend


## Where a hand or foot is on the ladder at phase u: it grips and is pushed
## down as the body rises, then reaches up to the next rung.
static func _climb_reach(u: float, high: float, low: float) -> float:
	if u < 0.72:
		return lerpf(high, low, u / 0.72)
	var t := (u - 0.72) / 0.28
	return lerpf(low, high, t * t * (3.0 - 2.0 * t))


static func _rung_x(y: float) -> float:
	return 4.6 - y * 0.22


# ---------- work strokes (soldier-rendering.js workFrameArt) ----------

const WORK_FRAMES := 32
## Per task: [phase, lean, hand x, hand y, tool angle] keys.
const WORK_STROKES := {
	"dig": [[0, 3, 2, -4, 44], [.19, 11, 4, -2, 56], [.34, 20, 4, 1, 62], [.42, 18, 4, 1, 61], [.62, 4, 1, -4, 23], [.73, -5, 1, -5, -13], [.83, 0, 1, -4, 20], [.91, 3, 2, -4, 44], [1, 3, 2, -4, 44]],
	"hammer": [[0, 4, 3, -3, 5], [.27, -5, 2, -7, -53], [.34, -6, 2, -7, -58], [.45, 15, 5, 0, 30], [.54, 12, 4, -1, 26], [.77, 4, 3, -3, 5], [1, 4, 3, -3, 5]],
}
static var _work_base := {}


## The rifle-free crew sprite as a PNG for the work frames' SVG.
static func _work_base_uri(team: String) -> String:
	if not _work_base.has(team):
		var vb: Array = Config.FRAME_VIEWBOX[team + "-gunner"]
		var sheet := _sheet_image(Config.SOLDIER_SHEETS["gunner"])
		var region := Rect2i(roundi(vb[0] / Config.SHEET_SCALE), roundi(vb[1] / Config.SHEET_SCALE), roundi(vb[2] / Config.SHEET_SCALE), roundi(vb[3] / Config.SHEET_SCALE))
		_work_base[team] = "data:image/png;base64," + Marshalls.raw_to_base64(sheet.get_region(region).save_png_to_buffer())
	return _work_base[team]


## Ports workFrameArt(): the crew figure, its torso leaning into a spade or a
## mallet stroke, both hands on the handle, soil lifted and tossed.
static func work_frame(team: String, task: String, index: int) -> Dictionary:
	var key := "work/%s/%s/%d" % [team, task, index]
	if _frames.has(key):
		return _frames[key]
	var phase := float(index) / WORK_FRAMES
	var keys: Array = WORK_STROKES[task]
	var next := 1
	while next < keys.size() - 1 and keys[next][0] <= phase:
		next += 1
	var a: Array = keys[next - 1]
	var b: Array = keys[next]
	var t: float = (phase - a[0]) / (b[0] - a[0])
	var ease: float = t * t * (3.0 - 2.0 * t)
	var v := []
	for i in range(1, 5):
		v.append(a[i] + (b[i] - a[i]) * ease)
	var lean: float = v[0]
	var x: float = v[1]
	var y: float = v[2]
	var angle: float = v[3]
	var rad := deg_to_rad(angle)
	var grip := Vector2(x + 6.0 * cos(rad), y + 6.0 * sin(rad))
	var cloth := "#555135" if team == "blue" else "#595858"
	var skin := "#d1c094" if team == "blue" else "#d3c3a3"
	var shoulder_x := -1.0 + sin(deg_to_rad(lean)) * 8.0
	var tool := "<path d=\"M13 -1.7H17L19 0 17 2H13Z\" fill=\"#878471\" stroke=\"#403f33\"/>" if task == "dig" \
		else "<rect x=\"10\" y=\"-3\" width=\"4\" height=\"6\" fill=\"#797164\" stroke=\"#423b30\"/>"
	var reach := 15 if task == "dig" else 11
	var soil := ""
	if task == "dig" and phase >= 0.42 and phase < 0.72:
		soil = "<path d=\"M14 -2l2 -2 2 1v2h-4Z\" transform=\"translate(%.2f %.2f) rotate(%.2f)\" fill=\"#947453\"/>" % [x, y, angle]
	elif task == "dig" and phase >= 0.72 and phase < 0.94:
		var toss := (phase - 0.72) / 0.22
		soil = "<g transform=\"translate(%.2f %.2f)\" fill=\"#997754\" opacity=\"%.2f\"><rect width=\"2.5\" height=\"2\"/><rect x=\"-2\" y=\"2\" width=\"1.4\" height=\"1.4\"/></g>" % [
			18.0 + 7.0 * toss, -9.0 - 5.0 * toss + 23.0 * toss * toss, 1.0 - toss * toss]
	var m: Array = Config.FRAME_METRICS[team + "-gunner"]
	var base := "<image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/>" % [_work_base_uri(team), m[0], m[1], m[2], m[3]]
	var arms := "M%.2f -6L-2 0 %.2f %.2fM%.2f -5L1 1 %.2f %.2f" % [shoulder_x, x, y, shoulder_x, grip.x, grip.y]
	var body := "<defs><clipPath id=\"legs\"><rect x=\"-12\" y=\"3\" width=\"26\" height=\"16\"/></clipPath><clipPath id=\"torso\"><path d=\"M-12 -18H13V-5H1V3.6H-12Z\"/></clipPath></defs>"
	body += "<g clip-path=\"url(#legs)\">%s</g>" % base
	body += "<g transform=\"rotate(%.2f -2 3)\"><g clip-path=\"url(#torso)\">%s</g></g>" % [lean, base]
	if task == "hammer":
		body += "<path d=\"M15 6v9\" stroke=\"#705337\" stroke-width=\"2.2\"/>"
	body += "<g transform=\"translate(%.2f %.2f) rotate(%.2f)\"><path d=\"M-2 0H%d\" stroke=\"#3d3022\" stroke-width=\"2\"/><path d=\"M-2 0H%d\" stroke=\"#ae8958\" stroke-width=\"1.1\"/>%s</g>" % [x, y, angle, reach, reach, tool]
	body += "<path d=\"%s\" fill=\"none\" stroke=\"#302e25\" stroke-width=\"3.3\" stroke-linejoin=\"bevel\"/>" % arms
	body += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"2.1\"/>" % [arms, cloth]
	body += "<g fill=\"%s\"><rect x=\"%.2f\" y=\"%.2f\" width=\"2\" height=\"2\"/><rect x=\"%.2f\" y=\"%.2f\" width=\"2\" height=\"2\"/></g>%s" % [skin, x - 1, y - 1, grip.x - 1, grip.y - 1, soil]
	var rect := Rect2(-12.0, -18.0, 39.0, 38.0)
	var k: float = WALK_ART[team].scale / Config.SHEET_SCALE / 34.0
	var w := ceili(rect.size.x * k)
	var h := ceili(rect.size.y * k)
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" viewBox=\"%.3f %.3f %.3f %.3f\" width=\"%d\" height=\"%d\">%s</svg>" % [
		rect.position.x, rect.position.y, rect.size.x, rect.size.y, w, h, body]
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	image.convert(Image.FORMAT_RGBA8)
	var map_per_pixel := 1.0 / k
	var centre := Vector2(rect.position.x + rect.size.x * 0.5, -(rect.position.y + rect.size.y * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {
		"texture": ImageTexture.create_from_image(image),
		"pixel_size": S * map_per_pixel,
		"offset": centre / map_per_pixel,
	}
	return _frames[key]


static func climb_frame(team: String, phase_index: int) -> Dictionary:
	var key := "climb/%s/%d" % [team, phase_index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var k: float = art.scale / Config.SHEET_SCALE / 34.0
	var p := float(phase_index) / CLIMB_PHASES
	var hip := Vector2(-0.6, 0.8)
	var shoulder := Vector2(1.9, -10.2)
	var limbs := {}
	for near in [false, true]:
		var u := fmod(p + (0.0 if near else 0.5), 1.0)
		var hand_y := _climb_reach(u, -19.0, -11.5)
		var hand := Vector2(_rung_x(hand_y) + 0.4, hand_y)
		var elbow := _joint(shoulder, hand, 5.6, 5.8, 1.0)
		# The foot moves with the other hand.
		var w := fmod(u + 0.5, 1.0)
		var foot_y := _climb_reach(w, 5.0, 15.4)
		var foot := Vector2(_rung_x(foot_y) - 1.6, foot_y)
		var knee := _joint(hip, foot, 8.2, 8.0, -1.0)
		limbs[near] = {"hand": hand, "elbow": elbow, "foot": foot, "knee": knee}
	var rect := Rect2(-9.0, -21.0, 22.0, 38.6)
	var out := PackedStringArray()
	var line := func(pts: Array, colour: String, width: float) -> void:
		var d := "M%.2f %.2f" % [pts[0].x, pts[0].y]
		for i in range(1, pts.size()):
			d += "L%.2f %.2f" % [pts[i].x, pts[i].y]
		out.append("<path d=\"%s\" stroke=\"%s\" stroke-width=\"%.2f\"/>" % [d, colour, width])
	var leg := func(l: Dictionary, colour: String) -> void:
		line.call([hip, l.knee, l.foot], art.outline, 3.6)
		line.call([hip, l.knee, l.foot], colour, 2.1)
		line.call([l.foot + Vector2(-1.4, 0.2), l.foot + Vector2(2.4, 0.2)], art.boot, 2.3)
	var arm := func(l: Dictionary, colour: String) -> void:
		line.call([shoulder, l.elbow, l.hand], art.outline, 3.2)
		line.call([shoulder, l.elbow, l.hand], colour, 1.8)
		out.append("<circle cx=\"%.2f\" cy=\"%.2f\" r=\"1.05\" fill=\"%s\" stroke=\"%s\" stroke-width=\".5\"/>" % [l.hand.x, l.hand.y, CLIMB_SKIN, art.outline])
	arm.call(limbs[false], art.shade)
	leg.call(limbs[false], art.shade)
	# The rifle slung across the back, muzzle up behind the shoulder.
	line.call([Vector2(-4.4, -15.5), Vector2(1.2, 5.0)], "#1c1610", 2.0)
	line.call([Vector2(-4.4, -15.5), Vector2(1.2, 5.0)], "#5a4127", 1.0)
	# The haversack and the body, leaning in to the ladder.
	out.append("<rect x=\"-4.6\" y=\"-7.6\" width=\"3.4\" height=\"5.2\" rx=\"1\" fill=\"%s\" stroke=\"%s\" stroke-width=\".7\" transform=\"rotate(13 -2.9 -5)\"/>" % [art.shade, art.outline])
	line.call([hip, shoulder], art.outline, 7.4)
	line.call([hip, shoulder], art.cloth, 6.0)
	leg.call(limbs[true], art.cloth)
	# Head turned up the ladder, under the helmet.
	var head := shoulder + Vector2(0.4, -3.6)
	out.append("<circle cx=\"%.2f\" cy=\"%.2f\" r=\"2.1\" fill=\"%s\" stroke=\"%s\" stroke-width=\".6\"/>" % [head.x + 0.4, head.y + 0.3, CLIMB_SKIN, art.outline])
	var helmet: String
	if team == "blue":
		helmet = "M%.2f %.2fQ%.2f %.2f %.2f %.2fZ" % [head.x - 4.2, head.y - 0.4, head.x, head.y - 5.6, head.x + 4.2, head.y - 0.4]
	else:
		helmet = "M%.2f %.2fL%.2f %.2fQ%.2f %.2f %.2f %.2fL%.2f %.2fZ" % [head.x - 2.9, head.y + 1.0, head.x - 2.7, head.y - 1.4, head.x, head.y - 4.8, head.x + 2.6, head.y - 1.4, head.x + 2.8, head.y - 0.4]
	out.append("<path d=\"%s\" fill=\"%s\" stroke=\"%s\" stroke-width=\".8\"/>" % [helmet, CLIMB_HELMET[team], art.outline])
	arm.call(limbs[true], art.cloth)
	var w := ceili(rect.size.x * k)
	var h := ceili(rect.size.y * k)
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%.3f %.3f %.3f %.3f\" width=\"%d\" height=\"%d\"><g fill=\"none\" stroke-linejoin=\"round\" stroke-linecap=\"round\">%s</g></svg>" % [
		rect.position.x, rect.position.y, rect.size.x, rect.size.y, w, h, "".join(out)]
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	image.convert(Image.FORMAT_RGBA8)
	var map_per_pixel := 1.0 / k
	var centre := Vector2(rect.position.x + rect.size.x * 0.5, -(rect.position.y + rect.size.y * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {
		"texture": ImageTexture.create_from_image(image),
		"pixel_size": S * map_per_pixel,
		"offset": centre / map_per_pixel,
	}
	return _frames[key]


## A frame with the original's battle-outline (a dark ink edge about .8 map
## units wide) and, when `glow` is set, the selection glow round it
## (drop-shadow(0 0 1px var(--mw-select))). Padded so nothing is clipped.
static func outlined(texture: Texture2D, map_per_texel: float, glow: Color = Color(0, 0, 0, 0)) -> Texture2D:
	var key := "%d/%s" % [texture.get_instance_id(), glow.to_html()]
	if _outlined.has(key):
		return _outlined[key]
	var source := texture.get_image()
	if source.is_compressed():
		source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	var w := source.get_width()
	var h := source.get_height()
	var out := Image.create(w + PAD * 2, h + PAD * 2, false, Image.FORMAT_RGBA8)
	var ink_r := maxf(1.0, 0.8 / map_per_texel)
	var glow_r := ink_r + 1.6 / map_per_texel
	var reach := mini(PAD, ceili(glow_r))
	var solid := PackedByteArray()
	solid.resize(w * h)
	for y in h:
		for x in w:
			solid[y * w + x] = 1 if source.get_pixel(x, y).a > 0.5 else 0
	# Distance to the figure, stamped out from its edge pixels only.
	var W := w + PAD * 2
	var H := h + PAD * 2
	var dist := PackedFloat32Array()
	dist.resize(W * H)
	dist.fill(99.0)
	var stamp: Array = []
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d := sqrt(dx * dx + dy * dy)
			if d <= glow_r:
				stamp.append(Vector3(dx, dy, d))
	for y in h:
		for x in w:
			if solid[y * w + x] == 0:
				continue
			var edge := x == 0 or y == 0 or x == w - 1 or y == h - 1 \
				or solid[y * w + x - 1] == 0 or solid[y * w + x + 1] == 0 or solid[(y - 1) * w + x] == 0 or solid[(y + 1) * w + x] == 0
			if not edge:
				continue
			for o in stamp:
				var k := (y + PAD + int(o.y)) * W + x + PAD + int(o.x)
				if o.z < dist[k]:
					dist[k] = o.z
	for y in H:
		for x in W:
			var best := dist[y * W + x]
			var c := Color(0, 0, 0, 0)
			if best <= ink_r:
				c = INK
			elif glow.a > 0.0 and best <= glow_r:
				c = Color(glow, glow.a * (1.0 - (best - ink_r) / (glow_r - ink_r)))
			var sx := x - PAD
			var sy := y - PAD
			if sx >= 0 and sy >= 0 and sx < w and sy < h:
				var p := source.get_pixel(sx, sy)
				if p.a > 0.0:
					c = c.blend(p)
			out.set_pixel(x, y, c)
	var result := ImageTexture.create_from_image(out)
	_outlined[key] = result
	return result


static func _shared_meshes() -> void:
	if _shadow_mesh:
		return
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.01
	disc.radial_segments = 20
	_shadow_mesh = disc
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.albedo_color = Color(0.118, 0.102, 0.082, 0.42)
	_shadow_material.no_depth_test = true
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.74
	torus.rings = 24
	torus.ring_segments = 4
	_ring_mesh = torus
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.albedo_color = Color("#f1d77a")
	_ring_material.no_depth_test = true
	_ring_material.render_priority = 2


func _init(id: int) -> void:
	soldier_id = id
	_shared_meshes()
	shadow = MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.scale = Vector3(0.9, 1.0, 0.45)
	shadow.position = Vector3(0.05, 0.01, 0.0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	ring = MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_material
	ring.scale = Vector3(1.0, 0.05, 0.6)
	ring.position.y = 0.03
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	sprite = Sprite3D.new()
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	set_upright(true)
	sprite.shaded = false
	sprite.double_sided = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)


## In the angled view a soldier stands upright in the ground, square to the
## camera and stretched by 1 / cos 52° so he shows at his full height: he
## stands on the trench floor and the trench walls hide what they would hide.
## The top-down view keeps a flat figure drawn over the ground.
func set_upright(on: bool) -> void:
	if on == (sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED) and sprite.has_meta("set"):
		return
	sprite.set_meta("set", true)
	if on:
		sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sprite.rotation = Vector3(0.0, CameraRig.YAW, 0.0)
		sprite.scale = Vector3(1.0, 1.0 / cos(CameraRig.ELEVATION), 1.0)
		sprite.no_depth_test = false
		sprite.render_priority = 0
	else:
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.rotation = Vector3.ZERO
		sprite.scale = Vector3.ONE
		sprite.no_depth_test = true
		sprite.render_priority = 1


## A small round texture for the smoke puffs and the cigarette's glow.
static func _dot_texture() -> Texture2D:
	if _dot == null:
		var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(4, 4))
				image.set_pixel(x, y, Color(1, 1, 1, 1.0 if d <= 3.6 else 0.0))
		_dot = ImageTexture.create_from_image(image)
	return _dot


static func _cue_sprite(colour: Color, size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = _dot_texture()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.double_sided = true
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.pixel_size = S * size / 8.0
	s.no_depth_test = true
	s.render_priority = 1
	s.modulate = colour
	s.set_meta("colour", colour)
	return s


func _build_smoke() -> void:
	_smoke = Node3D.new()
	add_child(_smoke)
	_smoke.add_child(_cue_sprite(Color("#d8c9a0"), 2.0))
	_smoke.add_child(_cue_sprite(Color("#e78b45"), 1.6))
	for p in PUFFS:
		_smoke.add_child(_cue_sprite(Color("#e1ded5"), p[2] * 2.0))


## Places the cigarette and puffs; offsets are in each sprite's own pixels.
func _update_smoke(on: bool, flip: bool, delta: float, light: Color) -> void:
	if not on:
		if _smoke != null:
			_smoke.visible = false
		return
	if _smoke == null:
		_build_smoke()
	_smoke.visible = true
	_smoke_clock += delta
	var dir := -1.0 if flip else 1.0
	var lift: float = Config.FEET_OFFSET + sprite.position.y / S
	var parts := _smoke.get_children()
	var places := [[2.0, -10.5], [4.5, -11.2]]
	for i in 2:
		var s: Sprite3D = parts[i]
		var scale := s.pixel_size / S
		s.offset = Vector2(places[i][0] * dir, lift - places[i][1]) / scale
		s.modulate = s.get_meta("colour") * light
	for i in PUFFS.size():
		var s: Sprite3D = parts[i + 2]
		var p: Array = PUFFS[i]
		var phase := floorf(fmod(_smoke_clock + p[3], PUFF_CYCLE) / PUFF_CYCLE * 5.0) / 5.0
		var scale := s.pixel_size / S
		s.offset = Vector2((p[0] + phase * 2.0) * dir, lift - p[1] + phase * 6.0) / scale
		var colour: Color = s.get_meta("colour") * light
		colour.a = 0.68 * (1.0 - phase)
		s.modulate = colour


## Updates the sprite from the soldier's state and position.
func refresh(s: Dictionary, pose: Dictionary, delta: float, light: Color) -> void:
	var colour := "blue" if s.side == 0 else "red"
	var key := colour + "-stand"
	# Duties pick a pose: prone sleepers, a man on a stretcher, a digger bent to work.
	var pose_frame: String = pose.get("frame", "")
	if pose.get("peek", false):
		key = colour + "-peek"
	elif pose.has("climb"):
		# About three and a half cycles (seven rungs) from fire step to parapet.
		key = "climb/%s/%d" % [colour, int(float(pose.climb) * 3.5 * CLIMB_PHASES) % CLIMB_PHASES]
	elif s.role == "mg":
		key = colour + "-gunner"
	elif pose_frame.begins_with("work/") and not pose.walk:
		# workPose(): a tool stroke on the battle clock, each man in his own time.
		var task := pose_frame.get_slice("/", 1)
		var period := (2.6 if task == "hammer" else 3.8) + (int(s.id) % 5) * 0.12
		var phase := fmod(Game.G.seconds / period + s.id * 0.371, 1.0)
		key = "work/%s/%s/%d" % [colour, task, int(phase * WORK_FRAMES)]
	elif pose_frame in ["prone", "stretcher"]:
		key = colour + "-" + pose_frame
	elif pose.walk:
		# Out of battle the men march with the rifle sloped on the shoulder.
		var phase := int(_gait_distance / STRIDE * WALK_PHASES) % WALK_PHASES
		var slant := clampi(roundi(_gait_dir.y * 2.0) + 2, 0, WALK_SLANTS.size() - 1)
		key = "walker/%s/%s/%d/%d" % [colour, "march" if marching(s) else "walk", phase, slant]
	elif s.wounded or pose_frame == "injured":
		key = colour + "-injured"
	elif pose_frame == "ready":
		key = colour + "-ready"
	_track_gait(Vector2(pose.x, pose.y), pose.walk)
	# Both sheets face right; the enemy is mirrored, and walkers turn to face their way.
	var flip: bool = (s.side == 1) != bool(pose.flip)
	if key != _frame_key or flip != _flip or _selected != _shown_selected:
		_frame_key = key
		_flip = flip
		_shown_selected = _selected
		var f: Dictionary
		if key.begins_with("climb/"):
			f = climb_frame(colour, int(key.get_slice("/", 2)))
		elif key.begins_with("work/"):
			f = work_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("walker/"):
			var part := key.split("/")
			f = walker_frame(part[1], part[2], int(part[3]), int(part[4]))
		elif key.ends_with("-peek"):
			f = peek_frame(colour)
		else:
			f = frame(key)
		var glow: Color = SELECT_COLOURS.get(UserSettings.colour_mode, SELECT_COLOURS.off) if _selected else Color(0, 0, 0, 0)
		sprite.texture = outlined(f.texture, f.pixel_size / S, glow)
		sprite.pixel_size = f.pixel_size
		sprite.flip_h = flip
		sprite.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
	sprite.modulate = light
	# An attacker dropping flat in the open for cover sinks low into the grass.
	sprite.position.y = -0.45 if pose.get("cover", false) else 0.0
	_update_status(s)
	var idle = Game.life.visible_idle(s) if s.side == 0 and s.alive and s.role == "line" else null
	_update_smoke(idle != null and idle.kind == "smoke" and not pose.walk, flip, delta, light)


## Follows the distance walked (soldierGait): a stride advances with the
## ground covered, so feet stay planted whatever the walking speed.
func _track_gait(at: Vector2, walking: bool) -> void:
	if not walking or _gait_last == Vector2.INF:
		_gait_last = at
		_gait_distance = 0.0
		return
	var d := at - _gait_last
	var distance := d.length()
	if distance > 0.01 and distance <= 24.0:
		_gait_distance = fmod(_gait_distance + distance, STRIDE)
		var blend := minf(1.0, distance / 3.0)
		_gait_dir += (d / distance - _gait_dir) * blend
	elif distance > 24.0:
		_gait_distance = 0.0
	_gait_last = at


## Walking out of battle: no assault, raid or attack forming, and the man is
## not one of the wave, a raider, a straggler falling back or a casualty.
static func marching(s: Dictionary) -> bool:
	var G := Game.G
	if G.assault[0] != null or G.assault[1] != null or G.attackPending or G.raid != null or G.eraid != null:
		return false
	return not s.get("wounded", false) and not (s.role in ["assault", "assaultAssembly", "retreat", "raid"])


## The original hides the ring and outlines the figure in the selection colour.
func set_selected(selected: bool) -> void:
	_selected = selected
	ring.visible = false
	if _status != null:
		_status.visible = selected


func _update_status(s: Dictionary) -> void:
	if not _selected or s.side != 0:
		if _status != null:
			_status.visible = false
		return
	if _status == null:
		_status = Label3D.new()
		_status.font_size = 40
		_status.pixel_size = 0.01
		_status.outline_size = 10
		_status.modulate = Color("#f1e3b9")
		_status.outline_modulate = Color("#24241d")
		_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status.no_depth_test = true
		_status.render_priority = 2
		_status.outline_render_priority = 1
		# Eleven map units below the feet (y 28 from the centre).
		_status.offset = Vector2(0, -11.0 * S / _status.pixel_size)
		add_child(_status)
	_status.visible = true
	_status.text = "MG crew" if s.role == "mg" else "%d/10 · %d%% morale" % [s.rounds, roundi(Game.soldier_morale(s))]
