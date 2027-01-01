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
## Mouths of the enemy's caves. Where there are any, his front line has a dugout too.
@export var caves: Array[Vector2] = []
## How white the earth is where it is dug or lies bare, 0 to 1.
@export var chalk := 0.0

@export_group("Heights")
## How high the land lies from our rear to theirs: points of (x, height), left
## to right, the land rising or falling evenly from one to the next and level at
## each. A trench needs a level shelf about 70 wide, so two points of the same
## height round it. None at all: level ground. The camp must lie at 0;
## the land beyond may fall below it.
@export var heights: Array[Vector2] = []
## How far the banks in no man's land wind to left and right, down the map. A
## bank that winds shows its face, and is seen to be one; an even slope looks
## like level ground. It dies away toward the trenches, which stay on their
## shelves. No bank may rise faster than 0.79 down the map, or it hides what is behind it.
@export var wander := 0.0
## How far a scarp between the front lines juts out in capes, down the map. Each
## ends in a wall that faces the camera, for there its whole height is seen;
## behind it the edge draws back slowly, so that no wall turns away and hides
## the ground. The walls stand clear of the rows where ways are dug (186, 305).
@export var capes := 0.0
## The rows where the walls begin, and how deep each is. Capes close together
## jut out less.
const CAPE_ROWS: Array[float] = [-420.0, -300.0, -172.0, -72.0, 92.0, 238.0, 372.0, 464.0, 596.0, 690.0, 830.0, 960.0]
const CAPE_WALL := 22.0


func hilly() -> bool:
	return not heights.is_empty()


## How high the land lies at p, shell holes and trenches aside. The rules and
## the drawing both ask this and nothing else.
func height_at(p: Vector2) -> float:
	if heights.is_empty():
		return 0.0
	var x := p.x
	if wander > 0.0:
		var room := smoothstep(lines[2] + 35.0, lines[2] + 120.0, x) * (1.0 - smoothstep(lines[3] - 120.0, lines[3] - 35.0, x))
		x += wander * room * (0.6 * sin(p.y * 0.021 + 1.1) + 0.4 * sin(p.y * 0.047 + 4.0 + x * 0.012))
	if capes > 0.0:
		var out := smoothstep(lines[2] + 20.0, lines[2] + 65.0, x) * (1.0 - smoothstep(lines[3] - 80.0, lines[3] - 32.0, x))
		x -= capes * out * _cape(p.y + 9.0 * sin(p.x * 0.045 + p.y * 0.006))
	if x <= heights[0].x:
		return heights[0].y
	for i in range(1, heights.size()):
		if x < heights[i].x:
			return lerpf(heights[i - 1].y, heights[i].y, smoothstep(heights[i - 1].x, heights[i].x, x))
	return heights[-1].y


## How far the edge of the scarp stands to the right at row y, 0 to 1.
func _cape(y: float) -> float:
	# High ground to the left juts right, and high ground to the right left.
	var ours := heights[0].y > heights[-1].y
	for i in range(1, CAPE_ROWS.size()):
		if y < CAPE_ROWS[i]:
			var from := CAPE_ROWS[i - 1]
			var wall := smoothstep(from, from + CAPE_WALL, y)
			var back := clampf((y - from - CAPE_WALL) / (CAPE_ROWS[i] - from - CAPE_WALL), 0.0, 1.0)
			if ours:
				return lerpf(_jut(i - 1), 0.0, wall) if wall < 1.0 else _jut(i) * back
			return _jut(i) * (wall - back)
	return 0.0


## How far the cape before wall i juts out.
static func _jut(i: int) -> float:
	return minf(1.0, (CAPE_ROWS[i] - CAPE_ROWS[i - 1] - CAPE_WALL) / 108.0) * (0.82 + 0.18 * sin(i * 2.3)) if i > 0 else 0.0


## The highest it lies anywhere, and the lowest.
func top() -> float:
	return heights.reduce(func(most, p): return maxf(most, p.y), 0.0)


func bottom() -> float:
	return heights.reduce(func(least, p): return minf(least, p.y), 0.0)
