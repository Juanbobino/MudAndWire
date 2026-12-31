class_name BuildupMarks
extends Node3D
## The enemy's preparations for an assault, as scouting reported them
## (Buildup.marks): ladders, wire gaps, gas cylinders and the assembly,
## pencilled on the map in a warning ochre where they were seen. A small
## stake marks each spot. Nothing shows until someone has gone to look. The
## marksmen in the ruined houses are marked in the same way (Ruins.marks).

const S := TrenchTerrain.S
const INK := Color("#f3b87c")
const OUTLINE := Color("#1b130c")

var _labels: Array[Label3D] = []
var _pulse := 0.0


func refresh(light: Color, delta: float) -> void:
	if Game.G.is_empty():
		return
	_pulse += delta
	var marks: Array = Game.buildup.marks() + Game.ruins.marks()
	for i in marks.size():
		if i >= _labels.size():
			var label := Label3D.new()
			label.font_size = 40
			label.pixel_size = 0.011
			label.outline_size = 12
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.render_priority = 3
			label.outline_render_priority = 2
			add_child(MapLabel.dress(label))
			_labels.append(label)
		var label := _labels[i]
		var mark: Dictionary = marks[i]
		var p := Vector2(mark.x, mark.y)
		label.visible = true
		label.text = "▼ " + String(mark.label) if mark.kind != "assembly" else String(mark.label)
		label.position = TrenchTerrain.world(p.x, p.y, TrenchTerrain.relief_at(p) * TrenchTerrain.LIFT + (2.4 if mark.kind == "marksman" else 1.0))
		var beat := 0.82 + 0.18 * sin(_pulse * 2.4 + i)
		label.modulate = Color(INK * light.lerp(Color.WHITE, 0.55), beat)
		label.outline_modulate = Color(OUTLINE, 0.95)
	for i in range(marks.size(), _labels.size()):
		_labels[i].visible = false
