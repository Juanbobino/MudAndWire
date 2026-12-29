class_name CampCrew
extends Node3D
## The men of the camp at their work: the two gunners at the field guns, the
## officers' orderly and the hospital orderly. Each has five tasks and goes
## through them in a random order, resting a moment between them. When the
## battery really fires, the gun's flash and smoke go up, the crew duck from
## the blast, and the gunners turn next to fetching and ramming a new shell.

const S := TrenchTerrain.S
## The camp's men are drawn a little smaller than the line's, as the tents are.
const SCALE := 0.75
## Walking pace in map units per battle second.
const PACE := 14.0
const STRIDE := SoldierView.STRIDE * SCALE

## The guns' places and the shell boxes by them.
const GUN_A: Vector2 = MapArt.FIELD_GUNS[0]
const GUN_B: Vector2 = MapArt.FIELD_GUNS[1]
## The mouth of the raised barrel on the howitzer's picture, from the gun's
## place: across and up it, in map units; and the way the barrel points on it.
## Both follow from the model (howitzer() in tools/pixel_models.py): its mouth
## is 22 ahead and 30.4 up, seen from 42 degrees above.
const MUZZLE := Vector2(22.0, 22.6)
const BARREL := Vector2(0.884, 0.468)
const SHELL_BOX := Vector2(-118, 293)
const OFFICERS := RearArea.OFFICERS
const HOSPITAL := RearArea.HOSPITAL
## The ground each tent stands on, its guy ropes included, and room for a man
## before it: no one walks across it, only round its front, and in or out by
## the door, a little to the right of the middle of its near side.
const TENT_HALF := Vector2(47, 34)
## Where a man inside is: straight in through the doorway, out of sight.
const DOOR := Vector2(4, 4)
## From its sill, so far before the tent's middle, the dark takes him by
## degrees until he is lost in it here.
const SILL := 24.0
const LOST := 9.0
## As dark as the inside itself (tent_inside.png).
const INSIDE := 0.28

var ground: Callable
var effects: CombatEffects
## The daylight on the men, set each frame by the battlefield.
var light := Color.WHITE
var men: Array = []
var _last_reload := 0.0
var _next_gun := 0


func _ready() -> void:
	_add_gunner(GUN_A, 0)
	_add_gunner(GUN_B, 1)
	_add_officer()
	_add_orderly()


# ---------- the men and their tasks ----------
# A task is a list of steps: {"to": point} walks there; {"pose": key,
# "time": seconds} holds a pose where he stands. "flip" faces him left,
# "carry" shows what he carries while it lasts.

func _add_gunner(gun: Vector2, index: int) -> void:
	var breech := gun + Vector2(-16, 9)
	var tasks := {
		"fetch a shell": [{"to": SHELL_BOX + Vector2(0, index * 6)}, {"pose": "gunner", "time": 1.6, "flip": true},
			{"to": breech, "carry": "shell"}, {"pose": "gunner", "time": 1.2, "carry": "shell"}],
		"ram the shell home": [{"to": breech}, {"pose": "work/dig", "time": 4.0}],
		"lay the gun": [{"to": gun + Vector2(-9, 13)}, {"pose": "gunner", "time": 5.0}],
		"swab the barrel": [{"to": gun + Vector2(27, 1)}, {"pose": "work/dig", "time": 4.5, "flip": true}],
		"check the wheels": [{"to": gun + Vector2(-8, 16)}, {"pose": "work/hammer", "time": 3.4}, {"pose": "gunner", "time": 1.6}],
	}
	_add_man("gunner %d" % (index + 1), breech, tasks, index)


func _add_officer() -> void:
	var home := OFFICERS + Vector2(54, 18)
	var tasks := {
		"write up the orders": [{"to": OFFICERS + Vector2(52, 13)}, {"pose": "letter", "time": 7.0}],
		"report inside": [{"to": OFFICERS + DOOR}, {"pose": "inside", "time": 8.0}],
		"check the tent": [{"to": OFFICERS + Vector2(50, 36)}, {"pose": "gunner", "time": 1.6, "flip": true},
			{"to": OFFICERS + Vector2(-50, 36)}, {"pose": "work/hammer", "time": 2.8}],
		"watch the front": [{"to": OFFICERS + Vector2(68, 9)}, {"pose": "guard", "time": 5.0}],
		"brew up": [{"to": OFFICERS + Vector2(58, 30)}, {"pose": "brew", "time": 7.0}],
	}
	_add_man("officers' orderly", home, tasks, 2)


