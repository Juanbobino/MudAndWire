class_name TrenchProps
extends Node3D
## Things built into the trenches, as models standing in the relief:
## - the scaling ladders on every fire step, three to a trench, that assault
##   parties climb to go over the top (Combat.LADDER_ROWS);
## - the trench upgrades (trenchUpgradeArt in the original, where they are
##   small flat marks): level 1 a sandbag parapet along the enemy-side lip,
##   level 2 timber revetments shoring the rear wall, level 3 plank landings
##   on the floor and boards facing the fire step.

const S := TrenchTerrain.S
const LIFT := TrenchTerrain.LIFT
## The original's timber bays and board landings (y of each station).
## How far a ladder's rails stand off the wall and parapet, in world units.
const LADDER_CLEAR := 0.9 * LIFT
const BAYS := [163.0, 225.0, 289.0, 389.0]

const COLOURS := {
	"bag": Color("#a48d68"), "bag_dark": Color("#86704f"),
	"wood": Color("#7a5a3a"), "wood_light": Color("#a07a4e"), "ladder": Color("#9c7b50"), "rung": Color("#b8935f"), "wood_dark": Color("#4a3622"),
}

var _key := ""
var _layers: Dictionary = {}
var _boxes: Dictionary = {}


func _material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 1.0
	return m


## Collects one box: size in map units (along the trench, high, across), the
## centre as a map point and a relief height, turned with the trench line.
func _add(colour: String, size: Vector3, p: Vector2, height: float, angle: float, tilt := 0.0) -> void:
	# Local x runs down the trench line (map direction (sin a, cos a)), y up,
	# z across it; tilt leans y about the trench line.
	var basis := Basis(Vector3.UP, angle - PI / 2.0) * Basis(Vector3.RIGHT, tilt)
	basis = basis.scaled_local(Vector3(size.x * S, size.y * S, size.z * S))
	var t := Transform3D(basis, TrenchTerrain.world(p.x, p.y, height))
	if not _boxes.has(colour):
		_boxes[colour] = []
	_boxes[colour].append(t)


