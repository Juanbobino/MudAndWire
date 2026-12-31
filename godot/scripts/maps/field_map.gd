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

@export_group("Heights")
## How high the land lies from our rear to theirs: points of (x, height), left
## to right, the land rising or falling evenly from one to the next and level at
## each. A trench needs a level shelf about 70 wide, so two points of the same
## height round it. None at all: level ground. The camp must lie at 0.
@export var heights: Array[Vector2] = []
## How far the banks in no man's land wind to left and right, down the map. A
## bank that winds shows its face, and is seen to be one; an even slope looks
## like level ground. It dies away toward the trenches, which stay on their
## shelves. No bank may rise faster than 0.79 down the map, or it hides what is behind it.
@export var wander := 0.0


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
	if x <= heights[0].x:
		return heights[0].y
	for i in range(1, heights.size()):
		if x < heights[i].x:
			return lerpf(heights[i - 1].y, heights[i].y, smoothstep(heights[i - 1].x, heights[i].x, x))
	return heights[-1].y


## The highest it lies anywhere.
func top() -> float:
	return heights.reduce(func(most, p): return maxf(most, p.y), 0.0)
