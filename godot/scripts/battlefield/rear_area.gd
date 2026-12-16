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
## One label per trench for works underway (trenchManagementOverlay()).
var _work_labels: Array[Label3D] = []


func _ready() -> void:
	# The tents, field guns, crates and dugouts are painted into the ground
	# picture (MapArt); only the crews and the labels stand in the scene.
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


static func dugout_centre(t: int) -> Vector2:
	var y := 333.0
	var x := Game.trench_x_at(t, y)
	var slope := (Game.trench_x_at(t, y + 1) - Game.trench_x_at(t, y - 1)) / 2.0
	var rear := -1.0 if t < 3 else 1.0
	return Vector2(x, y) + Vector2(1.0, -slope).normalized() * rear * 24.5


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
