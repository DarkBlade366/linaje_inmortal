class_name NewGameScreen
extends Control
## Where the player chooses their name and the surname of the family, over
## the darkened picture. In the middle, an unlit lamp and the full name as it
## is typed; below, "Encender mi lámpara". Pressing it lights the lamp, and
## the story begins once it burns (a touch makes it burn at once).

signal names_chosen(given_name: String, family_name: String)
signal back_pressed

## How long the lamp takes to light before the story begins.
const LIGHT_SECONDS := 0.6
const SIZE_PREVIEW := 46
const SIZE_FIELD := 28
const SIZE_BEGIN := 40
const PROBLEM_COLOUR := Color("f08a6a")
const WAITING := "· · ·"

var lists: NameLists
var dice: Dice

var back_button: Button
var given_field: LineEdit
var family_field: LineEdit
## The full name as it will be said, or WAITING while it cannot be used.
var preview: Label
## Why the names cannot be used yet; empty when they can.
var problem_label: Label
var suggest_button: Button
var begin_button: Button
var lamp: MenuFrame.Lamp
## The line of light under "Encender mi lámpara", shown when it can be pressed.
var begin_glow: Control

var _lighting := false
var _chosen := false
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuFrame.backdrop(self)
	var column := MenuFrame.page(self)
	back_button = MenuFrame.back_button(column)
	back_button.pressed.connect(func() -> void:
		if not _lighting:
			back_pressed.emit())
	MenuFrame.heading(column, "¿Quién eres?")
	MenuFrame.text(column, "En el valle se dice primero el apellido de la familia y después el nombre.", Style.SIZE_SMALL, Style.INK_DIM, null, true)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuFrame.card_box(false))
	column.add_child(card)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	card.add_child(inner)

	lamp = MenuFrame.Lamp.new()
	lamp.burning = 0.0
	lamp.size_by = 2.2
	lamp.custom_minimum_size = Vector2(0, 190)
	inner.add_child(lamp)
	preview = MenuFrame.text(inner, "", SIZE_PREVIEW, Style.GOLD, Style.display(), true)

	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 22)
	inner.add_child(fields)
	family_field = _field(fields, "Apellido")
	given_field = _field(fields, "Nombre")

	problem_label = MenuFrame.text(inner, "", Style.SIZE_SMALL - 2, PROBLEM_COLOUR, null, true)
	suggest_button = MenuFrame.word(inner, "⟳  Otro nombre", 24, Style.DULL_GOLD)
	suggest_button.pressed.connect(suggest)

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(push)
	begin_button = MenuFrame.word(column, "Encender mi lámpara", SIZE_BEGIN, Style.GOLD)
	begin_button.add_theme_constant_override("outline_size", 8)
	begin_button.pressed.connect(submit)
	begin_glow = Control.new()
	begin_glow.custom_minimum_size = Vector2(0, 8)
	begin_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	begin_glow.draw.connect(_draw_glow)
	column.add_child(begin_glow)

	suggest()
	_refresh()


## Fills both fields with names from the lists.
func suggest() -> void:
	if lists == null or dice == null or _lighting:
		return
	var names := lists.suggest(dice)
	set_names(names[0], names[1])


func set_names(given_name: String, family_name: String) -> void:
	given_field.text = given_name
	family_field.text = family_name
	_refresh()


## True when both names can be used.
func is_ready_to_begin() -> bool:
	return problem_text() == ""


## Why the names cannot be used yet, field by field; empty when they can.
func problem_text() -> String:
	var problems: Array[String] = []
	for pair: Array in [[family_field.text, "el apellido"], [given_field.text, "el nombre"]]:
		var typed: String = pair[0]
		var which: String = pair[1]
		if typed.strip_edges().is_empty():
			problems.append("Falta %s." % which)
		elif GameState.clean_name(typed).is_empty():
			problems.append("%s solo admite letras, hasta %d." % [which[0].to_upper() + which.substr(1), GameState.NAME_MAX_LENGTH])
	return " ".join(problems)


## Lights the lamp; the names are chosen once it burns.
func submit() -> void:
	if not is_ready_to_begin() or _lighting or _chosen:
		return
	_lighting = true
	begin_button.disabled = true
	suggest_button.disabled = true
	given_field.editable = false
	family_field.editable = false
	_tween = create_tween()
	_tween.tween_property(lamp, "burning", 1.0, LIGHT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_choose)


## Whether the lamp is lighting now.
func is_lighting() -> bool:
	return _lighting


## Makes the lamp burn at once, so the story begins without waiting.
func finish_lighting() -> void:
	if not _lighting:
		return
	if _tween != null:
		_tween.kill()
	lamp.burning = 1.0
	_choose()


func _input(event: InputEvent) -> void:
	if not _lighting:
		return
	var touched := false
	if event is InputEventMouseButton:
		touched = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		touched = (event as InputEventScreenTouch).pressed
	if touched:
		finish_lighting()


func _choose() -> void:
	if _chosen:
		return
	_chosen = true
	_lighting = false
	names_chosen.emit(GameState.clean_name(given_field.text), GameState.clean_name(family_field.text))


func _refresh() -> void:
	var problem := problem_text()
	var usable := problem == ""
	begin_button.disabled = not usable or _lighting
	begin_glow.visible = usable
	problem_label.text = problem
	problem_label.visible = not usable
	if usable:
		preview.text = "%s %s" % [GameState.clean_name(family_field.text), GameState.clean_name(given_field.text)]
		preview.add_theme_color_override("font_color", Style.GOLD)
	else:
		preview.text = WAITING
		preview.add_theme_color_override("font_color", Style.INK_FAINT)
	_mark(family_field)
	_mark(given_field)


## A field's line under it: gold when its name can be used, brasa when not.
func _mark(field: LineEdit) -> void:
	var fine := not GameState.clean_name(field.text).is_empty()
	var box := StyleBoxFlat.new()
	box.bg_color = MenuFrame.FIELD_COLOUR
	box.border_color = Style.GOLD if fine else Style.EMBER
	box.border_width_bottom = 2
	box.set_corner_radius_all(8)
	box.content_margin_left = 10
	box.content_margin_right = 10
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, box)
	field.set_meta("fine", fine)


## Whether a field shows its name as usable (gold) or not (brasa).
func field_looks_fine(field: LineEdit) -> bool:
	return field.get_meta("fine", false)


func _field(parent: HBoxContainer, title: String) -> LineEdit:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	MenuFrame.text(box, title, 17, Style.DULL_GOLD, Style.display())
	var field := LineEdit.new()
	field.max_length = GameState.NAME_MAX_LENGTH
	field.custom_minimum_size = Vector2(0, 64)
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_size_override("font_size", SIZE_FIELD)
	field.add_theme_color_override("font_uneditable_color", Style.INK_DIM)
	field.text_changed.connect(func(_text: String) -> void: _refresh())
	box.add_child(field)
	return field


func _draw_glow() -> void:
	var y := begin_glow.size.y / 2.0
	var steps := 40
	for i in steps:
		var along := float(i) / steps
		begin_glow.draw_line(Vector2(begin_glow.size.x * along, y), Vector2(begin_glow.size.x * (along + 1.0 / steps), y), Color(Style.GOLD, 0.7 * sin(along * PI)), 2.0)
