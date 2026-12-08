class_name TitleScreen
extends Control
## The first thing seen: the name of the game and a menu of words, wide at the
## top and narrower below: "Continuar" with where the player is just under
## it, then "Nueva partida" and "Ajustes".

signal continue_pressed
signal new_game_pressed
signal settings_pressed

enum Mode {
	## No game to continue.
	NEW,
	## There is a game to continue.
	CONTINUE,
	## The game of this slot is from a newer version: it cannot be continued,
	## but a game can be started in another slot.
	BLOCKED,
}

const GAME_NAME := "Linaje Inmortal"
const SIZE_CONTINUE := 46
const SIZE_NEW_GAME := 30
const SIZE_SETTINGS := 25

var mode: Mode = Mode.NEW
## Who and where, shown just under "Continuar".
var summary: String = ""

## The word at the top of the menu: "Continuar", or "Nueva partida" when there
## is nothing to continue.
var main_button: Button
## Null unless there is a game to continue.
var continue_button: Button
var new_game_button: Button
var settings_button: Button
var summary_label: Label
var notice_label: Label
var _art: LampArt


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 110)
	margin.add_theme_constant_override("margin_bottom", 90)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var title := _label(column, GAME_NAME, 60, Style.GOLD, Style.display())
	title.name = "GameName"
	_label(column, "El talento se agota; la llama no.", Style.SIZE_BODY, Style.INK_DIM, Style.italic())

	_art = LampArt.new()
	_art.lamp = StoryPage.Lamp.LIT
	_art.old_lamp = StoryPage.OldLamp.STILL
	_art.custom_minimum_size = Vector2(0, 330)
	column.add_child(_art)
	_art.settle()

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 0)
	column.add_child(menu)
	if mode == Mode.BLOCKED:
		notice_label = _label(menu, "La partida de esta ranura es de una versión más nueva del juego. Actualiza el juego para continuarla, o empieza otra en una ranura distinta.", Style.SIZE_SMALL, Style.INK, Style.regular())
		_space(menu, 24)
	if mode == Mode.CONTINUE:
		continue_button = _word(menu, "Continuar", SIZE_CONTINUE, Style.GOLD)
		continue_button.pressed.connect(func() -> void: continue_pressed.emit())
		# Just under "Continuar": it belongs to it.
		summary_label = _label(menu, summary, 18, Style.INK_DIM, Style.italic())
		summary_label.add_theme_constant_override("outline_size", 6)
		summary_label.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.8))
		_space(menu, 26)
	new_game_button = _word(menu, "Nueva partida", SIZE_NEW_GAME if mode == Mode.CONTINUE else SIZE_CONTINUE - 6, Style.INK if mode == Mode.CONTINUE else Style.GOLD)
	new_game_button.pressed.connect(func() -> void: new_game_pressed.emit())
	settings_button = _word(menu, "Ajustes", SIZE_SETTINGS, Style.INK_DIM)
	settings_button.pressed.connect(func() -> void: settings_pressed.emit())
	main_button = continue_button if continue_button != null else new_game_button


## Words that are a button, with a dark edge so they read over the picture.
func _word(parent: Control, text: String, font_size: int, color: Color) -> Button:
	var button := Style.word_button(text, font_size, color, true)
	parent.add_child(button)
	return button


func _label(parent: Control, text: String, font_size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _space(parent: Control, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size = Vector2(0, height)
	parent.add_child(space)
