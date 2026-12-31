extends Node
## Fixed game data, ported from src/configuration.js and src/sprite-definitions.js.
##
## Map coordinates are the original game's units: x runs from the friendly supply
## line (65) to the enemy supply line (935); y runs down the trenches (0 to 520).

## The battlefields, a file each (FieldMap).
const MAPS := {
	"somme": "res://maps/somme.tres",
	"ridge": "res://maps/ridge.tres",
	"spur": "res://maps/spur.tres",
	"wood": "res://maps/wood.tres",
	"craters": "res://maps/craters.tres",
	"village": "res://maps/village.tres",
}
const FIRST_MAP := "somme"

## The battlefield in play (use_map), and what is asked of it most: the centre
## x of each trench, friendly supply line first, and the centre-lines of the
## trenches and of the connections between them.
var map: FieldMap
var XS: Array[float]
var TRENCH_PATHS: Array[String]
var CONNECTION_PATHS: Array[String]

## Trench names, indexed like XS.
const TN: Array[String] = [
	"supply line", "second line", "front line",
	"enemy front line", "enemy second line", "enemy supply line",
]

## Soldiers a trench can hold.
const CAP := 10

## Standing places down each trench.
const BILLET_ROWS: Array[float] = [118.0, 153.0, 188.0, 223.0, 258.0, 293.0, 328.0, 363.0, 398.0, 433.0]

## Roles that take a soldier out of his trench's garrison.
const OFF_MAP: Array[String] = [
	"move", "assault", "retreat", "recon", "down", "raid", "rescue", "medic",
	"hospital", "supply", "reserve", "assaultAssembly", "rotation", "gunRelief", "marksman",
]

const SURNAMES := "Ashworth,Baker,Barlow,Booth,Carter,Chadwick,Clegg,Cooper,Dawson,Dixon,Ellis,Fletcher,Foster,Gibbs,Greenwood,Hargreaves,Harper,Holt,Hughes,Jarvis,Kemp,Lawson,Marsden,Mills,Naylor,Ogden,Parkin,Pearce,Platt,Reed,Rigby,Shaw,Sutcliffe,Tate,Thorpe,Varley,Walsh,Webb,Whitaker,Yates,Bell,Croft,Dunn,Firth,Hale,Ingham,Lowe,Moss,Nash,Pike"
const INITIALS := "ABCDEFGHJLMNPRSTW"
const RANK: Array[String] = ["Pte.", "L/Cpl.", "Cpl."]
const XPN: Array[String] = ["green", "seasoned", "veteran"]

const DIFFICULTY_LEVELS := {
	"reserve": {
		"label": "Reserve", "subtitle": "Easy",
		"description": "Slower morale wear, rare small assaults and generous, reliable food wagons.",
		"startingRations": 40, "moraleLoss": 0.6, "enemyRate": 0.55, "enemyShare": 0.45,
		"enemyMin": 2, "enemyFrontTarget": 4, "rationUse": 0.85, "rationDelivery": 1.35,
		"rationDelayScale": 0.25, "rationShortfallChance": 0.0, "rationShortfallShare": 1.0,
	},
	"line": {
		"label": "Line", "subtitle": "Normal",
		"description": "The current balance of morale, assaults and supplies.",
		"startingRations": 30, "moraleLoss": 1.0, "enemyRate": 1.0, "enemyShare": 0.7,
		"enemyMin": 3, "enemyFrontTarget": 5, "rationUse": 1.0, "rationDelivery": 1.0,
		"rationDelayScale": 1.0, "rationShortfallChance": 0.0, "rationShortfallShare": 1.0,
	},
	"front": {
		"label": "Front", "subtitle": "Hard",
		"description": "Faster morale wear, more and larger assaults, two machine guns in each enemy-held trench, tighter food allocations and occasional shortfalls.",
		"startingRations": 25, "moraleLoss": 1.35, "enemyRate": 1.35, "enemyShare": 0.85,
		"enemyMin": 3, "enemyFrontTarget": 7, "rationUse": 1.1, "rationDelivery": 0.85,
		"rationDelayScale": 1.35, "rationShortfallChance": 0.15, "rationShortfallShare": 0.75,
	},
	"verdun": {
		"label": "Verdun", "subtitle": "Very hard",
		"description": "Severe attrition, frequent heavy assaults, three machine guns in each enemy-held trench and scarce food wagons that are often delayed or spoiled.",
		"startingRations": 20, "moraleLoss": 1.8, "enemyRate": 1.8, "enemyShare": 1.0,
		"enemyMin": 4, "enemyFrontTarget": 9, "rationUse": 1.25, "rationDelivery": 0.65,
		"rationDelayScale": 2.2, "rationShortfallChance": 0.35, "rationShortfallShare": 0.6,
	},
}
const DIFFICULTY_ORDER: Array[String] = ["reserve", "line", "front", "verdun"]

