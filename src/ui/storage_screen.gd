class_name StorageScreen
extends Control
## The storehouse of the family: what it keeps, each thing with its painted
## icon and how much there is, and what it owes the Shen. It is the first
## form of the family's inventory; the pills, objects and wares of later
## chapters will come here.

const ICON_SIDE := 44.0
## What is kept, in order: its icon and its name.
const THINGS: Array[Array] = [
	["stones", "Piedras espirituales"],
	["herbs", "Hierbas"],
	["roots", "Raíces de niebla"],
	["pills", "Píldoras de apoyo"],
]

var _game: Game
var _amounts: Dictionary[String, Label] = {}
var _debt: Label


func _init(game: Game) -> void:
	_game = game


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


func refresh() -> void:
	var state := _game.state
	for thing: Array in THINGS:
		var words := ResourceBar.amount(state, thing[0])
		if _amounts[thing[0]].text != words:
			_amounts[thing[0]].text = words
	_debt.text = "Deuda con los Shen: %s piedras" % Format.whole(state.debt)
	_debt.add_theme_color_override("font_color", Style.EMBER if state.debt > 0 else Style.INK_DIM)


## What the storehouse says the family has, one line each.
func store_text() -> String:
	var lines: PackedStringArray = []
	for thing: Array in THINGS:
		lines.append("%s: %s" % [thing[1], _amounts[thing[0]].text])
	lines.append(_debt.text)
	return "\n".join(lines)


func amount_text(kind: String) -> String:
	return _amounts[kind].text if _amounts.has(kind) else ""


func debt_text() -> String:
	return _debt.text


func _build() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	_label(column, Style.SIZE_TITLE).text = "Almacén"
	_label(column, Style.SIZE_SMALL, Style.INK_DIM).text = "Lo que guarda la familia."
	_space(column, 14)
	for thing: Array in THINGS:
		column.add_child(_row(thing[0], thing[1]))
		_rule(column)
	_space(column, 18)
	_debt = _label(column, Style.SIZE_SMALL, Style.INK_DIM)


func _row(kind: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.custom_minimum_size = Vector2(0, ICON_SIDE + 16)
	var picture := GameIcons.view(kind)
	picture.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var name_label := Label.new()
	name_label.text = title
	name_label.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	name_label.add_theme_color_override("font_color", Style.INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	var amount := Label.new()
	amount.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	amount.add_theme_color_override("font_color", Style.GOLD)
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(amount)
	_amounts[kind] = amount
	return row


func _label(column: VBoxContainer, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	return label


func _rule(column: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(Style.GOLD, 0.2)
	line.custom_minimum_size = Vector2(0, 1)
	column.add_child(line)


func _space(column: VBoxContainer, height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	column.add_child(gap)
