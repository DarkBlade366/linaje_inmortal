class_name NavBar
extends VBoxContainer
## The places of the game behind one small round button at the bottom right
## of the screen, on the map and inside every place. Touching it unfolds the places above it, each a smaller round
## button with its icon and its name beside it; touching it again, or
## choosing a place, folds them away.
##
## A place shows only once it is open: before that it does not exist for the
## player. The place on screen is left out of the list; one that asks for attention
## carries a number in an ember circle, and while folded the round button
## carries the sum of them all.
##
## Inside a place it stands at the bottom right, mirroring the round valley
## disc at the bottom left that leads back, so any place is one touch away.

signal place_chosen(id: String)
## A place that is not open yet was asked for (by code: it is not shown).
signal closed_place_touched(id: String)

## How wide the round button that unfolds the places is.
const MENU_DISC := 60.0
## How wide a place's disc is.
const DISC := 50.0
## How far it stands from the screen's right and bottom edges.
const MARGIN := 18.0
const NAME_SIZE := 18
## The room a place takes: its name and, at the right, its disc.
const PLACE_SIZE := Vector2(190, DISC)
## The colours of the round buttons, the valley's wood: their disc, its
## rim (brighter on the place on screen), the names and their outline, and
## the cross drawn on the round button.
const COLOURS := {"fill": Style.WOOD, "rim": Style.WOOD_EDGE, "rim_lit": Style.WOOD_GLOW,
	"text": Style.CREAM, "text_lit": Style.CREAM_GOLD, "outline": Style.WOOD_DARK, "mark": Style.WOOD_EDGE}
const BACK: Color = COLOURS.outline
const LOOK_CURRENT := {"grey": 0.0, "light": 1.0, "colour": COLOURS.text_lit}
const LOOK_OPEN := {"grey": 0.0, "light": 1.0, "colour": COLOURS.text}
const BADGE_RADIUS := 11.0


## The number in an ember circle.
class Badge extends Control:
	var count := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(BADGE_RADIUS * 2 + 4, BADGE_RADIUS * 2 + 4)

	func _draw() -> void:
		if count <= 0:
			return
		var middle := size / 2.0
		draw_circle(middle, BADGE_RADIUS, Style.EMBER)
		draw_arc(middle, BADGE_RADIUS, 0, TAU, 24, Color.WHITE, 2.0)
		var words := str(count) if count < 100 else "99+"
		var font := Style.regular()
		var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(font, middle + Vector2(-width / 2.0, 5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


## A dark disc with a gold rim, drawn on a control.
static func draw_disc(on: CanvasItem, middle: Vector2, r: float, lit: bool) -> void:
	if lit:
		for radius in range(int(r) + 10, int(r), -3):
			on.draw_circle(middle, float(radius), Color(COLOURS.rim_lit, 0.12))
	# A soft shadow under it, to stand off the grass.
	on.draw_circle(middle + Vector2(0, 2.5), r, Color(0, 0, 0, 0.22))
	on.draw_circle(middle, r, Color(COLOURS.fill, 0.97))
	on.draw_arc(middle, r - 1.5, 0, TAU, 40, COLOURS.rim_lit if lit else COLOURS.rim, 3.5 if lit else 2.5, true)


## One place: its name, and its disc at the right.
class Place extends Button:
	var id := ""
	var place_name := ""
	var icon_view: TextureRect
	var name_label: Label
	var mark: Badge
	var current := false

	func _init(place_id: String, title: String) -> void:
		id = place_id
		place_name = title
		text = ""
		tooltip_text = title
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = PLACE_SIZE
		size_flags_horizontal = Control.SIZE_SHRINK_END
		WindowFrame.plain(self)
		icon_view = GameIcons.view(place_id)
		add_child(icon_view)
		name_label = Label.new()
		name_label.text = title
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.add_theme_font_override("font", Style.display())
		name_label.add_theme_font_size_override("font_size", NAME_SIZE)
		name_label.add_theme_color_override("font_outline_color", BACK)
		name_label.add_theme_constant_override("outline_size", 7)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(name_label)
		mark = Badge.new()
		add_child(mark)
		WordAnswer.attach(self)
		resized.connect(_lay_out)

	## The middle of the disc.
	func disc_middle() -> Vector2:
		return Vector2(size.x - DISC / 2.0, size.y / 2.0)

	func _lay_out() -> void:
		var side := DISC * 0.64
		icon_view.size = Vector2(side, side)
		icon_view.position = disc_middle() - Vector2(side, side) / 2.0
		name_label.position = Vector2(0, 0)
		name_label.size = Vector2(size.x - DISC - 10, size.y)
		mark.position = disc_middle() + Vector2(DISC * 0.36, -DISC * 0.36) - mark.size / 2.0
		queue_redraw()

	func _draw() -> void:
		NavBar.draw_disc(self, disc_middle(), DISC / 2.0, current)


## The round button that unfolds the places: the lineage's flame folded, a
## cross unfolded.
class FoldButton extends Button:
	var unfolded := false
	var mark: Badge
	var flame: TextureRect

	func _init() -> void:
		text = ""
		tooltip_text = "Lugares"
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(MENU_DISC, MENU_DISC)
		size_flags_horizontal = Control.SIZE_SHRINK_END
		WindowFrame.plain(self)
		flame = GameIcons.view("flame")
		flame.name = "Flame"
		add_child(flame)
		mark = Badge.new()
		add_child(mark)
		WordAnswer.attach(self)
		resized.connect(func() -> void:
			var side := MENU_DISC * 0.74
			flame.size = Vector2(side, side)
			flame.position = size / 2.0 - flame.size / 2.0
			mark.position = size / 2.0 + Vector2(MENU_DISC * 0.36, -MENU_DISC * 0.36) - mark.size / 2.0
			queue_redraw())

	func _draw() -> void:
		var middle := size / 2.0
		NavBar.draw_disc(self, middle, MENU_DISC / 2.0, unfolded)
		if unfolded:
			var a := MENU_DISC * 0.17
			draw_line(middle + Vector2(-a, -a), middle + Vector2(a, a), COLOURS.mark, 3.5, true)
			draw_line(middle + Vector2(-a, a), middle + Vector2(a, -a), COLOURS.mark, 3.5, true)


var _places: Dictionary[String, Place] = {}
var _open: Dictionary[String, bool] = {}
var _hidden: Dictionary[String, bool] = {}
var _badges: Dictionary[String, int] = {}
var _current: String = ""
## The round button that unfolds the places.
var menu: FoldButton
## Whether the places are unfolded.
var unfolded := false
## The place a tap on the current place goes back to (the valley's map), or
## "" to stay.
var home: String = ""


func _init() -> void:
	menu = FoldButton.new()
	menu.name = "Menu"
	menu.pressed.connect(func() -> void: set_unfolded(not unfolded))
	add_child(menu)


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stand()
	# Its size follows the places as they unfold.
	minimum_size_changed.connect(_stand)


func _stand() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN))


