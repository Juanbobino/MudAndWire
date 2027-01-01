class_name LandscapeView
extends Node3D
## The trees, stumps, bushes and fallen trunks of the battlefield (Landscape),
## standing to the camera in front of the ground they grow from. Each kind has
## its own sheet of pictures in assets/ground (GroundStyle); their shadows are
## GroundPieces'.
## It also keeps where a crow can perch: the broken tops of the snags and the
## crowns of the trees.

## The pictures on each kind's sheet, side by side, lowest first.
const FRAMES := {"snag": 6, "stump": 4, "tree": 5, "bush": 4, "log": 4, "rock": 4, "wall_ruin": 5}
## How far the trees are brought toward the camera (world units), so no bank
## below them cuts into the trunk. The view is orthographic: it does not move
## them on screen.
const NEARER := 0.5
const SHEET_WIDTH := 1024
## How many rows of a ruined wall's picture lie before its middle (`below`).
const WALL_BELOW := 16

var ground: Callable
## Each perch as a world point and the map point of its tree (FieldLife).
var perches: Array = []
var _built := ""
var _standing: MeshInstance3D
var _material: ShaderMaterial


## Stands up the battle's trees and finds the perches, once its ground is known.
func build() -> void:
	var trees: Array = Game.landscape.trees().filter(func(t): return MapArt.tree_shown(t))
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
		var picture := _picture(t)
		pictures.append(picture)
		if t.kind in ["snag", "tree"]:
			# At the top of the tree as it stands, in front of its wood.
			var foot := Vector2(t.x, t.y)
			perches.append({"at": _foot(foot) + view.y * (float(picture.top) - 2.0) * GroundStyle.PIXEL * TrenchTerrain.S + view.z * 0.1, "map": foot})
	_stand(trees, pictures)


## The way the camera looks at the field: x across the screen, y up it, z out of it.
static func facing() -> Basis:
	return Basis(Vector3.UP, CameraRig.YAW) * Basis(Vector3.RIGHT, -CameraRig.ELEVATION)


func _foot(p: Vector2) -> Vector3:
	return TrenchTerrain.world(p.x, p.y, ground.call(p) if ground.is_valid() else 0.0) + facing().z * NEARER


static var _frames := {}


## Every picture of a kind, cut close: {image, corner (from the foot, y down,
## in pixels), top (how high it stands, in pixels)}, as drawn and turned round.
static func frames(kind: String) -> Array:
	if not _frames.has(kind):
		var sheet := GroundStyle.image(kind)
		var wide: int = sheet.get_width() / int(FRAMES[kind])
		var tall := sheet.get_height()
		var out: Array = []
		for f in int(FRAMES[kind]):
			var pair: Array = []
			for flip in 2:
				var cell := sheet.get_region(Rect2i(f * wide, 0, wide, tall))
				if flip:
					cell.flip_x()
				var used := cell.get_used_rect()
				# A trunk on the ground lies about its middle; the rest stand on their feet.
				var foot := Vector2(wide / 2.0, roundf(tall * 0.62) if kind == "log" else tall - (WALL_BELOW if kind == "wall_ruin" else 2.0))
				pair.append({"image": cell.get_region(used), "corner": Vector2(used.position) - foot, "top": foot.y - used.position.y})
			out.append(pair)
		_frames[kind] = out
	return _frames[kind]


## The picture for a tree: one of the two nearest its height, so that trees
## alike in height are not all the same.
static func _picture(t: Dictionary) -> Dictionary:
	var all := frames(t.kind)
	var seed := int(t.seed)
	var order: Array = range(all.size())
	var tall: float = float(t.h) / GroundStyle.PIXEL
	order.sort_custom(func(a, b): return absf(all[a][0].top - tall) < absf(all[b][0].top - tall))
	var pick: int = seed % all.size() if t.kind in ["log", "wall_ruin"] else order[seed % 2]
	return (all[pick][seed / 2 % 2] as Dictionary).duplicate()


## All the trees as one mesh over one sheet of pictures. It is drawn after
## the ground and the works and before the men, who stay in view.
func _stand(trees: Array, pictures: Array) -> void:
	if _standing == null:
		_standing = MeshInstance3D.new()
		_standing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_material = ShaderMaterial.new()
		_material.shader = Shader.new()
		_material.shader.code = GroundPieces.HEAD % [", depth_draw_never", "filter_nearest_mipmap, repeat_disable"] + GroundStyle.UPRIGHT + GroundPieces.STANDING
		_material.render_priority = GroundStyle.LAYER_TREES
		_standing.material_override = _material
		add_child(_standing)
	_standing.mesh = null
	if trees.is_empty():
		return
	# Laid out in rows on the sheet, tallest first, eight clear pixels apart.
	var order: Array = range(pictures.size())
	order.sort_custom(func(a, b): return pictures[a].image.get_height() > pictures[b].image.get_height())
	var at := Vector2i(8, 8)
	var row := 0
	for i in order:
		var size: Vector2i = pictures[i].image.get_size()
		if at.x + size.x + 8 > SHEET_WIDTH:
			at = Vector2i(8, at.y + row + 8)
			row = 0
		pictures[i].at = at
		at.x += size.x + 8
		row = maxi(row, size.y)
	var sheet := Image.create(SHEET_WIDTH, at.y + row + 8, false, Image.FORMAT_RGBA8)
	for p in pictures:
		sheet.blit_rect(p.image, Rect2i(Vector2i.ZERO, p.image.get_size()), p.at)
	sheet.generate_mipmaps()
	_material.set_shader_parameter("picture", ImageTexture.create_from_image(sheet))
	var view := facing()
	var texel := TrenchTerrain.S * GroundStyle.PIXEL
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in trees.size():
		var foot := _foot(Vector2(trees[i].x, trees[i].y))
		# Its pixels in line with the ground's.
		foot += view.x * (snappedf(foot.dot(view.x), texel) - foot.dot(view.x)) + view.y * (snappedf(foot.dot(view.y), texel) - foot.dot(view.y))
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
		_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
