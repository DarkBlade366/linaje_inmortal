class_name ValleyScreen
extends Control
## The valley of the family: what it has stored and the buildings that can
## be improved with stones.

const Building := BuildingRules.Building

var _game: Game
var _rules: GameRules
var _store: Label
var _closed_note: Label
var _status: Dictionary[int, Label] = {}
var _gives: Dictionary[int, Label] = {}
var _buttons: Dictionary[int, Button] = {}


func _init(game: Game, rules: GameRules) -> void:
	_game = game
	_rules = rules


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


## What the storehouse says the family has.
func store_text() -> String:
	return _store.text


## The line that says when buildings open, while they are closed.
func closed_note() -> Label:
	return _closed_note


func status_text(building: BuildingRules.Building) -> String:
	return _status[building].text


func gives_text(building: BuildingRules.Building) -> String:
	return _gives[building].text


func improve_button(building: BuildingRules.Building) -> Button:
	return _buttons[building]


## Pays for the next level of that building.
func improve(building: BuildingRules.Building) -> void:
	_game.improve(building)
	refresh()


func refresh() -> void:
	var state := _game.state
	_store.text = "Piedras espirituales: %s\nHierbas: %s\nRaíces de niebla: %d" % [Format.whole(floorf(state.stones)), Format.whole(floorf(state.herbs)), state.roots]
	var open := _game.is_open(Unlocks.Feature.BUILDINGS)
	_closed_note.visible = not open
	_closed_note.text = "Los edificios se podrán mejorar en la etapa %d." % _rules.unlock_progress[Unlocks.Feature.BUILDINGS]
	for building: int in _buttons:
		var which := building as BuildingRules.Building
		var level := _game.building_level(which)
		var finished := level >= _game.building_max_level(which)
		_status[building].text = Words.building_status(which, level, _game.building_max_level(which))
		_gives[building].text = _gives_line(which, level)
		var button := _buttons[building]
		button.visible = open and not finished
		button.text = "%s por %s piedras" % [Words.building_verb(which, level), Format.whole(_game.building_cost(which))]
		button.disabled = _game.improve_refusal(which) != BuildingRules.Refusal.NONE


func _gives_line(building: BuildingRules.Building, level: int) -> String:
	match building:
		Building.VEIN:
			return "Puestos para cuidar la vena: %d. Cada nivel da uno más." % _game.task_slots(FamilyMember.Task.VEIN)
		Building.FIELDS:
			return "Puestos para trabajar los campos: %d. Cada nivel da uno más." % _game.task_slots(FamilyMember.Task.FIELDS)
		Building.MEDITATION:
			if level == 0:
				return "Construida, todos reúnen qi un %s más rápido." % Format.percent(_game.meditation_bonus(1))
			var now := "Todos reúnen qi un %s más rápido." % Format.percent(_game.meditation_bonus(level))
			if level >= _game.building_max_level(building):
				return now
			return "%s Con el siguiente nivel, un %s." % [now, Format.percent(_game.meditation_bonus(level + 1))]
	if level == 0:
		return "El humo y el polvo no dejan ver cómo arden las lámparas. Reparado, se distingue la de cada uno."
	return "Se distingue cómo arde la lámpara de cada uno."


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

	_label(column, Style.SIZE_TITLE).text = "El valle"
	_space(column, 10)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Almacén"
	_rule(column)
	_store = _label(column, Style.SIZE_BODY)
	_space(column, 14)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Edificios"
	_rule(column)
	_closed_note = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	for building: int in Building.values():
		_space(column, 8)
		_label(column, Style.SIZE_BODY).text = Words.building(building)
		_status[building] = _label(column, Style.SIZE_SMALL, Style.GOLD)
		_gives[building] = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
		var button := Button.new()
		button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		button.pressed.connect(improve.bind(building))
		column.add_child(button)
		_buttons[building] = button


func _label(column: VBoxContainer, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	return label


func _rule(column: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(Style.GOLD, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	column.add_child(line)


func _space(column: VBoxContainer, height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	column.add_child(gap)
