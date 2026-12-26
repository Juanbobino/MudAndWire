class_name FieldLife
extends Node3D
## Small life over the battlefield, all scenery: crows sitting on the
## shattered trees that scatter cawing when a shell lands or rounds strike
## near them and settle again somewhere else; flocks passing over by day;
## larks at first light; and in a gust, scraps of paper and dead leaves
## blowing across the ground. Nothing here touches the rules.

const S := TrenchTerrain.S
const CROWS := 6
## How near a burst or a round must come to put a crow up, in map units.
const SCARE_BLAST := 150.0
const SCARE_ROUND := 45.0
## Crows fly at this many map units a second, and sit a while between flights.
const CROW_SPEED := 75.0
const SIT := Vector2(35.0, 90.0)
const FLOCK_GAP := Vector2(80.0, 190.0)
const FLOCK_SPEED := 58.0
## World units above the ground a flock passes over.
const FLOCK_HEIGHT := 7.0
const SCRAPS := 18
## A gust stronger than this lifts scraps off the ground.
const SCRAP_GUST := 0.42
const INK := Color("#1d1b19")

var ground: Callable
var landscape: LandscapeView
var rig: CameraRig

var _crows: Array = []
var _flock: Array = []
var _scraps: Array = []
var _clock := 0.0
var _next_flock := 60.0
var _next_song := 0.0
var _next_caw := 0.0
var _next_scrap := 0.0
var _random := RandomNumberGenerator.new()
static var _textures: Dictionary = {}
var _scrap_mesh: QuadMesh
var _paper: StandardMaterial3D
var _leaf: StandardMaterial3D


func _ready() -> void:
	_random.seed = 0x1917
	_scrap_mesh = QuadMesh.new()
	_scrap_mesh.size = Vector2(2.4 * S, 1.6 * S)
	_paper = StandardMaterial3D.new()
	_paper.albedo_color = Color("#d9d1bd")
	_paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paper.roughness = 1.0
	_leaf = _paper.duplicate()
	_leaf.albedo_color = Color("#6e5b3a")


