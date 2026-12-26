class_name Battlefield
extends Node3D
## The battlefield scene: terrain, lighting, soldiers, flags and camera, plus
## mouse selection and orders. Game rules live in the Game autoload.

## A click on one soldier or a friendly flag: the men may answer (company remarks).
signal remark_requested(kind: String, id: int)
signal view_changed(view: String)
## The player clicked the field guns in the rear.
signal guns_clicked
## The officers' tent ("hq") or the hospital was clicked.
signal command_clicked(page: String)
## Aiming the field gun started ("he", "smoke", "gas") or ended ("").
signal aim_changed(kind: String)

const S := TrenchTerrain.S
## Screen radius (pixels at default zoom) within which a click picks a soldier.
const PICK_RADIUS := 20.0
const DRAG_THRESHOLD := 6.0
## Ground picture resolution, in pixels per map unit (the original's 1.4).
const GROUND_SCALE := 1.4
const GROUND_SCALE_WEB := 1.0

var rig: CameraRig
var terrain: MeshInstance3D
var sun: DirectionalLight3D
var environment: WorldEnvironment
var soldiers: Dictionary = {}
## Men of the supply and replacement parties on the rear route, by key.
var porters: Dictionary = {}
var flags: Array[TrenchFlag] = []
var selection_box: ColorRect
var effects: CombatEffects
var ordnance: OrdnanceEffects
var rear: RearArea
var props: TrenchProps
var machine_guns: MachineGuns
var rear_fog: RearFog
var buildup_marks: BuildupMarks
var ground_mist: GroundMist
var sight: SightOverlay
var _hover: Label
## The widest the hover text runs before it wraps, in pixels.
const HOVER_WIDTH := 340.0
var atmosphere: AtmosphereOverlay
## The field gun's shell while the player picks a target, or "".
var aiming := ""
var _aim_ring: MeshInstance3D
## The object whose orders are open ("hq", "cannon", "dugout:T", "mg:T:I" …),
## asked of the HUD each frame.
var object_shown: Callable
var _target_ring: MeshInstance3D

var _fire_trenches: Array[PackedVector2Array] = []
var _dug_links: Array = []
var _drag_start := Vector2.ZERO
var _dragging := false
var _pressed := false
var _soldier_layer: Node3D
var _ground_material: ShaderMaterial
var _water := PackedFloat32Array()
## The trees, stumps, bushes and grass (Landscape).
var landscape: LandscapeView
## Crows, passing flocks and wind-blown scraps.
var field_life: FieldLife
var _ground_texture: ImageTexture
var _ground_key := ""
var _trees_shown := ""
var _ground_check := 0.0
var _ground_task := -1
var _ground_image: Image


func _ready() -> void:
	rig = CameraRig.new()
	add_child(rig)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0.0)
	add_child(sun)
	environment = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#171914")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8a7d68")
	env.ambient_light_energy = 0.55
	# The ground and the figures carry the original's own colours.
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment = env
	add_child(environment)
	terrain = MeshInstance3D.new()
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_material = TrenchTerrain.make_material()
	terrain.material_override = _ground_material
	add_child(terrain)
	_soldier_layer = Node3D.new()
	add_child(_soldier_layer)
	effects = CombatEffects.new()
	effects.ground = _ground
	effects.muzzle_of = _muzzle_of
	add_child(effects)
	ordnance = OrdnanceEffects.new()
	ordnance.ground = _ground
	add_child(ordnance)
	rear = RearArea.new()
	rear.ground = _ground
	add_child(rear)
	rear.crew.effects = effects
	landscape = LandscapeView.new()
	landscape.ground = _ground
	add_child(landscape)
	field_life = FieldLife.new()
	field_life.ground = _ground
	field_life.landscape = landscape
	field_life.rig = rig
	add_child(field_life)
	props = TrenchProps.new()
	add_child(props)
	rear_fog = RearFog.new()
	add_child(rear_fog)
	buildup_marks = BuildupMarks.new()
	add_child(buildup_marks)
	ground_mist = GroundMist.new()
	add_child(ground_mist)
	machine_guns = MachineGuns.new()
	machine_guns.ground = _ground
	machine_guns.effects = effects
	add_child(machine_guns)
	_aim_ring = _ring(AIM_COLOURS.he)
	_target_ring = _ring(AIM_COLOURS.he)
	for t in Config.XS.size():
		var flag := TrenchFlag.new(t)
		flags.append(flag)
		flag.visible = false
		add_child(flag)
	var overlay := CanvasLayer.new()
	overlay.layer = 0
	add_child(overlay)
	atmosphere = AtmosphereOverlay.new()
	atmosphere.rig = rig
	overlay.add_child(atmosphere)
	sight = SightOverlay.new()
	sight.rig = rig
	sight.soldier_screen = func(id):
		var view = soldiers.get(id)
		return _soldier_screen(view) if view != null and view.visible else null
	overlay.add_child(sight)
	_hover = UiTheme.text_label("", 12, Color("#efe6cc"), null, false)
	var tip := PanelContainer.new()
	tip.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.1, 0.08, 0.92), Color("#847959"), 2, 8.0, 5.0))
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.visible = false
	tip.add_child(_hover)
	overlay.add_child(tip)
	selection_box = ColorRect.new()
	selection_box.color = Color(0.945, 0.843, 0.478, 0.12)
	selection_box.visible = false
	selection_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(selection_box)
	var border := ReferenceRect.new()
	border.border_color = Color("#f1d77a")
	border.editor_only = false
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selection_box.add_child(border)
	Game.game_started.connect(rebuild)
	Game.selection_changed.connect(_refresh_selection)
	Game.craters_changed.connect(_sink_holes)


## Rebuilds the terrain and soldiers for a new battle.
func rebuild() -> void:
	_fire_trenches = Game.trench_points
	_dug_links = [0, 1, 2, 3]
	if Game.G.links[2].dug:
		_dug_links.append("sap")
	_build_relief()
	landscape.build()
	field_life.reset()
	_ground_key = ""
	_ground_check = 0.0
	for child in _soldier_layer.get_children():
		child.queue_free()
	soldiers.clear()
	effects.reset()
	machine_guns.reset()
	ordnance.reset()
	set_aim("")
	rig.reset_focus()
	_apply_view()


func set_view(mode: String) -> void:
	rig.set_view(mode)
	_apply_view()
	view_changed.emit(mode)


func _apply_view() -> void:
	# In the top-down view, poles and flags lie flat toward the top of the screen,
	# as in the original 2D map; in 2.5D they stand up.
	for t in flags.size():
		var base := Vector2(Game.trench_x_at(t, 60.0) - 9.0, 60.0)
		var top := rig.view == "top"
		effects.top_view = top
		ordnance.top_view = top
		flags[t].position = TrenchTerrain.world(base.x, base.y, 0.6 if top else _ground(base))
		flags[t].rotation.x = -PI / 2.0 if top else 0.0
		flags[t].visible = true


## The relief follows the central sap once it is dug through.
func _build_relief() -> void:
	TrenchTerrain.build_relief(Game.central_sap_built())
	terrain.mesh = TrenchTerrain.build()
	_sink_holes()


## Sinks the shell holes, old and new, into the open ground.
func _sink_holes() -> void:
	if Game.G.is_empty():
		return
	TrenchTerrain.find_breaches()
	# Holes broken into the works are shaped as breaches, the rest as holes.
	var open: Array = MapArt.field_holes().duplicate()
	for c in Game.G.craters:
		if float(c.radius) >= 9.0 and not TrenchTerrain.breaks_works(c):
			open.append([float(c.x), float(c.y), float(c.radius), float(c.depth)])
	TrenchTerrain.set_holes(open)
	var at := PackedVector4Array()
	var how := PackedVector4Array()
	at.resize(TrenchTerrain.MAX_BREACHES)
	how.resize(TrenchTerrain.MAX_BREACHES)
	for i in TrenchTerrain.breaches.size():
		var b: Dictionary = TrenchTerrain.breaches[i]
		at[i] = Vector4(b.x, b.y, b.radius, 0.0)
		how[i] = Vector4(b.bowl, b.fill, b.seed, 0.0)
	_ground_material.set_shader_parameter("breach_at", at)
	_ground_material.set_shader_parameter("breach_how", how)
	_ground_material.set_shader_parameter("breach_count", TrenchTerrain.breaches.size())
	var list := Array(TrenchTerrain.holes)
	list.resize(TrenchTerrain.MAX_HOLES)
	for i in list.size():
		if list[i] == null:
			list[i] = Vector4.ZERO
	_ground_material.set_shader_parameter("holes", PackedVector4Array(list))
	_ground_material.set_shader_parameter("hole_count", TrenchTerrain.holes.size())
	_ground_material.set_shader_parameter("lift", TrenchTerrain.LIFT)


