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
## "go" (Begin battle), "primary", "small" (Pause in the header), "order" (the orders
## panel), "order_on" (an open order tab), "close" (Esc), "paper" (on paper).
static func style(button: Button, kind: String) -> Button:
	match kind:
		"primary":
			_states(button, box(PRIMARY, PRIMARY_BORDER, 4, 16, 10), box(PRIMARY.lightened(0.12), PRIMARY_BORDER, 4, 16, 10), TEXT, 14)
		"go":
			# The one thing to press on a page.
			_states(button, box(Color("#6b6136"), GOLD, 4, 18, 10), box(Color("#7b7040"), GOLD, 4, 18, 10), Color("#fbf3da"), 14, bold())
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
		"paper_line":
			_states(button, box(Color(0, 0, 0, 0), PAPER_BORDER, 0, 22, 9), box(Color("#cdb98a"), PAPER_RULE, 0, 22, 9), PAPER_INK, 14, heading_font())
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
## Lays out a panel at once. Containers arrange themselves only at the end of
## the frame, and a wrapped label not yet given its width asks for a line to
## every letter: a panel just rebuilt would be drawn far too tall for a frame,
## as if a window flashed open. Each pass hands widths down and heights back.
static func settle(panel: Control) -> void:
	for i in 3:
		_arrange(panel)


static func _arrange(c: Control) -> void:
	if not c.visible:
		return
	if c is Container:
		c.notification(Container.NOTIFICATION_SORT_CHILDREN)
	elif c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF:
		# Counting its lines makes it wrap to the width it has now.
		c.get_line_count()
		c.update_minimum_size()
	for child in c.get_children():
		if child is Control:
			_arrange(child)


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
	_style_controls(theme)
	theme.set_stylebox("panel", "TooltipPanel", box(Color("#20231c"), ORDERS_BORDER, 3, 8, 5))
	theme.set_color("font_color", "TooltipLabel", ORDERS_TEXT)
	theme.set_font_size("font_size", "TooltipLabel", 12)
	return theme


## Sliders, tick boxes and scroll bars in the panels' own colours.
static func _style_controls(theme: Theme) -> void:
	for kind in ["HSlider", "VSlider"]:
		var groove := box(Color("#171914"), CHIP_BORDER, 3, 0, 3)
		var filled := box(GOLD.darkened(0.25), GOLD.darkened(0.25), 3, 0, 3)
		theme.set_stylebox("slider", kind, groove)
		theme.set_stylebox("grabber_area", kind, filled)
		theme.set_stylebox("grabber_area_highlight", kind, filled)
		theme.set_icon("grabber", kind, _picture(16, _knob.bind(GOLD)))
		theme.set_icon("grabber_highlight", kind, _picture(16, _knob.bind(GOLD.lightened(0.25))))
	for kind in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", kind, box(Color(0, 0, 0, 0.25), Color(0, 0, 0, 0), 4, 4, 4, 0))
		theme.set_stylebox("grabber", kind, box(Color("#6d6a50"), Color(0, 0, 0, 0), 4, 4, 4, 0))
		theme.set_stylebox("grabber_highlight", kind, box(Color("#8a8562"), Color(0, 0, 0, 0), 4, 4, 4, 0))
		theme.set_stylebox("grabber_pressed", kind, box(GOLD, Color(0, 0, 0, 0), 4, 4, 4, 0))
	theme.set_icon("unchecked", "CheckBox", _picture(16, _tick_box.bind(false)))
	theme.set_icon("checked", "CheckBox", _picture(16, _tick_box.bind(true)))
	# The tick says it is on; the row itself stays quiet.
	for state in ["normal", "pressed"]:
		theme.set_stylebox(state, "CheckBox", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 3, 4, 4))
	for state in ["hover", "hover_pressed"]:
		theme.set_stylebox(state, "CheckBox", box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 3, 4, 4))
	theme.set_font_size("font_size", "CheckBox", 14)


## A small square picture, smoothed: `paint` gives the colour at a point.
static func _picture(size: int, paint: Callable) -> ImageTexture:
	var image := Image.create(size * 4, size * 4, false, Image.FORMAT_RGBA8)
	for y in size * 4:
		for x in size * 4:
			image.set_pixel(x, y, paint.call(Vector2(x + 0.5, y + 0.5) / 4.0))
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static func _knob(p: Vector2, colour: Color) -> Color:
	var r := p.distance_to(Vector2(8, 8))
	return colour if r < 5.6 else (Color("#171914") if r < 7.2 else Color(Color("#171914"), 0.0))


static func _tick_box(p: Vector2, on: bool) -> Color:
	var edge := maxf(absf(p.x - 8.0), absf(p.y - 8.0))
	if edge > 7.0:
		return Color(GOLD, 0.0)
	if edge > 5.8:
		return GOLD if on else ORDER_BORDER
	if on:
		for part in [[Vector2(4.2, 8.2), Vector2(7.0, 11.0)], [Vector2(7.0, 11.0), Vector2(11.8, 5.0)]]:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, part[0], part[1])) < 1.0:
				return Color("#fbf3da")
	return Color("#171914")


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
