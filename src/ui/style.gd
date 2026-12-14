class_name Style
extends RefCounted
## The look of the game, "ink and lamps": night paper, brush strokes and the
## warm gold of the lamps as the only strong colour. Every screen takes its
## colours, fonts and theme from here.

const NIGHT := Color("0c0e13")
const NIGHT_HIGH := Color("171a23")
const PAPER := Color("1b1e27")
const INK := Color("ebe4d2")
const INK_DIM := Color("9b9483")
const INK_FAINT := Color("5a5850")
const GOLD := Color("e9b24c")
const GOLD_DEEP := Color("a8692a")
const EMBER := Color("dc6a48")
const JADE := Color("86cfae")
## The pale gold of an old flame, of the pulse of qi, and of a muddy root.
const OLD_FLAME := Color("ffe9b8")
const PULSE := Color("fff1cf")
const DULL_GOLD := Color("c9b48a")

## The valley's wood and paper (chosen 14 December 2026 for the map's
## buttons and cards, livelier than the night and gold): warm wood, its
## light edge, cream letters on wood, and dark wood letters on light paper.
const WOOD := Color("7e4f2c")
const WOOD_DARK := Color("3e2413")
const WOOD_EDGE := Color("f4d69c")
const WOOD_GLOW := Color("ffe9b8")
const CREAM := Color("fff4de")
const CREAM_GOLD := Color("ffe39a")
const PAPER_LIGHT := Color("f6ecd6")
const INK_WOOD := Color("3e2413")
const INK_WOOD_DIM := Color("7a5a40")
const LACQUER := Color("9c3a1f")

const SIZE_TITLE := 46
const SIZE_HEADING := 34
const SIZE_BODY := 24
const SIZE_SMALL := 20
const SIZE_TINY := 16
## The name of the game, the big buttons that start or carry it on, and
## large text (the story, the breakthrough).
const SIZE_GAME_NAME := 64
const SIZE_MAIN_BUTTON := 30
const SIZE_LARGE := 28

const FONT_REGULAR := "res://assets/fonts/NotoSerif-Regular.ttf"
const FONT_BOLD := "res://assets/fonts/NotoSerif-Bold.ttf"
const FONT_ITALIC := "res://assets/fonts/NotoSerif-Italic.ttf"
## The letters of the name of the game and of the title menu.
const FONT_DISPLAY := "res://assets/fonts/CinzelDecorative-Bold.ttf"

static var _theme: Theme
static var _glow: GradientTexture2D


static func regular() -> Font:
	return load(FONT_REGULAR)


static func bold() -> Font:
	return load(FONT_BOLD)


static func italic() -> Font:
	return load(FONT_ITALIC)


static func display() -> Font:
	return load(FONT_DISPLAY)


## The theme shared by every screen. Built once.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = regular()
	_theme.default_font_size = SIZE_BODY
	_theme.set_color("font_color", "Label", INK)

	_theme.set_stylebox("normal", "Button", _box(Color(GOLD, 0.06), Color(GOLD, 0.55)))
	_theme.set_stylebox("hover", "Button", _box(Color(GOLD, 0.14), GOLD))
	_theme.set_stylebox("pressed", "Button", _box(Color(GOLD, 0.26), GOLD))
	_theme.set_stylebox("disabled", "Button", _box(Color(INK, 0.03), Color(INK_FAINT, 0.6)))
	_theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	_theme.set_color("font_color", "Button", INK)
	_theme.set_color("font_hover_color", "Button", GOLD)
	_theme.set_color("font_pressed_color", "Button", GOLD)
	_theme.set_color("font_disabled_color", "Button", INK_FAINT)

	var line := StyleBoxFlat.new()
	line.bg_color = Color(INK, 0.04)
	line.border_color = Color(GOLD, 0.6)
	line.border_width_bottom = 2
	line.content_margin_left = 12
	line.content_margin_right = 12
	_theme.set_stylebox("normal", "LineEdit", line)
	_theme.set_stylebox("focus", "LineEdit", line)
	_theme.set_color("font_color", "LineEdit", INK)
	_theme.set_color("caret_color", "LineEdit", GOLD)
	_theme.set_color("selection_color", "LineEdit", Color(GOLD, 0.35))

	var track := StyleBoxFlat.new()
	track.bg_color = Color(INK, 0.09)
	track.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(3)
	_theme.set_stylebox("background", "ProgressBar", track)
	_theme.set_stylebox("fill", "ProgressBar", fill)
	return _theme