## Repaints the ground picture when what it shows has changed (craters, wire,
## works, damage). The SVG is rendered off the main thread where possible.
func _update_ground(delta: float) -> void:
	if _ground_task >= 0:
		if not WorkerThreadPool.is_task_completed(_ground_task):
			return
		WorkerThreadPool.wait_for_task_completion(_ground_task)
		_ground_task = -1
		_show_ground_image()
	_ground_check -= delta
	if _ground_check > 0:
		return
	_ground_check = 0.4
	if Game.central_sap_built() != TrenchTerrain.with_sap or TrenchTerrain.front() != TrenchTerrain.built_front \
			or Game.raids.sap_drawn() != TrenchTerrain.built_dig:
		_build_relief()
	var key := MapArt.ground_key()
	if key == _ground_key:
		return
	_ground_key = key
	# Damaged or repaired connections change the shape of the ground too.
	_sink_holes()
	_show_trees()
	landscape.stand_trees()
	var svg := MapArt.ground_document(GROUND_SCALE_WEB if OS.has_feature("web") else GROUND_SCALE)
	_ground_image = Image.new()
	var image := _ground_image
	if OS.has_feature("web") or OS.get_processor_count() < 2:
		# Web builds may have no threads: render in place.
		image.load_svg_from_string(svg, 1.0)
		_show_ground_image()
		return
	_ground_task = WorkerThreadPool.add_task(func(): image.load_svg_from_string(svg, 1.0), true, "ground art")


## Tells the water where the painted trees stand, when they have changed.
func _show_trees() -> void:
	var svg := MapArt.trees_document()
	if svg == _trees_shown:
		return
	_trees_shown = svg
	var image := Image.new()
	image.load_svg_from_string(svg, 1.0)
	image.convert(Image.FORMAT_LA8)
	_ground_material.set_shader_parameter("trees", ImageTexture.create_from_image(image))


func _show_ground_image() -> void:
	if _ground_texture == null or _ground_texture.get_size() != Vector2(_ground_image.get_size()):
		_ground_texture = ImageTexture.create_from_image(_ground_image)
		_ground_material.set_shader_parameter("ground", _ground_texture)
	else:
		_ground_texture.update(_ground_image)


## The original's night shading (nightTone): the ground darkens toward
## a blue-grey, then the whole scene takes the units' tint.
func _update_ground_tint() -> void:
	var k := minf(1.0, Game.night_strength() / 0.68)
	var o := minf(1.0, k * 1.5)
	var ground := Color("#c89c78").lerp(Color("#646f78"), k)
	var units := Color("#e8d0b4").lerp(Color("#a9b3b8"), k)
	var tint := Color.WHITE.lerp(ground, o) * Color.WHITE.lerp(units, o)
	# Lightning lifts the night's shading off the ground for its instant.
	tint = tint.lerp(Color(0.92, 0.95, 1.0), atmosphere.lightning * 0.7)
	_ground_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	NightDim.apply(tint)
	landscape.light(tint)
	_update_water()


## Water standing in the trenches: it rises and falls smoothly on the floor.
func _update_water() -> void:
	var deep := PackedFloat32Array()
	for T in Game.G.get("trenches", []):
		deep.append(float(T.water) / 100.0)
	if deep.size() == Config.XS.size() and deep != _water:
		_water = deep
		_ground_material.set_shader_parameter("water", deep)
		_ground_material.set_shader_parameter("line_x", PackedFloat32Array(Config.XS))


func _ground(p: Vector2) -> float:
	return TrenchTerrain.height_at(p, _fire_trenches, _dug_links)


func _process(delta: float) -> void:
	if Game.G.is_empty():
		return
	var light := _light_colour()
	rear.crew.light = light
	MapLabel.fit_all(get_tree(), rig.zoom)
	var alive := {}
	machine_guns.held.clear()
	var loads := carried_men()
	var burdened := loads.values()
	var pace := delta * float(Game.G.timeSpeed if Game.G.running else 0)
	for s in Game.G.men:
		if not s.alive or s.role == "reserve":
			continue
		var duty: Dictionary = Game.duties.pos_override(s) if s.role in Game.DUTY_ROLES else {}
		if s.t < 0 and duty.is_empty():
			continue
		alive[s.id] = true
		var view: SoldierView = soldiers.get(s.id)
		if view == null:
			view = SoldierView.new(s.id)
			view.presence = 1.0 if s.side == 0 else 0.0
			soldiers[s.id] = view
			_soldier_layer.add_child(view)
			view.set_selected(s.id in Game.G.selection)
		# Enemy soldiers show only while one of our men can see them
		# (soldier-vision.js), and come and go by degrees, never at a stroke.
		if s.side == 0:
			view.presence = 0.0 if duty.get("hidden", false) else 1.0
		else:
			var level := 0.0 if duty.get("hidden", false) else view.kept_in_sight(s, _sighted(s), delta)
			view.presence = faded(view.presence, level, delta)
			view.step_up = move_toward(view.step_up, 1.0 if _on_step(s) else 0.0, delta / STEP_TIME)
		view.load_up = move_toward(view.load_up, 1.0, pace / SoldierView.LIFT_TIME) if s.id in burdened else 0.0
		if loads.has(s.id):
			# On another man's shoulder: drawn as part of him.
			var on := Game.pos_of(Game.by_id(loads[s.id]))
			view.last_at = Vector2(on.x, on.y)
			view.set_down = 1.0
			view.visible = false
			continue
		view.set_down = move_toward(view.set_down, 0.0, pace / (SoldierView.LIFT_TIME * 0.6))
		view.visible = view.presence > 0.01
		if not view.visible:
			continue
		var pose: Dictionary = duty if not duty.is_empty() else Game.pos_of(s)
		view.set_upright(rig.view != "top")
		pose = _gripping(s, pose)
		pose = _presented(s, pose)
		pose = _hand_to_hand(s, pose)
		if s.id in burdened:
			pose = pose.duplicate()
			pose.frame = "carry"
		elif view.set_down > 0.0 and s.wounded:
			# Let down off the shoulder that carried him.
			pose = pose.duplicate()
			pose.lift = float(pose.get("lift", 0.0)) + SoldierView.CARRY_HEIGHT * view.set_down
		if (pose.has("climb") or pose.get("grip", false)) and rig.view != "top":
			var spot := _climb_spot(pose)
			# The body hangs just behind the ladder, boots and hands on its
			# rungs ahead of him.
			_place(view, spot[0] - Vector2(TrenchTerrain.facing(s.t) * BEHIND_LADDER, 0.0))
			view.position.y = spot[1]
			pose = pose.duplicate()
			pose.climbPhase = spot[2]
		else:
			var at := Vector2(pose.x, pose.y)
			if s.wounded and s.side == 0 and view.last_at != Vector2.INF:
				# Lifted, set down or slumping off the fire step, he is never
				# moved at a stroke.
				at = view.last_at.move_toward(at, maxf(EASE_SPEED * delta * float(Game.G.timeSpeed if Game.G.running else 0), 0.0))
			view.last_at = at
			_place(view, at, pose.get("lift", 0.0))
			_to_the_grips(s, view, pose, delta)
		# The ring circles the body: in the top-down view the figure extends up the screen.
		view.ring.position.z = -Config.FEET_OFFSET * S if rig.view == "top" else 0.0
		view.refresh(s, pose, delta * (Game.G.timeSpeed if Game.G.running else 0), light)
	for id in soldiers.keys():
		if not alive.has(id):
			# His body falls from where he was last seen standing.
			effects.last_seen[id] = {"at": soldiers[id].position, "presence": soldiers[id].presence, "flip": soldiers[id].sprite.flip_h}
			soldiers[id].queue_free()
			soldiers.erase(id)
	effects.light = light
	_update_porters(delta, light)
	_update_prisoners(delta, light)
	_update_rats(light)
	field_life.refresh(light, rig.view == "top", delta)
	_update_sector_labels()
	_update_trench_hud()
	for t in flags.size():
		flags[t].configure(Game.owner(t) == 0, Game.G.wind)
		flags[t].blow(AtmosphereOverlay.gust, AtmosphereOverlay.wind_clock)
	rear.refresh(rig.view == "top")
	machine_guns.refresh(light, rig.view == "top", pace)
	rear_fog.refresh(light, delta)
	buildup_marks.refresh(light, delta)
	ground_mist.refresh(light)
	props.refresh()
	_update_rings()
	_update_object_highlight()
	_update_daylight()
	_update_ground(delta)
	_update_ground_tint()


