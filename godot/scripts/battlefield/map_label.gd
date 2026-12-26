class_name MapLabel
extends RefCounted
## The names and notes written over the map: all in the game's own bold face,
## and growing only gently as the view zooms in, so that close up they stay
## captions instead of covering what they name.

const GROUP := "map_labels"
## How much of the zoom the lettering follows (0 none, 1 all of it).
const FOLLOW := 0.3


## Dresses a label. `drop` hangs it that many map units below its point.
static func dress(label: Label3D, drop := 0.0) -> Label3D:
	label.font = UiTheme.bold()
	label.set_meta("size", label.pixel_size)
	label.set_meta("drop", drop)
	label.add_to_group(GROUP)
	fit(label, _zoom)
	return label


static var _zoom := 1.0


static func fit(label: Label3D, zoom: float) -> void:
	label.pixel_size = float(label.get_meta("size")) * pow(zoom, 1.0 - FOLLOW)
	var drop: float = label.get_meta("drop")
	if drop != 0.0:
		label.offset = Vector2(0, -drop * TrenchTerrain.S / label.pixel_size)


static func fit_all(tree: SceneTree, zoom: float) -> void:
	if is_equal_approx(zoom, _zoom):
		return
	_zoom = zoom
	for label in tree.get_nodes_in_group(GROUP):
		fit(label, zoom)
