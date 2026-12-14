class_name NavBar
extends HBoxContainer
## The bar at the bottom that moves between the places of the game. Each place
## is its painted icon with its name under it. The place on screen is in full
## colour and gold, a little bigger, with a soft glow and a gold line above;
## the others are faded, and the ones not open yet are nearly grey, with a
## lock. A place that asks for attention carries a number in an ember circle.

signal place_chosen(id: String)
## A place that is not open yet was touched.
signal closed_place_touched(id: String)

const HEIGHT := 108
const BACK := Color("0a0c10")
const ICON_SIZE := 46.0
const CURRENT_ICON_SIZE := 52.0
const ICON_MIDDLE := 40.0
const NAME_SIZE := 18
const NAME_TOP := 74.0
## How a place looks: colour taken out of its icon, light left in it, and the
## colour of its name.
const LOOK_CURRENT := {"grey": 0.0, "light": 1.0, "colour": Style.GOLD}
const LOOK_OPEN := {"grey": 0.5, "light": 0.72, "colour": Style.INK_DIM}
const LOOK_CLOSED := {"grey": 0.9, "light": 0.36, "colour": Style.INK_FAINT}
const BADGE_RADIUS := 13.0


## One place on the bar.
class Place extends Button:
	var id := ""
	var place_name := ""
	var icon_view: TextureRect
	var name_label: Label
	var mark: PlaceMark
	var current := false

	func _init(place_id: String, title: String) -> void:
		id = place_id
		place_name = title
		text = ""
		tooltip_text = title
		focus_mode = Control.FOCUS_ALL
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		WindowFrame.plain(self)
		icon_view = GameIcons.view(place_id)
		add_child(icon_view)
		name_label = Label.new()
		name_label.text = title
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_font_override("font", Style.display())
		name_label.add_theme_font_size_override("font_size", NAME_SIZE)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(name_label)
		mark = PlaceMark.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mark)
		WordAnswer.attach(self)
		resized.connect(_lay_out)

	func _lay_out() -> void:
		var side := CURRENT_ICON_SIZE if current else ICON_SIZE
		icon_view.size = Vector2(side, side)
		icon_view.position = Vector2(size.x / 2.0 - side / 2.0, ICON_MIDDLE - side / 2.0)
		name_label.position = Vector2(0, NAME_TOP)
		name_label.size = Vector2(size.x, NAME_SIZE + 8)
		mark.size = Vector2(BADGE_RADIUS * 2 + 4, BADGE_RADIUS * 2 + 4)
		mark.position = Vector2(size.x / 2.0 + ICON_SIZE / 2.0 - BADGE_RADIUS, ICON_MIDDLE - ICON_SIZE / 2.0 - 8)
		queue_redraw()

	func _draw() -> void:
		if not current:
			return
		# A soft glow behind the place on screen.
		var middle := Vector2(size.x / 2.0, ICON_MIDDLE)
		for radius in range(44, 0, -4):
			draw_circle(middle, float(radius), Color(Style.GOLD, 0.012))


## The number in an ember circle, or the lock of a closed place.
class PlaceMark extends Control:
	var count := 0
	var locked := false

	func _draw() -> void:
		var middle := size / 2.0
		if locked:
			draw_circle(middle, BADGE_RADIUS - 1.0, BACK)
			var s := 15.0
			draw_arc(middle + Vector2(0, -s * 0.12), s * 0.28, PI, TAU, 10, Style.INK_DIM, s * 0.12)
			draw_rect(Rect2(middle + Vector2(-s * 0.4, -s * 0.12), Vector2(s * 0.8, s * 0.58)), Style.INK_DIM)
		elif count > 0:
			draw_circle(middle, BADGE_RADIUS, Style.EMBER)
			draw_arc(middle, BADGE_RADIUS, 0, TAU, 24, BACK, 2.5)
			var words := str(count) if count < 100 else "99+"
			var font := Style.regular()
			var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string(font, middle + Vector2(-width / 2.0, 6), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)


var _places: Dictionary[String, Place] = {}
var _open: Dictionary[String, bool] = {}
var _badges: Dictionary[String, int] = {}
var _current: String = ""
## The place a tap on the current place goes back to (the valley's map), or
## "" to stay.
var home: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	add_theme_constant_override("separation", 0)
	# The mark of the current place is drawn where its button ends up.
	sort_children.connect(queue_redraw)


## How a place looks, by whether it is on screen and whether it is open.
static func look(is_current: bool, is_open_now: bool) -> Dictionary:
	if is_current:
		return LOOK_CURRENT
	return LOOK_OPEN if is_open_now else LOOK_CLOSED


## Adds a place to the bar. A place that is not open is shown asleep.
func add_place(id: String, title: String, is_open_now: bool) -> void:
	var place := Place.new(id, title)
	place.pressed.connect(func() -> void: choose(home if id == _current and not home.is_empty() else id))
	add_child(place)
	_places[id] = place
	_open[id] = is_open_now
	_badges[id] = 0
	_paint()


## Keeps a place out of sight on the bar: it can still be chosen by code.
func hide_place(id: String) -> void:
	if _places.has(id):
		_places[id].visible = false


## Opens or closes a place that is already on the bar.
func set_open(id: String, is_open_now: bool) -> void:
	if not _places.has(id) or _open[id] == is_open_now:
		return
	_open[id] = is_open_now
	_paint()


## How many things a place has waiting for the player; 0 shows nothing.
func set_badge(id: String, count: int) -> void:
	if not _places.has(id):
		return
	count = maxi(0, count)
	if _badges[id] == count:
		return
	_badges[id] = count
	_paint()


func badge(id: String) -> int:
	return _badges.get(id, 0)


## The number a place shows, or "" when it shows none.
func badge_text(id: String) -> String:
	if not _places.has(id) or not _open[id] or _badges[id] == 0:
		return ""
	return str(_badges[id]) if _badges[id] < 100 else "99+"


func title(id: String) -> String:
	return _places[id].place_name if _places.has(id) else ""


func place(id: String) -> Place:
	return _places.get(id)


func current() -> String:
	return _current


func is_open(id: String) -> bool:
	return _open.get(id, false)


func choose(id: String) -> void:
	if not _places.has(id):
		return
	if not _open[id]:
		closed_place_touched.emit(id)
		return
	_current = id
	_paint()
	queue_redraw()
	place_chosen.emit(id)


func _paint() -> void:
	for id: String in _places:
		var place_now := _places[id]
		var seen := look(id == _current, _open[id])
		place_now.current = id == _current
		GameIcons.fade(place_now.icon_view, seen["grey"], seen["light"])
		place_now.name_label.add_theme_color_override("font_color", seen["colour"])
		place_now.mark.locked = not _open[id]
		place_now.mark.count = _badges[id] if _open[id] else 0
		place_now.mark.queue_redraw()
		place_now._lay_out()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color(Style.GOLD, 0.35), 1.0)
	if _places.has(_current):
		var place_now := _places[_current]
		var middle := place_now.position.x + place_now.size.x / 2.0
		draw_line(Vector2(middle - 30, 0), Vector2(middle + 30, 0), Style.GOLD, 3.0)