const GAME_MODES := {
	"classic": {
		"label": "Classic",
		"detail": "Three turns of four days in the line, with rest between them, graded by Battalion at the end. Take all enemy trenches, or break the enemy company's morale, to win outright; events are drawn from the random pool.",
	},
	"scripted": {
		"label": "Scripted Campaign",
		"detail": "The authored tour of June 1916, in three turns of four days: dated battalion orders, company conversations and changing operation periods.",
	},
	"run": {
		"label": "Three Postings",
		"detail": "One company, three different sectors of four days each. Choose where to go and what to take along; your men and their experience come with you. Lose a sector and it is over.",
	},
	"sandbox": {
		"label": "Sandbox",
		"detail": "A test ground: press F9 for a panel that sets the hour and weather, sends the enemy over, raids, shells, prisoners, night work and the campaign on command. The enemy holds unless told and the game cannot be lost.",
	},
}
const MODE_ORDER: Array[String] = ["classic", "scripted", "run", "sandbox"]

const WORKS := {
	"repair": {"name": "Repair parapet", "men": 2, "ammo": 3, "rations": 2, "dur": 60},
	"upgrade": {"name": "Upgrade trench", "men": 3, "ammo": 8, "rations": 5, "dur": 120},
	"wire": {"name": "Lay barbed wire", "men": 2, "ammo": 4, "rations": 0, "dur": 90},
	"dugout": {"name": "Dig a dugout", "men": 3, "ammo": 6, "rations": 3, "dur": 150},
	"op": {"name": "Observation post", "men": 2, "ammo": 4, "rations": 0, "dur": 120},
	"drain": {"name": "Dig drainage", "men": 3, "ammo": 3, "rations": 2, "dur": 180},
}

const RAIDS := {
	"scout": "Scout their line",
	"wire": "Cut their wire",
	"mg": "Bomb the machine gun",
}

const HOSPITAL := Vector2(-82, 425)
const OFFICERS_CAMP := Vector2(-82, 95)

