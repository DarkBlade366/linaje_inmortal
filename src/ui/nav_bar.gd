class_name NavBar
extends HBoxContainer
## The bar at the bottom that moves between the places of the game.

signal place_chosen(id: String)
## A place that is not open yet was touched.
signal closed_place_touched(id: String)

const HEIGHT := 92

var _buttons: Dictionary[String, Button] = {}
var _open: Dictionary[String, bool] = {}
var _current: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	add_theme_constant_override("separation", 0)
	# The mark of the current place is drawn where its button ends up.
	sort_children.connect(queue_redraw)


## Adds a place to the bar. A place that is not open is shown faint.
func add_place(id: String, title: String, is_open: bool) -> void:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	Style.make_plain(button)
	button.pressed.connect(func() -> void: choose(id))
	add_child(button)
	_buttons[id] = button
	_open[id] = is_open
	_paint()


## Opens or closes a place that is already on the bar.
func set_open(id: String, is_open_now: bool) -> void:
	if not _buttons.has(id) or _open[id] == is_open_now:
		return
	_open[id] = is_open_now
	_paint()


## Changes what a place is called on the bar.
func set_title(id: String, title: String) -> void:
	if _buttons.has(id) and _buttons[id].text != title:
		_buttons[id].text = title


func title(id: String) -> String:
	return _buttons[id].text if _buttons.has(id) else ""


func current() -> String:
	return _current


func is_open(id: String) -> bool:
	return _open.get(id, false)


func choose(id: String) -> void:
	if not _buttons.has(id):
		return
	if not _open[id]:
		closed_place_touched.emit(id)
		return
	_current = id
	_paint()
	queue_redraw()
	place_chosen.emit(id)


func _paint() -> void:
	for id: String in _buttons:
		var color := Style.INK_FAINT
		if id == _current:
			color = Style.GOLD
		elif _open[id]:
			color = Style.INK_DIM
		_buttons[id].add_theme_color_override("font_color", color)
		_buttons[id].add_theme_color_override("font_hover_color", color)


func _draw() -> void:
	draw_line(Vector2.ZERO, Vector2(size.x, 0), Color(Style.GOLD, 0.30), 1.0)
	if _buttons.has(_current):
		var button := _buttons[_current]
		var middle := button.position.x + button.size.x / 2.0
		draw_line(Vector2(middle - 36, 0), Vector2(middle + 36, 0), Style.GOLD, 3.0)