## A box with a hairline border, used by buttons and panels.
static func _box(background: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box


## The sheet of dark paper a panel is written on.
static func sheet() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER
	box.border_color = Color(GOLD, 0.45)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 24
	return box


## Light paper in a frame of wood: the valley's cards.
static func wood_sheet() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER_LIGHT
	box.border_color = WOOD
	box.set_border_width_all(6)
	box.set_corner_radius_all(14)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 18
	box.shadow_offset = Vector2(0, 4)
	return box


## A button of wood with cream letters; dimmed, it is the colour of the
## paper with faint letters.
static func wood_button(button: Button, font_size: int) -> void:
	var states := {"normal": WOOD, "hover": WOOD.lightened(0.12), "pressed": WOOD.darkened(0.15),
		"focus": WOOD, "disabled": Color(WOOD, 0.25)}
	for state: String in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[state]
		box.border_color = WOOD_EDGE if state != "disabled" else Color(WOOD, 0.35)
		box.set_border_width_all(2)
		box.set_corner_radius_all(26)
		box.content_margin_left = 22
		box.content_margin_right = 22
		box.content_margin_top = 10
		box.content_margin_bottom = 10
		if state == "focus":
			box.draw_center = false
		button.add_theme_stylebox_override(state, box)
	button.add_theme_font_override("font", display())
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, CREAM)
	button.add_theme_color_override("font_disabled_color", Color(CREAM, 0.5))


## A button made only of words in the letters of the title, centred. With
## [param outline] the letters get a dark edge, to read over a picture.
static func word_button(text: String, font_size: int, color: Color, outline: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	make_plain(button)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_override("font", display())
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, color)
	if outline:
		button.add_theme_color_override("font_outline_color", Color(NIGHT, 0.85))
		button.add_theme_constant_override("outline_size", 8)
	return button


## A button that reads as text, with no box around it.
static func make_plain(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", INK_DIM)


## Soft light around a point, fading smoothly to nothing at [param radius].
static func draw_glow(canvas: CanvasItem, centre: Vector2, radius: float, color: Color, strength: float = 1.0) -> void:
	var area := Rect2(centre - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	canvas.draw_texture_rect(_glow_texture(), area, false, Color(color, clampf(0.32 * strength, 0.0, 1.0)))


static func _glow_texture() -> GradientTexture2D:
	if _glow != null:
		return _glow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = fade
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 128
	_glow.height = 128
	return _glow


## A lamp: a bowl on a stem, and its flame when [param burning] is above 0.
static func draw_lamp(canvas: CanvasItem, base: Vector2, scale_by: float, burning: float, color: Color, lean: float, seconds: float, ink: float) -> void:
	var unit := 26.0 * scale_by
	var line := Color(INK, 0.5 * ink)
	canvas.draw_line(base, base + Vector2(0, -unit * 1.2), line, 2.0, true)
	canvas.draw_line(base + Vector2(-unit * 0.6, 0), base + Vector2(unit * 0.6, 0), line, 2.0, true)
	canvas.draw_arc(base + Vector2(0, -unit * 1.2), unit * 0.7, 0.0, PI, 24, line, 2.0, true)
	if burning <= 0.0:
		return
	var flicker := 1.0 + 0.06 * sin(seconds * 5.3) + 0.04 * sin(seconds * 8.9)
	var root := base + Vector2(0, -unit * 1.25)
	var height := unit * 1.5 * flicker * burning
	var tip := root + Vector2(lean * height + sin(seconds * 3.1) * unit * 0.05, -height)
	draw_glow(canvas, root.lerp(tip, 0.45), unit * 3.4, color, 1.5 * burning)
	var flame := PackedVector2Array()
	for step in range(21):
		var along := step / 20.0
		var width := unit * 0.34 * sin(along * PI) * (1.0 - along * 0.35) * burning
		flame.append(root.lerp(tip, along) + Vector2(-width, 0))
	for step in range(20, -1, -1):
		var along := step / 20.0
		var width := unit * 0.34 * sin(along * PI) * (1.0 - along * 0.35) * burning
		flame.append(root.lerp(tip, along) + Vector2(width, 0))
	canvas.draw_colored_polygon(flame, Color(color, 0.9 * burning))
	canvas.draw_circle(root.lerp(tip, 0.3), unit * 0.13 * burning, Color("fff6dc", burning))
