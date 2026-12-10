class_name MenuFrame
extends RefCounted
## What the screens around the title share: the painted picture behind them,
## darkened; "‹ Volver" at the top left; the title between two gold lines;
## and the dark cards with a gold edge that hold what can be chosen.

const SHADE := 0.78
const CARD_COLOUR := Color("10161a")
const FIELD_COLOUR := Color("05080a")
const SIZE_HEADING := 44
const SIZE_BACK := 24


## Puts the moving picture, darkened, behind everything in [param screen].
static func backdrop(screen: Control) -> TitleScenery:
	var scenery := TitleScenery.new()
	screen.add_child(scenery)
	screen.move_child(scenery, 0)
	var shade := ColorRect.new()
	shade.color = Color(Style.NIGHT, SHADE)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(shade)
	screen.move_child(shade, 1)
	return scenery


## The page every screen writes on: margins and a column.
static func page(screen: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 48)
	screen.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	return column


## "‹ Volver", at the top left.
static func back_button(column: VBoxContainer) -> Button:
	var button := Style.word_button("‹  Volver", SIZE_BACK, Style.DULL_GOLD, true)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_constant_override("outline_size", 6)
	column.add_child(button)
	WordAnswer.attach(button)
	return button


## The title between two gold lines that fade, each ending in a diamond.
static func heading(column: VBoxContainer, text: String) -> Label:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	top.add_child(ornament(false))
	var title := Label.new()
	title.text = text
	title.add_theme_font_override("font", Style.display())
	title.add_theme_font_size_override("font_size", SIZE_HEADING)
	title.add_theme_color_override("font_color", Style.GOLD)
	title.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.9))
	title.add_theme_constant_override("outline_size", 8)
	top.add_child(title)
	top.add_child(ornament(true))
	return title


static func ornament(leftward: bool) -> Control:
	var line := Control.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void:
		var y := line.size.y / 2.0
		var steps := 24
		for i in steps:
			var along := float(i) / steps
			var fade := 1.0 - along if leftward else along
			line.draw_line(Vector2(line.size.x * along, y), Vector2(line.size.x * (along + 1.0 / steps), y), Color(Style.GOLD_DEEP, fade), 1.5)
		var tip := Vector2(4, y) if leftward else Vector2(line.size.x - 4, y)
		line.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -5), tip + Vector2(5, 0), tip + Vector2(0, 5), tip + Vector2(-5, 0)]), Style.GOLD))
	return line


## The box of a card. A highlighted one (the last game played) has a gold
## edge that glows.
static func card_box(highlighted: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(CARD_COLOUR, 0.92)
	box.border_color = Style.GOLD if highlighted else Color(Style.GOLD_DEEP, 0.7)
	box.set_border_width_all(2 if highlighted else 1)
	box.set_corner_radius_all(14)
	box.shadow_color = Color(Style.GOLD, 0.25) if highlighted else Color(0, 0, 0, 0.5)
	box.shadow_size = 18 if highlighted else 12
	box.content_margin_left = 18
	box.content_margin_right = 22
	box.content_margin_top = 18
	box.content_margin_bottom = 18
	return box


## A line of text with a dark edge, to read over the picture.
static func text(parent: Control, words: String, font_size: int, colour: Color, font: Font = null, centred := false) -> Label:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	if font != null:
		label.add_theme_font_override("font", font)
	if centred:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.9))
	label.add_theme_constant_override("outline_size", 6)
	parent.add_child(label)
	return label


## A button made of words that answers touches.
static func word(parent: Control, words: String, font_size: int, colour: Color) -> Button:
	var button := Style.word_button(words, font_size, colour, true)
	button.add_theme_constant_override("outline_size", 6)
	parent.add_child(button)
	WordAnswer.attach(button)
	return button


## A lamp drawn by code, lit as far as [member burning] says (0 is out).
class Lamp extends Control:
	var burning := 1.0:
		set(value):
			burning = value
			queue_redraw()
	var size_by := 1.0
	var seconds := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if burning > 0.0:
			seconds += delta
			queue_redraw()

	func _draw() -> void:
		var base := Vector2(size.x / 2.0, size.y * 0.86)
		if burning > 0.0:
			Style.draw_glow(self, base + Vector2(0, -34.0 * size_by), 46.0 * size_by * (0.6 + 0.4 * burning), Style.GOLD, 0.45 * burning)
		Style.draw_lamp(self, base, size_by, burning, Style.GOLD, 0.0, seconds, 1.0)
