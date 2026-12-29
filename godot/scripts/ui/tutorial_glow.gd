class_name TutorialGlow
extends Control
## Points at the thing a lesson speaks of: a ring that breathes round a man, a
## flag or a gun on the field, or a frame round a button; an arrow at the edge
## of the screen when it is out of the picture.

const GOLD := Color("#f3d27a")
const EDGE := 46.0

## A Control, {"at": Vector2 on the screen, "r": radius}, or null.
var target: Variant = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func point(at: Variant) -> void:
	target = at
	visible = at != null
	queue_redraw()


func _draw() -> void:
	if target == null:
		return
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
	if target is Control:
		if not is_instance_valid(target) or not target.is_visible_in_tree():
			return
		var frame: Rect2 = Rect2(target.global_position - global_position, target.size).grow(2.0 + 2.0 * beat)
		draw_rect(frame.grow(2.0), Color(GOLD, 0.25 + 0.2 * beat), false, 5.0)
		draw_rect(frame, Color(GOLD, 0.95), false, 2.0)
		return
	var at: Vector2 = target.at
	var inside := Rect2(Vector2.ZERO, size).grow(-EDGE)
	if inside.has_point(at):
		var r: float = target.r + 5.0 * beat
		draw_arc(at, r + 3.0, 0, TAU, 48, Color(GOLD, 0.22 + 0.2 * beat), 7.0, true)
		draw_arc(at, r, 0, TAU, 48, Color(GOLD, 0.95), 2.0, true)
		return
	var tip := at.clamp(inside.position, inside.end)
	var way := (at - tip).normalized()
	var side := way.orthogonal() * 13.0
	tip += way * (4.0 + 8.0 * beat)
	draw_colored_polygon(PackedVector2Array([tip + way * 16.0, tip + side - way * 8.0, tip - side - way * 8.0]), GOLD)
