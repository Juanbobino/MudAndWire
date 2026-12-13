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
	# The tents and crates are drawn into the ground picture (MapArt).
	_field_gun(GUNS + Vector2(-15, -17))
	_field_gun(GUNS + Vector2(-5, 20))
	_box(GUNS + Vector2(-40, 30), Vector3(13, 9, 11), Color("#5d4a32"))
	_box(GUNS + Vector2(-54, 28), Vector3(10, 8, 10), Color("#5d4a32"))
	for c in [[OFFICERS, 45, 18], [GUNS, -43, -22], [GUNS, 28, 24], [HOSPITAL, -46, -10]]:
		_crew(c[0] + Vector2(c[1], c[2]))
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
	return m


func _mesh(mesh: Mesh, colour: Color, at: Vector3, basis := Basis()) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(colour)
	node.transform = Transform3D(basis, at)
	add_child(node)
	return node


## A box sized in map units (width along x, height, depth along y).
func _box(p: Vector2, size: Vector3, colour: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size * S
	return _mesh(mesh, colour, _at(p, size.y * S / 2.0))


## A field gun facing the enemy (fieldGunArt): trail, wheels, shield and barrel.
func _field_gun(p: Vector2) -> void:
	var steel := Color("#4b4938")
	var trail := BoxMesh.new()
	trail.size = Vector3(34, 4, 5) * S
	_mesh(trail, steel, _at(p + Vector2(-16, 4), 3.0 * S), Basis(Vector3.FORWARD, -0.18))
	for side in [-1, 1]:
		var wheel := CylinderMesh.new()
		wheel.top_radius = 11.0 * S
		wheel.bottom_radius = 11.0 * S
		wheel.height = 2.5 * S
		_mesh(wheel, Color("#3a3227"), _at(p + Vector2(0, side * 9), 11.0 * S), Basis(Vector3.RIGHT, PI / 2.0))
		var hub := CylinderMesh.new()
		hub.top_radius = 2.5 * S
		hub.bottom_radius = 2.5 * S
		hub.height = 3.2 * S
		_mesh(hub, Color("#8a7a55"), _at(p + Vector2(0, side * 9), 11.0 * S), Basis(Vector3.RIGHT, PI / 2.0))
	var axle := CylinderMesh.new()
	axle.top_radius = 1.2 * S
	axle.bottom_radius = 1.2 * S
	axle.height = 18.0 * S
	_mesh(axle, steel, _at(p, 11.0 * S), Basis(Vector3.RIGHT, PI / 2.0))
	var shield := BoxMesh.new()
	shield.size = Vector3(1.5, 16, 20) * S
	_mesh(shield, Color("#63583e"), _at(p + Vector2(4, 0), 18.0 * S), Basis(Vector3.FORWARD, 0.12))
	var cradle := BoxMesh.new()
	cradle.size = Vector3(14, 6, 6) * S
	_mesh(cradle, Color("#303027"), _at(p + Vector2(2, 0), 15.0 * S))
	var barrel := CylinderMesh.new()
	barrel.top_radius = 2.2 * S
	barrel.bottom_radius = 3.0 * S
	barrel.height = 40.0 * S
	_mesh(barrel, Color("#676047"), _at(p + Vector2(24, 0), 17.0 * S), Basis(Vector3.FORWARD, -PI / 2.0 + 0.08))


## A dugout entrance dug into the trench's rear wall (the original's
## trench-dugout, here built up): a timber door frame on the trench side, a
## dark doorway, and a roof of corrugated iron under sandbags.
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
	var top_h := TrenchTerrain.relief_at(centre) * TrenchTerrain.LIFT
	var yaw := -atan2(across.y, across.x)
	var basis := Basis(Vector3.UP, yaw)
	var piece := func(size: Vector3, at: Vector2, h: float, colour: Color, tilt := 0.0) -> MeshInstance3D:
		var mesh := BoxMesh.new()
		mesh.size = size * S
		var m := _mesh(mesh, colour, TrenchTerrain.world(at.x, at.y, h), basis * Basis(Vector3.FORWARD, tilt))
		m.reparent(node)
		return m
	# Earth bank and roof: a mound over the shelter, its face cut back to the
	# frame. The bank reaches down to the trench floor, so it stands on the
	# ground the whole way and never hangs out over the open trench.
	var bank_top := top_h + 4.5 * S
	piece.call(Vector3(23, (bank_top - floor_h) / S, 28), place.call(-1.5, 0), (bank_top + floor_h) / 2.0, Color("#5a4a39"))
	piece.call(Vector3(23, 1.2, 24), place.call(-1.5, 0), bank_top + 0.4 * S, Color("#5e6355"), -0.06)
	# Sandbags over the iron, rounded like the ones on the parapets.
	for row in 3:
		for k in 4:
			var bag := SphereMesh.new()
			bag.radius = 0.5
			bag.height = 1.0
			bag.radial_segments = 8
			bag.rings = 4
			var at: Vector2 = place.call(-9.0 + row * 6.5, -9.5 + k * 6.2 + (row % 2) * 2.5)
			var m := _mesh(bag, Color("#7d6a4c") if (row + k) % 2 else Color("#6b5a3f"),
				TrenchTerrain.world(at.x, at.y, bank_top + 2.4 * S), basis.scaled_local(Vector3(6.4, 3.6, 8.6) * S))
			m.reparent(node)
	# The doorway, from the trench floor up to the lintel.
	var door_h := top_h + 4.0 * S - floor_h
	var door_at: Vector2 = place.call(7.0, 0)
	piece.call(Vector3(1.0, door_h / S, 13), door_at, floor_h + door_h / 2.0, Color("#231e19"))
	for side in [-1, 1]:
		piece.call(Vector3(3, door_h / S, 3), place.call(8.0, side * 8.0), floor_h + door_h / 2.0, Color("#967552"))
	piece.call(Vector3(4, 3, 20), place.call(8.0, 0), floor_h + door_h, Color("#7c5f42"))
	# Steps down, and a blanket half drawn across the door.
	for k in 3:
		piece.call(Vector3(3, 1.2, 12), place.call(10.0 + k * 3.0, 0), floor_h + (2.5 - k) * 2.0 * S, Color("#5d503a"))
	piece.call(Vector3(0.6, door_h / S * 0.85, 5), place.call(8.6, 4.0), floor_h + door_h * 0.45, Color("#48503b"))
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
	part.call(Vector3(13.5, 6.8, 9.8), Vector3(0, 3.4, 0), Color("#74502f"))
	part.call(Vector3(13.9, 0.9, 10.2), Vector3(0, 7.1, 0), Color("#987046"))
	for x in [-4.5, 0.0, 4.5]:
		part.call(Vector3(0.35, 0.3, 10.0), Vector3(x + 2.2, 7.6, 0), Color("#5e4027"))
	for x in [-6.8, 6.8]:
		part.call(Vector3(0.7, 7.0, 10.3), Vector3(x, 3.5, 0), Color("#523620"))
	part.call(Vector3(13.8, 1.0, 10.1), Vector3(0, 1.2, 0), Color("#523620"))
	part.call(Vector3(13.8, 1.0, 10.1), Vector3(0, 5.6, 0), Color("#523620"))
	part.call(Vector3(3.0, 1.2, 0.6), Vector3(0, 4.0, 5.1), Color("#3f2a19"))
	return node


func _crew(p: Vector2) -> void:
	var f := SoldierView.frame("blue-stand")
	var sprite := Sprite3D.new()
	sprite.texture = f.texture
	sprite.pixel_size = f.pixel_size * 0.75
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.offset = f.offset
	sprite.position = _at(p)
	add_child(sprite)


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
	add_child(label)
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
			crate.visible = show
			if show:
				# In its alcove in the rear wall, on the trench floor, square to the line.
				var slope := (Game.trench_x_at(t, c.y + 1.0) - Game.trench_x_at(t, c.y - 1.0)) / 2.0
				crate.position = TrenchTerrain.world(c.x + 2.5, c.y, TrenchTerrain.relief_at(Vector2(c.x + 2.5, c.y)) * TrenchTerrain.LIFT)
				crate.rotation.y = -atan(slope)
				crate.scale = Vector3.ONE * 1.25
			n += 1
	var relief := str([TrenchTerrain.with_sap, TrenchTerrain.built_front])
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