func _add_orderly() -> void:
	var home := HOSPITAL + Vector2(-54, -10)
	var tasks := {
		"write the sick list": [{"to": HOSPITAL + Vector2(-58, -4)}, {"pose": "letter", "time": 7.0}],
		"check the tent": [{"to": HOSPITAL + Vector2(-50, 36)}, {"pose": "gunner", "time": 1.5},
			{"to": HOSPITAL + Vector2(50, 36)}, {"pose": "gunner", "time": 1.5, "flip": true}],
		"fetch supplies": [{"to": HOSPITAL + Vector2(-68, 27)}, {"pose": "gunner", "time": 1.5, "flip": true},
			{"to": home, "carry": "kit"}, {"pose": "gunner", "time": 1.0, "carry": "kit"}],
		"see to the wounded": [{"to": HOSPITAL + DOOR}, {"pose": "inside", "time": 9.0}],
		"knock in a peg": [{"to": HOSPITAL + Vector2(50, 36)}, {"pose": "work/hammer", "time": 4.0, "flip": true}],
	}
	_add_man("hospital orderly", home, tasks, 3)


func _add_man(role: String, home: Vector2, tasks: Dictionary, id: int) -> void:
	var sprite := Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	add_child(sprite)
	var cue := Sprite3D.new()
	cue.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cue.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cue.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	cue.pixel_size = S * 0.9
	cue.render_priority = 1
	cue.visible = false
	add_child(cue)
	men.append({
		"role": role, "id": id, "home": home, "at": home, "tasks": tasks,
		"order": [], "task": "", "steps": [], "held": 0.0, "pose": "ease", "flip": false,
		"carry": "", "gait": 0.0, "walking": false, "dir": Vector2.RIGHT,
		"done": {}, "sprite": sprite, "cue": cue, "key": "",
	})
	men[-1].held = -1.0 - id * 0.7


## The task he turns to next: a fresh shuffle of his five once all are done,
## never the one he has just finished.
func _next_task(m: Dictionary) -> String:
	if m.order.is_empty():
		var names: Array = m.tasks.keys()
		names.shuffle()
		if names[0] == m.task and names.size() > 1:
			names.append(names.pop_front())
		m.order = names
	return m.order.pop_front()


func _begin(m: Dictionary, task: String) -> void:
	m.task = task
	m.steps = (m.tasks[task] as Array).duplicate(true)
	# Back to his place, and a moment at ease, after each task.
	m.steps.append({"to": m.home})
	m.steps.append({"pose": "ease", "time": randf_range(1.5, 3.5)})
	m.held = 0.0


# ---------- stepping ----------

## Advances the men by `dt` battle seconds.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	_watch_battery()
	for m in men:
		_step_man(m, dt)


func _step_man(m: Dictionary, dt: float) -> void:
	if m.steps.is_empty():
		if m.held < 0.0:
			# Staggered starts, so the camp does not move as one.
			m.held += dt
			m.pose = "ease"
			return
		if m.task != "":
			m.done[m.task] = int(m.done.get(m.task, 0)) + 1
		_begin(m, _next_task(m))
	var s: Dictionary = m.steps[0]
	if s.has("to") and not s.get("routed", false):
		# Round the tents' fronts, never across the cloth.
		s.routed = true
		var via := _route(m.at, s.to)
		for i in via.size():
			m.steps.insert(i, {"to": via[i], "routed": true, "carry": s.get("carry", "")})
		s = m.steps[0]
	m.carry = s.get("carry", "")
	if s.has("to"):
		var to: Vector2 = s.to
		var gap: Vector2 = to - m.at
		var reach := PACE * dt
		m.walking = gap.length() > 0.05
		if m.walking:
			m.dir = gap.normalized()
			m.flip = gap.x < -0.01 if absf(gap.x) > 0.3 else m.flip
		if gap.length() <= reach:
			m.at = to
			m.gait += gap.length()
			m.steps.pop_front()
		else:
			m.at += m.dir * reach
			m.gait += reach
		m.pose = "walk"
		return
	m.walking = false
	m.pose = s.pose
	m.flip = s.get("flip", false)
	m.held += dt
	if m.held >= float(s.time):
		m.held = 0.0
		m.steps.pop_front()


