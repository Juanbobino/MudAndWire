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


## The original's typefaces (10-typography.css): Old Standard TT for body text,
## Special Elite for headings, Cutive Mono for labels and figures. Arrows and
## the status bullet are not in them; a small subset of DejaVu Sans backs up
## every font, since a browser has no system fonts to borrow from.
const SYMBOLS_FONT := "res://assets/fonts/DejaVuSans-Symbols.ttf"
const BODY_FONT := "res://assets/fonts/OldStandardTT-Regular.ttf"
const BODY_BOLD_FONT := "res://assets/fonts/OldStandardTT-Bold.ttf"
const BODY_ITALIC_FONT := "res://assets/fonts/OldStandardTT-Italic.ttf"
const HEADING_FONT := "res://assets/fonts/SpecialElite-Regular.ttf"
const LABEL_FONT := "res://assets/fonts/CutiveMono-Regular.ttf"

static var _fonts := {}


## One of the game's fonts, with the symbol fallback attached.
static func font(path: String) -> Font:
	if not _fonts.has(path):
		var f: FontFile = load(path)
		var symbols: Font = load(SYMBOLS_FONT)
		if f != null and symbols != null and not f.fallbacks.has(symbols):
			f.fallbacks = [symbols]
		_fonts[path] = f
	return _fonts[path]


static func body() -> Font:
	return font(BODY_FONT)


static func bold() -> Font:
	return font(BODY_BOLD_FONT)


static func italic() -> Font:
	return font(BODY_ITALIC_FONT)


static func heading_font() -> Font:
	return font(HEADING_FONT)


static func label_font() -> Font:
	return font(LABEL_FONT)


## Makes the body font the default everywhere, including 3D labels.
static func add_symbol_fallback() -> void:
	ThemeDB.fallback_font = body()


## Every font the interface uses, for the glyph check.
static func all_fonts() -> Array:
	return [body(), bold(), italic(), heading_font(), label_font()]


## The original's colours (styles/*.css), by where they are used.
const SETUP_BOX := Color("#24271e")
const SETUP_BORDER := Color("#77734f")
const FIELDSET := Color("#777052")
const LEGEND := Color("#d5c58f")
const OPTION := Color("#34382a")
const OPTION_BORDER := Color("#66694e")
const OPTION_ON := Color("#51543b")
const GOLD := Color("#d6bd7c")
const PRIMARY := Color("#48543a")
const PRIMARY_BORDER := Color("#819264")
const SOFT := Color("#d1cbb8")
const LIVE := Color("#b7c49a")
const CHIP := Color(23 / 255.0, 25 / 255.0, 20 / 255.0, 0.85)
const CHIP_BORDER := Color("#555443")
const CHIP_TEXT := Color("#eee5cf")
const ORDERS := Color(37 / 255.0, 40 / 255.0, 31 / 255.0, 0.95)
const ORDERS_BORDER := Color("#9a9063")
const ORDERS_TEXT := Color("#ede5cf")
const ORDERS_DETAIL := Color("#c8c4ae")
const ORDER := Color("#404933")
const ORDER_BORDER := Color("#787f58")
const ORDER_TEXT := Color("#f1ead7")
const NOTE := Color("#20231c")
const NOTE_RULE := Color("#aa9568")
## Paper: the journal, dispatches and orders of the week.
const PAPER := Color("#e5d6b3")
const PAPER_BORDER := Color("#ad9468")
const PAPER_INK := Color("#3b2e20")
const PAPER_MUTED := Color("#55432c")
const PAPER_RULE := Color("#715333")
const PAPER_BUTTON := Color("#473723")
const PAPER_BUTTON_TEXT := Color("#f1dfb3")
const PAPER_BUTTON_BORDER := Color("#927247")
const PAPER_SECTION := Color(218 / 255.0, 198 / 255.0, 151 / 255.0, 0.667)
const PAPER_SECTION_BORDER := Color("#856c4c")
const PAPER_CARD := Color("#eee0b8")
const PAPER_CARD_BORDER := Color("#987c55")


## A box with separate horizontal and vertical padding, as in the CSS.
static func box(fill: Color, border: Color, radius := 4, pad_x := 10.0, pad_y := 10.0, width := 1) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(radius)
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = pad_y
	b.content_margin_bottom = pad_y
	return b


static func _states(button: Button, normal: StyleBoxFlat, hover: StyleBoxFlat, text: Color, size: int, f: Font = null) -> void:
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("hover_pressed", hover)
	var off := normal.duplicate()
	off.bg_color.a *= 0.45
	off.border_color.a *= 0.45
	button.add_theme_stylebox_override("disabled", off)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, text)
	var faded := text
	faded.a = 0.4
	button.add_theme_color_override("font_disabled_color", faded)
	button.add_theme_font_size_override("font_size", size)
	if f != null:
		button.add_theme_font_override("font", f)


