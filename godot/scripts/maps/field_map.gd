class_name FieldMap
extends Resource
## One battlefield: where its trenches run and what its ground is like. Each
## map is a file of its own in res://maps, listed in Config.MAPS; Config.use_map
## puts one in play. Nothing about a single map belongs anywhere else.
##
## In map units: x runs from our supply line to the enemy's, y down the
## trenches (0 to 520). Every map has six fire trenches, three a side, and the
## camp behind ours; the camp's ways out begin at x 65, so the first trench
## stays there. The connections meet the lines about rows 80 and 470.

@export var id := ""
@export var label := ""
## What the player is told of it before he begins.
@export_multiline var detail := ""

@export_group("Trenches")
## Centre x of each trench, our supply line first.
@export var lines: Array[float] = []
## Centre-lines of the fire trenches, as SVG path data.
@export var trench_paths: Array[String] = []
## The communication trenches joining the lines: ours and theirs by turns.
@export var connection_paths: Array[String] = []

## How far our front line (x) and theirs (y) bend, one way in the upper half of
## the sector and the other way in the lower, so that no man's land is wide in
## one place and narrow in another. The wire bends with them. On a map with
## hills each line must still lie on its level shelf.
@export var bend := Vector2.ZERO

@export_group("Ground")
## Old shell holes: in no man's land, between our lines, between theirs.
@export var holes_field := 34
@export var holes_ours := 7
@export var holes_theirs := 7
## Trees and stumps left of the wood in no man's land.
@export var trees := 17
## Ruined houses: x, y and kind (Ruins.NAMES). Those between the lines matter
## in the fighting (Ruins): keep them clear of the wire and of the rows where
## the ways to a captured line are dug and raids cross (Raids.LINK_ROWS, 156 to
## 367), and 62 apart down the map. Those above and below the
## sector are there to be looked at.
@export var houses: Array[Vector3] = []
## The houses have cellars: a man shelled in one is half as likely to be hit.
@export var cellars := false
## Where streets and squares are paved: the middle of each patch of cobbles.
@export var cobbles: Array[Vector2] = []
## Standing wheat: it hides men a little, and stops no bullet (Landscape).
@export var wheat: Array[Rect2] = []
## Woods, thick with broken and whole trees and with boulders.
@export var woods: Array[Rect2] = []
## What is left of smaller houses: a corner, a length of wall, a chimney. Low,
## and cover like a boulder (Landscape). Keep them off trenches and ways.
@export var remains: Array[Vector2] = []
## How white the earth is where it is dug or lies bare, 0 to 1.
@export var chalk := 0.0

@export_group("Heights")
## How high the land lies from our rear to theirs: points of (x, height), left
## to right, the land rising or falling steadily from one to the next and level at
## each. A trench needs a level shelf about 70 wide, so two points of the same
## height round it. None at all: level ground. The camp must lie at 0;
## the land beyond may fall below it.
@export var heights: Array[Vector2] = []
## How deep the folds are that run down the slope between the front lines, up and
## down from its steady rise. Seen from the side an even slope looks flat; its
## folds turn to the light and away from it, and show it. Trenches stay level.
@export var folds := 0.0


## How far trench t has bent from its straight course at row y. Nothing where
## the connections meet it.
func bent(t: int, y: float) -> float:
	var far := bend.x if t == 2 else (bend.y if t == 3 else 0.0)
	return far * sin(TAU * (clampf(y, 80.0, 470.0) - 80.0) / 390.0)


## The trenches as they run, bent; and the connections, each of which ends in
## the front line.
func trenches() -> Array[String]:
	var out: Array[String] = []
	for t in trench_paths.size():
		out.append(_bent_path(trench_paths[t], t, 0))
	return out


func connections() -> Array[String]:
	var out: Array[String] = []
	for i in connection_paths.size():
		out.append(_bent_path(connection_paths[i], 2 if i % 2 == 0 else 3, points(connection_paths[i]).size() - 2))
	return out


## The points of an SVG path of straight lines, "M x y L x y x y ...".
static func points(d: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	var regex := RegEx.new()
	regex.compile("(-?[\\d.]+) (-?[\\d.]+)")
	for m in regex.search_all(d):
		out.append(Vector2(float(m.get_string(1)), float(m.get_string(2))))
	return out


func _bent_path(path: String, t: int, from: int) -> String:
	if bend == Vector2.ZERO:
		return path
	var out := PackedStringArray()
	var pts := points(path)
	for i in pts.size():
		out.append("%.2f %.2f" % [pts[i].x + (bent(t, pts[i].y) if i >= from else 0.0), pts[i].y])
	return "M" + out[0] + "L" + " ".join(out.slice(1))


func hilly() -> bool:
	return not heights.is_empty()


## How high the land lies at p, shell holes and trenches aside. The rules and
## the drawing both ask this and nothing else.
func height_at(p: Vector2) -> float:
	if heights.is_empty():
		return 0.0
	return _rise(p.x) + _fold(p)


func _fold(p: Vector2) -> float:
	if folds == 0.0:
		return 0.0
	var open := smoothstep(lines[2] + 42.0, lines[2] + 170.0, p.x) * (1.0 - smoothstep(lines[3] - 170.0, lines[3] - 42.0, p.x))
	var y := p.y + 0.22 * p.x
	return folds * open * (0.62 * sin(y * 0.037 + 0.6) + 0.38 * sin(y * 0.0613 + 2.4 + p.x * 0.006))


func _rise(x: float) -> float:
	if x <= heights[0].x:
		return heights[0].y
	for i in range(1, heights.size()):
		if x < heights[i].x:
			return lerpf(heights[i - 1].y, heights[i].y, _steady(inverse_lerp(heights[i - 1].x, heights[i].x, x)))
	return heights[-1].y


## A steady slope from 0 to 1, rounded off at its foot and its top.
static func _steady(t: float) -> float:
	const ROUND := 0.15
	var u := minf(t, 1.0 - t)
	var v := (u * u / (2.0 * ROUND) if u < ROUND else u - ROUND / 2.0) / (1.0 - ROUND)
	return v if t < 0.5 else 1.0 - v


## The highest it lies anywhere, and the lowest.
func top() -> float:
	return heights.reduce(func(most, p): return maxf(most, p.y), 0.0)


func bottom() -> float:
	return heights.reduce(func(least, p): return minf(least, p.y), 0.0)
