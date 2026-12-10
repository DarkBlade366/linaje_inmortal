class_name StoryScreen
extends Control
## The story told page by page, as a manhwa: the painted picture of the page
## above, travelling slowly while it is read, and the text below. A touch or
## a click anywhere turns the page; "Saltar" at the bottom ends the story.

signal finished

const FADE_SECONDS := 0.9
## The picture's share of the height of the screen.
const PICTURE_SHARE := 0.6
const HINT_NEXT := "Toca para seguir"
const HINT_LAST := "Toca para empezar"

var pages: Array[StoryPage] = []
var given_name: String = ""
var family_name: String = ""
## Page shown first, counting from 1. Development only.
var first_page: int = 1

var picture: StoryPicture
var skip_button: Button
var hint_label: Label
var _text: Label
var _counter: Label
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

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lower.add_child(row)
	skip_button = MenuFrame.word(row, "Saltar", Style.SIZE_SMALL, Style.DULL_GOLD)
	skip_button.pressed.connect(skip)
	_counter = Label.new()
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	_counter.add_theme_color_override("font_color", Style.INK_FAINT)
	row.add_child(_counter)
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	hint_label.add_theme_color_override("font_color", Style.INK_DIM)
	row.add_child(hint_label)

	_index = clampi(first_page - 1, 0, maxi(pages.size() - 1, 0))
	_show_page(true)


func _process(delta: float) -> void:
	_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
	_text.modulate.a = _fade
	hint_label.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() / 1000.0 * 2.2)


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


func hint_text() -> String:
	return hint_label.text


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
	_counter.text = "%d / %d" % [_index + 1, pages.size()]
	hint_label.text = HINT_LAST if _index == pages.size() - 1 else HINT_NEXT
	_fade = 0.0
