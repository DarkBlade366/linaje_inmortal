class_name HallScreen
extends Control
## The Hall of Lamps: one lamp for each member of the family. A lamp shows
## how bright its owner's flame burns, and nothing more exact than that.
##
## The Hall begins run-down: only the player's own lamp can be told clearly.

signal member_chosen(id: int)

const COLUMNS := 3
const PLAYER := 0
# How strongly each brightness is drawn.
const BURNING := [0.55, 0.8, 1.0]
# A lamp that cannot be told clearly: lit, and that is all.
const UNCLEAR_BURNING := 0.45

var _game: Game
var _family_rules: FamilyRules
var _title: Label
var _note: Label
var _cells: Dictionary[int, LampCell] = {}


func _init(game: Game, family_rules: FamilyRules) -> void:
	_game = game
	_family_rules = family_rules


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


## The lamp of that relative, or of the player with [constant PLAYER].
func cell(id: int) -> LampCell:
	return _cells.get(id)


func cell_count() -> int:
	return _cells.size()


func note_text() -> String:
	return _note.text


## Brightness of the player's own lamp.
func player_lamp() -> FamilyRules.Lamp:
	return _family_rules.lamp_of(_game.state.character.flame)


func refresh() -> void:
	_title.text = "Salón de las Lámparas"
	var brightness := player_lamp()
	_cells[PLAYER].burning = BURNING[brightness]
	_note.text = "Tu lámpara arde %s.\n\nEl Salón está en mal estado: el humo y el polvo no dejan distinguir cómo arden las demás." % Words.lamp(brightness).to_lower()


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
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	column.add_child(_title)
	var line := ColorRect.new()
	line.color = Color(Style.GOLD, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	column.add_child(line)

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 14)
	column.add_child(grid)
	_add_cell(grid, PLAYER, "%s (tú)" % _game.state.character.name, true)
	for member in _game.state.family:
		_add_cell(grid, member.id, member.character.name, false)

	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_note.add_theme_color_override("font_color", Style.INK_DIM)
	column.add_child(_note)


func _add_cell(grid: GridContainer, id: int, owner_name: String, clear: bool) -> void:
	var lamp := LampCell.new()
	lamp.owner_name = owner_name
	lamp.clear = clear
	lamp.burning = UNCLEAR_BURNING
	lamp.beat = id * 1.7
	if id != PLAYER:
		lamp.pressed.connect(func() -> void: member_chosen.emit(id))
	grid.add_child(lamp)
	_cells[id] = lamp
