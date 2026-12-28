class_name RearArea
extends Node3D
## The company's rear behind the reserve line (rearAssets(), campGround(),
## fieldGunArt(), angledTentArt() and rifleStockCrates() in the original):
## the officers' tent, the field guns with their crews and shells, the aid
## post, and the rifle-ammunition crates in the support trenches.

const S := TrenchTerrain.S
const OFFICERS := Vector2(-82, 95)
const GUNS := Vector2(-88, 260)
const HOSPITAL := Vector2(-82, 425)

var ground: Callable
var crew: CampCrew
var gun_label: Label3D
var hospital_label: Label3D
## Rifle-ammunition crates in the held support lines, as models.
var _crates: Array[Node3D] = []
## Dugout models by trench, rebuilt when the relief changes.
var _dugouts: Dictionary = {}
var _dugout_relief := ""
## One label per trench for works underway (trenchManagementOverlay()).
var _work_labels: Array[Label3D] = []


func _ready() -> void:
	# The tents and the field guns are painted into the ground picture
	# (MapArt.field_gun_painted); the shell boxes, crates and dugouts are models.
	_box(GUNS + Vector2(-40, 30), Vector3(13, 9, 11), Color("#5d4a32"))
	_box(GUNS + Vector2(-54, 28), Vector3(10, 8, 10), Color("#5d4a32"))
	# The camp's men at their work (CampCrew).
	crew = CampCrew.new()
	crew.ground = ground
	add_child(crew)
	gun_label = _label(GUNS + Vector2(0, 39))
	_label(OFFICERS + Vector2(0, 39)).text = "OFFICERS"
	hospital_label = _label(HOSPITAL + Vector2(0, 39))
	for t in Config.XS.size():
		var label := _label(Vector2.ZERO)
		label.font_size = 30
		label.modulate = Color("#e0c77d")
		_work_labels.append(label)


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return TrenchTerrain.world(p.x, p.y, (ground.call(p) if ground.is_valid() else 0.0) + lift)


static func _material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 1.0
	return NightDim.register(m)


func _mesh(mesh: PrimitiveMesh, colour: Color, at: Vector3, basis := Basis()) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = NightDim.painted(mesh)
	node.material_override = _material(colour)
	node.transform = Transform3D(basis, at)
	add_child(node)
	return node


