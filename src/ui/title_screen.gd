class_name TitleScreen
extends Control
## The first thing seen: the name of the game and how to enter it.

signal continue_pressed
signal new_game_pressed
signal start_over_pressed

enum Mode {
	## No game to continue: the only way in is a new one.
	NEW,
	## There is a game to continue.
	CONTINUE,
	## The save is from a newer game: there is no way in.
	BLOCKED,
}

const GAME_NAME := "Linaje Inmortal"

var mode: Mode = Mode.NEW
## Who and where, shown under the button to continue.
var summary: String = ""

var main_button: Button
var start_over_button: Button
var _art: LampArt


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	margin.add_theme_constant_override("margin_top", 150)
	margin.add_theme_constant_override("margin_bottom", 70)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	_art = LampArt.new()
	_art.lamp = StoryPage.Lamp.LIT
	_art.old_lamp = StoryPage.OldLamp.STILL
	_art.custom_minimum_size = Vector2(0, 330)
	column.add_child(_art)
	_art.settle()

	var title := _text(column, GAME_NAME, Style.SIZE_GAME_NAME, Style.GOLD)
	title.add_theme_font_override("font", Style.bold())
	_text(column, "El talento se agota; la llama no.", Style.SIZE_BODY, Style.INK_DIM).add_theme_font_override("font", Style.italic())

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)

	if mode == Mode.BLOCKED:
		_text(column, "Tu partida es de una versión más nueva del juego. Actualiza el juego para continuar.", Style.SIZE_BODY, Style.INK)
		return
	main_button = Button.new()
	main_button.text = "Continuar" if mode == Mode.CONTINUE else "Comenzar"
	main_button.custom_minimum_size = Vector2(0, 92)
	main_button.add_theme_font_size_override("font_size", Style.SIZE_MAIN_BUTTON)
	main_button.add_theme_color_override("font_color", Style.GOLD)
	main_button.pressed.connect(func() -> void:
		if mode == Mode.CONTINUE:
			continue_pressed.emit()
		else:
			new_game_pressed.emit()
	)
	column.add_child(main_button)
	if mode == Mode.CONTINUE:
		_text(column, summary, Style.SIZE_SMALL, Style.INK_DIM)
		start_over_button = Button.new()
		start_over_button.text = "Empezar de nuevo"
		start_over_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		Style.make_plain(start_over_button)
		start_over_button.pressed.connect(func() -> void: start_over_pressed.emit())
		column.add_child(start_over_button)


func _text(column: VBoxContainer, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	column.add_child(label)
	return label
