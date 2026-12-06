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

const SIZE_TITLE := 46
const SIZE_HEADING := 34
const SIZE_BODY := 24
const SIZE_SMALL := 20
const SIZE_TINY := 16

const FONT_REGULAR := "res://assets/fonts/NotoSerif-Regular.ttf"
const FONT_BOLD := "res://assets/fonts/NotoSerif-Bold.ttf"
const FONT_ITALIC := "res://assets/fonts/NotoSerif-Italic.ttf"

static var _theme: Theme
static var _glow: GradientTexture2D


static func regular() -> Font:
	return load(FONT_REGULAR)


static func bold() -> Font:
	return load(FONT_BOLD)


static func italic() -> Font:
	return load(FONT_ITALIC)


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
