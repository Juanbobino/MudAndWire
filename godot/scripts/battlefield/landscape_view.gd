class_name LandscapeView
extends Node3D
## The trees, stumps, logs, bushes and grass of the battlefield (Landscape)
## are painted into the ground picture with the tents (MapArt.landscape_art).
## This keeps only where a crow can perch on them: the broken tops of the
## snags and the crowns of the trees, standing to the camera as drawn.

var ground: Callable
## Each perch as a world point and the map point of its tree (FieldLife).
var perches: Array = []
var _built := ""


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
		var lift: float = ground.call(top) if ground.is_valid() else 0.0
		perches.append({"at": TrenchTerrain.world(top.x, top.y, lift + 0.08), "map": Vector2(t.x, t.y)})
