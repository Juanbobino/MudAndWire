class_name LandscapeView
extends Node3D
## The trees, stumps and bushes of the battlefield (Landscape), standing to
## the camera in front of the ground they grow from. Only their shadows, the
## fallen logs and the grass are painted into the ground (MapArt.landscape_art).
## It also keeps where a crow can perch: the broken tops of the snags and the
## crowns of the trees.

## Picture pixels to a map unit.
const SCALE := 2.5
## How far the trees are brought toward the camera (world units), so no bank
## below them cuts into the trunk. The view is orthographic: it does not move
## them on screen.
const NEARER := 0.5
const SHEET_WIDTH := 1024

var ground: Callable
## Each perch as a world point and the map point of its tree (FieldLife).
var perches: Array = []
var _built := ""
var _standing: MeshInstance3D
var _material: StandardMaterial3D


## Stands up the battle's trees and finds the perches, once its ground is known.
func build() -> void:
	var trees: Array = Game.landscape.trees().filter(func(t): return t.kind != "log" and MapArt.tree_shown(t))
	var key := str(trees.map(func(t): return [t.x, t.y, t.seed]))
	if key == _built:
		return
	_built = key
	# Back to front, so the nearer tree covers the farther.
	trees.sort_custom(func(a, b): return a.y < b.y)
	perches.clear()
	var pictures: Array = []
	var view := facing()
	for t in trees:
		var drawn: Dictionary = MapArt.tree_art(t)
		pictures.append(_picture(t, MapArt.tree_parts(drawn.art)[1]))
		if t.kind in ["snag", "tree"]:
			# At the top of the tree as it stands, in front of its wood.
			var foot := Vector2(t.x, t.y)
			perches.append({"at": _foot(foot) + view.y * (float(drawn.top) - 1.0) * TrenchTerrain.S + view.z * 0.1, "map": foot})
	_stand(trees, pictures)


## The way the camera looks at the field: x across the screen, y up it, z out of it.
static func facing() -> Basis:
	return Basis(Vector3.UP, CameraRig.YAW) * Basis(Vector3.RIGHT, -CameraRig.ELEVATION)


func _foot(p: Vector2) -> Vector3:
	return TrenchTerrain.world(p.x, p.y, ground.call(p) if ground.is_valid() else 0.0) + facing().z * NEARER


## One tree's picture cut close, and where its corner lies from the foot
## (pixels, y down).
func _picture(t: Dictionary, art: String) -> Dictionary:
	var wide := float(t.h) * 1.3 + 40.0
	var tall := float(t.h) * 1.3 + 20.0
	var image := Image.new()
	image.load_svg_from_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s %s %s %s\" width=\"%d\" height=\"%d\" shape-rendering=\"crispEdges\">%s</svg>" % [
		-wide / 2.0, -tall + 6.0, wide, tall, ceili(wide * SCALE), ceili(tall * SCALE), art], 1.0)
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	return {"image": image.get_region(used), "corner": Vector2(used.position) - Vector2(wide / 2.0, tall - 6.0) * SCALE}


## All the trees as one mesh over one sheet of pictures. It is drawn after
## the ground and the works and before the men, who stay in view.
func _stand(trees: Array, pictures: Array) -> void:
	if _standing == null:
		_standing = MeshInstance3D.new()
		_standing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		_material.texture_repeat = false
		_material.render_priority = -1
		_standing.material_override = _material
		add_child(_standing)
	_standing.mesh = null
	if trees.is_empty():
		return
	# Laid out in rows on the sheet, tallest first, two clear pixels apart.
	var order: Array = range(pictures.size())
	order.sort_custom(func(a, b): return pictures[a].image.get_height() > pictures[b].image.get_height())
	var at := Vector2i(2, 2)
	var row := 0
	for i in order:
		var size: Vector2i = pictures[i].image.get_size()
		if at.x + size.x + 2 > SHEET_WIDTH:
			at = Vector2i(2, at.y + row + 2)
			row = 0
		pictures[i].at = at
		at.x += size.x + 2
		row = maxi(row, size.y)
	var sheet := Image.create(SHEET_WIDTH, at.y + row + 2, false, Image.FORMAT_RGBA8)
	for p in pictures:
		sheet.blit_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.at)
	_material.albedo_texture = ImageTexture.create_from_image(sheet)
	var view := facing()
	var texel := TrenchTerrain.S / SCALE
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in trees.size():
		var foot := _foot(Vector2(trees[i].x, trees[i].y))
		var size := Vector2(pictures[i].image.get_size())
		var corner: Vector2 = pictures[i].corner
		var from := Vector2(pictures[i].at)
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var p := (corner + c * size) * texel
			tool.set_uv((from + c * size) / Vector2(sheet.get_size()))
			tool.add_vertex(foot + view.x * p.x - view.y * p.y)
	_standing.mesh = tool.commit()


## The hour's light, as it falls on the painted ground.
func light(tint: Color) -> void:
	if _material != null:
		_material.albedo_color = tint