## How a place looks, by whether it is on screen.
static func look(is_current: bool) -> Dictionary:
	return LOOK_CURRENT if is_current else LOOK_OPEN


## Unfolds the places, or folds them away.
func set_unfolded(on: bool) -> void:
	unfolded = on
	_paint()


## Adds a place above the others; it shows once it is open.
func add_place(id: String, title: String, is_open_now: bool) -> void:
	var place := Place.new(id, title)
	place.pressed.connect(func() -> void: choose(home if id == _current and not home.is_empty() else id))
	add_child(place)
	# The places stand above the round button, the first one nearest it.
	move_child(place, 0)
	_places[id] = place
	_open[id] = is_open_now
	_hidden[id] = false
	_badges[id] = 0
	_paint()


## Keeps a place out of sight for good: it can still be chosen by code.
func hide_place(id: String) -> void:
	if _places.has(id):
		_hidden[id] = true
		_paint()


## Opens or closes a place that is already there.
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
	if not shown(id) or _badges[id] == 0:
		return ""
	return str(_badges[id]) if _badges[id] < 100 else "99+"


## What waits in all the places there are: the number on the round button.
func waiting() -> int:
	var total := 0
	for id: String in _places:
		if shown(id):
			total += _badges[id]
	return total


## Whether a place is there for the player: open and not kept out.
func shown(id: String) -> bool:
	return _places.has(id) and _open[id] and not _hidden[id]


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
	unfolded = false
	_paint()
	place_chosen.emit(id)


func _paint() -> void:
	for id: String in _places:
		var place_now := _places[id]
		place_now.visible = unfolded and shown(id) and id != _current
		var seen := look(id == _current)
		place_now.current = id == _current
		GameIcons.fade(place_now.icon_view, seen["grey"], seen["light"])
		place_now.name_label.add_theme_color_override("font_color", seen["colour"])
		place_now.mark.count = _badges[id] if shown(id) else 0
		place_now.mark.queue_redraw()
		place_now._lay_out()
	menu.unfolded = unfolded
	menu.flame.visible = not unfolded
	menu.mark.count = 0 if unfolded else waiting()
	menu.mark.queue_redraw()
	menu.queue_redraw()