## In training the map names the two sides (YOUR SECTOR / ENEMY SECTOR).
var _sector_labels: Array[Label3D] = []


func _update_sector_labels() -> void:
	var training: bool = Game.G.get("tutorial", false)
	if _sector_labels.is_empty() and training:
		for spec in [["YOUR SECTOR", Vector2(80, 30), Color("#b9e4ef")], ["ENEMY SECTOR", Vector2(890, 30), Color("#f0c1b4")]]:
			var label := Label3D.new()
			label.text = spec[0]
			label.font_size = 44
			label.pixel_size = 0.011
			label.outline_size = 12
			label.modulate = spec[2]
			label.outline_modulate = Color("#171914")
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.position = TrenchTerrain.world(spec[1].x, spec[1].y, _ground(spec[1]) + 1.0 * S)
			add_child(MapLabel.dress(label))
			_sector_labels.append(label)
	for label in _sector_labels:
		label.visible = training


## Ports trenchHud() from soldier-rendering.js: floating status labels and
## observation-post marker above each trench.
var _trench_hud: Array = []


static func trench_hud_data(t: int) -> Dictionary:
	var G := Game.G
	var T: Dictionary = G.trenches[t]
	var own: bool = t <= G.F
	var fogged: bool = not own and RearFog.hides(t)
	var st := ""
	if (G.assault[0] != null and G.assault[0].engaged and G.assault[0].to == t) \
			or (G.assault[1] != null and G.assault[1].engaged and G.assault[1].to == t):
		st = "CONTESTED"
	elif float(T.get("supp", 0.0)) > 0.0 and not fogged:
		st = "PINNED"
	elif float(T.get("consol", 100.0)) < 100.0 and not fogged:
		st = "DIGGING IN %d%%" % floori(float(T.consol))
	elif own and t > 0 and Game.combat.isolated(t):
		st = "CUT OFF"
	var raids: Array[String] = []
	if T.get("raidWireKnown", false) and not own:
		raids.append("WIRE %d%%" % roundi(float(T.get("wire", 0.0))))
	if T.get("raidGunKnown", false) and not own:
		var known: Array = Game.combat.guns(t).filter(func(g): return g.get("mgObserved", false))
		if known.any(func(g): return g.mgDestroyed):
			raids.append("MG WRECK OBSERVED")
		elif G.seconds < float(T.get("mgJam", 0.0)):
			raids.append("MG SILENCED %ds" % ceili(float(T.mgJam) - G.seconds))
		else:
			raids.append("MG STATUS UNCONFIRMED")
	return {
		"status": st,
		"works": own and T.get("project") != null,
		"raids": raids,
		"op": bool(T.get("op", false)) and not fogged,
	}


func _make_hud_label(colour: Color) -> Label3D:
	var label := Label3D.new()
	label.font_size = 36
	label.pixel_size = 0.010
	label.outline_size = 10
	label.modulate = colour
	label.outline_modulate = Color("#171914")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 2
	label.visible = false
	add_child(MapLabel.dress(label))
	return label


func _make_op_marker() -> Node3D:
	var root := Node3D.new()
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(4.0, 12.0, 4.0) * S
	var post := MeshInstance3D.new()
	post.mesh = NightDim.painted(post_mesh)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color("#6b5a3c")
	pm.roughness = 1.0
	post.material_override = NightDim.register(pm)
	post.position = Vector3(0.0, 6.0 * S, 0.0)
	root.add_child(post)
	var hood_mesh := BoxMesh.new()
	hood_mesh.size = Vector3(12.0, 5.0, 6.0) * S
	var hood := MeshInstance3D.new()
	hood.mesh = NightDim.painted(hood_mesh)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("#b7a078")
	hm.roughness = 1.0
	hood.material_override = NightDim.register(hm)
	hood.position = Vector3(0.0, 12.5 * S, 0.0)
	root.add_child(hood)
	root.visible = false
	add_child(root)
	return root


func _update_trench_hud() -> void:
	if _trench_hud.is_empty():
		for t in Config.XS.size():
			_trench_hud.append({
				"status": _make_hud_label(Color("#ffd27a")),
				"works": _make_hud_label(Color("#cfe3a8")),
				"raids": _make_hud_label(Color("#ffd27a")),
				"op": _make_op_marker(),
			})
	var top := rig.view == "top"
	for t in Config.XS.size():
		var data := trench_hud_data(t)
		var entry: Dictionary = _trench_hud[t]
		var x: float = Config.XS[t]
		var st: String = data.status
		var st_label: Label3D = entry.status
		st_label.visible = st != ""
		if st_label.visible:
			st_label.text = st
			st_label.position = TrenchTerrain.world(x, 79.0, 0.78 if top else _ground(Vector2(x, 79.0)) + 0.28)
		var works_label: Label3D = entry.works
		works_label.visible = data.works
		if works_label.visible:
			var wy := 91.0 if st != "" else 79.0
			works_label.text = "WORKS"
			works_label.position = TrenchTerrain.world(x, wy, 0.78 if top else _ground(Vector2(x, wy)) + 0.28)
		var raids_label: Label3D = entry.raids
		var raids: Array = data.raids
		raids_label.visible = not raids.is_empty()
		if raids_label.visible:
			var ry := 102.0 if st != "" else 90.0
			raids_label.text = "\n".join(raids)
			raids_label.position = TrenchTerrain.world(x, ry, 0.78 if top else _ground(Vector2(x, ry)) + 0.28)
		var op_node: Node3D = entry.op
		op_node.visible = data.op
		if op_node.visible:
			var op_at := Vector2(Game.trench_x_at(t, 46.0) + 18.0, 46.0)
			op_node.position = TrenchTerrain.world(op_at.x, op_at.y, 0.6 if top else _ground(op_at))


## Ports companyRatsSvg(), and more: pixel rats scurry along the trenches we
## hold (TrenchLife.rats), dashing and sitting up by turns, and a great many
## more while the stores are infested. They stand upright like the men.
const RAT_SHEET := "res://assets/sprites/rat.png"
const RAT_FRAME := Vector2i(18, 10)
var _rats: Array[Sprite3D] = []


func _rat_sprite() -> Sprite3D:
	var rat := Sprite3D.new()
	rat.texture = load(RAT_SHEET)
	rat.region_enabled = true
	rat.pixel_size = S * 0.5
	# Feet on the ground: the frame is lifted by half its height.
	rat.offset = Vector2(0.0, RAT_FRAME.y / 2.0)
	rat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	rat.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	rat.rotation = Vector3(0.0, CameraRig.YAW, 0.0)
	rat.scale = Vector3(1.0, 1.0 / cos(CameraRig.ELEVATION), 1.0)
	add_child(rat)
	return rat


func _update_rats(light: Color) -> void:
	var list: Array = Game.life.rats()
	while _rats.size() < list.size():
		_rats.append(_rat_sprite())
	var top := rig.view == "top"
	for k in _rats.size():
		var rat := _rats[k]
		rat.visible = k < list.size()
		if not rat.visible:
			continue
		var r: Dictionary = list[k]
		var p := TrenchLife.rat_point(r.t, r.i, Game.G.seconds)
		var frame := (2 + int(Game.G.seconds * 9.0 + r.i)) % 2 if p.run else 2
		rat.region_rect = Rect2(frame * RAT_FRAME.x, 0, RAT_FRAME.x, RAT_FRAME.y)
		rat.flip_h = p.flip
		var at := Vector2(p.x, p.y)
		rat.position = TrenchTerrain.world(at.x, at.y, 0.58 if top else _ground(at) - 0.1 * S)
		rat.scale = Vector3.ONE if top else Vector3(1.0, 1.0 / cos(CameraRig.ELEVATION), 1.0)
		rat.billboard = BaseMaterial3D.BILLBOARD_ENABLED if top else BaseMaterial3D.BILLBOARD_DISABLED
		rat.modulate = light