## The turns a walk from `from` to `to` takes round the tents: out of the
## door and along the front if he starts inside, to the front corner on his
## side, along the front, and in by the door if he is going inside.
static func _route(from: Vector2, to: Vector2) -> Array[Vector2]:
	var via: Array[Vector2] = []
	for centre in [OFFICERS, HOSPITAL]:
		var box := Rect2(centre - TENT_HALF, TENT_HALF * 2.0)
		var front := box.end.y
		var start := from
		var goal := to
		if box.has_point(start):
			start = Vector2(start.x, front)
			via.append(start)
		var entering := box.has_point(goal)
		if entering:
			goal = Vector2(goal.x, front)
		if _crosses(start, goal, box):
			var near_start := Vector2(box.position.x if start.x < centre.x else box.end.x, front)
			var near_goal := Vector2(box.position.x if goal.x < centre.x else box.end.x, front)
			if start.y < front - 0.1:
				via.append(near_start)
			if goal.y < front - 0.1 and not near_goal in via:
				via.append(near_goal)
		if entering:
			via.append(goal)
	return via


## The light on someone at `p`: 1 in the open, less as he goes in through the
## doorway of a tent, 0 once he is out of sight.
static func door_light(p: Vector2) -> float:
	for centre in [OFFICERS, HOSPITAL]:
		var in_it: Vector2 = p - centre
		if absf(in_it.x - DOOR.x) < 12.0 and in_it.y > -6.0 and in_it.y < SILL:
			return 0.0 if in_it.y < LOST else lerpf(INSIDE, 1.0, (in_it.y - LOST) / (SILL - LOST))
	return 1.0


## Whether `p` is before a tent's door or in it.
static func at_a_door(p: Vector2) -> bool:
	return [OFFICERS, HOSPITAL].any(func(c): return absf(p.x - c.x - DOOR.x) < 24.0 and p.y > c.y - 6.0 and p.y < c.y + 46.0)


## A colour in that light.
static func dimmed(colour: Color, share: float) -> Color:
	return Color(colour.r * share, colour.g * share, colour.b * share, colour.a)


## Whether the straight walk from a to b passes over the box.
static func _crosses(a: Vector2, b: Vector2, box: Rect2) -> bool:
	var inner := box.grow(-0.5)
	for i in range(1, 40):
		if inner.has_point(a.lerp(b, i / 40.0)):
			return true
	return false


## An order to fire: the reload jumps back up. The gunners lay the guns until
## the shell goes.
func _watch_battery() -> void:
	var reload: float = Game.G.sides[0].get("gunReload", 0.0)
	var ordered := reload > _last_reload + 0.5
	_last_reload = reload
	if not ordered:
		return
	for m in men:
		if m.role.begins_with("gunner"):
			m.order.erase("lay the gun")
			m.steps = [{"to": m.home}, {"pose": "gunner", "time": 4.0}]
			m.task = ""
			m.held = 0.0


## Where the shell leaves a gun, in the scene: the end of its barrel as drawn.
func muzzle(gun: Vector2) -> Vector3:
	var view := GroundStyle.facing()
	return _at(gun) + (view.x * MUZZLE.x + view.y * MUZZLE.y) * S


## The way a barrel points, in the scene: forward and up, as steeply as it is
## drawn. One long along the map.
static func barrel() -> Vector3:
	var view := GroundStyle.facing()
	var ahead := TrenchTerrain.level(1.0, 0.0).normalized()
	var rise := ahead.dot(view.x) * BARREL.y / BARREL.x - ahead.dot(view.y)
	return ahead + Vector3.UP * rise / view.y.y


## The guns fire by turns as each shell goes: flash and smoke at the mouth,
## and the crew duck. Returns where the shell leaves from.
func fire() -> Vector3:
	var gun := GUN_A if _next_gun == 0 else GUN_B
	_next_gun = 1 - _next_gun
	var mouth := muzzle(gun)
	if effects != null:
		# A little toward the camera, so that the barrel does not cut into it.
		effects.cannon_blast(mouth + GroundStyle.facing().z * 0.6, Vector2(gun.x + MUZZLE.x, gun.y), barrel().normalized())
	for m in men:
		# Everyone ducks from the blast where he stands...
		var duck := [{"pose": "gunner", "time": 1.3}]
		if m.role.begins_with("gunner"):
			# ...and the gunners load again: a shell from the boxes, rammed home.
			m.order.erase("fetch a shell")
			m.order.erase("ram the shell home")
			m.order.push_front("ram the shell home")
			m.order.push_front("fetch a shell")
			m.steps = duck
			m.task = ""
		else:
			m.steps = duck + (m.steps as Array)
		m.held = 0.0
	return mouth