## A box sized in map units (width along x, height, depth along y).
func _box(p: Vector2, size: Vector3, colour: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size * S
	return _mesh(mesh, colour, _at(p, size.y * S / 2.0))


## Outlines the chosen object in yellow: a dugout
## ("dugout:T") or a trench's ammunition crates ("stock:T").
func highlight(kind: String) -> void:
	var lit: Array = []
	if kind.begins_with("dugout:") and _dugouts.has(int(kind.get_slice(":", 1))):
		lit = _meshes(_dugouts[int(kind.get_slice(":", 1))])
	elif kind.begins_with("stock:"):
		var t := int(kind.get_slice(":", 1))
		for i in _crates.size():
			if _crate_trench.get(i, -1) == t:
				lit.append_array(_meshes(_crates[i]))
	var all: Array = []
	for d in _dugouts.values():
		all.append_array(_meshes(d))
	for c in _crates:
		all.append_array(_meshes(c))
	for node in all:
		var m: StandardMaterial3D = node.material_override
		var on: bool = node in lit
		var mode := BaseMaterial3D.STENCIL_MODE_OUTLINE if on else BaseMaterial3D.STENCIL_MODE_DISABLED
		if m.stencil_mode != mode:
			# A yellow edge traced round the object's outline, as a chosen
			# soldier glows (SoldierView.outlined).
			m.stencil_mode = mode
			m.stencil_color = HIGHLIGHT
			m.stencil_outline_thickness = OUTLINE


const HIGHLIGHT := Color("#f1d77a")
## How thick the yellow edge is, in world units.
const OUTLINE := 0.05
var _crate_trench: Dictionary = {}


static func _meshes(root: Node) -> Array:
	var out := []
	for child in root.get_children():
		if child is MeshInstance3D:
			out.append(child)
		out.append_array(_meshes(child))
	return out


## A dugout entrance dug into the trench's rear wall (the original's
## trench-dugout, here built up): a cut through the wall down to a dark
## doorway in a timber frame, logs and sandbags over it, earth heaped behind.
## The middle of a trench's dugout, on the map (for clicks).
static func dugout_centre(t: int) -> Vector2:
	var y := 333.0
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
	var rear := -1.0 if t < 3 else 1.0
	return Vector2(x, y) + Vector2(1.0, -slope).normalized() * rear * 24.5


func _dugout(t: int) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	var y := 333.0
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
	var rear := -1.0 if t < 3 else 1.0
	# Local frame: +x points from the dugout toward the trench, +y down the map.
	# The trench runs along (slope, 1); its normal is (1, -slope).
	var across := Vector2(1.0, -slope).normalized() * -rear
	var along := Vector2(-across.y, across.x)
	var centre := Vector2(x, y) + across * -24.5
	var place := func(lx: float, ly: float) -> Vector2:
		return centre + across * lx + along * ly
	var floor_h := TrenchTerrain.relief_at(Vector2(x, y)) * TrenchTerrain.LIFT
	# The heaped earth behind the doorway.
	var top_h := TrenchTerrain.relief_at(place.call(-10.0, 0.0)) * TrenchTerrain.LIFT
	var yaw := -atan2(across.y, across.x)
	var basis := Basis(Vector3.UP, yaw)
	var piece := func(size: Vector3, at: Vector2, h: float, colour: Color, tilt := 0.0) -> MeshInstance3D:
		var mesh := BoxMesh.new()
		mesh.size = size * S
		var m := _mesh(mesh, colour, TrenchTerrain.world(at.x, at.y, h), basis * Basis(Vector3.FORWARD, tilt))
		m.reparent(node)
		return m
	# A round pole from one point to another, by the local frame.
	var pole := func(a: Vector2, ha: float, b: Vector2, hb: float, thick: float, colour: Color) -> void:
		var pa: Vector2 = place.call(a.x, a.y)
		var pb: Vector2 = place.call(b.x, b.y)
		var from := TrenchTerrain.world(pa.x, pa.y, ha)
		var to := TrenchTerrain.world(pb.x, pb.y, hb)
		var mesh := CylinderMesh.new()
		mesh.top_radius = thick * S
		mesh.bottom_radius = thick * S
		mesh.height = from.distance_to(to)
		mesh.radial_segments = 10
		var up := (to - from).normalized()
		var side := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		_mesh(mesh, colour, (from + to) / 2.0, Basis(side, up, side.cross(up))).reparent(node)
	var bag := func(at: Vector2, h: float, turned: bool, shade: int) -> void:
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 12
		mesh.rings = 6
		var q: Vector2 = place.call(at.x, at.y)
		var size := Vector3(8.2, 3.6, 5.0) if turned else Vector3(5.0, 3.6, 8.2)
		_mesh(mesh, [Color("#86734f"), Color("#7a6845"), Color("#6f5e3f")][shade % 3],
			TrenchTerrain.world(q.x, q.y, h), basis.scaled_local(size * S)).reparent(node)
	# The earth itself is heaped and cut in the relief (TrenchTerrain): here
	# stand the doorway at the foot of the way down, the logs of the roof
	# showing over it, and the sandbags that hold the earth back.
	var lintel := top_h + 1.5 * S
	piece.call(Vector3(1.0, (lintel - floor_h) / S, 14), place.call(-2.0, 0), (lintel + floor_h) / 2.0, Color("#0e0b09"))
	for side in [-1, 1]:
		pole.call(Vector2(0.5, side * 7.0), floor_h, Vector2(0.5, side * 7.0), lintel, 1.4, Color("#80674a"))
	for k in 3:
		pole.call(Vector2(0.8 - k * 3.4, -11.0 + k), lintel + (1.2 + k * 0.5) * S, Vector2(0.8 - k * 3.4, 11.0 - k), lintel + (1.2 + k * 0.5) * S, 1.75,
			[Color("#9a7c57"), Color("#8a6e4d"), Color("#7c6345")][k])
	# Two courses along the back of the logs, one down either side of the cut.
	for k in 4:
		bag.call(Vector2(-10.0, -10.5 + k * 7.0), lintel + 2.4 * S, false, k)
	for k in 3:
		bag.call(Vector2(-10.6, -7.0 + k * 7.0), lintel + 5.0 * S, false, k + 1)
	for side in [-1, 1]:
		for k in 2:
			bag.call(Vector2(4.6 + k * 6.2, side * 10.2), top_h + (0.6 - k * 1.6) * S, true, k + side + 1)
		bag.call(Vector2(7.6, side * 10.4), top_h + 2.6 * S, true, side + 1)
	return node


## A rifle-ammunition crate (angledCrateArt): a plank box with a light lid,
## dark rope-handle cleats and corner battens. 13.5 × 10 units, 7 high.
func _crate() -> Node3D:
	var node := Node3D.new()
	add_child(node)
	var part := func(size: Vector3, at: Vector3, colour: Color) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size * S
		var m := _mesh(mesh, colour, at * S)
		m.reparent(node, false)
	part.call(Vector3(13.5, 6.8, 9.8), Vector3(0, 3.4, 0), Color("#7a6040"))
	part.call(Vector3(13.9, 0.9, 10.2), Vector3(0, 7.1, 0), Color("#94784f"))
	for x in [-4.5, 0.0, 4.5]:
		part.call(Vector3(0.35, 0.3, 10.0), Vector3(x + 2.2, 7.6, 0), Color("#66502f"))
	for x in [-6.8, 6.8]:
		part.call(Vector3(0.7, 7.0, 10.3), Vector3(x, 3.5, 0), Color("#57432c"))
	part.call(Vector3(13.8, 1.0, 10.1), Vector3(0, 1.2, 0), Color("#57432c"))
	part.call(Vector3(13.8, 1.0, 10.1), Vector3(0, 5.6, 0), Color("#57432c"))
	part.call(Vector3(3.0, 1.2, 0.6), Vector3(0, 4.0, 5.1), Color("#3f2a19"))
	return node


func _label(p: Vector2) -> Label3D:
	var label := Label3D.new()
	label.font_size = 40
	label.pixel_size = 0.011
	label.outline_size = 12
	label.modulate = Color("#e5d9bb")
	label.outline_modulate = Color("#171914")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = _at(p, 0.3)
	add_child(MapLabel.dress(label))
	return label


## Places everything on the current ground and refreshes what changes.
func refresh(top_view: bool) -> void:
	var G := Game.G
	if G.is_empty():
		return
	var s: Dictionary = G.sides[0]
	var state := "EMPTY" if s.shells < 1 else ("RELOADING" if s.gunReload > 0 else "READY")
	gun_label.text = "CANNONS · %d · %s" % [s.shells, state]
	var beds := 0
	for m in G.men:
		if m.alive and m.side == 0 and m.role == "hospital":
			beds += 1
	hospital_label.text = "HOSPITAL · %d IN CARE" % beds
	var n := 0
	for t in [0, 1]:
		var show: bool = Game.owner(t) == 0 and t < G.F
		for c in Game.rifle_crate_positions(t):
			if n >= _crates.size():
				_crates.append(_crate())
			var crate := _crates[n]
			_crate_trench[n] = t
			crate.visible = show
			if show:
				# In its alcove in the rear wall, on the trench floor, square to the line.
				var slope := (Game.trench_x_at(t, c.y + 1.0) - Game.trench_x_at(t, c.y - 1.0)) / 2.0
				crate.position = TrenchTerrain.world(c.x + 2.5, c.y, TrenchTerrain.relief_at(Vector2(c.x + 2.5, c.y)) * TrenchTerrain.LIFT)
				crate.rotation.y = -atan(slope)
				crate.scale = Vector3.ONE * 1.25
			n += 1
	var relief := str([TrenchTerrain.with_sap, TrenchTerrain.built_front, TrenchTerrain.built_dugouts])
	if _dugout_relief != relief:
		_dugout_relief = relief
		for t in _dugouts.keys():
			_dugouts[t].queue_free()
		_dugouts.clear()
	for t in G.trenches.size():
		var dug: bool = G.trenches[t].dugout
		if dug and not _dugouts.has(t):
			_dugouts[t] = _dugout(t)
		elif not dug and _dugouts.has(t):
			_dugouts[t].queue_free()
			_dugouts.erase(t)
	for t in _work_labels.size():
		var label := _work_labels[t]
		var p = G.trenches[t].get("project")
		label.visible = p != null
		if p == null:
			continue
		var progress: float = Game.duties.project_progress(t)
		label.text = "%s · %s" % [Duties.WORKS[p.type].name.to_upper(), "PARTY ON THE WAY" if progress < 0 else "%d%%" % roundi(progress * 100)]
		var at := Vector2(Game.trench_x_at(t, 470.0), 488.0)
		label.position = TrenchTerrain.world(at.x, at.y, (0.0 if top_view else ground.call(at)) + 0.3)