## Stands a figure at a map point. In the angled view his feet are on the
## ground at that point, so a man walking a trench walks on its floor. The
## top-down view draws the figure upright on the map with its feet 17 units
## below the point, as the original does.
## A climber goes up the rungs of the ladder he stands at (TrenchProps
## .ladders), from its foot to its head on the parapet, then steps off onto
## the ground beyond. Returns the map point and the height of his feet.
## While an attack forms up, the man at the foot of a ladder takes hold of
## it, hands up on the rungs, ready to climb at the whistle.
func _gripping(s: Dictionary, pose: Dictionary) -> Dictionary:
	if rig.view == "top" or not Game.G.attackPending or pose.has("climb") or pose.get("walk", false) \
			or s.wounded or s.role not in ["line", "assaultAssembly"]:
		return pose
	# Only the men going over, not every man who happens to stand by a ladder.
	if Game.G.attackStage == null or not s.id in Game.G.attackStage.ids:
		return pose
	var ladder := TrenchProps.ladder_at_foot(Vector2(pose.x, pose.y))
	if ladder.is_empty():
		return pose
	var held := pose.duplicate()
	held.grip = true
	held.climbTop = [ladder.head.x, ladder.head.y]
	return held


## In the fight for a trench, men face each other crouched with bayonets
## fixed; a man striking lunges at his opponent and back (Combat.strike).
func _hand_to_hand(s: Dictionary, pose: Dictionary) -> Dictionary:
	if rig.view == "top" or not Game.combat.in_close_fight(s):
		return pose
	# Where the fight has him, not up on the fire step.
	var base := Game.pos_of(s)
	var shown := pose.duplicate()
	shown.frame = "guard"
	shown.walk = false
	shown.x = base.x
	shown.y = base.y
	var me := Vector2(base.x, base.y)
	var foe := Vector2.INF
	for m in Game.G.men:
		if m.side != s.side and Game.combat.in_close_fight(m):
			var q := Game.pos_of(m)
			var v := Vector2(q.x, q.y)
			if me.distance_to(v) < me.distance_to(foe):
				foe = v
	var age: float = Game.G.seconds - float(s.get("meleeAt", -100.0))
	# Every move is along the trench, so he stays down on its floor: his
	# distance out from its centre-line is kept, only his place along it
	# changes. Off the line, the trench walls would lift him up onto the top.
	var t: int = _fight_trench(s)
	var off: float = base.x - Game.trench_x_at(t, base.y)
	var along := func(y: float) -> Vector2: return Vector2(Game.trench_x_at(t, y) + off, y)
	if age < LUNGE:
		foe = Vector2(s.meleeX, s.meleeY)
		var dy := foe.y - me.y
		var reach := minf(maxf(0.0, absf(dy) - 4.0), 10.0) * sin(PI * age / LUNGE) - GUARD_BACK * (1.0 - sin(PI * age / LUNGE))
		var at: Vector2 = along.call(me.y + signf(dy if dy != 0.0 else 1.0) * reach)
		shown.x = at.x
		shown.y = at.y
	if foe != Vector2.INF:
		var faces_right := foe.x > me.x
		shown.flip = faces_right == (s.side == 1)
		if age >= LUNGE:
			# On guard a pace back along the trench from his man.
			var dy2 := foe.y - me.y
			var back: Vector2 = along.call(shown.y - signf(dy2 if dy2 != 0.0 else 1.0) * GUARD_BACK)
			shown.x = back.x
			shown.y = back.y
	return shown


## The trench a man in the close fight is fighting in.
func _fight_trench(s: Dictionary) -> int:
	var a = Game.G.assault[s.side] if s.role == "assault" else null
	return int(a.to) if a != null else clampi(int(s.t), 0, Config.XS.size() - 1)


## Seconds of a bayonet lunge, out and back.
const LUNGE := 0.55
## How far back from his opponent a man stands on guard (map units).
const GUARD_BACK := 5.0


func _climb_spot(pose: Dictionary) -> Array:
	var top := Vector2(pose.climbTop[0], pose.climbTop[1])
	var ladder := TrenchProps.ladder_near(top)
	var f: float = pose.get("climb", 0.0)
	if ladder.is_empty():
		var foot := TrenchTerrain.STEP_HEIGHT * TrenchTerrain.LIFT
		return [Vector2(pose.x, pose.y), lerpf(foot, _ground(top), clampf(f, 0.0, 1.0)), f * 3.5]
	var low: float = ladder.low - 0.2 * TrenchTerrain.LIFT
	var high: float = ladder.high - 0.4 * TrenchTerrain.LIFT
	# The frames' limbs are drawn for a fixed body rise per cycle; a cycle is
	# set to an even number of rungs, so each boot comes down on a rung and
	# stays put on it while he pulls himself up.
	var rung: float = (ladder.high - ladder.low) / TrenchTerrain.LIFT / 7.6
	var cycle: float = 2.0 * maxf(1.0, roundf(CLIMB_HALF_STRIDE / rung)) * rung
	if pose.get("grip", false):
		return [ladder.foot, low, -1.0]
	var rise := clampf(f / 0.85, 0.0, 1.0)
	var climbed: float = (high - low) / TrenchTerrain.LIFT
	if f < 0.85:
		var p: Vector2 = (ladder.foot as Vector2).lerp(ladder.head, rise)
		return [p, lerpf(low, high, rise), CLIMB_START + climbed * rise / cycle]
	var off := (f - 0.85) / 0.15
	var q: Vector2 = (ladder.head as Vector2).lerp(top, off)
	return [q, lerpf(high, _ground(top), off), CLIMB_START + (climbed + off * climbed * 0.15 / 0.85) / cycle]


## The climbing frames lift the body 6.5 units (sprite units, one per relief
## unit on screen) for each boot's push (make_idle_sprites BODY_RISE / 2); the
## cycle starts with the near boot leaving the floor.
const CLIMB_HALF_STRIDE := 6.5
const CLIMB_START := 0.22
## How far behind the ladder line a climber's middle is drawn: the frames
## put the rung under his lower boot half a unit ahead of it (climb_frame).
const BEHIND_LADDER := 0.5


func _place(view: SoldierView, p: Vector2, lift := 0.0) -> void:
	if rig.view == "top":
		view.position = TrenchTerrain.world(p.x, p.y + Config.FEET_OFFSET, 0.6)
	else:
		view.position = TrenchTerrain.world(p.x, p.y, _ground(p) + lift)


## How long a gunner takes to step up to his gun or away from it.
const TO_GUN_TIME := 0.5


## Moves the man who works a machine gun up to it, behind it, so that his hands
## come to its grips; once there his fists are drawn round them (MachineGuns).
## Only what the camera sees counts: the gun stands above him on the parapet.
func _to_the_grips(s: Dictionary, view: SoldierView, pose: Dictionary, delta: float) -> void:
	var index := int(s.get("mgGun", 0))
	var working: bool = rig.view != "top" and s.role == "mg" and not s.wounded and not pose.get("walk", false) \
		and s.t >= 0 and Game.combat.guns(s.t).any(func(g): return g.index == index and not g.mgDestroyed) \
		and Game.gun_crew(s.t, index).find(s) == 0
	if working:
		var basis := rig.camera.global_transform.basis
		var gap := machine_guns.grips_world(s.t, index) - (view.position + view.hands_offset(s.side))
		var back := minf(0.0, gap.dot(basis.z) - 0.05)
		view.to_gun = basis.x * gap.dot(basis.x) + basis.y * gap.dot(basis.y) + basis.z * back
	view.at_gun = move_toward(view.at_gun, 1.0 if working else 0.0, delta / TO_GUN_TIME)
	view.position += view.to_gun * smoothstep(0.0, 1.0, view.at_gun)
	if working and view.at_gun > 0.95 and view.presence > 0.5:
		machine_guns.held["%d:%d" % [s.t, index]] = s.side


