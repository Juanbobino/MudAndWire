class_name SightOverlay
extends Control
## The selected soldier's watch sight (soldier-vision.js mwVisionOverlay):
## a pale fan of the ground he can see, cut short by trench walls, smoke and
## the dark; dashed lines to every enemy he has confirmed; and brackets where
## a lost contact was last seen. Shown while "Show sight" is on.

var rig: CameraRig
var enabled := false
var _ends: Array = []
var _origin := Vector2.ZERO
var _key := ""
var _clock := 0.0
var _marking := false
## Screen position of a soldier's body, given by the battlefield.
var soldier_screen: Callable


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Ports mwVisionSelection(): the first selected man standing watch.
static func watcher() -> Variant:
	for id in Game.G.get("selection", []):
		var s = Game.by_id(id)
		if s != null and s.alive and s.side == 0 and SoldierVision.observer(s):
			return s
	return null


## Ports mwVisionSummary().
static func summary() -> String:
	var s = watcher()
	if s == null:
		return "Sleeping and wounded men are not standing watch. Wake a fit soldier to inspect sight."
	var V := Game.vision
	V.update()
	var n: int = Game.G.men.filter(func(t): return t.side != s.side and V.contacts.get("%d>%d" % [s.id, t.id], {}).get("confirmed", false)).size()
	var post: bool = s.t >= 0 and s.t < Game.G.trenches.size() and Game.G.trenches[s.t].op
	return "Watch sight %d map units%s. %s. Walls, smoke, fog and darkness block or shorten sight; rifle range alone does not permit a shot. Reports remain estimates." % [
		roundi(V.sight_range(s)), " · observation post" if post else "",
		("%d visually confirmed %s" % [n, "contact" if n == 1 else "contacts"]) if n else "No visually confirmed target"]


func _process(delta: float) -> void:
	_clock += delta
	var mark = Game.G.get("attention") if not Game.G.is_empty() else null
	_marking = mark != null and Time.get_ticks_msec() < mark.until
	var s = watcher() if enabled and not Game.G.is_empty() else null
	visible = s != null or _marking
	if s == null:
		_ends.clear()
		queue_redraw()
		return
	if _clock < 0.1:
		queue_redraw()
		return
	_clock = 0.0
	var V := Game.vision
	V.update()
	var a := Game.pos_of(s)
	var range: float = V.sight_range(s)
	var key := "%d|%d|%d|%s|%d" % [s.id, roundi(a.x / 2), roundi(a.y / 2), V.environment, roundi(range)]
	if key != _key:
		_key = key
		_origin = Vector2(a.x, a.y)
		_ends.clear()
		for i in 64:
			var angle := i * PI / 32.0
			var dir := Vector2(cos(angle), sin(angle))
			var far := _origin + dir * range
			var hit = V.block(s, a, {"x": far.x, "y": far.y})
			var lo := 0.0
			var hi := minf(range, maxf(0.0, hit.distance - 0.7)) if hit != null else range
			for _n in 6:
				var mid := (lo + hi) / 2.0
				var p := _origin + dir * mid
				if mid <= range * exp(-SoldierVision.smoke_depth(a, {"x": p.x, "y": p.y})):
					lo = mid
				else:
					hi = mid
			_ends.append(_origin + dir * lo)
	queue_redraw()


## Ports mwAttentionVisuals(): a pulsing ring on the men a journal warning names.
func _draw_attention() -> void:
	var a = Game.G.get("attention")
	var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 160.0)
	for i in a.ids.size():
		if a.cycle >= 0 and i != a.cycle:
			continue
		var p = soldier_screen.call(a.ids[i]) if soldier_screen.is_valid() else null
		if p == null:
			continue
		draw_arc(p, 22.0, 0, TAU, 32, Color(0.96, 0.45, 0.25, 0.9 * pulse), 2.5, true)
		draw_arc(p, 28.0, 0, TAU, 32, Color(0.96, 0.85, 0.55, 0.5 * pulse), 1.5, true)


func _draw() -> void:
	if _marking:
		_draw_attention()
	var s = watcher()
	if s == null or _ends.is_empty() or rig == null:
		return
	var V := Game.vision
	var o := rig.map_to_screen(_origin)
	var pts := PackedVector2Array()
	for p in _ends:
		pts.append(rig.map_to_screen(p))
	for i in pts.size():
		draw_colored_polygon(PackedVector2Array([o, pts[i], pts[(i + 1) % pts.size()]]), Color(0.718, 0.698, 0.545, 0.075))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.788, 0.749, 0.576, 0.4), 1.0, true)
	var here := rig.map_to_screen(Vector2(Game.pos_of(s).x, Game.pos_of(s).y))
	for target in Game.G.men:
		if target.side == s.side or not V.contacts.get("%d>%d" % [s.id, target.id], {}).get("confirmed", false) \
				or not V.detected[0].has(target.id):
			continue
		var p = V.points.get(target.id)
		if p != null:
			draw_dashed_line(here, rig.map_to_screen(Vector2(p.x, p.y)), Color(0.776, 0.702, 0.494, 0.55), 1.0, 5.0)
	var seen := {}
	for id in V.memories:
		var m: Dictionary = V.memories[id]
		var age: float = Game.G.seconds - m.at
		if V.detected[0].has(id) or age > 7.0 or seen.has("%d:%d" % [m.x, m.y]):
			continue
		seen["%d:%d" % [m.x, m.y]] = true
		var c := Color(0.753, 0.69, 0.529, 0.4 * (1.0 - age / 7.0))
		for corner in [[-28, -18, 11], [17, -18, 11], [-28, 18, 11], [17, 18, 11]]:
			var p0 := rig.map_to_screen(Vector2(m.x + corner[0], m.y + corner[1]))
			var p1 := rig.map_to_screen(Vector2(m.x + corner[0] + corner[2], m.y + corner[1]))
			draw_line(p0, p1, c, 1.0)
