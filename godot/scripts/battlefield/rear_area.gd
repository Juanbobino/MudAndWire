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
var _crates: Array[MeshInstance3D] = []
## One label per trench for works underway (trenchManagementOverlay()).
var _work_labels: Array[Label3D] = []


func _ready() -> void:
	for p in [OFFICERS, GUNS, HOSPITAL]:
		_camp_ground(p)
	_tent(OFFICERS, false)
	_tent(HOSPITAL, true)
	_field_gun(GUNS + Vector2(-15, -17))
	_field_gun(GUNS + Vector2(-5, 20))
	_crew(GUNS + Vector2(-43, -22))
	_crew(GUNS + Vector2(28, 24))
	_box(GUNS + Vector2(-40, 30), Vector3(13, 9, 11), Color("#5d4a32"))
	_box(GUNS + Vector2(-54, 28), Vector3(10, 8, 10), Color("#5d4a32"))
	gun_label = _label(GUNS + Vector2(0, 44))
	_label(OFFICERS + Vector2(0, 44)).text = "OFFICERS"
	_label(HOSPITAL + Vector2(0, 46)).text = "AID POST"
	for i in 4:
		var crate := _box(Vector2.ZERO, Vector3(13.5, 9, 12), Color("#7d5530"))
		_crates.append(crate)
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


func _camp_ground(p: Vector2) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(116, 80) * S
	var node := _mesh(mesh, Color("#655440"), TrenchTerrain.world(p.x, p.y, 0.1))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A ridge tent seen from the angled view (angledTentArt): 64 × 38, 30 high.
func _tent(p: Vector2, medical: bool) -> void:
	var cloth := Color("#a69b7c") if medical else Color("#928565")
	var mesh := PrismMesh.new()
	mesh.size = Vector3(38, 30, 64) * S
	_mesh(mesh, cloth, _at(p, 15.0 * S), Basis(Vector3.UP, PI / 2.0))
	# The dark entrance on the near gable.
	var door := PrismMesh.new()
	door.size = Vector3(16, 17, 0.6) * S
	_mesh(door, Color("#302b24"), _at(p + Vector2(0, 19.4), 8.5 * S))
	# Guy ropes and pegs.
	for side in [-1, 1]:
		for end in [-1, 1]:
			var rope := CylinderMesh.new()
			rope.top_radius = 0.008
			rope.bottom_radius = 0.008
			rope.height = 0.75
			var from := _at(p + Vector2(side * 16, end * 19), 15.0 * S)
			var to := _at(p + Vector2(side * 41, end * 25), 0.0)
			var mid := (from + to) / 2.0
			var dir := (to - from).normalized()
			var b := Basis(Quaternion(Vector3.UP, dir))
			_mesh(rope, Color("#ad9c78"), mid, b.scaled(Vector3(1, (to - from).length() / 0.75, 1)))
	if medical:
		# A red cross on white on each roof slope, so the aid post reads from both views.
		for side in [-1, 1]:
			var patch := BoxMesh.new()
			patch.size = Vector3(13, 0.4, 13) * S
			var slope := Basis(Vector3.FORWARD, side * atan2(30.0, 19.0))
			var at := _at(p + Vector2(side * 9.5, 0), 15.6 * S)
			_mesh(patch, Color("#e8e2d0"), at, slope)
			for arm in [Vector3(9, 0.5, 3), Vector3(3, 0.5, 9)]:
				var bar := BoxMesh.new()
				bar.size = arm * S
				_mesh(bar, Color("#a3261f"), at + slope.y * 0.02, slope)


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
	var n := 0
	for t in [0, 1]:
		var show: bool = Game.owner(t) == 0 and t < G.F
		for c in Game.rifle_crate_positions(t):
			var crate := _crates[n]
			crate.visible = show
			if show:
				var lift: float = 0.62 if top_view else ground.call(Vector2(c.x, c.y)) + 4.5 * S
				crate.position = TrenchTerrain.world(c.x, c.y, lift)
			n += 1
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