## Where a soldier is shown, which can differ from where the rules keep him:
## - a rifleman standing to, firing, or awaiting an assault on his trench
##   steps up onto the fire step;
## - an enemy rifleman does the same on his side of the field, taking a
##   moment to step up and down (SoldierView.step_up).
func _presented(s: Dictionary, pose: Dictionary) -> Dictionary:
	if rig.view == "top" or s.role != "line" or s.wounded or pose.get("walk", false) or s.t < 0 or s.t >= Config.XS.size() \
			or pose.get("grip", false):
		return pose
	if absf(pose.x - Game.trench_x_at(s.t, pose.y)) > 6.0 or pose.get("frame", "") == "cards":
		return pose
	var G := Game.G
	if Combat.pinned(s) and absf(pose.x - Game.trench_x_at(s.t, pose.y)) <= 6.0:
		# Pinned: crouched low against the wall, off the fire step.
		var low := pose.duplicate()
		low.frame = "kneel"
		return low
	var threat = G.assault[1 - s.side]
	var defending: bool = threat != null and threat.to == s.t and not threat.engaged
	var fired: bool = _at_the_lip(s)
	if s.side == 1:
		# He steps up onto his own fire step, behind his parapet, as our men
		# do, and down again to the trench floor.
		var up: float = soldiers[s.id].step_up if soldiers.has(s.id) else 0.0
		if up <= 0.0:
			return pose
		var ledge: Vector2 = TrenchTerrain.across(s.t, pose.y, TrenchTerrain.STEP_OFFSET).p
		var climbed := Vector2(pose.x, pose.y).lerp(ledge, smoothstep(0.0, 1.0, up))
		var shown := pose.duplicate()
		shown.x = climbed.x
		shown.y = climbed.y
		return shown
	# Only the front line stands to on the fire step; the support and reserve
	# lines have nobody to shoot at and wait on the trench floor at ease.
	if s.side == 0 and ((G.standTo and s.t >= G.F) or fired or defending):
		var step: Vector2 = TrenchTerrain.across(s.t, pose.y, TrenchTerrain.STEP_OFFSET).p
		var shown := pose.duplicate()
		shown.x = step.x
		shown.y = step.y
		return shown
	var idle = Game.life.visible_idle(s) if s.side == 0 else null
	if idle != null and idle.kind == "watch":
		# The sentry stands on the fire step at the periscope, and ducks to the
		# trench floor when a sniper's round smacks into the parapet by it.
		var ducked := TrenchLife.ducking(idle, G.seconds)
		var shown := pose.duplicate()
		if not ducked:
			var step: Vector2 = TrenchTerrain.across(s.t, pose.y, TrenchTerrain.STEP_OFFSET).p
			shown.x = step.x
			shown.y = step.y
		shown.frame = "kneel" if ducked else "watch"
		_sniped(s, idle)
		return shown
	if idle != null and idle.kind in ["look", "letter", "clean", "brew", "doze"]:
		var shown := pose.duplicate()
		shown.frame = idle.kind
		if idle.kind != "look":
			shown.x -= TrenchTerrain.facing(s.t) * SAT_BACK
		return shown
	if idle != null and idle.kind == "smoke" and s.t < G.F and idle.get("sit", false):
		var shown := pose.duplicate()
		shown.frame = "smoke"
		shown.x -= TrenchTerrain.facing(s.t) * SAT_BACK
		return shown
	if s.side == 0 and s.t < G.F and pose.get("frame", "") == "":
		var shown := pose.duplicate()
		shown.frame = "ease"
		return shown
	return pose


## How far back a man sits, against the rear wall, so that his legs lie on the
## trench floor.
const SAT_BACK := 5.0
## Sentries already shot at, by the start of their watch.
var _sniped_at: Dictionary = {}


## The sniper's round: a crack, and earth and sand off the parapet beside
## the periscope, once, as the sentry ducks.
func _sniped(s: Dictionary, idle: Dictionary) -> void:
	if not TrenchLife.ducking(idle, Game.G.seconds) or _sniped_at.get(s.id, -1.0) == idle.start:
		return
	_sniped_at[s.id] = idle.start
	var lip: Vector2 = TrenchTerrain.across(s.t, Game.pos_of(s).y + 4.0, TrenchTerrain.STEP_OFFSET + 6.0).p
	effects.strike(lip, Vector2(-TrenchTerrain.facing(s.t), 0.0))
	Sound.play("rifle", clampf((lip.x - 500.0) / 500.0, -0.8, 0.8), 1)


## A rifleman shows himself to shoot: he rises a moment before his round
## (the man chosen for the next shot, Combat.shooter_plan), fires, and ducks
## back down just after.
const RISE_BEFORE := 0.75
const DUCK_AFTER := 0.75
## An enemy rifleman starts to show WATCH_BEFORE his shot, stays plain for
## WATCH_HOLD after it, and is lost to view little by little until WATCH_GONE.
const WATCH_BEFORE := 2.0
const WATCH_HOLD := 2.0
const WATCH_GONE := 8.0
## How long after his shot he stays up on the fire step.
const STEP_HOLD := 4.0
## How fast a wounded man may be shifted on screen, map units a second:
## faster than anyone walks, so it shows only where he changes hands.
const EASE_SPEED := 45.0
## Real seconds an enemy takes to come fully into view, to go out of it, and
## to step up or down: they hold at any battle speed.
const FADE_IN := 1.2
const FADE_OUT := 2.2
const STEP_TIME := 0.7


## `from` moved toward the level `to` at the pace enemies come and go.
static func faded(from: float, to: float, delta: float) -> float:
	return move_toward(from, to, delta / (FADE_IN if to > from else FADE_OUT))


## How plainly an enemy who fires from his trench has given himself away.
static func watch_level(s: Dictionary) -> float:
	if s.wounded or not s.role in ["line", "mg"]:
		return 0.0
	var now: float = Game.G.seconds
	var level := 0.0
	var wait: float = float(s.get("aimAt", -100.0)) - now
	if s.role == "line" and Game.combat.shooter_plan(s.side) == s.id and wait <= WATCH_BEFORE and wait > -0.3:
		level = clampf((WATCH_BEFORE - wait) / WATCH_BEFORE, 0.0, 1.0)
	var since := now - float(s.get("visionFiredAt", -100.0))
	if since >= 0.0:
		level = maxf(level, 1.0 - smoothstep(WATCH_HOLD, WATCH_GONE, since))
	return level


## How plainly an enemy should show now, 0 to 1; what is drawn eases to it.
func _sighted(s: Dictionary) -> float:
	if s.role == "raid" and Game.G.eraid != null:
		return 1.0 if Game.raids.enemy_raider_visible(s) else 0.0
	if s.t >= 0 and RearFog.hides(s.t):
		return 0.0
	var level: float = Game.vision.clarity(s)
	if s.role == "line" or (s.role == "mg" and Game.gun_crew(s.t, s.get("mgGun", 0)).find(s) == 0):
		level = maxf(level, watch_level(s))
	return level


## Whether an enemy rifleman is up on his fire step: about to fire, just
## fired, or awaiting our assault on his trench.
func _on_step(s: Dictionary) -> bool:
	if s.role != "line" or s.wounded:
		return false
	var G := Game.G
	var threat = G.assault[0]
	if threat != null and threat.to == s.t and not threat.engaged:
		return true
	var wait: float = float(s.get("aimAt", -100.0)) - G.seconds
	if Game.combat.shooter_plan(1) == s.id and wait <= WATCH_BEFORE and wait > -0.3:
		return true
	return G.seconds - float(s.get("visionFiredAt", -100.0)) < STEP_HOLD


func _at_the_lip(s: Dictionary) -> bool:
	var now: float = Game.G.seconds
	if now - float(s.get("visionFiredAt", -100.0)) < DUCK_AFTER and s.role == "line":
		return true
	var aim: float = s.get("aimAt", -100.0)
	return Game.combat.shooter_plan(s.side) == s.id and aim - now <= RISE_BEFORE and aim - now > -0.3


## The supply and replacement parties walking up the rear route.
func _update_porters(delta: float, light: Color) -> void:
	var seen := {}
	var figure := {"id": -1, "side": 0, "role": "supply", "wounded": false, "alive": true, "t": -1}
	for p in Game.command.porters():
		seen[p.key] = true
		var view: SoldierView = porters.get(p.key)
		if view == null:
			view = SoldierView.new(0)
			porters[p.key] = view
			_soldier_layer.add_child(view)
		view.set_upright(rig.view != "top")
		_place(view, Vector2(p.x, p.y))
		view.ring.position.z = -Config.FEET_OFFSET * S if rig.view == "top" else 0.0
		view.refresh(figure, {"x": p.x, "y": p.y, "walk": p.walk, "flip": false}, delta * (Game.G.timeSpeed if Game.G.running else 0), light)
	for key in porters.keys():
		if not seen.has(key):
			porters[key].queue_free()
			porters.erase(key)


## Prisoners with their hands up, waiting or marched back (Prisoners).
var prisoner_views := {}
func _update_prisoners(delta: float, light: Color) -> void:
	var seen := {}
	var theirs := {"id": -2, "side": 1, "role": "prisoner", "wounded": false, "alive": true, "t": -1}
	var ours := {"id": -3, "side": 0, "role": "prisoner", "wounded": false, "alive": true, "t": -1}
	for p in Game.prisoners.figures():
		var figure: Dictionary = ours if p.side == 0 else theirs
		seen[p.key] = true
		var view: SoldierView = prisoner_views.get(p.key)
		if view == null:
			view = SoldierView.new(0)
			prisoner_views[p.key] = view
			_soldier_layer.add_child(view)
		view.set_upright(rig.view != "top")
		view.presence = float(p.get("presence", 1.0))
		_place(view, Vector2(p.x, p.y))
		view.ring.position.z = -Config.FEET_OFFSET * S if rig.view == "top" else 0.0
		view.refresh(figure, {"x": p.x, "y": p.y, "walk": p.walk, "flip": p.flip, "frame": "surrender" if p.surrender else ""}, delta * (Game.G.timeSpeed if Game.G.running else 0), light)
	for key in prisoner_views.keys():
		if not seen.has(key):
			prisoner_views[key].queue_free()
			prisoner_views.erase(key)