# ---------- drawing ----------

func _process(delta: float) -> void:
	var G := Game.G
	if G.is_empty():
		return
	step(delta * (G.timeSpeed if G.running else 0))
	for m in men:
		_draw_man(m)


func _at(p: Vector2, lift := 0.0) -> Vector3:
	return TrenchTerrain.world(p.x, p.y, (ground.call(p) if ground.is_valid() else 0.0) + lift)


func _frame_key(m: Dictionary) -> String:
	var seconds: float = Game.G.get("seconds", 0.0)
	var pose: String = m.pose
	if pose == "walk":
		var phase := int(m.gait / STRIDE * SoldierView.WALK_PHASES) % SoldierView.WALK_PHASES
		var slant := clampi(roundi(m.dir.y * 2.0) + 2, 0, SoldierView.WALK_SLANTS.size() - 1)
		return "walker/blue/march/%d/%d" % [phase, slant]
	if pose.begins_with("work/"):
		var task := pose.get_slice("/", 1)
		var period: float = (2.6 if task == "hammer" else 3.8) + m.id * 0.12
		var phase: float = fmod(seconds / period + m.id * 0.371, 1.0)
		return "work/blue/%s/%d" % [task, int(phase * SoldierView.WORK_FRAMES)]
	if pose in ["letter", "brew", "clean"]:
		var beat: float = {"letter": 0.9, "brew": 0.75, "clean": 0.6}[pose]
		return "blue-%s%d" % [pose, int(seconds / beat + m.id) % 2]
	return "blue-" + ("ease" if pose == "inside" else pose)


func _draw_man(m: Dictionary) -> void:
	var sprite: Sprite3D = m.sprite
	var key := _frame_key(m)
	var look := "%s/%s" % [key, m.flip]
	if look != m.key:
		m.key = look
		var f: Dictionary
		if key.begins_with("work/"):
			f = SoldierView.work_frame("blue", key.get_slice("/", 2), int(key.get_slice("/", 3)))
		elif key.begins_with("walker/"):
			var part := key.split("/")
			f = SoldierView.walker_frame(part[1], part[2], int(part[3]), int(part[4]))
		else:
			f = SoldierView.frame(key)
		sprite.texture = SoldierView.outlined(f.texture, f.pixel_size / S)
		sprite.pixel_size = f.pixel_size * SCALE
		sprite.flip_h = m.flip
		sprite.offset = Vector2(-f.offset.x if m.flip else f.offset.x, f.offset.y)
	# Gone in through the door, out of sight until he comes out.
	var share := door_light(m.at)
	sprite.visible = m.pose != "inside" and share > 0.0
	sprite.position = _at(m.at)
	sprite.modulate = dimmed(light, share)
	var cue: Sprite3D = m.cue
	cue.visible = m.carry != "" and sprite.visible
	if cue.visible:
		cue.texture = _cue_texture(m.carry)
		cue.position = sprite.position
		# Held before him at the chest, in the hand on the side he faces.
		var ahead := 4.5 if m.carry == "shell" else 4.0
		cue.offset = Vector2(-ahead if m.flip else ahead, 11.0) / 0.9
		cue.modulate = dimmed(light, share)


static var _cues := {}


## A brass shell or a medical box, a few pixels each in the sprites' manner.
static func _cue_texture(kind: String) -> Texture2D:
	if _cues.has(kind):
		return _cues[kind]
	var rows: Array
	var palette: Dictionary
	if kind == "shell":
		rows = ["..kkkkkkk.", ".kbbbbbbhgk", "kbbbbbbbhgg", ".kdddddddk.", "..kkkkkkk.."]
		palette = {"k": "#201f1a", "b": "#c9a24e", "d": "#8a6a2c", "h": "#6e5a30", "g": "#7d7d74"}
	else:
		rows = ["kkkkkkk", "kwwrwwk", "kwrrrwk", "kwwrwwk", "kgggggk", "kkkkkkk"]
		palette = {"k": "#201f1a", "w": "#e6e0cf", "r": "#a33a2c", "g": "#b9b19a"}
	var width := 0
	for r in rows:
		width = maxi(width, r.length())
	var image := Image.create(width, rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var c: String = rows[y][x]
			if palette.has(c):
				image.set_pixel(x, y, Color(palette[c]))
	_cues[kind] = ImageTexture.create_from_image(image)
	return _cues[kind]
