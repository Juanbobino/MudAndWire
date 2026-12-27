class_name BattleBar
extends Control
## What the screen shows while the camera follows a battle (BattleCamera):
## black bars top and bottom, and over the lower one the cannons, which are
## out of the picture then, with a button to take the view back.

signal aim_requested(kind: String)

const HEIGHT := 52.0
const GUNS := [["he", "Shell"], ["gas", "Gas"], ["smoke", "Smoke"], ["barrage", "Bombard"]]

var camera: BattleCamera
var panel: PanelContainer
var view_button: Button
var guns := {}
var _shells: Label
var _bars: Array[ColorRect] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color("#0b0c0a")
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		add_child(bar)
		_bars.append(bar)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CHIP, UiTheme.CHIP_BORDER, 6, 12, 7, 1))
	panel.visible = false
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	_shells = UiTheme.text_label("", 12, UiTheme.LIVE, null, false)
	_shells.custom_minimum_size.x = 150
	row.add_child(_shells)
	for gun in GUNS:
		var b := UiTheme.make_button(gun[1], "order", func(): aim_requested.emit(gun[0]))
		b.focus_mode = Control.FOCUS_NONE
		row.add_child(b)
		guns[gun[0]] = b
	view_button = UiTheme.make_button("", "order", func(): camera.toggle())
	view_button.focus_mode = Control.FOCUS_NONE
	view_button.custom_minimum_size.x = 150
	row.add_child(view_button)


## How far the black bars have come in, 0 to 1.
func shown() -> float:
	return camera.presence if camera != null else 0.0


## `clear`: nothing else holds the foot of the screen.
func refresh(aiming: String, clear: bool) -> void:
	if camera == null:
		return
	var k := smoothstep(0.0, 1.0, camera.presence)
	for i in 2:
		_bars[i].visible = k > 0.0
		_bars[i].size = Vector2(size.x, HEIGHT)
		_bars[i].position = Vector2(0, -HEIGHT * (1.0 - k) if i == 0 else size.y - HEIGHT * k)
	panel.visible = camera.battle() and clear
	if not panel.visible:
		return
	var gun: Dictionary = Game.G.sides[0]
	var blocker: String = Game.artillery.gun_blocker()
	_shells.text = "Cannons · %d · %s" % [int(gun.shells), "ready" if blocker == "" else
		("%ds" % ceili(gun.gunReload) if gun.gunReload > 0 else "no shells" if gun.shells < 1 else "waiting")]
	for kind in guns:
		var b: Button = guns[kind]
		b.disabled = (Game.artillery.barrage_blocker() if kind == "barrage" else blocker) != ""
		var look := "order_on" if aiming == kind else "order"
		if b.get_meta("look", "") != look:
			b.set_meta("look", look)
			UiTheme.style(b, look)
	view_button.text = "%s · %s" % [UserSettings.key_label("battleCamera"), "Free view" if camera.active else "Follow battle"]
	panel.reset_size()
	panel.position = Vector2(round((size.x - panel.size.x) / 2.0), size.y - HEIGHT - panel.size.y - 10.0)
