class_name BattleCamera
extends Node
## Takes the camera to the fighting. When the men form up for an assault, or
## the enemy is seen coming over, the view glides in on it and stays with it:
## with the men across no man's land, in among them when they fight for the
## trench (now the whole of it, now one pair up close), and on the men who run
## when a side breaks. Then it goes back to where the captain was looking.
##
## The captain keeps the last word: dragging or zooming takes the view back at
## once, until the next battle or until he asks for it again (`follow`); while
## he aims the cannons the camera draws back and holds still. It can be turned
## off for good in Settings (UserSettings.battle_camera).

const S := TrenchTerrain.S
## How quickly the view closes on what it follows (share a second), and how
## quickly it goes in or out.
const FOLLOW := 1.5
const ZOOM := 1.2
## The scale stays as it is when it is this near to the one wanted.
const ZOOM_REST := 0.006
## Closest and widest it goes, and how close for one pair of men.
const NEAR := 0.4
const WIDE := 0.8
const PAIR := 0.25
## Room left round the men, in map units.
const ROOM := Vector2(170.0, 130.0)
## More room at the top in a trench fight, for the panel there.
const HEADROOM := 50.0
## Seconds of each shot in the trench fight: the whole of it, then one pair.
const SHOT_ALL := 5.0
const SHOT_PAIR := 4.5
## Seconds it stays on the men who run, and then on the empty ground.
const LINGER := 6.0
const LINGER_LOST := 2.5
## The view while the cannons are aimed.
const AIM_ZOOM := 0.85
## Seconds it holds after a shell is ordered.
const AFTER_SHOT := 1.0

var rig: CameraRig
## Whether an enemy can be made out now (Battlefield gives this).
var seen: Callable
## Whether the cannons are being aimed.
var aiming := false
## Off in captures that set their own view.
var enabled := true
## The view follows the battle now.
var active := false
## The captain has taken the view back for this battle.
var released := false
## 0 to 1: how far the black bars have come in (Hud).
var presence := 0.0

var _back := {}
var _shot := 0.0
var _pair := -1
var _over := 0.0
var _hold := 0.0
var _battle := false
## He asked for it in this battle, though it is turned off in Settings.
var _asked := false
var _last := {}


func _ready() -> void:
	rig.taken.connect(release)


func reset() -> void:
	active = false
	released = false
	presence = 0.0
	aiming = false
	_asked = false
	_hold = 0.0
	_back = {}
	_last = {}
	_over = 0.0
	_battle = false


## Whether there is a battle to follow.
func battle() -> bool:
	return _battle


## The captain takes the view.
func release() -> void:
	if active:
		active = false
		released = true
		_asked = false
		_back = {}


## The captain asks for the view of the battle, whatever the setting says.
func follow() -> void:
	released = false
	_asked = true


func toggle() -> void:
	if active:
		release()
	elif _battle:
		follow()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	var G := Game.G
	if G.is_empty() or not G.started or G.result != "":
		active = false
		_battle = false
		presence = move_toward(presence, 0.0, delta * 2.0)
		return
	var subject := _subject() if rig.view != "top" else {}
	if not subject.is_empty():
		_battle = true
		_last = subject
		_over = LINGER_LOST
	elif _battle and G.running:
		# Nothing left to follow: a moment more on where it was.
		_over -= delta
		if _over <= 0.0:
			_battle = false
	if not _battle:
		released = false
		_asked = false
		if active:
			active = false
			if not _back.is_empty():
				rig.glide_to(_back.focus, _back.zoom, 1.6)
			_back = {}
	elif not released and not active and (_asked or (enabled and UserSettings.battle_camera)) and not aiming and G.raid == null:
		active = true
		_shot = 0.0
		_pair = -1
		_back = {"focus": rig.focus, "zoom": rig.zoom}
	if active and not UserSettings.battle_camera and not _asked:
		release()
	presence = move_toward(presence, 1.0 if active else 0.0, delta / 0.7)
	if not active or _last.is_empty():
		return
	if aiming:
		_hold = AFTER_SHOT
		_towards(_field_of_fire(), AIM_ZOOM, delta, 3.0, 3.0)
		return
	if _hold > 0.0:
		_hold -= delta
		return
	if not G.running:
		return
	var view := _frame(_last, delta)
	_towards(view.at, view.zoom, delta, FOLLOW, ZOOM)


