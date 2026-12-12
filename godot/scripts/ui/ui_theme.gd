class_name UiTheme
extends RefCounted
## Shared look for the interface, taken from the original's colours.

const BG := Color("#171914")
const PANEL := Color("#22251d")
const PANEL_BORDER := Color("#434638")
const BUTTON := Color("#34382a")
const BUTTON_HOVER := Color("#484d37")
const BUTTON_BORDER := Color("#596047")
const BUTTON_PRESSED := Color("#3d513a")
const TEXT := Color("#e9e1ce")
const MUTED := Color("#b8b7a5")
const ACCENT := Color("#e0c77d")
const HEADING := Color("#d5c58f")


static func _box(fill: Color, border: Color, radius := 4, pad := 10) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad
	box.content_margin_right = pad
	box.content_margin_top = pad * 0.6
	box.content_margin_bottom = pad * 0.6
	return box


## Arrows and the status bullet are missing from Godot's default font. The
## desktop borrows them from system fonts; a browser has none, so a small
## subset of DejaVu Sans (assets/fonts) backs up every font in the game.
const SYMBOLS_FONT := "res://assets/fonts/DejaVuSans-Symbols.ttf"


static func add_symbol_fallback() -> void:
	var base: Font = ThemeDB.fallback_font
	var symbols: Font = load(SYMBOLS_FONT)
	if base != null and symbols != null and not base.fallbacks.has(symbols):
		var fallbacks := base.fallbacks.duplicate()
		fallbacks.append(symbols)
		base.fallbacks = fallbacks


static func build() -> Theme:
	add_symbol_fallback()
	var theme := Theme.new()
	theme.default_font_size = 15
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", _box(PANEL, PANEL_BORDER, 6, 14))
	theme.set_stylebox("normal", "Button", _box(BUTTON, BUTTON_BORDER))
	theme.set_stylebox("hover", "Button", _box(BUTTON_HOVER, BUTTON_BORDER))
	theme.set_stylebox("pressed", "Button", _box(BUTTON_PRESSED, ACCENT))
	theme.set_stylebox("disabled", "Button", _box(BUTTON.darkened(0.3), BUTTON_BORDER.darkened(0.3)))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ACCENT))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", TEXT)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_disabled_color", "Button", MUTED.darkened(0.4))
	return theme


static func heading(text: String, size := 13) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_color_override("font_color", HEADING)
	label.add_theme_font_size_override("font_size", size)
	return label


static func muted(text: String, size := 13) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MUTED)
	label.add_theme_font_size_override("font_size", size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