## A pixel crow: sitting, or in flight with its wings up or down.
static func _bird(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var rows: Array = {
		"sit": ["..###......", ".##o##.....", "bb#####....", "...#####...", "...#o####..", "....#oo###.", ".....#ooo##", "......#####", "......b.b.##", ".....bb.bb.."].map(func(r): return r.rpad(12, ".")),
		"up": ["#.......#", ".#.....#.", "..#####..", "...###...", "....#...."],
		"down": [".........", "...###...", "..#####..", ".#.....#.", "#.......#"],
	}[kind]
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			# Black plumage with a grey sheen; slate beak and legs.
			if rows[y][x] != ".":
				image.set_pixel(x, y, {"#": INK, "o": Color("#3b3d40"), "b": Color("#5b574c")}[rows[y][x]])
	var texture := ImageTexture.create_from_image(image)
	_textures[kind] = texture
	return texture


func _sprite() -> Sprite3D:
	var s := Sprite3D.new()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	s.double_sided = true
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.pixel_size = S * 1.3
	add_child(s)
	return s


## Fresh birds for a new battle, on the trees as planted.
func reset() -> void:
	for c in _crows:
		c.node.queue_free()
	for b in _flock:
		b.node.queue_free()
	for p in _scraps:
		p.node.queue_free()
	_crows.clear()
	_flock.clear()
	_scraps.clear()
	_clock = 0.0
	_next_flock = 40.0 + _random.randf() * 60.0
	if landscape == null or landscape.perches.is_empty():
		return
	# Crows keep to the broken trees near the lines.
	var near: Array = _forward_perches()
	if near.is_empty():
		near = landscape.perches
	var order: Array = range(near.size())
	for i in CROWS:
		# One to a tree while there are trees enough.
		var pick: int = order.pop_at(_random.randi() % order.size()) if not order.is_empty() else _random.randi() % near.size()
		var c := {"node": _sprite(), "perch": near[pick], "state": "sit",
			"until": _random.randf_range(SIT.x, SIT.y), "turn": 0.0}
		c.node.position = c.perch.at
		_crows.append(c)


func _forward_perches() -> Array:
	return landscape.perches.filter(func(p): return p.map.x > 40.0 and p.map.x < 960.0 and p.map.y > 0.0 and p.map.y < 520.0)


func refresh(light: Color, top: bool, delta: float) -> void:
	var G := Game.G
	if G.is_empty():
		return
	visible = not top
	if top:
		return
	if _crows.is_empty() and landscape != null and not landscape.perches.is_empty():
		reset()
	var dt: float = delta if G.running and G.result == "" else 0.0
	_clock += dt
	var tint := light.darkened(0.1)
	_step_crows(dt, tint)
	_step_flock(dt, tint)
	_step_scraps(dt)
	if dt > 0.0 and Game.day_phase() == "DAWN" and _clock >= _next_song and Sound.settings.backgroundEffects:
		Sound.ambient("birdsong", _random.randf_range(-0.7, 0.7))
		_next_song = _clock + _random.randf_range(5.0, 13.0)


# ---------- crows ----------

## True when a shell has just burst, or a round just struck, near a map point.
func _danger_near(p: Vector2) -> bool:
	var G := Game.G
	for b in G.blasts:
		if float(b.age) < 0.4 and p.distance_to(Vector2(b.x, b.y)) < SCARE_BLAST:
			return true
	for i in G.impacts:
		if float(i.age) < 0.1 and p.distance_to(Vector2(i.x, i.y)) < SCARE_ROUND:
			return true
	for g in G.grenadeBursts:
		if G.seconds - float(g.at) < 0.4 and p.distance_to(Vector2(g.x, g.y)) < SCARE_BLAST * 0.6:
			return true
	return false


func _fly(c: Dictionary, away_from: Vector2) -> void:
	var options: Array = _forward_perches().filter(func(p): return p.map.distance_to(away_from) > SCARE_BLAST * 1.3 and p != c.perch)
	if options.is_empty():
		options = landscape.perches
	var to: Dictionary = options[_random.randi() % options.size()]
	var distance: float = c.perch.map.distance_to(to.map)
	c.state = "fly"
	c.from = c.node.position
	c.to = to
	c.start = _clock
	c.length = clampf(distance / CROW_SPEED, 2.0, 9.0)


func _step_crows(dt: float, tint: Color) -> void:
	var scared := false
	for c in _crows:
		var node: Sprite3D = c.node
		node.modulate = tint
		if c.state == "sit":
			node.texture = _bird("sit")
			# Finer than in flight, his feet on the wood.
			node.pixel_size = S * 0.8
			node.offset.y = 3.0
			node.position = c.perch.at
			c.until -= dt
			c.turn -= dt
			if c.turn <= 0.0:
				node.flip_h = not node.flip_h
				c.turn = _random.randf_range(2.0, 7.0)
			if dt > 0.0 and _danger_near(c.perch.map):
				# Up all at once, and away from it.
				_fly(c, c.perch.map)
				scared = true
			elif c.until <= 0.0:
				_fly(c, c.perch.map)
		else:
			var t: float = clampf((_clock - c.start) / c.length, 0.0, 1.0)
			var to: Vector3 = c.to.at
			var at: Vector3 = c.from.lerp(to, t)
			at.y += sin(t * PI) * (2.0 + c.length * 0.25)
			node.flip_h = to.x < c.from.x
			node.position = at
			# Wings beating, gliding the last stretch in.
			var beat := int(_clock * 9.0) % 2 if t < 0.8 else 0
			node.texture = _bird("up" if beat == 0 else "down")
			node.pixel_size = S * 1.3
			node.offset.y = 0.0
			if t >= 1.0:
				c.state = "sit"
				c.perch = c.to
				c.until = _random.randf_range(SIT.x, SIT.y)
	if scared and _clock >= _next_caw:
		Sound.ambient("caw", _random.randf_range(-0.5, 0.5))
		Sound.ambient("flap", 0.0)
		_next_caw = _clock + 4.0


# ---------- flocks ----------

func _step_flock(dt: float, tint: Color) -> void:
	var G := Game.G
	if _flock.is_empty() and _clock >= _next_flock:
		_next_flock = _clock + _random.randf_range(FLOCK_GAP.x, FLOCK_GAP.y)
		if Game.day_phase() != "NIGHT" and not Game.is_rain() and Sound.settings.backgroundEffects:
			_start_flock(G.get("wind", 1))
	if _flock.is_empty():
		return
	var gone := true
	for b in _flock:
		b.map += b.v * dt
		var node: Sprite3D = b.node
		var h: float = FLOCK_HEIGHT + b.lift + sin(_clock * 1.7 + b.phase) * 0.15
		node.position = TrenchTerrain.world(b.map.x, b.map.y, h)
		node.texture = _bird("up" if int(_clock * 7.0 + b.phase) % 2 == 0 else "down")
		node.modulate = Color(tint, 0.9)
		node.flip_h = b.v.x < 0.0
		if b.map.x > -700.0 and b.map.x < 1700.0:
			gone = false
	if gone:
		for b in _flock:
			b.node.queue_free()
		_flock.clear()


## A loose V of rooks or starlings crossing the sector, mostly downwind.
## `from_x` starts it somewhere other than off the edge (for captures).
func _start_flock(wind: float, from_x := NAN) -> void:
	var dir := wind if _random.randf() < 0.75 else -wind
	var count := _random.randi_range(6, 11)
	var lead := Vector2(-650.0 if dir > 0 else 1650.0, _random.randf_range(0.0, 520.0))
	if not is_nan(from_x):
		lead = Vector2(from_x, 260.0)
	var v := Vector2(dir * FLOCK_SPEED, _random.randf_range(-14.0, 14.0))
	for i in count:
		var rank := float((i + 1) >> 1)
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := lead - Vector2(dir * rank * 14.0, -side * rank * 11.0) + Vector2(_random.randf_range(-3, 3), _random.randf_range(-3, 3))
		var node := _sprite()
		node.pixel_size = S * 1.0
		_flock.append({"node": node, "map": at, "v": v, "lift": _random.randf_range(-0.4, 0.4), "phase": _random.randf() * 6.0})


# ---------- blown scraps ----------

func _step_scraps(dt: float) -> void:
	var gust := AtmosphereOverlay.gust
	var wind: float = Game.G.get("wind", 1)
	if dt > 0.0 and gust > SCRAP_GUST and _scraps.size() < SCRAPS and _clock >= _next_scrap and rig != null:
		_next_scrap = _clock + _random.randf_range(0.15, 0.5) / gust
		var size := get_viewport().get_visible_rect().size
		# Lifted somewhere upwind on the screen, so it crosses what is shown.
		var sx := size.x * (_random.randf_range(0.0, 0.35) if wind > 0 else _random.randf_range(0.65, 1.0))
		var p := rig.screen_to_map(Vector2(sx, _random.randf_range(0.1, 0.95) * size.y))
		var node := MeshInstance3D.new()
		node.mesh = _scrap_mesh
		var paper := _random.randf() < 0.35
		node.material_override = _paper if paper else _leaf
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_scraps.append({"node": node, "map": p, "speed": _random.randf_range(45.0, 85.0), "age": 0.0,
			"life": _random.randf_range(3.0, 6.0), "spin": Vector3(_random.randf_range(-6, 6), _random.randf_range(-4, 4), _random.randf_range(-6, 6)),
			"phase": _random.randf() * 6.0, "size": _random.randf_range(0.8, 1.6) if paper else _random.randf_range(0.6, 1.0)})
	for p in _scraps:
		p.age += dt
		var push: float = p.speed * (0.4 + gust)
		p.map += Vector2(wind * push, sin(p.age * 2.0 + p.phase) * 12.0) * dt
		var hop := absf(sin(p.age * 3.1 + p.phase)) * (0.15 + gust * 0.6)
		var node: MeshInstance3D = p.node
		var at: Vector2 = p.map
		var base: float = ground.call(at) if ground.is_valid() else 0.0
		var spin: Vector3 = p.spin * p.age
		node.transform = Transform3D(Basis.from_euler(spin).scaled(Vector3.ONE * p.size), TrenchTerrain.world(at.x, at.y, base + 0.06 + hop))
		node.transparency = clampf((p.age - p.life + 0.8) / 0.8, 0.0, 1.0)
	var keep: Array = []
	for p in _scraps:
		if p.age < p.life:
			keep.append(p)
		else:
			p.node.queue_free()
	_scraps = keep


## Puts a flock overhead now, at map x (for captures).
func flock_now(x: float) -> void:
	_start_flock(Game.G.get("wind", 1), x)
