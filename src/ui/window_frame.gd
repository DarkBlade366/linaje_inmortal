class_name WindowFrame
extends RefCounted
## What the windows over the whole screen share (the settings, erasing a
## game): a dark ink box with a thin gold edge, a Cinzel title between two gold
## lines, and a gold cross in a circle to close.

const WINDOW_COLOUR := Color("10161a")
const TITLE_SIZE := 40
const CROSS_SIZE := 56.0


static func box() -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.bg_color = WINDOW_COLOUR
	frame.border_color = Style.GOLD_DEEP
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(14)
	frame.shadow_color = Color(0, 0, 0, 0.6)
	frame.shadow_size = 24
	frame.content_margin_left = 40
	frame.content_margin_right = 40
	frame.content_margin_top = 28
	frame.content_margin_bottom = 30
	return frame


## A button with nothing around it in any state: no box, no focus ring.
static func plain(button: Button) -> void:
	Style.make_plain(button)
	for state: String in ["hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())


## The title between two gold lines, balanced by the cross on its right.
## Returns {"title": Label, "cross": Button}.
static func header(column: VBoxContainer, words: String) -> Dictionary:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(CROSS_SIZE, CROSS_SIZE)
	top.add_child(balance)
	top.add_child(MenuFrame.ornament(false))
	var title := Label.new()
	title.text = words
	title.add_theme_font_override("font", Style.display())
	title.add_theme_font_size_override("font_size", TITLE_SIZE)
	title.add_theme_color_override("font_color", Style.GOLD)
	title.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	top.add_child(title)
	top.add_child(MenuFrame.ornament(true))
	var cross := Button.new()
	cross.custom_minimum_size = Vector2(CROSS_SIZE, CROSS_SIZE)
	cross.focus_mode = Control.FOCUS_ALL
	cross.tooltip_text = "Cerrar"
	plain(cross)
	cross.draw.connect(func() -> void: draw_cross(cross))
	cross.mouse_entered.connect(cross.queue_redraw)
	cross.mouse_exited.connect(cross.queue_redraw)
	top.add_child(cross)
	return {"title": title, "cross": cross}


static func draw_cross(cross: Button) -> void:
	var c := cross.size / 2.0
	var bright := cross.is_hovered() or cross.has_focus()
	cross.draw_circle(c, 24.0, Color(Style.NIGHT, 0.6))
	cross.draw_arc(c, 24.0, 0, TAU, 40, Style.GOLD if bright else Color(Style.GOLD_DEEP, 0.8), 1.5, true)
	cross.draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), Style.GOLD, 3.0, true)
	cross.draw_line(c + Vector2(9, -9), c + Vector2(-9, 9), Style.GOLD, 3.0, true)


## Whether an event on the shade around a window is a touch that closes it:
## pressing the left button or a finger.
static func touches_outside(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		return click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false