## Closes on a map point and a zoom, fast at first and settling gently.
func _towards(at: Vector2, zoom: float, delta: float, rate: float, zoom_rate: float) -> void:
	# Near enough, the scale holds still: a zoom that creeps on for ever would
	# have the picture swim.
	rig.look(rig.focus.lerp(TrenchTerrain.world(at.x, at.y), 1.0 - exp(-rate * delta)),
		rig.zoom if absf(zoom - rig.zoom) < ZOOM_REST else lerpf(rig.zoom, zoom, 1.0 - exp(-zoom_rate * delta)))


## The ground the cannons are wanted on: before and in the trench at issue.
func _field_of_fire() -> Vector2:
	var F: int = clampi(Game.G.F, 0, Config.XS.size() - 2)
	return Vector2(lerpf(Config.XS[F], Config.XS[F + 1], 0.6), 265.0)


## What there is to see now: {points, kind}, or {} when there is no battle.
func _subject() -> Dictionary:
	var G := Game.G
	var fight = Game.fight.going_on()
	if fight != null:
		return {"kind": "fight", "points": _places(Game.fight.attackers(fight) + Game.fight.defenders(fight)), "fight": fight}
	var r = G.get("fightReport")
	if r != null and G.seconds - float(r.at) < LINGER and G.seconds >= float(r.at):
		# The men who run, for as long as they are in the open.
		var running: Array = G.retreats.map(func(x): return Game.by_id(x.id)).filter(func(s): return s != null and s.alive and s.side == (1 if r.won else 0))
		var a = G.assault[r.side]
		if a != null and a.returning:
			running.append_array(a.ids.map(Game.by_id).filter(func(s): return s != null and s.alive))
		var points := _places(running)
		points.append(Vector2(Game.trench_x_at(r.t, 265.0), 265.0))
		return {"kind": "rout", "points": points}
	if G.attackPending and G.attackStage != null:
		return {"kind": "forming", "points": _places(G.attackStage.ids.map(Game.by_id).filter(func(s): return s != null and s.alive))}
	for side in 2:
		var a = G.assault[side]
		if a == null:
			continue
		var men: Array = a.ids.map(Game.by_id).filter(func(s): return s != null and s.alive)
		if side == 1:
			# Only once somebody has seen them come: the camera gives nothing away.
			men = men.filter(func(s): return seen.is_valid() and seen.call(s))
		if men.is_empty():
			continue
		var points := _places(men)
		if side == 1:
			# With the men who wait for them on the parapet.
			var y := 0.0
			for p in points:
				y += p.y / points.size()
			points.append(Vector2(Game.trench_x_at(a.to, y), y))
		return {"kind": "crossing", "points": points, "ahead": 0.0 if a.returning or side == 1 else 45.0}
	return {}


func _places(men: Array) -> Array:
	return men.map(func(s):
		var p := Game.pos_of(s)
		return Vector2(p.x, p.y))


## Where to look, and how close, to have it all in the picture; in the trench
## fight the whole of it and one pair up close by turns.
func _frame(subject: Dictionary, delta: float) -> Dictionary:
	if subject.kind == "fight":
		_shot += delta
		if _shot >= SHOT_ALL + SHOT_PAIR:
			_shot = 0.0
		if _shot < SHOT_ALL:
			_pair = -1
		else:
			var b = _closest_to_ending(subject.fight)
			if b != null:
				return {"at": Vector2(Game.trench_x_at(subject.fight.to, b.y), b.y), "zoom": PAIR}
	var box := Rect2(subject.points[0], Vector2.ZERO)
	for p in subject.points:
		box = box.expand(p)
	var at := box.get_center() + Vector2(subject.get("ahead", 0.0), 0.0)
	var room := ROOM
	if subject.kind in ["fight", "rout"]:
		# Clear of the panel at the top that tells how the fight goes.
		at.y -= HEADROOM / 2.0
		room.y += HEADROOM
	return {"at": at, "zoom": zoom_for(box.size + room)}


## The pair it watches up close: the one nearest its end when the shot began.
func _closest_to_ending(a: Dictionary) -> Variant:
	for b in a.bouts:
		if b.men[0].has(_pair):
			return b
	var best = null
	for b in a.bouts:
		if not b.men[0].is_empty() and (best == null or b.last - b.age < best.last - best.age):
			best = b
	if best != null:
		_pair = best.men[0][0]
	return best


## The zoom that has an area of this size (map units) in the picture.
func zoom_for(size: Vector2) -> float:
	var whole := rig.map_size()
	return clampf(maxf(size.x / whole.x, size.y / whole.y), NEAR, WIDE)
