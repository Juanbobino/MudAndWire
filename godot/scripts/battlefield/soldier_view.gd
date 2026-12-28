class_name SoldierView
extends Node3D
## One soldier on the battlefield: his sprite, ground shadow and selection ring,
## and the cigarette and smoke of a man having a smoke in a quiet trench.
## The sprite always faces the camera, like the original's upright figures.

const S := TrenchTerrain.S
## The smoke cue (activitySvg): puffs rise from the cigarette over
## 2.8 s, staggered. Positions in map units from the soldier's centre, up negative.
const PUFFS := [[6.0, -15.0, 2.2, 0.0], [9.0, -20.0, 2.8, 0.8], [12.0, -26.0, 3.2, 1.6]]
const PUFF_CYCLE := 2.8

static var _frames: Dictionary = {}
## The muzzle of each frame (its rightmost inked pixel, which is the rifle's
## tip in every firing pose), in texture pixels.
static var _muzzles: Dictionary = {}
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
## How far he has come into view (0 unseen, 1 plain): Battlefield eases it.
var presence := 1.0
## How far an enemy has stepped up onto his fire step (0 floor, 1 up).
var step_up := 0.0
## How far a gunner has moved up to his gun from his billet, 0 to 1, and the
## step (in the scene) that puts his hands on its grips.
var at_gun := 0.0
var to_gun := Vector3.ZERO
## The middle of a gunner's two hands (map units about the man, feet on y 17).
const GUNNER_HANDS := {"blue": Vector2(5.3, -0.9), "red": Vector2(5.35, 1.1)}
## Seconds a man takes to swing round on the ground before crawling home.
const TURN_TIME := 0.8
## The way he faced when he was last hit (Sprite3D.flip_h), and which hit.
var _hit_flip := false
var _hit_at := -1000.0
## Where he was last drawn on the map.
var last_at := Vector2.INF
var _own_shadow: StandardMaterial3D
var _frame_key := ""
var _flip := false
## Distance walked into the current stride, and the smoothed travel direction (soldierGait).
var _gait_distance := 0.0
var _gait_dir := Vector2(1, 0)
var _gait_last := Vector2.INF
var _smoke: Node3D
## True while he is drawn with a cigarette in his mouth, and where its lit end
## is, from the middle of his picture (its pixels, y up, as he faces right).
var _smoking := false
var _wants_smoke := false
var _tip := Vector2.ZERO
## The little stove and its steam, the sleeper's z, the sentry's periscope.
var _cues: Node3D
var _cue_clock := 0.0
static var _periscope_texture: Texture2D
var _selected := false
var _shown_selected := false
## The selected soldier's rounds and morale, under his feet (troopSvg).
var _status: Label3D
var _smoke_clock := 0.0


## Texture and placement for one sprite frame.
static func frame(key: String) -> Dictionary:
	if _frames.has(key):
		return _frames[key]
	var kind := key.get_slice("-", 1)
	var sheet_key := "gunner" if kind == "gunner" else ("march" if kind.begins_with("march") \
		else ("idle" if kind == "ease" or kind == "cower" or kind == "guard" or kind.begins_with("cards") or kind.begins_with("climb") \
			or kind.begins_with("letter") or kind.begins_with("clean") or kind.begins_with("brew") or kind.begins_with("doze") or kind.begins_with("smoke") \
			else key.get_slice("-", 0)))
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
## in turn, the rifle slung across the back. Eight pixel frames from the
## idle sheet (tools/make_idle_sprites.py) make one cycle of two rungs.
const CLIMB_PHASES := 8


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


