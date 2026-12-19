class_name NightDim
extends RefCounted
## Darkens the placed 3D works at night: ladders, sandbags, revetments,
## crates, dugouts and wire. The men and the guns are drawn by their own
## light, so after dark they stand out against duller works instead of the
## works glowing as brightly as they do. Each material registers once with
## its daytime colour; apply() tints them all by the night's dimness.

## The tint of the works in full dark: darker and colder than the men's.
const NIGHT := Color(0.5, 0.5, 0.58)

static var _materials: Array = []
static var _tint := Color.WHITE


static func register(m: StandardMaterial3D) -> StandardMaterial3D:
	m.set_meta("day_colour", m.albedo_color)
	m.albedo_color = m.albedo_color * _tint
	_materials.append(weakref(m))
	return m


## The tint for a daylight level (Game.daylight): white by day, NIGHT by night.
static func tint_for(day: float) -> Color:
	return NIGHT.lerp(Color.WHITE, smoothstep(0.15, 0.6, day))


static func apply(tint: Color) -> void:
	if tint.is_equal_approx(_tint):
		return
	_tint = tint
	var live: Array = []
	for ref in _materials:
		var m = ref.get_ref()
		if m == null:
			continue
		live.append(ref)
		m.albedo_color = (m.get_meta("day_colour") as Color) * tint
	_materials = live