## A flat ring on the ground, scaled to a radius in map units.
## The field gun's aiming mark, by shell: high explosive, smoke, gas.
const AIM_COLOURS := {"he": Color("#f2c66d"), "artillery": Color("#f2c66d"), "barrage": Color("#f0955a"), "smoke": Color("#e2ded2"), "gas": Color("#cdd67e")}
## Room round the scatter circle for the outer ticks (the mark's quad is
## this much wider than the circle).
const AIM_MARGIN := 1.25
## The aiming mark laid on the ground: the scatter circle filled faintly,
## a dashed edge that turns slowly, a ring that pulses out from the centre,
## cross ticks and a centre dot, each line a steady width on screen and
## edged dark so it reads on mud, smoke and night alike. The same mark,
## still and fading, shows the last target.
const AIM_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix;
uniform vec4 colour : source_color = vec4(0.95, 0.78, 0.43, 1.0);
uniform float live = 1.0;
uniform float fade = 1.0;
uniform float clock = 0.0;
const float MARGIN = 1.25;

// Coverage of a line `dist` away (in mark units) `px` pixels wide.
float line(float dist, float px, float unit) {
	return 1.0 - smoothstep(px * 0.5 * unit - unit * 0.6, px * 0.5 * unit + unit * 0.6, abs(dist));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * MARGIN;
	float d = length(p);
	float unit = max(fwidth(d), 1e-4);
	float angle = atan(p.y, p.x);
	// The faint fill of the scatter circle, deepest at its edge.
	float fill = (0.07 + 0.11 * d * d) * (1.0 - smoothstep(1.0 - unit, 1.0 + unit, d));
	// The edge: dashed and turning while aiming, whole for the last target.
	float dashes = mix(1.0, smoothstep(0.35, 0.45, abs(fract(angle / TAU * 28.0 + clock * 0.06) - 0.5) * 2.0), live);
	float edge = line(d - 1.0, 2.4, unit) * dashes;
	float edge_dark = line(d - 1.0, 5.0, unit) * dashes;
	float inner = line(d - 0.5, 1.2, unit) * 0.45;
	// A ring pulsing out from the centre to the edge.
	float beat = fract(clock * 0.7);
	float pulse = live * line(d - mix(0.15, 1.0, beat), 1.6, unit) * (1.0 - beat) * 0.8;
	// Cross ticks: inside round the centre, and outside the edge.
	vec2 a = abs(p);
	float along = min(a.x, a.y);
	float reach = max(a.x, a.y);
	float tick_in = step(0.12, reach) * step(reach, 0.34);
	float tick_out = step(1.04, reach) * step(reach, 1.2);
	float cross = (1.0 - smoothstep(unit * 0.7, unit * 1.9, along)) * max(tick_in, tick_out);
	float cross_dark = (1.0 - smoothstep(unit * 1.6, unit * 3.2, along)) * max(tick_in, tick_out);
	float dot = 1.0 - smoothstep(0.03, 0.03 + unit * 1.5, d);
	float bright = clamp(edge + inner + pulse + cross + dot, 0.0, 1.0);
	float dark = clamp(edge_dark + cross_dark, 0.0, 1.0) * 0.55;
	vec3 shade = mix(vec3(0.08, 0.07, 0.05), colour.rgb, bright / max(bright + dark * (1.0 - bright), 1e-4));
	ALBEDO = mix(colour.rgb, shade, step(0.001, bright + dark));
	ALPHA = clamp(max(fill, bright + dark * (1.0 - bright)), 0.0, 1.0) * fade * mix(0.7, 1.0, live);
}
"""


func _ring(colour: Color) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var m := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = AIM_SHADER
	m.shader = shader
	m.set_shader_parameter("colour", colour)
	m.render_priority = 2
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _place_ring(ring: MeshInstance3D, p: Vector2, radius: float, kind := "he", live := true, fade := 1.0) -> void:
	ring.visible = true
	ring.position = TrenchTerrain.world(p.x, p.y, 0.8 if rig.view == "top" else _ground(p) + 0.1)
	ring.scale = Vector3.ONE * radius * AIM_MARGIN * S
	var m: ShaderMaterial = ring.material_override
	m.set_shader_parameter("colour", AIM_COLOURS.get(kind, AIM_COLOURS.he))
	m.set_shader_parameter("live", 1.0 if live else 0.0)
	m.set_shader_parameter("fade", fade)
	m.set_shader_parameter("clock", Time.get_ticks_msec() / 1000.0)


## The scatter circle under the cursor while aiming, and the last target for 15 s.
func _update_rings() -> void:
	var G := Game.G
	if aiming != "" and (Game.artillery.barrage_blocker() if aiming == "barrage" else Game.artillery.gun_blocker()) != "":
		set_aim("")
	if aiming != "":
		var p := rig.screen_to_map(get_viewport().get_mouse_position())
		var r := Game.artillery.scatter(p.x, p.y) + (Artillery.BARRAGE_SPREAD if aiming == "barrage" else 0.0)
		_place_ring(_aim_ring, p, r, aiming)
	else:
		_aim_ring.visible = false
	var last = G.get("lastArtilleryTarget")
	if last != null and G.seconds < last.until:
		_place_ring(_target_ring, Vector2(last.x, last.y), last.r, str(last.get("kind", "he")), false,
			clampf((last.until - G.seconds) / 3.0, 0.0, 1.0))
	else:
		_target_ring.visible = false


## Marks the chosen object plainly, as a chosen soldier is marked: a yellow
## edge traced all the way round it. Models are outlined by RearArea and
## MachineGuns; the tents, painted into the ground, get a yellow line round
## their painted shape.
func _update_object_highlight() -> void:
	var kind: String = object_shown.call() if object_shown.is_valid() else ""
	var shapes := _highlight_shapes(kind) if rig.view != "top" else []
	var key := "%s|%s" % [kind, str(shapes)]
	if key != _outline_key:
		_outline_key = key
		if _outline != null:
			_outline.queue_free()
			_outline = null
		if not shapes.is_empty():
			_outline = _outline_mesh(shapes)
	_show_gun_outline(kind == "cannon" and rig.view != "top")
	# Dugouts and crates are models: they take a yellow edge of their own.
	rear.highlight(kind)
	machine_guns.highlight(kind)


var _outline: MeshInstance3D
var _outline_key := ""


## The painted outline of an object, as polygons on the map: the tents as
## drawn standing to the camera.
func _highlight_shapes(kind: String) -> Array:
	match kind:
		"hq", "hospital":
			var centre := RearArea.OFFICERS if kind == "hq" else RearArea.HOSPITAL
			var w := 32.0
			var d := 19.0
			var rise := MapArt.camera_unproject(0, -30.0)
			var points := PackedVector2Array([Vector2(-w, -d), Vector2(w, -d), Vector2(w, d), Vector2(-w, d),
				Vector2(0, -d) + rise, Vector2(0, d) + rise])
			for i in points.size():
				points[i] += centre
			return [Geometry2D.convex_hull(points)]
	return []


# ---------- the battery's outline ----------

## The map area round both painted guns, and the outline's texels per map unit.
const GUN_OUTLINE_RECT := Rect2(-150, 205, 122, 100)
const GUN_OUTLINE_TEXELS := 5.0
## How far the line stands out from the guns' own ink edge, in map units.
const GUN_OUTLINE_WIDTH := 2.2
static var _gun_outline_texture: Texture2D
var _gun_outline: MeshInstance3D


## Shows a yellow line hugging each painted gun, wheels, trail, shield and
## barrel, as the soldiers' outline hugs them; hides it again.
func _show_gun_outline(on: bool) -> void:
	if on and _gun_outline == null:
		_gun_outline = _gun_outline_mesh()
	elif not on and _gun_outline != null:
		_gun_outline.queue_free()
		_gun_outline = null


## The guns' silhouette grown by the line's width, less the guns themselves:
## a band of yellow round their painted shape (MapArt.field_gun_painted).
static func gun_outline_texture() -> Texture2D:
	if _gun_outline_texture != null:
		return _gun_outline_texture
	var art := ""
	for at in MapArt.FIELD_GUNS:
		art += MapArt.field_gun_painted(at)
	var shadow := RegEx.create_from_string("<ellipse[^>]*/>")
	art = shadow.sub(art, "", true)
	var strokes := RegEx.create_from_string("\\sstroke(-[a-z]+)?=\"[^\"]*\"")
	var fills := RegEx.create_from_string("fill=\"[^\"]*\"")
	var grown := fills.sub(strokes.sub(art, "", true), "fill=\"#fff\" stroke=\"#fff\" stroke-width=\"%s\" stroke-linejoin=\"round\"" % str(GUN_OUTLINE_WIDTH * 2.0), true)
	var r := GUN_OUTLINE_RECT
	var head := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%d\" viewBox=\"%s %s %s %s\">" % [
		int(r.size.x * GUN_OUTLINE_TEXELS), int(r.size.y * GUN_OUTLINE_TEXELS), r.position.x, r.position.y, r.size.x, r.size.y]
	var outer := Image.new()
	outer.load_svg_from_string(head + grown + "</svg>")
	var inner := Image.new()
	inner.load_svg_from_string(head + art + "</svg>")
	outer.convert(Image.FORMAT_RGBA8)
	inner.convert(Image.FORMAT_RGBA8)
	var a := outer.get_data()
	var b := inner.get_data()
	var colour: Color = SoldierView.SELECT_COLOURS.get(UserSettings.colour_mode, SoldierView.SELECT_COLOURS.off)
	var out := PackedByteArray()
	out.resize(a.size())
	for i in range(0, a.size(), 4):
		out[i] = colour.r8
		out[i + 1] = colour.g8
		out[i + 2] = colour.b8
		out[i + 3] = (a[i + 3] * (255 - b[i + 3])) / 255
	_gun_outline_texture = ImageTexture.create_from_image(Image.create_from_data(outer.get_width(), outer.get_height(), false, Image.FORMAT_RGBA8, out))
	return _gun_outline_texture


## The outline laid on the ground over the battery, following its relief.
func _gun_outline_mesh() -> MeshInstance3D:
	var r := GUN_OUTLINE_RECT
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 16
	var rows := 14
	for j in rows:
		for i in cols:
			var quad := []
			for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
				var uv := Vector2(float(c[0]) / cols, float(c[1]) / rows)
				var m := r.position + r.size * uv
				quad.append([uv, TrenchTerrain.world(m.x, m.y, _ground(m) + 0.06)])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[k][0])
				st.add_vertex(quad[k][1])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = gun_outline_texture()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# On the ground: the crew standing at the guns stay in front of it.
	material.render_priority = 1
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## A yellow line round each polygon (map points), lying on the ground.
func _outline_mesh(shapes: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 1.1
	for shape in shapes:
		var grown: Array = Geometry2D.offset_polygon(shape, 1.2, Geometry2D.JOIN_ROUND)
		if grown.is_empty():
			continue
		var line: PackedVector2Array = grown[0]
		for i in line.size():
			var a: Vector2 = line[i]
			var b: Vector2 = line[(i + 1) % line.size()]
			var n := (b - a).normalized().orthogonal() * half
			var v := []
			for m in [a - n, b - n, b + n, a + n]:
				v.append(TrenchTerrain.world(m.x, m.y, _ground(m) + 0.05))
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[k])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = SoldierView.SELECT_COLOURS.off
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 2
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Starts or stops aiming the field gun.
func set_aim(kind: String) -> void:
	if kind != "" and Game.artillery.gun_blocker() != "":
		Game.toast(Game.artillery.gun_blocker())
		kind = ""
	if kind == aiming:
		return
	aiming = kind
	if kind != "":
		Game.toast("Click the target · right-click or Esc to cancel")
	aim_changed.emit(kind)


## Wounded men being carried, by the id of the man who has each: those
## brought in from the open and those on their way to the hospital.
func carried_men() -> Dictionary:
	var out := {}
	for s in Game.G.men:
		if s.alive and s.get("rescuedBy") != null:
			var bearer = Game.by_id(s.rescuedBy)
			if bearer != null and bearer.alive:
				out[s.id] = bearer.id
	for r in Game.G.hospitalRuns:
		if r.phase == "in" and not r.walking and r.medic >= 0:
			var medic = Game.by_id(r.medic)
			if medic != null and medic.alive and medic.role == "medic":
				out[r.patient] = medic.id
	return out


func _light_colour() -> Color:
	var day := Game.scene_light()
	var light := Color(0.42, 0.44, 0.55).lerp(Color.WHITE, smoothstep(0.15, 0.6, day))
	# Lightning shows the men up, a cold white, for an instant.
	return light.lerp(Color(0.95, 0.97, 1.0), atmosphere.lightning * 0.8)


func _update_daylight() -> void:
	var day := Game.scene_light()
	# Rain overcast (rainLightLevels): a grey, flatter light.
	var shade := atmosphere.rain_shade
	# With the linear tone mapper a sunlit face should land near its own colour.
	sun.light_energy = lerpf(0.06, 0.72, smoothstep(0.1, 0.55, day)) * (1.0 - shade * 1.1)
	sun.light_color = Color("#9fb0d6").lerp(Color("#ffe7c4"), smoothstep(0.1, 0.5, day)).lerp(Color("#b9c2bf"), shade * 1.5)
	environment.environment.ambient_light_energy = lerpf(0.18, 0.42, day) * (1.0 - shade * 0.35)
	# A lightning stroke: hard, cold light from high overhead, sharp shadows.
	var flash := atmosphere.lightning
	if flash > 0.0:
		sun.light_energy += flash * 1.4
		sun.light_color = sun.light_color.lerp(Color(0.86, 0.9, 1.0), flash)
		environment.environment.ambient_light_energy += flash * 0.5


func _refresh_selection() -> void:
	for id in soldiers:
		soldiers[id].set_selected(id in Game.G.selection)


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if Game.G.is_empty() or not Game.G.started:
		return
	if event is InputEventMouseButton:
		if aiming != "" and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if event.button_index == MOUSE_BUTTON_LEFT:
				var p := rig.screen_to_map(event.position)
				if aiming == "barrage":
					Game.artillery.bombard_at(p.x, p.y)
				else:
					Game.artillery.cannon_at(p.x, p.y, aiming)
			set_aim("")
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed = true
				_dragging = false
				_drag_start = event.position
			elif _pressed:
				_pressed = false
				if _dragging:
					_finish_drag(event.position, event.shift_pressed)
				else:
					_click(event.position, event.shift_pressed)
				_dragging = false
				selection_box.visible = false
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_order_at(event.position)
	elif event is InputEventMouseMotion and not _pressed:
		_show_hover(event.position)
	elif event is InputEventMouseMotion and _pressed:
		if not _dragging and event.position.distance_to(_drag_start) > DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			var rect := Rect2(_drag_start, event.position - _drag_start).abs()
			selection_box.position = rect.position
			selection_box.size = rect.size
			selection_box.visible = true


## The hover text of the original's <title> elements: a soldier's state,
## a gun, a dugout or a trench flag under the pointer.
func _hover_text(at: Vector2) -> String:
	var best := _pick_radius()
	var found = null
	for id in soldiers:
		if not soldiers[id].visible:
			continue
		var d := _soldier_screen(soldiers[id]).distance_to(at)
		if d < best:
			best = d
			found = Game.by_id(id)
	if found != null:
		return soldier_hover(found)
	for t in range(Game.G.F + 1):
		for gun in Game.combat.guns(t):
			var g := Game.combat.gun_position(t, gun.index)
			var gp := Vector2(g.x, g.y)
			if at.distance_to(rig.camera.unproject_position(TrenchTerrain.world(gp.x, gp.y, _ground(gp) + 4.0 * S))) < 30.0 / rig.zoom:
				return "Machine gun %d · click for orders" % (gun.index + 1)
	for t in Game.G.trenches.size():
		if Game.G.trenches[t].dugout and t <= Game.G.F:
			var c := RearArea.dugout_centre(t)
			if at.distance_to(rig.camera.unproject_position(TrenchTerrain.world(c.x, c.y, TrenchTerrain.relief_at(c) * TrenchTerrain.LIFT + 0.3))) < 34.0 / rig.zoom:
				return "%s dugout · click to open or close the resting roster" % Game.tn(t).capitalize()
	var flag := _flag_at(at)
	if flag:
		return "Your trench — click to select its garrison" if flag.own else "Enemy trench"
	return ""


## Ports desc() with the idle activity: what the hover says about a man.
static func soldier_hover(s: Dictionary) -> String:
	if s.side != 0:
		return "Enemy soldier"
	var d: String = Game.combat.label(s)
	if s.xp >= 1:
		d += " · section NCO"
	d += " · morale %d%%" % roundi(Game.soldier_morale(s))
	if s.role != "mg":
		d += " · rifle %d/10 rounds" % int(s.rounds)
	if s.wounded:
		d += " ✚ wounded"
	else:
		if s.fat >= 70:
			d += " · exhausted"
		elif s.fat >= 35:
			d += " · tired"
		if s.get("shaken", 0.0) > 0:
			d += " · shaken"
		if s.role == "mg":
			d += " · MG crew"
		if s.role == "work":
			d += " · digging"
		if Duties.rest_role(s):
			d += " · " + Game.duties.rest_description(s).to_lower()
	var idle = s.get("idle")
	var activity: String = TrenchLife.NAMES.get(idle.kind, "") if idle is Dictionary else ""
	var where: String = Game.tn(s.t) if s.t >= 0 else ""
	var parts: Array = [d, Config.XPN[int(s.xp)]]
	if Combat.veteran(s):
		parts.append("veteran of %d actions" % int(s.actions))
	if where != "":
		parts.append(where)
	if activity != "":
		parts.append(activity)
	if s.rounds == 0 and not s.wounded and s.role != "mg":
		parts.append("empty rifle — order back to rear stock")
	elif Game.soldier_morale(s) < 20:
		parts.append("morale low · relieve this soldier")
	return " · ".join(parts)


func _show_hover(at: Vector2) -> void:
	var tip := _hover.get_parent() as Control
	var text := _hover_text(at) if aiming == "" else ""
	tip.visible = text != ""
	if text == "":
		return
	# Broken by hand between its " · " parts at a comfortable width: a wrapping
	# label in a shrinking panel stands one letter to a line, or keeps an old
	# height far too tall.
	var font := _hover.get_theme_font("font")
	var lines := PackedStringArray()
	var line := ""
	for part in text.split(" · "):
		var joined := part if line == "" else line + " · " + part
		if line != "" and font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > HOVER_WIDTH:
			lines.append(line + " ·")
			line = part
		else:
			line = joined
	lines.append(line)
	_hover.text = "\n".join(lines)
	tip.size = Vector2.ZERO
	tip.reset_size()
	var size := tip.get_combined_minimum_size()
	var view := get_viewport().get_visible_rect().size
	tip.position = Vector2(minf(at.x + 16, view.x - size.x - 8), minf(at.y + 18, view.y - size.y - 8))


## Where a round leaves from in the angled view: the tip of the firing man's
## rifle as his sprite draws it, or the end of a machine gun's barrel (the
## gun sprite's muzzle anchor). Null in the top-down view.
func _muzzle_of(b: Dictionary) -> Variant:
	if rig.view == "top":
		return null
	if b.get("machineGun", false):
		# The gun whose barrel end is the round's origin.
		var o := Vector2(b.originX, b.originY)
		for t in Config.XS.size():
			for gun in Game.combat.guns(t):
				if Game.combat.gun_muzzle(t, gun.index).distance_to(o) < 1.0:
					return machine_guns.muzzle_world(t, gun.index)
		return TrenchTerrain.world(o.x, o.y, _ground(o))
	var view = soldiers.get(b.get("shooter", -1))
	return view.muzzle_world() if view != null else null


## Screen position of a soldier's body (half his height above the feet).
func _soldier_screen(view: SoldierView) -> Vector2:
	if rig.view == "top":
		return rig.camera.unproject_position(view.global_position + rig.camera.global_transform.basis.y * 17.0 * S)
	return rig.camera.unproject_position(view.global_position + Vector3.UP * 17.0 * S / cos(CameraRig.ELEVATION))


func _pick_radius() -> float:
	return PICK_RADIUS / rig.zoom


func _click(at: Vector2, additive: bool) -> void:
	var best_id := 0
	var best := _pick_radius()
	for id in soldiers:
		var s = Game.by_id(id)
		if s == null or s.side != 0 or not soldiers[id].visible:
			continue
		var d := _soldier_screen(soldiers[id]).distance_to(at)
		if d < best:
			best = d
			best_id = id
	if best_id:
		# A gunner at his gun opens the gun's orders (mwGunPanel), unless adding to a selection.
		var gunner = Game.by_id(best_id)
		if not additive and gunner.role == "mg" and gunner.t <= Game.G.F:
			Game.set_selection([])
			command_clicked.emit("mg:%d:%d" % [gunner.t, int(gunner.get("mgGun", 0))])
			return
		var ids: Array = Game.G.selection.duplicate()
		if additive:
			if best_id in ids:
				ids.erase(best_id)
			else:
				ids.append(best_id)
		else:
			ids = [best_id]
		Game.set_selection(ids)
		if not additive:
			remark_requested.emit("soldier", best_id)
		return
	var guns := rig.map_to_screen(RearArea.GUNS, 0.6 if rig.view == "top" else 0.5)
	if at.distance_to(guns) < 60.0 / rig.zoom:
		guns_clicked.emit()
		return
	for place in [[RearArea.OFFICERS, "hq"], [RearArea.HOSPITAL, "hospital"]]:
		if at.distance_to(rig.map_to_screen(place[0], 0.6 if rig.view == "top" else 0.5)) < 60.0 / rig.zoom:
			command_clicked.emit(place[1])
			return
	for t in [0, 1]:
		if Game.owner(t) != 0 or t >= Game.G.F:
			continue
		for c in Game.rifle_crate_positions(t):
			var p := Vector2(c.x + 2.5, c.y)
			var h := TrenchTerrain.relief_at(p) * TrenchTerrain.LIFT + 5.0 * S
			if at.distance_to(rig.camera.unproject_position(TrenchTerrain.world(p.x, p.y, h))) < 26.0 / rig.zoom:
				command_clicked.emit("stock:%d" % t)
				return
	for t in Game.G.trenches.size():
		if Game.G.trenches[t].dugout and t <= Game.G.F:
			var c := RearArea.dugout_centre(t)
			var h := TrenchTerrain.relief_at(c) * TrenchTerrain.LIFT + 0.3
			if at.distance_to(rig.camera.unproject_position(TrenchTerrain.world(c.x, c.y, h))) < 34.0 / rig.zoom:
				command_clicked.emit("dugout:%d" % t)
				return
	# Our machine guns: their emplacement opens the gun's orders.
	for t in range(Game.G.F + 1):
		for gun in Game.combat.guns(t):
			var g := Game.combat.gun_position(t, gun.index)
			var gp := Vector2(g.x, g.y)
			if at.distance_to(rig.camera.unproject_position(TrenchTerrain.world(gp.x, gp.y, _ground(gp) + 4.0 * S))) < 30.0 / rig.zoom:
				command_clicked.emit("mg:%d:%d" % [t, gun.index])
				return
	var flag := _flag_at(at)
	if flag and flag.own:
		Game.select_trench(flag.trench)
		remark_requested.emit("trench", flag.trench)
		return
	if not additive:
		Game.set_selection([])


func _flag_at(at: Vector2) -> TrenchFlag:
	for flag in flags:
		var top := flag.global_position + flag.global_transform.basis.y * TrenchFlag.POLE_HEIGHT * 0.8
		var cloth := rig.camera.unproject_position(top + flag.global_transform.basis.x * 0.6 * (1.0 if Game.G.wind >= 0 else -1.0))
		var base := rig.camera.unproject_position(flag.global_position)
		if at.distance_to(cloth) < _pick_radius() * 1.4 or at.distance_to(base) < _pick_radius():
			return flag
	return null


func _finish_drag(at: Vector2, additive: bool) -> void:
	var rect := Rect2(_drag_start, at - _drag_start).abs()
	var ids: Array = Game.G.selection.duplicate() if additive else []
	for id in soldiers:
		var s = Game.by_id(id)
		if s and s.side == 0 and rect.has_point(_soldier_screen(soldiers[id])) and not (id in ids):
			ids.append(id)
	Game.set_selection(ids)


## Right-click a neighbouring friendly line to send the selection there.
func _order_at(at: Vector2) -> void:
	if Game.G.selection.is_empty():
		return
	var p := rig.screen_to_map(at)
	var nearest := -1
	var best := 60.0
	for t in Config.XS.size():
		var d := absf(p.x - Game.trench_x_at(t, p.y))
		if d < best:
			best = d
			nearest = t
	if nearest < 0:
		return
	if nearest in Game.move_destinations():
		Game.order_move(nearest)
	else:
		Game.toast("Choose an adjacent friendly line that the selected men can reach.")