## Sprite frames: region on the PNG (pixels) and placement in map units relative
## to the soldier's position. The original SVG sheets were drawn at 4x the PNG size.
const SHEET_SCALE := 4.0
const SOLDIER_SHEETS := {
	"blue": "res://assets/sprites/soldiers-friendly.png",
	"red": "res://assets/sprites/soldiers-enemy.png",
	"gunner": "res://assets/sprites/gunners.png",
	# Marching with the rifle at the slope (tools/make_march_sprites.py).
	"march": "res://assets/sprites/soldiers-march.png",
	# At ease, at cards and on the ladders (tools/make_idle_sprites.py).
	"idle": "res://assets/sprites/soldiers-idle.png",
}
## viewBox on the 4x sheet: x, y, w, h.
const FRAME_VIEWBOX := {
	"blue-stand": [145, 75, 225, 334], "blue-walk1": [566, 75, 239, 334],
	"blue-walk2": [1006, 75, 241, 334], "blue-ready": [1429, 113, 275, 296],
	"blue-prone": [41, 689, 384, 106], "blue-injured": [541, 615, 248, 185],
	"blue-stretcher": [926, 691, 334, 106], "blue-dead": [1370, 691, 363, 107],
	"red-stand": [166, 56, 196, 366], "red-walk1": [576, 56, 209, 366],
	"red-walk2": [1019, 56, 209, 366], "red-ready": [1445, 94, 228, 328],
	"red-prone": [24, 653, 399, 128], "red-injured": [526, 586, 252, 200],
	"red-stretcher": [914, 689, 381, 100], "red-dead": [1370, 702, 375, 100],
	"blue-gunner": [286, 184, 354, 621], "red-gunner": [1158, 126, 320, 676],
	"blue-march1": [0, 0, 276, 372], "blue-march2": [284, 0, 276, 372],
	"red-march1": [568, 0, 244, 400], "red-march2": [820, 0, 244, 400],
	"blue-ease": [0, 0, 328, 372], "blue-cards0": [336, 0, 292, 196], "blue-cards1": [636, 0, 292, 196], "blue-cards2": [936, 0, 292, 196], "blue-cards3": [1236, 0, 292, 196], "blue-climb0": [1536, 0, 484, 380], "blue-climb1": [2028, 0, 484, 380], "blue-climb2": [2520, 0, 484, 380], "blue-climb3": [3012, 0, 484, 380], "blue-climb4": [3504, 0, 484, 380], "blue-climb5": [3996, 0, 484, 380], "blue-climb6": [4488, 0, 484, 380], "blue-climb7": [4980, 0, 484, 380], "blue-climbgrip": [5472, 0, 484, 380], "blue-cower": [5964, 0, 484, 380], "blue-guard": [6456, 0, 380, 300], "blue-letter0": [6844, 0, 292, 196], "blue-letter1": [7144, 0, 292, 196], "blue-clean0": [7444, 0, 292, 196], "blue-clean1": [7744, 0, 292, 196], "blue-brew0": [8044, 0, 292, 196], "blue-brew1": [8344, 0, 292, 196], "blue-doze0": [8644, 0, 292, 196], "blue-doze1": [8944, 0, 292, 196], "blue-smoke0": [9244, 0, 292, 196], "blue-smoke1": [9544, 0, 292, 196], "blue-smoke2": [9844, 0, 292, 196], "red-ease": [10144, 0, 280, 400], "red-cards0": [10432, 0, 296, 212], "red-cards1": [10736, 0, 296, 212], "red-cards2": [11040, 0, 296, 212], "red-cards3": [11344, 0, 296, 212], "red-climb0": [11648, 0, 452, 408], "red-climb1": [12108, 0, 452, 408], "red-climb2": [12568, 0, 452, 408], "red-climb3": [13028, 0, 452, 408], "red-climb4": [13488, 0, 452, 408], "red-climb5": [13948, 0, 452, 408], "red-climb6": [14408, 0, 452, 408], "red-climb7": [14868, 0, 452, 408], "red-climbgrip": [15328, 0, 452, 408], "red-cower": [15788, 0, 452, 408], "red-guard": [16248, 0, 336, 332], "red-letter0": [16592, 0, 296, 212], "red-letter1": [16896, 0, 296, 212], "red-clean0": [17200, 0, 296, 212], "red-clean1": [17504, 0, 296, 212], "red-brew0": [17808, 0, 296, 212], "red-brew1": [18112, 0, 296, 212], "red-doze0": [18416, 0, 296, 212], "red-doze1": [18720, 0, 296, 212], "red-smoke0": [19024, 0, 296, 212], "red-smoke1": [19328, 0, 296, 212], "red-smoke2": [19632, 0, 296, 212],
}
## Placement box in map units: x, y, w, h (y = 17 is the feet).
const FRAME_METRICS := {
	"blue-stand": [-5.556, -17.0, 22.904, 34.0], "blue-walk1": [-7.846, -17.0, 24.329, 34.0],
	"blue-walk2": [-8.202, -17.0, 24.533, 34.0], "blue-ready": [-10.289, -13.132, 27.994, 30.132],
	"blue-prone": [-16.142, 6.21, 39.09, 10.79], "blue-injured": [-10.391, -1.832, 25.246, 18.832],
	"blue-stretcher": [-16.346, 6.21, 34.0, 10.79], "blue-dead": [-16.295, 6.108, 36.952, 10.892],
	"red-stand": [-3.119, -17.0, 18.208, 34.0], "red-walk1": [-6.231, -17.0, 19.415, 34.0],
	"red-walk2": [-6.277, -17.0, 19.415, 34.0], "red-ready": [-7.903, -13.47, 21.18, 30.47],
	"red-prone": [-16.31, 5.109, 37.066, 11.891], "red-injured": [-10.876, -1.579, 23.41, 18.579],
	"red-stretcher": [-16.032, 7.71, 35.393, 9.29], "red-dead": [-14.87, 7.71, 34.836, 9.29],
	"blue-gunner": [-8.601, -13.0, 17.101, 30.0], "red-gunner": [-5.701, -13.0, 14.201, 30.0],
	"blue-march1": [-10.493, -20.563, 28.096, 37.868], "blue-march2": [-10.849, -20.563, 28.096, 37.868],
	"red-march1": [-8.461, -19.973, 22.667, 37.158], "red-march2": [-8.785, -19.973, 22.667, 37.158],
	"blue-ease": [-14.072, -20.563, 33.389, 37.868], "blue-cards0": [-10.391, -2.646, 29.724, 19.952], "blue-cards1": [-10.391, -2.646, 29.724, 19.952], "blue-cards2": [-10.391, -2.646, 29.724, 19.952], "blue-cards3": [-10.391, -2.646, 29.724, 19.952], "blue-climb0": [-20.062, -21.072, 49.269, 38.683], "blue-climb1": [-20.062, -21.072, 49.269, 38.683], "blue-climb2": [-20.062, -21.072, 49.269, 38.683], "blue-climb3": [-20.062, -21.072, 49.269, 38.683], "blue-climb4": [-20.062, -21.072, 49.269, 38.683], "blue-climb5": [-20.062, -21.072, 49.269, 38.683], "blue-climb6": [-20.062, -21.072, 49.269, 38.683], "blue-climb7": [-20.062, -21.072, 49.269, 38.683], "blue-climbgrip": [-20.062, -21.072, 49.269, 38.683], "blue-cower": [-20.062, -21.072, 49.269, 38.683], "blue-guard": [-10.289, -13.132, 38.683, 30.539], "blue-letter0": [-10.391, -2.646, 29.724, 19.952], "blue-letter1": [-10.391, -2.646, 29.724, 19.952], "blue-clean0": [-10.391, -2.646, 29.724, 19.952], "blue-clean1": [-10.391, -2.646, 29.724, 19.952], "blue-brew0": [-10.391, -2.646, 29.724, 19.952], "blue-brew1": [-10.391, -2.646, 29.724, 19.952], "blue-doze0": [-10.391, -2.646, 29.724, 19.952], "blue-doze1": [-10.391, -2.646, 29.724, 19.952], "blue-smoke0": [-10.391, -2.646, 29.724, 19.952], "blue-smoke1": [-10.391, -2.646, 29.724, 19.952], "blue-smoke2": [-10.391, -2.646, 29.724, 19.952], "red-ease": [-10.162, -19.973, 26.011, 37.158], "red-cards0": [-10.876, -2.322, 27.497, 19.694], "red-cards1": [-10.876, -2.322, 27.497, 19.694], "red-cards2": [-10.876, -2.322, 27.497, 19.694], "red-cards3": [-10.876, -2.322, 27.497, 19.694], "red-climb0": [-17.379, -20.716, 41.989, 37.902], "red-climb1": [-17.379, -20.716, 41.989, 37.902], "red-climb2": [-17.379, -20.716, 41.989, 37.902], "red-climb3": [-17.379, -20.716, 41.989, 37.902], "red-climb4": [-17.379, -20.716, 41.989, 37.902], "red-climb5": [-17.379, -20.716, 41.989, 37.902], "red-climb6": [-17.379, -20.716, 41.989, 37.902], "red-climb7": [-17.379, -20.716, 41.989, 37.902], "red-climbgrip": [-17.379, -20.716, 41.989, 37.902], "red-cower": [-17.379, -20.716, 41.989, 37.902], "red-guard": [-7.903, -13.47, 31.213, 30.842], "red-letter0": [-10.876, -2.322, 27.497, 19.694], "red-letter1": [-10.876, -2.322, 27.497, 19.694], "red-clean0": [-10.876, -2.322, 27.497, 19.694], "red-clean1": [-10.876, -2.322, 27.497, 19.694], "red-brew0": [-10.876, -2.322, 27.497, 19.694], "red-brew1": [-10.876, -2.322, 27.497, 19.694], "red-doze0": [-10.876, -2.322, 27.497, 19.694], "red-doze1": [-10.876, -2.322, 27.497, 19.694], "red-smoke0": [-10.876, -2.322, 27.497, 19.694], "red-smoke1": [-10.876, -2.322, 27.497, 19.694], "red-smoke2": [-10.876, -2.322, 27.497, 19.694],
}
## Feet sit 17 map units below a soldier's position.
const FEET_OFFSET := 17.0

## Battlefield colours.
const ALLY_CLOTH := Color("#7090a1")
const ENEMY_CLOTH := Color("#b47762")


## Parses the "M x y L x y x y ..." polylines used by the original game.
static func parse_path(d: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	var regex := RegEx.new()
	regex.compile("(-?[\\d.]+) (-?[\\d.]+)")
	for m in regex.search_all(d):
		points.append(Vector2(float(m.get_string(1)), float(m.get_string(2))))
	return points


func _init() -> void:
	use_map(FIRST_MAP)


## Puts a battlefield in play; one it does not know is the first.
func use_map(id: String) -> void:
	map = load(MAPS.get(id, MAPS[FIRST_MAP]))
	XS = map.lines
	TRENCH_PATHS = map.trench_paths
	CONNECTION_PATHS = map.connection_paths
