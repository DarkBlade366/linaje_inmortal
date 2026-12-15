class_name IconDisc
extends Button
## A round button of the valley's wood with a painted icon and no words, like
## the discs of the places: the way back to the valley, the groups of the
## force's side rail. It can carry a count in a small dark circle and a gold
## ring when it is the one chosen. Its name, for whoever cannot see the
## picture, is its tooltip.

## The share of the disc the icon fills, and a photo (a face) fills.
const ICON_SHARE := 0.66
const FACE_SHARE := 0.9
const COUNT_SIZE := 14

## How wide the disc is.
var diameter := 56.0:
	set(value):
		diameter = value
		custom_minimum_size = Vector2(value, value)
		_lay_out()
## The painted icon on the disc (GameIcons).
var picture := "":
	set(value):
		picture = value
		_show_picture()
## A photo in place of the painted icon (a person's own face), round
## already; null shows the icon.
var face: Texture2D:
	set(value):
		face = value
		_show_picture()
## Whether it carries the gold ring of the one chosen.
var lit := false:
	set(value):
		lit = value
		queue_redraw()
## A number on its lower right; 0 shows none.
var count := 0:
	set(value):
		count = value
		queue_redraw()

var icon_view: TextureRect


func _init(icon_name := "", words := "", side := 56.0) -> void:
	text = ""
	tooltip_text = words
	focus_mode = Control.FOCUS_ALL
	WindowFrame.plain(self)
	diameter = side
	picture = icon_name
	WordAnswer.attach(self)
	resized.connect(_lay_out)


# Placed by anchors before it joins the screen, it learns its size only
# there.
func _ready() -> void:
	_lay_out()


func _show_picture() -> void:
	if icon_view != null:
		icon_view.free()
		icon_view = null
	if face != null:
		icon_view = TextureRect.new()
		icon_view.name = "Face"
		icon_view.texture = face
		icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon_view)
	elif GameIcons.has(picture):
		icon_view = GameIcons.view(picture)
		add_child(icon_view)
	_lay_out()


func _lay_out() -> void:
	if icon_view != null:
		var side := diameter * (FACE_SHARE if face != null else ICON_SHARE)
		icon_view.size = Vector2(side, side)
		icon_view.position = size / 2.0 - icon_view.size / 2.0
	queue_redraw()


func _draw() -> void:
	var middle := size / 2.0
	NavBar.draw_disc(self, middle, diameter / 2.0, lit)
	if icon_view != null:
		icon_view.modulate = Color(1, 1, 1, 0.45 if disabled else 1.0)
	if count <= 0:
		return
	var words := str(count) if count < 100 else "99+"
	var font := Style.bold()
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_SIZE).x
	var radius := maxf(11.0, width / 2.0 + 5.0)
	var at := middle + Vector2(diameter * 0.36, diameter * 0.36)
	draw_circle(at, radius, Style.WOOD_DARK)
	draw_arc(at, radius, 0, TAU, 24, Style.WOOD_EDGE, 1.5, true)
	draw_string(font, at + Vector2(-width / 2.0, 5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_SIZE, Style.CREAM)