## Styles a button like one of the original's:
## "primary" (Begin battle), "small" (Pause in the header), "order" (the orders
## panel), "order_on" (an open order tab), "close" (Esc), "paper" (on paper).
static func style(button: Button, kind: String) -> Button:
	match kind:
		"primary":
			_states(button, box(PRIMARY, PRIMARY_BORDER, 4, 16, 10), box(PRIMARY.lightened(0.12), PRIMARY_BORDER, 4, 16, 10), TEXT, 14)
		"small":
			var c := Color(52 / 255.0, 56 / 255.0, 42 / 255.0, 0.8)
			_states(button, box(c, Color("#747455"), 4, 8, 3), box(c.lightened(0.15), Color("#747455"), 4, 8, 3), TEXT, 11)
		"order":
			_states(button, box(ORDER, ORDER_BORDER, 3, 12, 8), box(ORDER.lightened(0.12), ORDER_BORDER, 3, 12, 8), ORDER_TEXT, 12)
		"order_on":
			_states(button, box(ORDER.lightened(0.18), GOLD, 3, 12, 8), box(ORDER.lightened(0.24), GOLD, 3, 12, 8), ORDER_TEXT, 12)
		"close":
			_states(button, box(Color("#34372b"), ORDER_BORDER, 3, 7, 3), box(Color("#45493a"), ORDER_BORDER, 3, 7, 3), Color.WHITE, 10)
		"paper":
			_states(button, box(PAPER_BUTTON, PAPER_BUTTON_BORDER, 0, 22, 11, 2), box(PAPER_BUTTON.lightened(0.12), PAPER_BUTTON_BORDER, 0, 22, 11, 2), PAPER_BUTTON_TEXT, 14, heading_font())
		"paper_small":
			_states(button, box(PAPER_BUTTON, PAPER_BUTTON_BORDER, 0, 9, 5), box(PAPER_BUTTON.lightened(0.12), PAPER_BUTTON_BORDER, 0, 9, 5), PAPER_BUTTON_TEXT, 11, label_font())
	return button


static func make_button(text: String, kind: String, action: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	style(b, kind)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## A wrapped label in a given font, size and colour.
static func text_label(text: String, size: int, colour: Color, f: Font = null, wrap := true) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	if f != null:
		label.add_theme_font_override("font", f)
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## A rich-text line with the game's fonts ([b] and [i] work).
static func rich(bbcode: String, size: int, colour: Color, base: Font = null) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_override("normal_font", base if base != null else body())
	r.add_theme_font_override("bold_font", bold() if base == null else base)
	r.add_theme_font_override("italics_font", italic() if base == null else base)
	for key in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		r.add_theme_font_size_override(key, size)
	r.add_theme_color_override("default_color", colour)
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	return r


## The aged paper of the journal and dispatches.
static func paper_box(pad := 36.0) -> StyleBoxFlat:
	var b := box(PAPER, PAPER_BORDER, 2, pad, pad)
	b.border_color = PAPER_BORDER
	b.shadow_color = Color(0, 0, 0, 0.45)
	b.shadow_size = 18
	return b


static func build() -> Theme:
	add_symbol_fallback()
	var theme := Theme.new()
	theme.default_font = body()
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", box(ORDERS, ORDERS_BORDER, 5, 14, 12))
	theme.set_stylebox("normal", "Button", box(ORDER, ORDER_BORDER, 3, 12, 8))
	theme.set_stylebox("hover", "Button", box(ORDER.lightened(0.12), ORDER_BORDER, 3, 12, 8))
	theme.set_stylebox("pressed", "Button", box(ORDER.lightened(0.18), GOLD, 3, 12, 8))
	theme.set_stylebox("hover_pressed", "Button", box(ORDER.lightened(0.24), GOLD, 3, 12, 8))
	theme.set_stylebox("disabled", "Button", box(Color(ORDER, 0.45), Color(ORDER_BORDER, 0.45), 3, 12, 8))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_font_size("font_size", "Button", 12)
	theme.set_color("font_color", "Button", ORDER_TEXT)
	theme.set_color("font_hover_color", "Button", ORDER_TEXT)
	theme.set_color("font_pressed_color", "Button", ORDER_TEXT)
	theme.set_color("font_hover_pressed_color", "Button", ORDER_TEXT)
	theme.set_color("font_disabled_color", "Button", Color(ORDER_TEXT, 0.4))
	theme.set_stylebox("panel", "TooltipPanel", box(Color("#20231c"), ORDERS_BORDER, 3, 8, 5))
	theme.set_color("font_color", "TooltipLabel", ORDERS_TEXT)
	theme.set_font_size("font_size", "TooltipLabel", 12)
	return theme


static func heading(text: String, size := 13) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_override("font", heading_font())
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
