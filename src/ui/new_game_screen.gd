class_name NewGameScreen
extends Control
## Where the player chooses their name and the surname of the family.

signal names_chosen(given_name: String, family_name: String)

var lists: NameLists
var dice: Dice

var given_field: LineEdit
var family_field: LineEdit
var preview: Label
var begin_button: Button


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
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	_text(column, "¿Quién eres?", Style.SIZE_TITLE, Style.GOLD)
	_text(column, "En el valle se dice primero el apellido de la familia y después el nombre.", Style.SIZE_BODY, Style.INK_DIM)
	_gap(column, 28)

	_text(column, "El apellido de tu familia", Style.SIZE_SMALL, Style.INK_DIM)
	family_field = _field(column)
	_gap(column, 8)
	_text(column, "Tu nombre", Style.SIZE_SMALL, Style.INK_DIM)
	given_field = _field(column)

	var suggest_button := Button.new()
	suggest_button.text = "Proponme otros"
	suggest_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	suggest_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(suggest_button)
	suggest_button.pressed.connect(suggest)
	column.add_child(suggest_button)

	_gap(column, 28)
	preview = _text(column, "", Style.SIZE_HEADING, Style.INK)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)

	begin_button = Button.new()
	begin_button.text = "Encender mi lámpara"
	begin_button.custom_minimum_size = Vector2(0, 92)
	begin_button.add_theme_font_size_override("font_size", Style.SIZE_MAIN_BUTTON)
	begin_button.add_theme_color_override("font_color", Style.GOLD)
	begin_button.pressed.connect(submit)
	column.add_child(begin_button)

	suggest()


## Fills both fields with names from the lists.
func suggest() -> void:
	if lists == null or dice == null:
		return
	var names := lists.suggest(dice)
	set_names(names[0], names[1])


func set_names(given_name: String, family_name: String) -> void:
	given_field.text = given_name
	family_field.text = family_name
	_refresh()


## True when both names can be used.
func is_ready_to_begin() -> bool:
	return not GameState.clean_name(given_field.text).is_empty() and not GameState.clean_name(family_field.text).is_empty()


func submit() -> void:
	if is_ready_to_begin():
		names_chosen.emit(GameState.clean_name(given_field.text), GameState.clean_name(family_field.text))


func _refresh() -> void:
	begin_button.disabled = not is_ready_to_begin()
	if is_ready_to_begin():
		preview.text = "%s %s" % [GameState.clean_name(family_field.text), GameState.clean_name(given_field.text)]
		preview.add_theme_color_override("font_color", Style.INK)
	else:
		preview.text = "Solo letras, hasta %d." % GameState.NAME_MAX_LENGTH
		preview.add_theme_color_override("font_color", Style.EMBER)


func _field(column: VBoxContainer) -> LineEdit:
	var field := LineEdit.new()
	field.max_length = GameState.NAME_MAX_LENGTH
	field.custom_minimum_size = Vector2(0, 76)
	field.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	field.text_changed.connect(func(_text: String) -> void: _refresh())
	column.add_child(field)
	return field


func _text(column: VBoxContainer, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	column.add_child(label)
	return label


func _gap(column: VBoxContainer, height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	column.add_child(gap)
