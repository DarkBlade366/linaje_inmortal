class_name StoryScreen
extends Control
## The story told page by page, as a manhwa: the painted picture of the page
## above, travelling slowly while it is read, and the text below. A touch or
## a click anywhere turns the page; "Saltar ››" at the bottom right ends the
## story. Once the text of a page has appeared, a small arrow beats under it,
## as in visual novels, to say that a touch goes on.

signal finished

const FADE_SECONDS := 0.9
## The picture's share of the height of the screen.
const PICTURE_SHARE := 0.6
const SKIP_TEXT := "Saltar ››"

var pages: Array[StoryPage] = []
var given_name: String = ""
var family_name: String = ""
## Page shown first, counting from 1. Development only.
var first_page: int = 1

var picture: StoryPicture
var skip_button: Button
var next_mark: NextMark
var _text: Label
var _index: int = 0
var _fade: float = 1.0
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	picture = StoryPicture.new()
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.size_flags_stretch_ratio = PICTURE_SHARE
	column.add_child(picture)

	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.size_flags_stretch_ratio = 1.0 - PICTURE_SHARE
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 40)
	column.add_child(margin)

	var lower := VBoxContainer.new()
	lower.add_theme_constant_override("separation", 16)
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(lower)

	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	_text.add_theme_constant_override("line_spacing", 8)
	lower.add_child(_text)

	next_mark = NextMark.new()
	next_mark.custom_minimum_size = Vector2(NextMark.WIDTH, NextMark.HEIGHT)
	next_mark.size_flags_horizontal = Control.SIZE_SHRINK_END
	next_mark.visible = false
	lower.add_child(next_mark)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	lower.add_child(row)
	skip_button = MenuFrame.word(row, SKIP_TEXT, Style.SIZE_SMALL, Style.DULL_GOLD)
	skip_button.pressed.connect(skip)

	_index = clampi(first_page - 1, 0, maxi(pages.size() - 1, 0))
	_show_page(true)


func _process(delta: float) -> void:
	_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
	_text.modulate.a = _fade
	next_mark.visible = _fade >= 1.0 and not _done


## A touch or a click anywhere but on "Saltar" turns the page, when the finger
## or the button is lifted.
func _gui_input(event: InputEvent) -> void:
	var lifted := false
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		lifted = click.button_index == MOUSE_BUTTON_LEFT and not click.pressed
	elif event is InputEventScreenTouch:
		lifted = not (event as InputEventScreenTouch).pressed
	if lifted:
		accept_event()
		advance()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		advance()


func page_number() -> int:
	return _index + 1


func page_text() -> String:
	return _text.text


## Goes to the next page, or ends the story after the last one.
func advance() -> void:
	if _done:
		return
	if _index >= pages.size() - 1:
		_end()
		return
	_index += 1
	_show_page(false)


func skip() -> void:
	if not _done:
		_end()


func _end() -> void:
	_done = true
	finished.emit()


func _show_page(first: bool) -> void:
	if pages.is_empty():
		return
	var page := pages[_index]
	_text.text = page.text_for(given_name, family_name)
	picture.show_page(page, first)
	_fade = 0.0
	next_mark.visible = false


## The small gold arrow that beats under a page once its text is in: a touch
## goes on. Drawn, not written, because the fonts of the game lack the glyph.
class NextMark extends Control:
	const WIDTH := 28.0
	const HEIGHT := 22.0
	## How far it bobs down and back, and how many times a second.
	const BOB := 4.0
	const BEATS := 1.2

	var seconds: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if not visible:
			seconds = 0.0
			return
		seconds += delta
		queue_redraw()

	## How far down the arrow is at a time: 0 at rest, BOB at the bottom.
	static func drop(time: float) -> float:
		return BOB * 0.5 * (1.0 - cos(time * BEATS * TAU))

	func _draw() -> void:
		var top := drop(seconds) + 2.0
		var half := WIDTH * 0.32
		var middle := size.x - WIDTH * 0.5
		var tip := Vector2(middle, top + half * 1.1)
		var points := PackedVector2Array([Vector2(middle - half, top), Vector2(middle + half, top), tip])
		draw_colored_polygon(points, Style.GOLD)
