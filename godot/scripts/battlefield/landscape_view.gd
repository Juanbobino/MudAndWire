class_name LandscapeView
extends Node3D
## The trees, stumps, logs, bushes and grass of the battlefield (Landscape)
## are painted into the ground picture with the tents (MapArt.landscape_art).
## This keeps only where a crow can perch on them: the broken tops of the
## snags and the crowns of the trees, standing to the camera as drawn; and it
## stands up the trees that lean out over a trench (MapArt.tree_overhangs).

var ground: Callable
## Each perch as a world point and the map point of its tree (FieldLife).
var perches: Array = []
var _built := ""
var _standing: Array[Sprite3D] = []
var _stood := ""
## Picture pixels to a map unit, as sharp as the ground around them.
const SCALE := 1.4
## How far the standing trees are brought toward the camera (world units), so
## no bank below them cuts into the trunk. The view is orthographic: it does
## not move them on screen.
const NEARER := 0.5


## Finds the perches for the battle's trees once its ground is known.
func build() -> void:
	var trees: Array = Game.landscape.trees()
	var key := "%d:%d" % [trees.size(), int(trees[0].seed) if not trees.is_empty() else 0]
	if key == _built:
		return
	_built = key
	perches.clear()
	for t in trees:
		if t.kind not in ["snag", "tree"] or not MapArt.tree_shown(t):
			continue
		var drawn: Dictionary = MapArt.tree_art(t)
		var top := MapArt.upright_point(t.x, t.y, float(drawn.top) - 1.0)
		if MapArt.tree_overhangs(t):
			# Up in the air over the trench, not down on its floor.
			var foot := Vector2(t.x, t.y)
			perches.append({"at": TrenchTerrain.world(top.x, top.y, _height(foot)) + _toward_camera() * (NEARER + 0.1), "map": foot})
			continue
		var lift := _height(top)
		perches.append({"at": TrenchTerrain.world(top.x, top.y, lift + 0.08), "map": Vector2(t.x, t.y)})


func _height(p: Vector2) -> float:
	return ground.call(p) if ground.is_valid() else 0.0


func _toward_camera() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_basis.z if camera != null else Vector3.ZERO


## Stands up the trees that hang over a trench, as the ground is painted
## without them. Drawn after the works and before the men, who stay in view.
func stand_trees() -> void:
	var over: Array = Game.landscape.trees().filter(MapArt.tree_overhangs)
	var key := str(over.map(func(t): return [t.x, t.y, t.seed]))
	if key == _stood:
		return
	_stood = key
	for s in _standing:
		s.queue_free()
	_standing.clear()
	over.sort_custom(func(a, b): return a.y < b.y)
	for t in over:
		var h: float = t.h
		var wide := h * 1.3 + 40.0
		var tall := h * 1.3 + 20.0
		var image := Image.new()
		image.load_svg_from_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s %s %s %s\" width=\"%d\" height=\"%d\" shape-rendering=\"crispEdges\">%s</svg>" % [
			-wide / 2.0, -tall + 6.0, wide, tall, ceili(wide * SCALE), ceili(tall * SCALE), MapArt.tree_parts(MapArt.tree_art(t).art)[1]], 1.0)
		var s := Sprite3D.new()
		s.texture = ImageTexture.create_from_image(image)
		s.pixel_size = TrenchTerrain.S / SCALE
		s.offset = Vector2(0.0, (tall / 2.0 - 6.0) * SCALE)
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		s.shaded = false
		s.render_priority = -1
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = TrenchTerrain.world(t.x, t.y, _height(Vector2(t.x, t.y))) + _toward_camera() * NEARER
		add_child(s)
		_standing.append(s)


## The hour's light, as it falls on the painted ground.
func light(tint: Color) -> void:
	for s in _standing:
		s.modulate = tint
