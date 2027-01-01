class_name HighGround
## What it is worth to be above the enemy, on a map with hills (FieldMap.heights).
## Everything here is 1 on level ground: nothing changes there.

## The rise that has its full effect, in map units.
const FULL := 84.0
## Sight and aim, looking down and looking up a full rise.
const SIGHT_DOWN := 1.25
const SIGHT_UP := 0.88
const AIM_DOWN := 1.12
const AIM_UP := 0.9
## How much longer a full climb takes, and how much sooner men are down one.
const CLIMB := 1.2
const DESCENT := 0.88
## How fast rain fills a trench at the top of the land, and one at its foot,
## where what runs off the slope comes to rest; and how fast they dry.
const WET_TOP := 0.55
const WET_FOOT := 1.2
const DRY_TOP := 1.4
## How strongly gas is drawn downhill (share of the wind, by the slope).
const GAS_DRAW := 1.6


## How far `to` lies above `from`, -1 to 1 of a full rise.
static func rise(from: Vector2, to: Vector2) -> float:
	if not Config.map.hilly():
		return 0.0
	return clampf((Config.map.height_at(to) - Config.map.height_at(from)) / FULL, -1.0, 1.0)


static func _by(up: float, climbing: float, falling: float) -> float:
	return lerpf(1.0, climbing, up) if up > 0.0 else lerpf(1.0, falling, -up)


## How far a man sees that way.
static func sight(from: Vector2, to: Vector2) -> float:
	return _by(rise(from, to), SIGHT_UP, SIGHT_DOWN)


## How well he hits there.
static func aim(from: Vector2, to: Vector2) -> float:
	return _by(rise(from, to), AIM_UP, AIM_DOWN)


## How high a trench lies, in map units.
static func of_line(t: int) -> float:
	return Config.map.height_at(Vector2(Config.XS[t], 258.0))


## How long the way from one trench to another takes.
static func crossing(a: int, b: int) -> float:
	return _by(rise(Vector2(Config.XS[a], 258.0), Vector2(Config.XS[b], 258.0)), CLIMB, DESCENT)


## Where trench t lies between the foot of the land (0) and its top (1).
static func _share(t: int) -> float:
	var low := Config.map.bottom()
	return (of_line(t) - low) / maxf(1.0, Config.map.top() - low)


## How fast rain fills trench t.
static func wet(t: int) -> float:
	if not Config.map.hilly():
		return 1.0
	return lerpf(WET_FOOT, WET_TOP, _share(t))


## How fast it dries.
static func dry(t: int) -> float:
	return 1.0 if not Config.map.hilly() else lerpf(1.0, DRY_TOP, _share(t))


## How fast gas drifts at p before a wind blowing to `wind` (-1 or 1): slowly up
## a slope, quickly down it.
static func drift(p: Vector2, wind: float) -> float:
	if not Config.map.hilly():
		return 1.0
	var slope := (Config.map.height_at(p + Vector2(20, 0)) - Config.map.height_at(p - Vector2(20, 0))) / 40.0
	return clampf(1.0 - GAS_DRAW * slope * signf(wind), 0.4, 1.6)


## What there is to say about attacking trench b from trench a, or nothing.
static func word(a: int, b: int) -> String:
	var up := rise(Vector2(Config.XS[a], 258.0), Vector2(Config.XS[b], 258.0))
	if up > 0.15:
		return "Uphill. The crossing takes %d%% longer, and they shoot down on you." % roundi((crossing(a, b) - 1.0) * 100)
	if up < -0.15:
		return "Downhill. The crossing takes %d%% less time, and your men shoot down on them." % roundi((1.0 - crossing(a, b)) * 100)
	return ""
