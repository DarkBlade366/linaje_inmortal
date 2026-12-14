class_name RoundButton
extends Button
## A small round button of the valley's wood: a disc with a painted icon (or
## an arrow up, to improve) and a word or two under it. Dimmed, it can still
## be read but not pressed.

## How wide the disc is.
const DISC := 56.0
const CAPTION_SIZE := 16
## How wide the words under it may run before they wrap.
const CAPTION_WIDTH := 116.0
## How see-through it is dimmed.
const DIMMED := 0.45

## The words under the disc.
var caption := "":
	set(value):
		caption = value
		tooltip_text = value
		if _label != null:
			_label.text = value
## The painted icon on the disc (GameIcons), or "up" for an arrow up.
var picture := "":
	set(value):
		picture = value
		_show_picture()

var _label: Label
var _icon: TextureRect


func _init(icon_name := "", words := "") -> void:
	text = ""
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(CAPTION_WIDTH, DISC + CAPTION_SIZE * 2 + 14)
	WindowFrame.plain(self)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override("font", Style.display())
	_label.add_theme_font_size_override("font_size", CAPTION_SIZE)
	_label.add_theme_color_override("font_color", Style.CREAM)
	_label.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	caption = words
	picture = icon_name
	WordAnswer.attach(self)
	resized.connect(_lay_out)


## The middle of the disc.
func disc_middle() -> Vector2:
	return Vector2(size.x / 2.0, DISC / 2.0 + 2.0)


func _show_picture() -> void:
	if _icon != null:
		_icon.queue_free()
		_icon = null
	if GameIcons.has(picture):
		_icon = GameIcons.view(picture)
		add_child(_icon)
		_lay_out()
	queue_redraw()


func _lay_out() -> void:
	if _icon != null:
		var side := DISC * 0.64
		_icon.size = Vector2(side, side)
		_icon.position = disc_middle() - _icon.size / 2.0
	_label.position = Vector2(0, DISC + 6)
	_label.size = Vector2(size.x, CAPTION_SIZE * 2 + 8)
	queue_redraw()


func _draw() -> void:
	# Dimmed, the disc, its icon and its words fade together.
	var fade := Color(1, 1, 1, DIMMED if disabled else 1.0)
	_label.modulate = fade
	if _icon != null:
		_icon.modulate = fade
	var middle := disc_middle()
	NavBar.draw_disc(self, middle, DISC / 2.0, false)
	if disabled:
		draw_circle(middle, DISC / 2.0 + 1.0, Color(Style.WOOD_DARK, 1.0 - DIMMED))
	if picture == "up":
		# An arrow up: what improving does.
		var a := DISC * 0.2
		var stroke := 4.0
		var ink := Color(Style.WOOD_EDGE, fade.a)
		draw_line(middle + Vector2(0, a), middle + Vector2(0, -a), ink, stroke, true)
		draw_polyline(PackedVector2Array([middle + Vector2(-a * 0.8, -a * 0.1), middle + Vector2(0, -a - 1.0),
			middle + Vector2(a * 0.8, -a * 0.1)]), ink, stroke, true)