func _build() -> void:
	for layer in _layers.values():
		layer.queue_free()
	_layers.clear()
	for colour in _boxes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mm.mesh = mesh
		mm.instance_count = _boxes[colour].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, _boxes[colour][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = _material(COLOURS[colour])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_layers[colour] = node
	_boxes.clear()


static func _near(y: float, rows: Array, gap: float) -> bool:
	for r in rows:
		if absf(y - r) < gap:
			return true
	return false


func refresh() -> void:
	var G := Game.G
	if G.is_empty() or TrenchTerrain.heights.is_empty():
		return
	var key := str([G.trenches.map(func(T): return T.upgrade), TrenchTerrain.with_sap, TrenchTerrain.built_front])
	if key == _key:
		return
	_key = key
	for t in Config.XS.size():
		_ladders(t)
		var level: int = G.trenches[t].upgrade
		if level >= 1:
			_sandbags(t)
		if level >= 2:
			_revetments(t)
		if level >= 3:
			_landings(t)
	_build()


## A ladder from the fire step up over the parapet: two rails and six rungs.
func _ladders(t: int) -> void:
	for y in Combat.LADDER_ROWS:
		var foot: Dictionary = TrenchTerrain.across(t, y, TrenchTerrain.STEP_OFFSET + 1.5)
		var head: Dictionary = TrenchTerrain.across(t, y, 21.0)
		var along := Vector2(sin(foot.angle), cos(foot.angle)) # down the trench line
		# Standing on the fire step and resting on the parapet, the ladder lies
		# clear of the wall the whole way up: wherever the ground along either
		# rail would come through it, the head is raised until it does not.
		var low := maxf(TrenchTerrain.STEP_HEIGHT * LIFT, _ground_under(foot.p, along) + 0.3 * LIFT)
		var high := maxf(9.0 * LIFT, _ground_under(head.p, along) + LADDER_CLEAR)
		for k in range(1, 25):
			var f := k / 24.0
			var need := _ground_under(foot.p.lerp(head.p, f), along) + LADDER_CLEAR
			high = maxf(high, low + (need - low) / f)
		var a := TrenchTerrain.world(foot.p.x, foot.p.y, low)
		var b := TrenchTerrain.world(head.p.x, head.p.y, high)
		var length := a.distance_to(b) / S
		var tilt := atan2((b - a).y, Vector2(b.x - a.x, b.z - a.z).length())
		var facing := TrenchTerrain.facing(t)
		for side in [-4.0, 4.0]:
			var mid: Vector2 = (foot.p + head.p) / 2.0 + along * side
			_add("ladder", Vector3(1.5, length, 1.5), mid, (low + high) / 2.0, foot.angle, -facing * (PI / 2.0 - tilt))
		for k in 7:
			var f := (k + 0.6) / 7.6
			var p: Vector2 = foot.p.lerp(head.p, f)
			_add("rung", Vector3(9.0, 1.1, 1.1), p, lerpf(low, high, f), foot.angle)


## The highest ground under a ladder's two rails and its middle at p.
func _ground_under(p: Vector2, along: Vector2) -> float:
	var top := -INF
	for side in [-4.8, 0.0, 4.8]:
		top = maxf(top, TrenchTerrain.relief_at(p + along * side) * LIFT)
	return top


## Two courses of sandbags along the enemy-side lip, leaving the connections,
## the gun emplacements and the ladders clear.
func _sandbags(t: int) -> void:
	var y := 2.0
	var row := 0
	while y < 520.0:
		if not TrenchTerrain.is_open(y) and not _near(y, Combat.GUN_POSITIONS, 22.0) and not _near(y, Combat.LADDER_ROWS, 6.0):
			var q: Dictionary = TrenchTerrain.across(t, y, 21.5)
			var h := TrenchTerrain.relief_at(q.p) * LIFT
			_add("bag" if row % 2 == 0 else "bag_dark", Vector3(6.0, 3.2, 5.0), q.p, h + 1.3 * S, q.angle)
			var r: Dictionary = TrenchTerrain.across(t, y + 2.8, 21.0)
			_add("bag_dark" if row % 2 == 0 else "bag", Vector3(5.6, 3.0, 4.6), r.p, h + 4.6 * S, r.angle)
		y += 5.6
		row += 1


## Timber revetments: a plank wall with two posts against the rear wall.
func _revetments(t: int) -> void:
	for y in BAYS:
		var wall: Dictionary = TrenchTerrain.across(t, y, -10.5)
		var floor_h := -15.0 * LIFT
		var top := -2.0 * LIFT
		_add("wood", Vector3(26.0, (top - floor_h) / S, 1.2), wall.p, (floor_h + top) / 2.0, wall.angle)
		for k in 4:
			var board := (k + 0.5) / 4.0
			_add("wood_light", Vector3(25.6, 0.5, 1.3), wall.p, lerpf(floor_h, top, board), wall.angle)
		for side in [-12.5, 12.5]:
			var post: Dictionary = TrenchTerrain.across(t, y + side, -9.6)
			_add("wood_dark", Vector3(1.6, (top - floor_h) / S + 2.0, 1.6), post.p, (floor_h + top) / 2.0 + 1.0 * S, post.angle)


## Plank landings on the floor and boards facing the fire step.
func _landings(t: int) -> void:
	for y in BAYS:
		for k in 5:
			var slat: Dictionary = TrenchTerrain.across(t, y - 10.0 + k * 5.0, -2.0)
			_add("wood_light", Vector3(3.2, 0.8, 11.0), slat.p, -15.0 * LIFT + 0.4 * S, slat.angle)
	for line in TrenchTerrain.fire_step_lines():
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			var mid := (a + b) / 2.0
			var face := mid - Vector2(TrenchTerrain.facing(_trench_of(mid)) * TrenchTerrain.STEP_WIDTH / 2.0, 0.0)
			var angle := atan2(b.x - a.x, b.y - a.y)
			var riser := (TrenchTerrain.STEP_HEIGHT + 15.0) * LIFT
			_add("wood", Vector3(a.distance_to(b), riser / S, 0.8), face, (TrenchTerrain.STEP_HEIGHT - 15.0) / 2.0 * LIFT, angle)


static func _trench_of(p: Vector2) -> int:
	var best := 0
	for t in Config.XS.size():
		if absf(Game.trench_x_at(t, p.y) - p.x) < absf(Game.trench_x_at(best, p.y) - p.x):
			best = t
	return best
