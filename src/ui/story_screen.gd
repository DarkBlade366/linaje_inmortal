class_name StoryScreen
extends Control
## Story told page by page, with the Hall of Lamps above the text.

signal finished

const FADE_SECONDS := 0.9

var pages: Array[StoryPage] = []
var given_name: String = ""
var family_name: String = ""
## Page shown first, counting from 1. Development only.
var first_page: int = 1

var next_button: Button
var skip_button: Button
var _art: LampArt
var _text: Label
var _counter: Label
var _index: int = 0
var _fade: float = 1.0
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 110)
	margin.add_theme_constant_override("margin_bottom", 60)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)

	_art = LampArt.new()
	_art.custom_minimum_size = Vector2(0, 330)
	column.add_child(_art)

	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	_text.add_theme_constant_override("line_spacing", 10)
	column.add_child(_text)

	var row := HBoxContainer.new()
	column.add_child(row)
	skip_button = Button.new()
	skip_button.text = "Saltar"
	skip_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(skip_button)
	skip_button.pressed.connect(skip)
	row.add_child(skip_button)
	_counter = Label.new()
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_counter.add_theme_color_override("font_color", Style.INK_FAINT)
	row.add_child(_counter)
	next_button = Button.new()
	next_button.custom_minimum_size = Vector2(220, 76)
	next_button.pressed.connect(advance)
	row.add_child(next_button)

	_index = clampi(first_page - 1, 0, maxi(pages.size() - 1, 0))
	_show_page()
	_art.settle()


func _process(delta: float) -> void:
	_fade = minf(_fade + delta / FADE_SECONDS, 1.0)
	_text.modulate.a = _fade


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
	_show_page()


func skip() -> void:
	if not _done:
		_end()


func _end() -> void:
	_done = true
	finished.emit()


func _show_page() -> void:
	if pages.is_empty():
		return
	var page := pages[_index]
	_text.text = page.text_for(given_name, family_name)
	_art.lamp = page.lamp
	_art.old_lamp = page.old_lamp
	_counter.text = "%d / %d" % [_index + 1, pages.size()]
	next_button.text = "Empezar" if _index == pages.size() - 1 else "Seguir"
	_fade = 0.0
