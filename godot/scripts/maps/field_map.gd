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