## A prisoner, rifle gone and hands up over his helmet: standing (phase -1)
## or walking, the stride of the walk frames under the crew figure's torso.
static func surrender_frame(team: String, phase_index: int) -> Dictionary:
	var key := "surrender/%s/%d" % [team, phase_index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var cloth := "#555135" if team == "blue" else "#595858"
	var skin := "#d1c094" if team == "blue" else "#d3c3a3"
	var m: Array = Config.FRAME_METRICS[team + "-gunner"]
	var base := "<image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/>" % [_work_base_uri(team), m[0], m[1], m[2], m[3]]
	var body := "<defs><clipPath id=\"torso\"><rect x=\"-12\" y=\"-18\" width=\"26\" height=\"%.1f\"/></clipPath><clipPath id=\"head\"><rect x=\"-12\" y=\"-18\" width=\"26\" height=\"10.5\"/></clipPath></defs>" % (20.5 if phase_index < 0 else 21.0)
	var bob := 0.0
	if phase_index < 0:
		# Standing: the crew figure's legs, below the tunic.
		body += "<defs><clipPath id=\"legs\"><rect x=\"-12\" y=\"2\" width=\"26\" height=\"20\"/></clipPath></defs>"
		body += "<g clip-path=\"url(#legs)\">%s</g>" % base
	else:
		var legs := _walker_legs(art, float(phase_index) / WALK_PHASES, 1.0, 0.0)
		bob = legs.bob
		body += "<g transform=\"translate(0 1.7)\" fill=\"none\" stroke-linejoin=\"round\">"
		for side in ["far", "near"]:
			var leg: Dictionary = legs[side]
			body += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"3.55\"/>" % [leg.seam, art.outline]
			body += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"2\"/>" % [leg.seam, art.shade if side == "far" else art.cloth]
			body += "<path d=\"%s\" stroke=\"%s\" stroke-width=\"2.2\"/>" % [leg.boot, art.boot]
		body += "</g>"
	# A plain tunic, no weapon and no arms of its own, belted at the waist.
	body += "<g transform=\"translate(0 %.2f)\">" % bob
	body += "<path d=\"M-3.3 -8.2 L3.3 -8.2 L3.9 2.6 L-3.9 2.6 Z\" fill=\"%s\" stroke=\"%s\" stroke-width=\"0.9\" stroke-linejoin=\"round\"/>" % [cloth, art.outline]
	body += "<rect x=\"-3.8\" y=\"-0.4\" width=\"7.6\" height=\"1.2\" fill=\"%s\"/>" % art.outline
	body += "</g>"
	# Hands up to the height of the helmet, elbows out at the shoulders.
	var arms := "M-2.8 %.2fL-6.0 %.2f -5.7 %.2fM2.8 %.2fL6.0 %.2f 5.7 %.2f" % [-7.2 + bob, -8.6 + bob, -13.4 + bob, -7.2 + bob, -8.6 + bob, -13.4 + bob]
	body += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"3.3\" stroke-linejoin=\"round\" stroke-linecap=\"round\"/>" % [arms, art.outline]
	body += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"2.1\" stroke-linejoin=\"round\" stroke-linecap=\"round\"/>" % [arms, cloth]
	body += "<g transform=\"translate(0 %.2f)\"><g clip-path=\"url(#head)\">%s</g></g>" % [bob, base]
	body += "<g fill=\"%s\" stroke=\"%s\" stroke-width=\"0.5\"><rect x=\"-6.8\" y=\"%.2f\" width=\"2.2\" height=\"2.3\"/><rect x=\"4.6\" y=\"%.2f\" width=\"2.2\" height=\"2.3\"/></g>" % [skin, art.outline, -15.6 + bob, -15.6 + bob]
	var rect := Rect2(-12.0, -21.0, 26.0, 41.0)
	var k: float = art.scale / Config.SHEET_SCALE / 34.0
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


# ---------- hit, falling, crawling and limping ----------

## A man hit does not change from standing to lying at a stroke: he jerks,
## his knees go, and he pitches over. Seconds of battle from hit to ground.
const FALL_TIME := 1.5
const FALL_FRAMES := 14
## Keys of a fall forward: [share of the fall, hip x, hip y, lean in degrees,
## near knee x y, near foot x y, far knee x y, far foot x y], feet on y 15.3.
const FALL_FORE := [
	[0.0, -1.0, 1.0, 0, 0.5, 8.0, 1.2, 15.3, -1.5, 8.0, -2.5, 15.3],
	[0.14, -2.2, 1.6, -13, 1.6, 8.2, 1.6, 15.3, -1.0, 8.6, -3.0, 15.3],
	[0.34, -1.6, 4.6, 7, 3.6, 9.8, 0.4, 15.3, 1.2, 10.6, -3.6, 15.3],
	[0.52, -2.2, 8.2, 16, 1.6, 15.2, -5.4, 15.4, -0.6, 15.2, -7.4, 15.4],
	[0.66, -1.8, 8.6, 30, 1.6, 15.3, -5.8, 15.5, -0.8, 15.3, -7.8, 15.5],
	[0.84, 0.0, 11.6, 66, -3.4, 15.0, -10.8, 15.5, -4.4, 15.2, -12.0, 15.5],
	[1.0, 1.2, 13.4, 84, -6.6, 14.8, -14.4, 15.5, -7.0, 15.2, -15.0, 15.5],
]
## Of a fall backward, for a man badly hurt who ends on his back.
const FALL_BACK := [
	[0.0, -1.0, 1.0, 0, 0.5, 8.0, 1.2, 15.3, -1.5, 8.0, -2.5, 15.3],
	[0.16, -1.8, 1.6, 12, 1.6, 8.2, 1.6, 15.3, -1.0, 8.6, -3.0, 15.3],
	[0.4, -4.0, 6.2, -8, 2.8, 8.8, 3.4, 15.3, 1.0, 9.4, 0.4, 15.3],
	[0.6, -5.6, 12.4, -20, 1.6, 9.0, 5.6, 15.4, 0.4, 10.4, 4.0, 15.4],
	[0.82, -4.0, 13.4, -56, 3.6, 11.8, 9.8, 15.5, 2.8, 12.8, 8.6, 15.5],
	[1.0, -2.2, 13.8, -84, 5.6, 14.4, 13.4, 15.5, 5.0, 14.8, 12.8, 15.5],
]
## How much of the fall a man goes through who is only lightly hit: down on
## a knee and up again (limping off), or down on his belly (crawling).
const KNEEL_AT := 0.55
const CRAWL_PHASES := 12
## Map units covered by one push of the knee, and by one limping stride.
const CRAWL_STRIDE := 9.0
const LIMP_STRIDE := 15.0
const RUN_STRIDE := 26.0
const STOOP_STRIDE := 15.0
## The distance walked is counted round to a whole number of every stride.
const GAIT_WRAP := 12870.0
static var _torso_uris := {}


static func _torso_uri(team: String) -> String:
	if not _torso_uris.has(team):
		var tb: Array = WALK_ART[team].torso
		var torso := _sheet_image(Config.SOLDIER_SHEETS[team]).get_region(Rect2i(roundi(tb[0] / 4.0), roundi(tb[1] / 4.0), roundi(tb[2] / 4.0), roundi(tb[3] / 4.0)))
		_torso_uris[team] = "data:image/png;base64," + Marshalls.raw_to_base64(torso.save_png_to_buffer())
	return _torso_uris[team]


## A leg from hip to knee to foot, in the walker's cloth and boots.
static func _leg_svg(art: Dictionary, hip: Vector2, knee: Vector2, foot: Vector2, near: bool) -> String:
	var seam := "M%.2f %.2fL%.2f %.2f %.2f %.2f" % [hip.x, hip.y, knee.x, knee.y, foot.x, foot.y]
	var boot := "M%.2f %.2fL%.2f %.2f" % [foot.x - 0.6, foot.y, foot.x + 2.0, foot.y]
	return "<path d=\"%s\" stroke=\"%s\" stroke-width=\"3.55\"/><path d=\"%s\" stroke=\"%s\" stroke-width=\"2\"/><path d=\"%s\" stroke=\"%s\" stroke-width=\"2.2\"/>" % [
		seam, art.outline, seam, art.cloth if near else art.shade, boot, art.boot]


## Draws SVG `body` (map units about the man, feet on y 17) as a frame.
static func _svg_frame(key: String, team: String, rect: Rect2, body: String) -> Dictionary:
	var k: float = WALK_ART[team].scale / Config.SHEET_SCALE / 34.0
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" viewBox=\"%.3f %.3f %.3f %.3f\" width=\"%d\" height=\"%d\">%s</svg>" % [
		rect.position.x, rect.position.y, rect.size.x, rect.size.y, ceili(rect.size.x * k), ceili(rect.size.y * k), body]
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	image.convert(Image.FORMAT_RGBA8)
	var centre := Vector2(rect.position.x + rect.size.x * 0.5, -(rect.position.y + rect.size.y * 0.5 - Config.FEET_OFFSET))
	_frames[key] = {"texture": ImageTexture.create_from_image(image), "pixel_size": S / k, "offset": centre * k}
	return _frames[key]


## The upper body, rifle in hand, leaning `lean` degrees about the hip.
static func _torso_svg(team: String, hip: Vector2, lean: float) -> String:
	var art: Dictionary = WALK_ART[team]
	var unit: float = 34.0 / art.scale
	return "<g transform=\"translate(%.2f %.2f) rotate(%.2f)\"><image href=\"%s\" x=\"%.3f\" y=\"-18\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/></g>" % [
		hip.x, hip.y, lean, _torso_uri(team), art.x - art.hip, art.torso[2] * unit, art.torso[3] * unit]


## One frame of a fall ("fore" or "back"), `index` of FALL_FRAMES.
static func fall_frame(team: String, way: String, index: int) -> Dictionary:
	var key := "fall/%s/%s/%d" % [team, way, index]
	if _frames.has(key):
		return _frames[key]
	var keys: Array = FALL_FORE if way == "fore" else FALL_BACK
	var u := float(index) / (FALL_FRAMES - 1)
	var v := _pose_at(keys, u)
	var art: Dictionary = WALK_ART[team]
	var hip := Vector2(v[0], v[1])
	var body := "<g fill=\"none\" stroke-linejoin=\"round\">%s%s</g>" % [
		_leg_svg(art, hip + Vector2(-0.8, 0), Vector2(v[7], v[8]), Vector2(v[9], v[10]), false),
		_leg_svg(art, hip + Vector2(0.8, 0), Vector2(v[3], v[4]), Vector2(v[5], v[6]), true)]
	return _svg_frame(key, team, Rect2(-26, -21, 54, 39), body + _torso_svg(team, hip, v[2]))


## Crawling home on his belly: one knee drawn up and pushed back while the
## hurt leg trails, the shoulders hitching forward with each push.
static func crawl_frame(team: String, index: int) -> Dictionary:
	var key := "crawl/%s/%d" % [team, index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var pull := 0.5 - 0.5 * cos(float(index) / CRAWL_PHASES * TAU)
	var hip := Vector2(1.8 - pull * 0.8, 13.6 - pull * 0.5)
	var body := "<g fill=\"none\" stroke-linejoin=\"round\">%s%s</g>" % [
		_leg_svg(art, hip, Vector2(-8.6, 14.9), Vector2(-15.6, 15.5), false),
		_leg_svg(art, hip, Vector2(lerpf(-9.0, -5.4, pull), lerpf(14.6, 11.6, pull)), Vector2(lerpf(-15.4, -11.0, pull), 15.4), true)]
	# The prone rifleman from the hips up.
	var m: Array = Config.FRAME_METRICS[team + "-prone"]
	var vb: Array = Config.FRAME_VIEWBOX[team + "-prone"]
	var q := Config.SHEET_SCALE
	var region := Rect2i(roundi(vb[0] / q), roundi(vb[1] / q), roundi(vb[2] / q), roundi(vb[3] / q))
	var cut := roundi(region.size.x * 0.36)
	region.position.x += cut
	region.size.x -= cut
	var uri := "data:image/png;base64," + Marshalls.raw_to_base64(_sheet_image(Config.SOLDIER_SHEETS[team]).get_region(region).save_png_to_buffer())
	body += "<g transform=\"translate(%.2f %.2f)\"><image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/></g>" % [
		1.4 - pull * 1.6, -pull * 0.7, uri, m[0] + m[2] * 0.36, m[1], m[2] * 0.64, m[3]]
	return _svg_frame(key, team, Rect2(-20, -2, 46, 20), body)


# ---------- hand to hand ----------

## Seconds of each move of the bayonet fight, and the frames drawn of it.
const MELEE_TIME := {"guard": 1.7, "thrust": 0.75, "swing": 0.85, "parry": 0.6}
const MELEE_FRAMES := 12
## Keys as FALL_FORE's, from the guard and back to it: rifle low, knees bent.
const MELEE := {
	"guard": [
		[0.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
		[0.5, 0.2, 3.7, 12, 4.8, 9.0, 5.2, 15.3, -2.4, 10.2, -6.2, 15.3],
		[1.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
	],
	"thrust": [
		[0.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
		[0.26, -3.4, 3.8, 1, 2.6, 8.4, 4.6, 15.0, -4.6, 9.8, -6.6, 15.3],
		[0.46, 6.2, 5.6, 21, 11.6, 9.0, 11.6, 15.3, 0.8, 11.4, -6.0, 15.4],
		[0.66, 6.0, 5.4, 19, 11.4, 9.0, 11.6, 15.3, 0.8, 11.2, -6.0, 15.4],
		[1.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
	],
	"swing": [
		[0.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
		[0.32, -2.6, 1.8, -34, 3.0, 8.0, 4.8, 15.3, -4.2, 9.0, -6.4, 15.3],
		[0.54, 4.2, 4.4, 36, 9.0, 9.0, 9.2, 15.3, 0.2, 10.8, -6.0, 15.4],
		[0.68, 4.4, 4.8, 42, 9.2, 9.2, 9.2, 15.3, 0.4, 11.0, -6.0, 15.4],
		[1.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
	],
	"parry": [
		[0.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
		[0.4, -4.6, 2.6, -24, 1.6, 7.8, 4.4, 15.3, -5.4, 9.2, -7.6, 15.3],
		[0.6, -4.4, 3.0, -18, 1.8, 8.0, 4.4, 15.3, -5.2, 9.4, -7.6, 15.3],
		[1.0, -0.6, 3.2, 9, 4.2, 8.8, 5.2, 15.3, -2.8, 9.8, -6.2, 15.3],
	],
}
static var _muzzle_tips := {}


## One frame of a move ("guard", "thrust", "swing", "parry") with the bayonet.
static func melee_frame(team: String, move: String, index: int) -> Dictionary:
	var key := "melee/%s/%s/%d" % [team, move, index]
	if _frames.has(key):
		return _frames[key]
	var v := _pose_at(MELEE[move], float(index) / (MELEE_FRAMES - 1))
	var art: Dictionary = WALK_ART[team]
	var hip := Vector2(v[0], v[1])
	var tip := _rifle_tip(team)
	var blade := "<g transform=\"translate(%.2f %.2f) rotate(%.2f)\" fill=\"none\"><path d=\"M%.2f %.2fh5.4\" stroke=\"%s\" stroke-width=\"1.9\"/><path d=\"M%.2f %.2fh4.8\" stroke=\"#d3d5cc\" stroke-width=\"0.95\"/></g>" % [
		hip.x, hip.y, v[2], tip.x - 0.4, tip.y, art.outline, tip.x - 0.4, tip.y]
	var body := "<g fill=\"none\" stroke-linejoin=\"round\">%s%s</g>" % [
		_leg_svg(art, hip + Vector2(-0.8, 0), Vector2(v[7], v[8]), Vector2(v[9], v[10]), false),
		_leg_svg(art, hip + Vector2(0.8, 0), Vector2(v[3], v[4]), Vector2(v[5], v[6]), true)]
	return _svg_frame(key, team, Rect2(-24, -24, 62, 42), body + blade + _torso_svg(team, hip, v[2]))


## The muzzle on the upper body's picture, in map units from the hip.
static func _rifle_tip(team: String) -> Vector2:
	if not _muzzle_tips.has(team):
		var art: Dictionary = WALK_ART[team]
		var tb: Array = art.torso
		var unit: float = 34.0 / art.scale
		var torso := _sheet_image(Config.SOLDIER_SHEETS[team]).get_region(Rect2i(roundi(tb[0] / 4.0), roundi(tb[1] / 4.0), roundi(tb[2] / 4.0), roundi(tb[3] / 4.0)))
		var tip := Vector2(16.0, -10.0)
		for x in range(torso.get_width() - 1, -1, -1):
			var rows := 0.0
			var n := 0
			for y in torso.get_height():
				if torso.get_pixel(x, y).a > 0.5:
					rows += y + 0.5
					n += 1
			if n > 0:
				tip = Vector2(art.x - art.hip + (x + 1.0) * 4.0 * unit, -18.0 + rows / n * 4.0 * unit)
				break
		_muzzle_tips[team] = tip
	return _muzzle_tips[team]


## Limping: bent forward over the hurt leg, which takes short stiff steps.
static func limp_frame(team: String, index: int) -> Dictionary:
	var key := "limp/%s/%d" % [team, index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var phase := float(index) / WALK_PHASES
	var dip := maxf(0.0, sin(phase * TAU))
	var hip := Vector2(-1.0, 1.6 + dip * 1.7)
	var legs := ""
	for near in [false, true]:
		var step := fmod(phase + (0.0 if near else 0.5), 1.0)
		var reach := 2.4 if near else 5.0
		var swing := step >= 0.5
		var t := (step - 0.5) * 2.0 if swing else step * 2.0
		var along := lerpf(-reach, reach, smoothstep(0.0, 1.0, t)) if swing else lerpf(reach, -reach, t)
		var foot := Vector2(hip.x + along, 15.3 - ((0.9 if near else 2.6) * sin(t * PI) if swing else 0.0))
		var knee := hip.lerp(foot, 0.52) + Vector2(0.4 if near else 1.6, 0.0)
		legs += _leg_svg(art, hip + Vector2(0.8 if near else -0.8, 0.0), knee, foot, near)
	# A field dressing tied round the thigh.
	var wrap := "<path d=\"M%.2f %.2fl3.2 0.6\" stroke=\"#d9d0b4\" stroke-width=\"2\"/>" % [hip.x - 0.8, hip.y + 4.4]
	return _svg_frame(key, team, Rect2(-14, -20, 38, 38), "<g fill=\"none\" stroke-linejoin=\"round\">%s%s</g>" % [legs, wrap] + _torso_svg(team, hip, 13.0 + dip * 5.0))


## Crossing at a rush (leaning into it, knees up) or bent low from hole to
## hole, `index` of the stride.
static func pace_frame(team: String, gait: String, index: int) -> Dictionary:
	var key := "pace/%s/%s/%d" % [team, gait, index]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var run := gait == "run"
	var phase := float(index) / WALK_PHASES
	var reach := (RUN_STRIDE if run else STOOP_STRIDE) / 4.0
	var hip := Vector2(-1.5, 1.0 if run else 5.6) + Vector2(0.0, -(1.5 if run else 0.5) * absf(sin(phase * TAU)))
	var legs := ""
	for near in [false, true]:
		var step := fmod(phase + (0.0 if near else 0.5), 1.0)
		var swing := step >= 0.5
		var t := (step - 0.5) * 2.0 if swing else step * 2.0
		var along := lerpf(-reach, reach, smoothstep(0.0, 1.0, t)) if swing else lerpf(reach, -reach, t)
		var foot := Vector2(hip.x + along, 15.3 - ((5.6 if run else 1.8) * sin(t * PI) if swing else 0.0))
		var knee := hip.lerp(foot, 0.5) + Vector2((3.6 if swing else 0.8) if run else 3.4, -0.8 if swing and run else 0.0)
		legs += _leg_svg(art, hip + Vector2(0.8 if near else -0.8, 0.0), knee, foot, near)
	return _svg_frame(key, team, Rect2(-16, -21, 44, 39), "<g fill=\"none\" stroke-linejoin=\"round\">%s</g>" % legs + _torso_svg(team, hip, 14.0 if run else 30.0))


## Getting down: a dive on to his belly ("prone"), or on to one knee behind
## something ("kneel"). Steps drawn, and seconds down and up again.
const DOWN_FRAMES := 9
const DOWN_TIME := {"prone": 0.55, "kneel": 0.35}
const UP_TIME := {"prone": 0.7, "kneel": 0.4}
## Keys as FALL_FORE's: a lunge off the back foot, ending stretched out.
const DIVE := [
	[0.0, -1.5, 2.0, 16, 2.0, 8.6, 1.2, 15.3, -2.0, 8.8, -5.0, 15.3],
	[0.5, -0.5, 5.6, 30, 5.0, 10.4, 3.4, 15.3, -4.0, 11.0, -9.6, 15.0],
	[1.0, 0.6, 9.0, 46, 3.4, 14.4, -3.4, 15.4, -5.6, 12.4, -12.0, 14.6],
]
const KNEEL := [
	[0.0, -1.0, 1.0, 4, 0.5, 8.0, 1.2, 15.3, -1.5, 8.0, -2.5, 15.3],
	[1.0, -2.6, 9.2, 27, 4.6, 9.0, 3.4, 15.3, -3.0, 15.1, -9.8, 15.4],
]
## Where a man creeping forward bent low (pace_frame's stoop) starts from: he
## goes down, and gets up again, without ever straightening.
const FROM_STOOP := [0.0, -1.5, 5.6, 30, 3.2, 10.4, 1.0, 15.3, 0.6, 10.4, -4.0, 15.3]
## The share of a dive after which he is stretched out in the air.
const DIVE_FLAT := 0.5


## One step (0 up, DOWN_FRAMES - 1 down) of getting down: `way` is "prone" or
## "kneel", with "_low" added for a man who was bent low already.
static func down_frame(team: String, way: String, index: int) -> Dictionary:
	var kind := way.trim_suffix("_low")
	var u := float(index) / (DOWN_FRAMES - 1)
	if kind == "prone" and index >= DOWN_FRAMES - 1:
		return frame(team + "-prone")
	var key := "down/%s/%s/%d" % [team, way, index]
	if _frames.has(key):
		return _frames[key]
	if kind == "prone" and u > DIVE_FLAT:
		# Stretched out behind his rifle, landing on elbows and belly.
		var air := 1.0 - (u - DIVE_FLAT) / (1.0 - DIVE_FLAT)
		var vb: Array = Config.FRAME_VIEWBOX[team + "-prone"]
		var m: Array = Config.FRAME_METRICS[team + "-prone"]
		var q := Config.SHEET_SCALE
		var region := Rect2i(roundi(vb[0] / q), roundi(vb[1] / q), roundi(vb[2] / q), roundi(vb[3] / q))
		var uri := "data:image/png;base64," + Marshalls.raw_to_base64(_sheet_image(Config.SOLDIER_SHEETS[team]).get_region(region).save_png_to_buffer())
		return _svg_frame(key, team, Rect2(-24, -14, 54, 34), "<g transform=\"translate(%.2f %.2f) rotate(%.2f)\"><image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/></g>" % [
			-14.0, 15.0 - air * 1.0, -20.0 * air, uri, m[0] + 14.0, m[1] - 15.0, m[2], m[3]])
	var keys: Array = DIVE if kind == "prone" else KNEEL
	if way != kind:
		keys = [FROM_STOOP] + keys.slice(1)
	var v := _pose_at(keys, u / DIVE_FLAT if kind == "prone" else u)
	var art: Dictionary = WALK_ART[team]
	var hip := Vector2(v[0], v[1])
	var body := "<g fill=\"none\" stroke-linejoin=\"round\">%s%s</g>" % [
		_leg_svg(art, hip + Vector2(-0.8, 0), Vector2(v[7], v[8]), Vector2(v[9], v[10]), false),
		_leg_svg(art, hip + Vector2(0.8, 0), Vector2(v[3], v[4]), Vector2(v[5], v[6]), true)]
	return _svg_frame(key, team, Rect2(-24, -21, 54, 39), body + _torso_svg(team, hip, v[2]))


## The pose at share `u` of a list of keys (see FALL_FORE).
static func _pose_at(keys: Array, u: float) -> Array[float]:
	var next := 1
	while next < keys.size() - 1 and keys[next][0] < u:
		next += 1
	var a: Array = keys[next - 1]
	var b: Array = keys[next]
	var t := clampf((u - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	var v: Array[float] = []
	for i in range(1, a.size()):
		v.append(lerpf(a[i], b[i], t))
	return v


## How long an attacker whose getting down was watched is still drawn once he
## is hard to make out, and for how long he shows as he gets up again.
const DROP_WATCHED := 9.0
const RISE_WATCHED := 1.2
## How plainly he shows meanwhile, at most.
const DROP_CLARITY := 0.8
var _last_level := 0.0
var _kept_level := 0.0
var _kept_for := 0.0
var _was_in_cover := false


## How plainly an enemy shows, given how clearly our men make him out. Down in
## cover they soon lose him, but whoever saw him drop knows where he lies, so
## he does not melt away in the middle of his dive.
func kept_in_sight(s: Dictionary, level: float, delta: float) -> float:
	var in_cover: bool = s.role == "assault" and Game.pos_of(s).get("cover", false)
	if in_cover and not _was_in_cover:
		_kept_level = minf(maxf(_last_level, level), DROP_CLARITY)
		_kept_for = DROP_WATCHED
	elif _was_in_cover and not in_cover:
		_kept_for = minf(_kept_for, RISE_WATCHED)
	_was_in_cover = in_cover
	_kept_for = maxf(0.0, _kept_for - delta)
	if not in_cover:
		_last_level = level
	return maxf(level, _kept_level) if _kept_for > 0.0 else level


## How far down he is, 0 to 1, which way he got down, and whether he goes
## bent low when he is on his feet.
var low := 0.0
var low_kind := ""
var bent := false


## Down in a shell hole: how far he sinks below its floor's edge (figure
## units), so that only helmet, shoulders and rifle show over the lip.
const HOLE_SINK := 11.0
var _in_hole := false


## Eases him down or up; the frame key while he is anything but upright.
func _get_down(colour: String, pose: Dictionary, pose_frame: String, delta: float) -> String:
	if pose.walk:
		bent = pose_frame == "stoop"
	if pose_frame in ["prone", "kneel"] and not pose.walk:
		if low_kind != pose_frame:
			low_kind = pose_frame
			low = 0.0
		low = minf(1.0, low + delta / float(DOWN_TIME[low_kind]))
	elif low > 0.0:
		low = maxf(0.0, low - delta / float(UP_TIME[low_kind]))
	var way := low_kind + ("_low" if bent else "")
	if low <= 0.0:
		return "" if low_kind == "" or pose_frame != low_kind or pose.walk else "down/%s/%s/0" % [colour, way]
	return "down/%s/%s/%d" % [colour, way, roundi(low * (DOWN_FRAMES - 1))]


## Flat on his back with his arm in a sling: the stretcher case, off his
## stretcher and on the ground.
static func lying_frame(team: String) -> Dictionary:
	var key := "lying/%s" % team
	if _frames.has(key):
		return _frames[key]
	var vb: Array = Config.FRAME_VIEWBOX[team + "-stretcher"]
	var m: Array = Config.FRAME_METRICS[team + "-stretcher"]
	var q := Config.SHEET_SCALE
	var region := Rect2i(roundi(vb[0] / q), roundi(vb[1] / q), roundi(vb[2] / q), roundi(vb[3] / q))
	var unit: float = m[3] / region.size.y
	region.size.y = LYING_ROWS[team]
	_frames[key] = {
		"texture": ImageTexture.create_from_image(_sheet_image(Config.SOLDIER_SHEETS[team]).get_region(region)),
		"pixel_size": S * unit,
		"offset": Vector2((m[0] + m[2] * 0.5) / unit, region.size.y * 0.5),
	}
	return _frames[key]


## A bearer with a wounded man over his shoulder, `index` of the stride.
## While he is still lifting (`raise` below CARRY_LIFTS) he comes up from a
## crouch with the man rising from the ground.
static func carry_frame(team: String, index: int, raise: int) -> Dictionary:
	var key := "carry/%s/%d/%d" % [team, index, raise]
	if _frames.has(key):
		return _frames[key]
	var art: Dictionary = WALK_ART[team]
	var up := smoothstep(0.0, 1.0, float(raise) / CARRY_LIFTS)
	var phase := float(index) / WALK_PHASES
	# Bent under the weight, in short heavy steps.
	var hip := Vector2(-1.0, lerpf(8.5, 2.2, up) - 0.7 * absf(sin(phase * TAU)) * up)
	var lean := lerpf(52.0, 15.0, up)
	var legs := ""
	for near in [false, true]:
		var step := fmod(phase + (0.0 if near else 0.5), 1.0)
		var swing := step >= 0.5
		var t := (step - 0.5) * 2.0 if swing else step * 2.0
		var along := lerpf(-4.2, 4.2, smoothstep(0.0, 1.0, t)) if swing else lerpf(4.2, -4.2, t)
		var foot := Vector2(hip.x + along, 15.3 - (1.8 * sin(t * PI) if swing else 0.0) * up)
		var knee := hip.lerp(foot, 0.52) + Vector2(lerpf(4.5, 1.4, up), 0.0)
		legs += _leg_svg(art, hip + Vector2(0.8 if near else -0.8, 0.0), knee, foot, near)
	var m: Array = Config.FRAME_METRICS[team + "-gunner"]
	# Head and body of the crew figure, who has no rifle; the arms drawn anew.
	var body := "<defs><clipPath id=\"torso\"><path d=\"M-12 -18H13V-5H1V3.6H-12Z\"/></clipPath>"
	body += "<clipPath id=\"upper\"><rect x=\"-24\" y=\"-10\" width=\"24.5\" height=\"20\"/></clipPath>"
	body += "<clipPath id=\"lower\"><rect x=\"-0.5\" y=\"-10\" width=\"24\" height=\"20\"/></clipPath></defs>"
	body += "<g fill=\"none\" stroke-linejoin=\"round\">%s</g>" % legs
	body += "<g transform=\"translate(%.2f %.2f) rotate(%.2f) translate(2 -3)\"><g clip-path=\"url(#torso)\"><image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/></g></g>" % [
		hip.x, hip.y, lean, _work_base_uri(team), m[0], m[1], m[2], m[3]]
	# The wounded man lies across the shoulders, sagging at both ends:
	# his head behind, his legs in front.
	var man := lying_frame(team)
	var unit: float = man.pixel_size / S
	var picture: Image = outlined(man.texture, unit).get_image()
	picture.flip_x()
	var size := Vector2(picture.get_width(), picture.get_height()) * unit
	var uri := "data:image/png;base64," + Marshalls.raw_to_base64(picture.save_png_to_buffer())
	var shoulder := hip + Vector2(0.0, -10.5).rotated(deg_to_rad(lean)) + Vector2(-1.5, -0.3)
	var at := Vector2(lerpf(4.0, shoulder.x, up), lerpf(14.0, shoulder.y, up))
	for half in [["lower", 24.0], ["upper", -20.0]]:
		body += "<g transform=\"translate(%.2f %.2f) rotate(%.2f)\"><g clip-path=\"url(#%s)\"><image href=\"%s\" x=\"%.3f\" y=\"%.3f\" width=\"%.3f\" height=\"%.3f\" preserveAspectRatio=\"none\"/></g></g>" % [
			at.x, at.y, float(half[1]) * up, half[0], uri, -size.x * 0.5, -size.y * 0.5, size.x, size.y]
	# His arm round the man's legs.
	var cloth: String = art.cloth
	var from := hip + Vector2(0.0, -7.5).rotated(deg_to_rad(lean))
	var hand := at + Vector2(9.0, 1.5).rotated(deg_to_rad(24.0 * up))
	var arm := "M%.2f %.2fL%.2f %.2f %.2f %.2f" % [from.x, from.y, from.x + 5.0, from.y + 4.0, hand.x, hand.y]
	body += "<path d=\"%s\" fill=\"none\" stroke=\"#302e25\" stroke-width=\"3.3\" stroke-linejoin=\"bevel\"/><path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"2.1\"/>" % [arm, arm, cloth]
	body += "<circle cx=\"%.2f\" cy=\"%.2f\" r=\"1.2\" fill=\"%s\"/>" % [hand.x, hand.y, "#d1c094" if team == "blue" else "#d3c3a3"]
	return _svg_frame(key, team, Rect2(-22, -24, 46, 42), body)


## Steps in lifting a man, the time it takes, and how high he is then held.
const CARRY_LIFTS := 6
const LIFT_TIME := 0.9
const CARRY_STRIDE := 13.0
const CARRY_HEIGHT := 1.0
## How far this man has got a casualty on to his shoulder, 0 to 1.
var load_up := 0.0
## How high a man just set down still is, 1 (on the shoulder) to 0.
var set_down := 0.0


## Rows of the stretcher picture above the stretcher itself.
const LYING_ROWS := {"blue": 17, "red": 15}


## The frame for a wounded man still reacting to being hit, or "" once he is
## past it. Badly hurt he goes over on his back; lightly, he drops to a knee
## (and gets up to limp off), or down to crawl.
static func hit_frame(colour: String, s: Dictionary, pose_frame: String) -> String:
	var u: float = (Game.G.seconds - float(s.get("hitAt", -100.0))) / FALL_TIME
	if not s.wounded or u < 0.0 or u >= 1.0:
		return ""
	if s.get("hitLow", false) and pose_frame in ["lying", "crawl"]:
		return ""
	var way := "fore"
	match pose_frame:
		"lying":
			way = "back"
		"crawl":
			u *= 0.94
		"limp":
			u = KNEEL_AT * sin(u * PI)
		"injured":
			u *= KNEEL_AT
		_:
			return ""
	return "fall/%s/%s/%d" % [colour, way, roundi(u * (FALL_FRAMES - 1))]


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
	# Depth-tested like the figure, so the trench wall hides it too.
	_shadow_material.no_depth_test = false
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
	shadow.position = Vector3(0.05, 0.03, 0.0)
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


## Where a gunner's hands are drawn, from where he stands, in the scene.
func hands_offset(side: int) -> Vector3:
	var hands: Vector2 = GUNNER_HANDS["blue" if side == 0 else "red"]
	return sprite.transform.basis * Vector3(hands.x * (1.0 if side == 0 else -1.0), Config.FEET_OFFSET - hands.y, 0.0) * S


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


## Before a tent's door and in it he is as near all the way up as at his feet,
## like the canvas he passes under; he looks the same on screen.
var _square := false
func set_square(on: bool) -> void:
	if on == _square or sprite.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
		return
	_square = on
	if on:
		sprite.basis = GroundStyle.facing()
	else:
		sprite.rotation = Vector3(0.0, CameraRig.YAW, 0.0)
		sprite.scale = Vector3(1.0, 1.0 / cos(CameraRig.ELEVATION), 1.0)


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
	for p in PUFFS:
		_smoke.add_child(_cue_sprite(Color("#e1ded5"), p[2] * 0.9))


## The cigarette, painted into the soldier's own picture so that it can never
## part from his lips, nor its lit end from the paper.
const PAPER := 4
const LIT: Array[Color] = [Color("#e0602a"), Color("#ff8a3c")]
static var _smokers: Dictionary = {}


## Frame f (as from frame()) of a man with a cigarette in his mouth, with "tip":
## its lit end from the middle of the picture. A frame without a face is unchanged.
static func smoker_frame(key: String, f: Dictionary) -> Dictionary:
	if _smokers.has(key):
		return _smokers[key]
	var source: Image = f.texture.get_image()
	if source.is_compressed():
		source.decompress()
	source.convert(Image.FORMAT_RGBA8)
	if key.contains("-smoke"):
		# Drawn sitting with it in his hand: the lit end is in the picture.
		var held := f.duplicate()
		for y in source.get_height():
			for x in source.get_width():
				if source.get_pixel(x, y).is_equal_approx(LIT[1]):
					held.tip = Vector2(x + 0.5 - source.get_width() / 2.0, source.get_height() / 2.0 - (y + 0.5))
		_smokers[key] = held
		return held
	var mouth := _find_mouth(source)
	if mouth.x < 0:
		_smokers[key] = f
		return f
	var w := source.get_width()
	var h := source.get_height()
	# (One pixel of shaded cheek lies between his lips and the paper.)
	var start := mouth.x + 2
	var end := start + PAPER + LIT.size()
	var more := maxi(0, end - w)
	var image := Image.create(w + more, h, false, Image.FORMAT_RGBA8)
	image.blit_rect(source, Rect2i(0, 0, w, h), Vector2i.ZERO)
	for i in PAPER:
		image.set_pixel(start + i, mouth.y, Color("#efe6cf"))
	for i in LIT.size():
		image.set_pixel(start + PAPER + i, mouth.y, LIT[i])
	var drawn := f.duplicate()
	drawn.texture = ImageTexture.create_from_image(image)
	drawn.offset = f.offset + Vector2(more / 2.0, 0.0)
	drawn.tip = Vector2(end - 0.5 - (w + more) / 2.0, h / 2.0 - (mouth.y + 0.5))
	_smokers[key] = drawn
	return drawn


## The smoke rising from the lit end of his cigarette.
func _update_smoke(flip: bool, delta: float, light: Color) -> void:
	if _smoke != null:
		_smoke.visible = _smoking and visible
	if not _smoking or not visible:
		return
	if _smoke == null:
		_build_smoke()
	_smoke_clock += delta
	var dir := -1.0 if flip else 1.0
	var tip := sprite.offset + Vector2(_tip.x * dir, _tip.y)
	_smoke.global_position = sprite.global_transform * Vector3(tip.x * sprite.pixel_size, tip.y * sprite.pixel_size, 0.0)
	var puffs := _smoke.get_children()
	for i in PUFFS.size():
		var s: Sprite3D = puffs[i]
		var phase := fmod(_smoke_clock + PUFFS[i][3], PUFF_CYCLE) / PUFF_CYCLE
		var scale := s.pixel_size / S
		# Up and a little ahead as each puff rises, thinning as it goes.
		s.offset = Vector2((i * 1.2 + phase * 1.5) * dir, 2.0 + i * 2.5 + phase * 3.5) / scale
		var colour: Color = s.get_meta("colour") * light
		colour.a = 0.6 * minf(phase * 5.0, 1.0) * (1.0 - phase)
		s.modulate = colour


## The mouth in a soldier's picture, in its pixels: low on his face, at its
## front. Found from the picture, so a man sitting, kneeling or standing all
## get the cigarette in the right place; (-1, -1) if no face shows.
static func _find_mouth(image: Image) -> Vector2i:
	# His face: the highest pale, warm pixels in the picture. Helmet, rifle
	# and kit are all dark, so the first skin from the top is the face (the
	# hands come lower, below a gap).
	var w := image.get_width()
	var h := image.get_height()
	var band := maxi(3, int(h * 0.12))
	var first := -1
	var last := -1
	var front := -1
	for y in h:
		if first >= 0 and y > first + band:
			break
		var row := false
		for x in w:
			if _skin(image.get_pixel(x, y)):
				row = true
				if first < 0:
					first = y
				front = maxi(front, x)
		if row:
			last = y
		elif first >= 0 and y > last + 1:
			break
	if first < 0:
		return Vector2i(-1, -1)
	# The mouth: low on the face, at its front.
	var y := first + int((last - first) * 0.75)
	for x in range(front, -1, -1):
		if _skin(image.get_pixel(x, y)):
			return Vector2i(x, y)
	return Vector2i(front, y)


static func _skin(c: Color) -> bool:
	return c.a > 0.5 and c.r > 0.7 and c.g > 0.58 and c.b > 0.42 and c.r - c.b > 0.06


## The periscope: a dark box on a pole, its glass catching the light.
static func _periscope() -> Texture2D:
	if _periscope_texture == null:
		var image := Image.create(5, 22, false, Image.FORMAT_RGBA8)
		var wood := Color("#3b3328")
		for y in 22:
			image.set_pixel(2, y, wood)
			if y > 3:
				image.set_pixel(1, y, wood.darkened(0.25))
		for y in 5:
			for x in 5:
				image.set_pixel(x, y, wood if y > 0 and x < 4 else Color("#211d17"))
		image.set_pixel(3, 2, Color("#9fb4b8"))
		image.set_pixel(3, 3, Color("#d8e4e2"))
		_periscope_texture = ImageTexture.create_from_image(image)
	return _periscope_texture


func _build_cues() -> void:
	_cues = Node3D.new()
	add_child(_cues)
	# 0: flame, 1: embers' glow, 2-4: steam, 5: z, 6: periscope.
	_cues.add_child(_cue_sprite(Color("#f0a04a"), 3.4))
	_cues.add_child(_cue_sprite(Color("#ffe3a0"), 1.8))
	for i in 3:
		_cues.add_child(_cue_sprite(Color("#eeece6"), 2.8 + i * 0.8))
	var z := Label3D.new()
	z.text = "z"
	z.font_size = 40
	z.outline_size = 8
	z.outline_modulate = Color(0.1, 0.1, 0.08, 0.8)
	z.pixel_size = S * 0.14
	z.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	z.no_depth_test = true
	z.render_priority = 2
	z.set_meta("colour", Color("#efe6cc"))
	_cues.add_child(z)
	var scope := _cue_sprite(Color.WHITE, 1.0)
	scope.texture = _periscope()
	scope.pixel_size = S * 0.9
	scope.no_depth_test = false
	scope.render_priority = 0
	_cues.add_child(scope)


## Places one cue at map units (x ahead, y up negative) from the soldier, as the smoke does.
func _cue_at(node: Node3D, x: float, y: float, dir: float) -> void:
	var lift: float = Config.FEET_OFFSET + sprite.position.y / S
	if node is Sprite3D:
		var scale: float = node.pixel_size / S
		node.offset = Vector2(x * dir, lift - y) / scale
	elif node is Label3D:
		var scale: float = node.pixel_size / S
		node.offset = Vector2(x * dir, lift - y) / scale


func _update_cues(kind: String, flip: bool, delta: float, light: Color) -> void:
	if kind not in ["brew", "doze", "watch"]:
		if _cues != null:
			_cues.visible = false
		return
	if _cues == null:
		_build_cues()
	_cues.visible = true
	_cue_clock += delta
	var dir := -1.0 if flip else 1.0
	var parts := _cues.get_children()
	for i in parts.size():
		parts[i].visible = false
	match kind:
		"brew":
			# Steam off the tin of tea in his hands.
			for i in 3:
				var puff: Sprite3D = parts[2 + i]
				var phase := fmod(_cue_clock * 0.45 + i / 3.0, 1.0)
				puff.visible = true
				_cue_at(puff, 5.4 + phase * 2.5 + sin(phase * 6.0 + i) * 0.8, 10.0 - phase * 12.0, dir)
				var c: Color = puff.get_meta("colour") * light
				c.a = 0.45 * minf(phase * 5.0, 1.0) * (1.0 - phase)
				puff.modulate = c
		"doze":
			var z: Label3D = parts[5]
			var phase := fmod(_cue_clock / 2.6 + soldier_id * 0.37, 1.0)
			z.visible = true
			z.text = "z" if phase < 0.5 else "Z"
			_cue_at(z, 3.0 + phase * 5.0, 2.0 - phase * 10.0, dir)
			var c: Color = z.get_meta("colour")
			c.a = sin(phase * PI) * 0.85
			z.modulate = c
			z.outline_modulate.a = c.a * 0.8
		"watch":
			var scope: Sprite3D = parts[6]
			scope.visible = true
			# Held up before his face, its head over the parapet.
			_cue_at(scope, 5.0, -14.0, dir)
			scope.modulate = light


## Updates the sprite from the soldier's state and position.
func refresh(s: Dictionary, pose: Dictionary, delta: float, light: Color) -> void:
	var colour := "blue" if s.side == 0 else "red"
	var key := colour + "-stand"
	# Duties pick a pose: prone sleepers, a man on a stretcher, a digger bent to work.
	var pose_frame: String = pose.get("frame", "")
	var limps: bool = pose_frame == "limp" or (pose.walk and (pose_frame == "injured" or (s.wounded and s.role == "move")))
	var struck := hit_frame(colour, s, pose_frame)
	var down := ""
	if struck != "" or s.wounded or s.role == "mg" or pose.has("climb") or pose.has("climbPhase") or pose_frame not in ["", "run", "stoop", "prone", "kneel", "ready"]:
		low = 0.0
	else:
		down = _get_down(colour, pose, pose_frame, delta)
	if struck != "":
		key = struck
	elif pose_frame == "carry":
		var phase := int(_gait_distance / CARRY_STRIDE * WALK_PHASES) % WALK_PHASES if pose.walk else 0
		key = "carry/%s/%d/%d" % [colour, phase, int(load_up * CARRY_LIFTS)]
	elif pose_frame == "lying":
		key = "lying/%s" % colour
	elif pose_frame == "crawl":
		key = "crawl/%s/%d" % [colour, int(_gait_distance / CRAWL_STRIDE * CRAWL_PHASES) % CRAWL_PHASES]
	elif limps:
		key = "limp/%s/%d" % [colour, int(_gait_distance / LIMP_STRIDE * WALK_PHASES) % WALK_PHASES]
	elif pose.has("climbPhase") and float(pose.climbPhase) < 0.0:
		key = colour + "-climbgrip"
	elif pose.has("climb"):
		# Limbs in step with how far up the ladder he is (Battlefield._climb_spot),
		# or about three and a half cycles from fire step to parapet.
		var phase: float = pose.get("climbPhase", float(pose.climb) * 3.5)
		key = "%s-climb%d" % [colour, posmod(int(floor(phase * CLIMB_PHASES)), CLIMB_PHASES)]
	elif s.role == "mg":
		key = colour + "-gunner"
	elif pose_frame.begins_with("work/") and not pose.walk:
		# workPose(): a tool stroke on the battle clock, each man in his own time.
		var task := pose_frame.get_slice("/", 1)
		var period := (2.6 if task == "hammer" else 3.8) + (int(s.id) % 5) * 0.12
		var phase := fmod(Game.G.seconds / period + s.id * 0.371, 1.0)
		key = "work/%s/%s/%d" % [colour, task, int(phase * WORK_FRAMES)]
	elif down != "":
		key = down
	elif pose_frame in ["prone", "stretcher"]:
		key = colour + "-" + pose_frame
	elif pose_frame == "surrender":
		var phase := int(_gait_distance / STRIDE * WALK_PHASES) % WALK_PHASES if pose.walk else -1
		key = "surrender/%s/%d" % [colour, phase]
	elif pose_frame == "cards" and not pose.walk:
		# A hand held up, now and then a card played down, each man in his own time.
		var phase := fmod(Game.G.seconds / 6.5 + s.id * 0.293, 1.0)
		key = colour + "-cards%d" % (1 if phase < 0.08 else (2 if phase < 0.2 else (3 if phase < 0.5 else 0)))
	elif pose.walk and pose_frame in ["run", "stoop"]:
		key = "pace/%s/%s/%d" % [colour, pose_frame, int(_gait_distance / (RUN_STRIDE if pose_frame == "run" else STOOP_STRIDE) * WALK_PHASES) % WALK_PHASES]
	elif pose.walk:
		# Out of battle the men march with the rifle sloped on the shoulder.
		var phase := int(_gait_distance / STRIDE * WALK_PHASES) % WALK_PHASES
		var slant := clampi(roundi(_gait_dir.y * 2.0) + 2, 0, WALK_SLANTS.size() - 1)
		key = "walker/%s/%s/%d/%d" % [colour, "march" if marching(s) else "walk", phase, slant]
	elif s.wounded or pose_frame == "injured":
		key = colour + "-injured"
	elif pose_frame == "ready":
		key = colour + "-ready"
	elif pose_frame in ["ease", "look", "watch"]:
		key = colour + "-ease"
	elif pose_frame == "cower":
		key = colour + "-cower"
	elif pose_frame.begins_with("melee/"):
		var part := pose_frame.split("/")
		key = "melee/%s/%s/%d" % [colour, part[1], clampi(roundi(float(part[2]) * (MELEE_FRAMES - 1)), 0, MELEE_FRAMES - 1)]
	elif pose_frame == "guard":
		key = colour + "-guard"
	elif pose_frame in ["letter", "clean", "brew", "doze"] and not pose.walk:
		# The pencil, the rag or the stirring hand at work, the sleeper's slow
		# breathing, each man in his own time.
		var beat: float = {"letter": 0.9, "clean": 0.6, "brew": 0.75, "doze": 2.2}[pose_frame]
		key = "%s-%s%d" % [colour, pose_frame, int(Game.G.seconds / beat + s.id) % 2]
	elif pose_frame == "smoke" and not pose.walk:
		# The hand rests on his knee, and now and then goes up for a draw.
		var phase := fmod(Game.G.seconds / 7.0 + s.id * 0.317, 1.0)
		key = colour + "-smoke%d" % (2 if phase > 0.7 and phase < 0.93 else (1 if phase > 0.66 and phase < 0.97 else 0))
	_track_gait(Vector2(pose.x, pose.y), pose.walk)
	# Both sheets face right; the enemy is mirrored, and walkers turn to face their way.
	var flip: bool = (s.side == 1) != bool(pose.flip)
	if key.begins_with("lying/"):
		# He went over backward, so his head lies the other way.
		flip = not flip
	if pose_frame == "watch":
		# The sentry faces their line.
		flip = TrenchTerrain.facing(s.t) < 0.0 if s.t >= 0 else flip
	if pose_frame == "look" and not pose.walk:
		# Looking about: turning one way, then the other.
		flip = flip != (int(Game.G.seconds / 1.7 + s.id * 0.61) % 3 == 1)
	flip = _as_hit(s, key, struck != "", flip)
	var idle = Game.life.visible_idle(s) if s.side == 0 and s.alive and s.role == "line" else null
	var smoking: bool = idle != null and idle.kind == "smoke" and not pose.walk
	if key != _frame_key or smoking != _wants_smoke or flip != _flip or _selected != _shown_selected:
		_frame_key = key
		_flip = flip
		_shown_selected = _selected
		var f: Dictionary
		if key.begins_with("work/"):
			f = work_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("fall/"):
			f = fall_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("crawl/"):
			f = crawl_frame(colour, int(key.get_slice("/", 2)))
		elif key.begins_with("limp/"):
			f = limp_frame(colour, int(key.get_slice("/", 2)))
		elif key.begins_with("down/"):
			f = down_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("pace/"):
			f = pace_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("melee/"):
			f = melee_frame(colour, key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("carry/"):
			f = carry_frame(colour, int(key.get_slice("/", 2)), int(key.get_slice("/", 3)))
		elif key.begins_with("lying/"):
			f = lying_frame(colour)
		elif key.begins_with("surrender/"):
			f = surrender_frame(colour, int(key.get_slice("/", 2)))
		elif key.begins_with("walker/"):
			var part := key.split("/")
			f = walker_frame(part[1], part[2], int(part[3]), int(part[4]))
		else:
			f = frame(key)
		var glow: Color = SELECT_COLOURS.get(UserSettings.colour_mode, SELECT_COLOURS.off) if _selected else Color(0, 0, 0, 0)
		_wants_smoke = smoking
		_smoking = false
		if smoking:
			f = smoker_frame(key, f)
			_smoking = f.has("tip")
			_tip = f.get("tip", Vector2.ZERO)
		sprite.texture = outlined(f.texture, f.pixel_size / S, glow)
		sprite.pixel_size = f.pixel_size
		sprite.flip_h = flip
		sprite.offset = Vector2(-f.offset.x if flip else f.offset.x, f.offset.y)
	sprite.modulate = Color(light, light.a * presence)
	_fade_shadow()
	# A man filing up the sap is sunk to the shoulders in it.
	if pose.get("hole", false):
		_in_hole = true
	elif low <= 0.0:
		_in_hole = false
	sprite.position.y = -0.45 if pose.get("cover", false) and pose.walk else (-HOLE_SINK * S * low if _in_hole else 0.0)
	_update_status(s)
	_update_stripe(s)
	_update_smoke(flip, delta, light)
	_update_cues(pose_frame if not pose.walk else "", flip, delta, light)


## A man goes down facing the way he faced when he was hit, whichever way he
## will make off afterwards, and lies as he fell.
func _as_hit(s: Dictionary, key: String, struck: bool, flip: bool) -> bool:
	sprite.scale.x = 1.0
	var at := float(s.get("hitAt", -1000.0))
	if s.wounded and at != _hit_at:
		_hit_at = at
		_hit_flip = _flip if _frame_key != "" else (s.side == 1)
	if not s.wounded or _hit_at <= -1000.0:
		return flip
	if struck:
		return _hit_flip
	if key.begins_with("crawl/") and flip != _hit_flip:
		# Down on his belly, he swings round to crawl home: seen end on
		# halfway, never mirrored at a stroke.
		var turn: float = (Game.G.seconds - _hit_at - (0.0 if s.get("hitLow", false) else FALL_TIME)) / TURN_TIME
		if turn >= 0.0 and turn < 1.0:
			sprite.scale.x = maxf(0.3, absf(cos(turn * PI)))
			return flip if turn >= 0.5 else _hit_flip
	return not _hit_flip if s.role == "down" and key.begins_with("lying/") else flip


## His shadow comes and goes with him. Men in plain view share one material.
func _fade_shadow() -> void:
	if presence >= 1.0:
		shadow.material_override = _shadow_material
		return
	if _own_shadow == null:
		_own_shadow = _shadow_material.duplicate()
	_own_shadow.albedo_color.a = _shadow_material.albedo_color.a * presence
	shadow.material_override = _own_shadow


## Where the rifle's tip is drawn now, in world space: the bullets of this
## man leave from here. Null while he has no picture.
func muzzle_world() -> Variant:
	var texture := sprite.texture
	if texture == null or not visible:
		return null
	if not _muzzles.has(_frame_key):
		var image := texture.get_image()
		var tip := Vector2(-1, -1)
		var rows := 0.0
		var count := 0
		for x in range(image.get_width() - 1, -1, -1):
			for y in image.get_height():
				if image.get_pixel(x, y).a > 0.5:
					rows += y
					count += 1
			if count > 0:
				tip = Vector2(x, rows / count)
				break
		_muzzles[_frame_key] = tip
	var px: Vector2 = _muzzles[_frame_key]
	if px.x < 0.0:
		return null
	var size := Vector2(texture.get_width(), texture.get_height())
	var u := px.x + 0.5
	if sprite.flip_h:
		u = size.x - u
	var local := Vector3((sprite.offset.x + u - size.x / 2.0) * sprite.pixel_size,
		(sprite.offset.y + size.y / 2.0 - (px.y + 0.5)) * sprite.pixel_size, 0.0)
	return sprite.global_transform * local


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
		_gait_distance = fmod(_gait_distance + distance, GAIT_WRAP)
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


static var _stripe_texture: Texture2D
var _stripe: Sprite3D


## A veteran (Combat.veteran) wears a small gold chevron over his helmet.
func _update_stripe(s: Dictionary) -> void:
	var show: bool = s.side == 0 and Combat.veteran(s) and sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED
	if not show:
		if _stripe != null:
			_stripe.visible = false
		return
	if _stripe == null:
		if _stripe_texture == null:
			# A gold chevron two pixels thick, inked round its edge.
			var img := Image.create(11, 8, false, Image.FORMAT_RGBA8)
			var gold := Color("#f0cc62")
			var ink := Color("#1c1a12")
			var core := {}
			for x in range(1, 10):
				var y := 5 - absi(x - 5)
				core[Vector2i(x, y + 1)] = true
				core[Vector2i(x, y + 2)] = true
			for p in core:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = p + d
					if q.x >= 0 and q.y >= 0 and q.x < 11 and q.y < 8 and not core.has(q):
						img.set_pixelv(q, ink)
			for p in core:
				img.set_pixelv(p, gold)
			_stripe_texture = ImageTexture.create_from_image(img)
		_stripe = Sprite3D.new()
		_stripe.texture = _stripe_texture
		_stripe.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_stripe.pixel_size = 0.9 * S
		_stripe.shaded = false
		_stripe.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.add_child(_stripe)
	_stripe.visible = true
	# Just above the top of the picture, over the helmet.
	if sprite.texture != null:
		var top: float = sprite.offset.y + sprite.texture.get_height() / 2.0
		# The picture's top includes the outline padding and the rifle's
		# reach; the helmet sits a little below it, over the feet.
		_stripe.position = Vector3(0.0, top * sprite.pixel_size - 1.2 * S, 0.02)
	_stripe.modulate = Color(sprite.modulate.lerp(Color.WHITE, 0.4), presence)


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
		add_child(MapLabel.dress(_status, 11.0))
	_status.visible = true
	_status.text = "MG crew" if s.role == "mg" else "%d/10 · %d%% morale" % [s.rounds, roundi(Game.soldier_morale(s))]
