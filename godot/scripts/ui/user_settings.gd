class_name UserSettings
extends RefCounted
## Player settings kept between sessions: sound levels, background effects,
## colour accessibility and key bindings. Ports settings.js (MW_SETTINGS,
## MW_CONTROL_DEFS); stored in user://settings.cfg instead of localStorage.

## Where settings are kept (tests point it elsewhere).
static var path := "user://settings.cfg"

## MW_CONTROL_DEFS: the original's actions and keys, in its display order.
## "close" (Escape) and "multiSelect" (Shift) are shown but fixed.
const CONTROLS := {
	"journal": {"label": "Company Journal", "key": KEY_TAB},
	"calendar": {"label": "Company calendar", "key": KEY_C},
	"works": {"label": "Trench works", "key": KEY_R},
	"watch": {"label": "Run fast / normal speed", "key": KEY_T},
	"deployment": {"label": "Troop deployment", "key": KEY_D},
	"dispatches": {"label": "Campaign dispatches", "key": KEY_O},
	"raidGround": {"label": "Raid: go to ground / resume", "key": KEY_SPACE},
	"pause": {"label": "Pause / resume", "key": KEY_P},
	"flare": {"label": "Fire a Very light", "key": KEY_F},
	"recenter": {"label": "Recenter the view", "key": KEY_H},
	"cannon": {"label": "Aim the cannons", "key": KEY_G},
	"battleCamera": {"label": "Follow the battle / free view", "key": KEY_B},
	"settings": {"label": "Settings", "key": KEY_F10},
}
## Keys the original lists but does not let the player change.
const FIXED := [["Close what is open / game menu", "Escape"], ["Hold to select several soldiers", "Shift"], ["Move the view", "Drag / arrows"]]

## Accent sets for colour-blind players (the original's data-color-mode
## palettes): friendly and enemy flag cloth.
const COLOUR_MODES := {
	"off": {"label": "Off · original colours", "ally": Color("#7090a1"), "enemy": Color("#b47762")},
	"deuteranopia": {"label": "Deuteranopia", "ally": Color("#82cfff"), "enemy": Color("#ffca6a")},
	"protanopia": {"label": "Protanopia", "ally": Color("#93d7ff"), "enemy": Color("#f5ce7a")},
	"tritanopia": {"label": "Tritanopia", "ally": Color("#91dfcb"), "enemy": Color("#f5a7b9")},
}
const COLOUR_ORDER: Array[String] = ["off", "deuteranopia", "protanopia", "tritanopia"]

static var colour_mode := "off"
## Whether the camera goes to the fighting by itself (BattleCamera).
static var battle_camera := true
## Whether this player has had the first-day tour (FirstDayTour).
static var toured := false
## The first-time notes (FieldTips): whether they come at all, and those already read.
static var tips := true
static var tips_seen: Dictionary = {}
static var bindings: Dictionary = {}
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for action in CONTROLS:
		bindings[action] = CONTROLS[action].key
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key in ["ambientEnabled", "ambientVolume", "combatVolume", "interfaceVolume", "backgroundEffects", "muted"]:
		if cfg.has_section_key("sound", key):
			Sound.settings[key] = cfg.get_value("sound", key)
	battle_camera = bool(cfg.get_value("display", "battleCamera", true))
	toured = bool(cfg.get_value("tour", "firstDay", false))
	tips = bool(cfg.get_value("tips", "on", true))
	var read = cfg.get_value("tips", "seen", {})
	tips_seen = read if read is Dictionary else {}
	var mode: String = cfg.get_value("display", "colourMode", "off")
	colour_mode = mode if COLOUR_MODES.has(mode) else "off"
	for action in CONTROLS:
		var code = cfg.get_value("controls", action, CONTROLS[action].key)
		if code is int and code > 0:
			bindings[action] = code


static func save() -> void:
	var cfg := ConfigFile.new()
	for key in Sound.settings:
		cfg.set_value("sound", key, Sound.settings[key])
	cfg.set_value("display", "colourMode", colour_mode)
	cfg.set_value("display", "battleCamera", battle_camera)
	cfg.set_value("tour", "firstDay", toured)
	cfg.set_value("tips", "on", tips)
	cfg.set_value("tips", "seen", tips_seen)
	for action in bindings:
		cfg.set_value("controls", action, bindings[action])
	cfg.save(path)


## The action bound to a key, or "".
static func action_for(keycode: int) -> String:
	ensure_loaded()
	for action in bindings:
		if bindings[action] == keycode:
			return action
	return ""


static func key_label(action: String) -> String:
	ensure_loaded()
	return OS.get_keycode_string(bindings.get(action, 0))


## Ports mwSetBinding(): a key already used elsewhere is swapped with it.
static func set_binding(action: String, keycode: int) -> String:
	ensure_loaded()
	if keycode == KEY_ESCAPE:
		return "Escape always closes menus and cannot be bound."
	var other := action_for(keycode)
	if other != "" and other != action:
		bindings[other] = bindings[action]
	bindings[action] = keycode
	save()
	return "%s swapped with %s." % [CONTROLS[action].label, CONTROLS[other].label] if other != "" and other != action else ""


## Sound, colours and keys back to their defaults (resetAll).
static func reset_all() -> void:
	Sound.settings.merge(Sound.DEFAULTS, true)
	colour_mode = "off"
	battle_camera = true
	tips = true
	tips_seen = {}
	reset_keys()


static func reset_keys() -> void:
	for action in CONTROLS:
		bindings[action] = CONTROLS[action].key
	save()


static func ally_colour() -> Color:
	ensure_loaded()
	return COLOUR_MODES[colour_mode].ally


static func enemy_colour() -> Color:
	ensure_loaded()
	return COLOUR_MODES[colour_mode].enemy
