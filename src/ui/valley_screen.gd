class_name ValleyScreen
extends Control
## The valley of the family: what it has stored and the buildings that can
## be improved with stones.

const Building := BuildingRules.Building

var _game: Game
var _rules: GameRules
var _store: Label
var _main: ScrollContainer
var _events_box: VBoxContainer
var _no_events: Label
var _event_view: ScrollContainer
var _event_title: Label
var _event_text: Label
var _event_result: Label
var _options_box: VBoxContainer
var _continue_button: Button
var _event_buttons: Array[Button] = []
var _option_buttons: Array[Button] = []
# The event on screen, or null.
var _shown: PendingEvent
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
	_store.text = "Piedras espirituales: %s\nHierbas: %s\nRaíces de niebla: %d\nPíldoras de apoyo: %d\nDeuda con los Shen: %s piedras" % [Format.whole(floorf(state.stones)), Format.whole(floorf(state.herbs)), state.roots, state.support_pills, Format.whole(state.debt)]
	_refresh_events()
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
	_main = _scroll()
	var column := _column(_main)
	_label(column, Style.SIZE_TITLE).text = "El valle"
	_space(column, 10)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Sucesos"
	_rule(column)
	_no_events = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	_no_events.text = "Nada pide tu atención ahora."
	_events_box = VBoxContainer.new()
	_events_box.add_theme_constant_override("separation", 6)
	column.add_child(_events_box)
	_space(column, 14)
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


	_event_view = _scroll()
	_event_view.visible = false
	var sheet := _column(_event_view)
	var back := Button.new()
	back.text = "‹  Valle"
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(back)
	back.pressed.connect(close_event)
	sheet.add_child(back)
	_event_title = _label(sheet, Style.SIZE_HEADING)
	_rule(sheet)
	_event_text = _label(sheet, Style.SIZE_BODY)
	_space(sheet, 10)
	_event_result = _label(sheet, Style.SIZE_BODY, Style.GOLD)
	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", 4)
	sheet.add_child(_options_box)
	_continue_button = Button.new()
	_continue_button.text = "Continuar"
	_continue_button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	_continue_button.pressed.connect(close_event)
	sheet.add_child(_continue_button)


# --- events -------------------------------------------------------------------

## The buttons of the events that wait, oldest first.
func event_buttons() -> Array[Button]:
	return _event_buttons


## The buttons of what can be answered to the event on screen.
func option_buttons() -> Array[Button]:
	return _option_buttons


func is_event_open() -> bool:
	return _event_view.visible


func event_title_text() -> String:
	return _event_title.text


func event_body_text() -> String:
	return _event_text.text


## What happened after the last answer, or "".
func result_text() -> String:
	return _event_result.text if _event_result.visible else ""


func continue_button() -> Button:
	return _continue_button


## Shows the event at that place of the queue with what can be answered.
func open_event(index: int) -> void:
	if index < 0 or index >= _game.events().size():
		return
	_shown = _game.events()[index]
	_event_result.text = ""
	_event_result.visible = false
	_main.visible = false
	_event_view.visible = true
	_event_view.scroll_vertical = 0
	_show_event()


## Goes back to the valley.
func close_event() -> void:
	_shown = null
	_event_view.visible = false
	_main.visible = true
	refresh()


## Answers the event on screen with the option at that place.
func answer(option: int) -> void:
	var index := _game.events().find(_shown)
	if index == -1:
		return
	var outcome := _game.choose_event(index, option)
	if outcome.is_empty():
		return
	_event_result.text = outcome
	_event_result.visible = true
	_show_event()
	refresh()


# Draws the event on screen. Once it is answered and gone, only what
# happened is left, with the way back.
func _show_event() -> void:
	for old in _options_box.get_children():
		_options_box.remove_child(old)
		old.queue_free()
	_option_buttons.clear()
	var index := _game.events().find(_shown)
	_continue_button.visible = index == -1
	if index == -1:
		return
	_event_title.text = _game.event_title(index)
	_event_text.text = _game.event_text(index)
	var options := _game.event_options(index)
	for place in range(options.size()):
		var option := options[place]
		var button := Button.new()
		button.text = option.label if option.chance < 0.0 else "%s  (sale bien el %s)" % [option.label, Format.percent(option.chance)]
		button.disabled = not option.enabled
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		button.pressed.connect(answer.bind(place))
		_options_box.add_child(button)
		_option_buttons.append(button)
		if not option.stake.is_empty():
			_label(_options_box, Style.SIZE_TINY, Style.INK_DIM).text = option.stake
		_space(_options_box, 6)


func _refresh_events() -> void:
	var waiting := _game.events()
	_no_events.visible = waiting.is_empty()
	var titles: PackedStringArray = []
	for index in range(waiting.size()):
		titles.append(_game.event_title(index))
	var shown: PackedStringArray = []
	for button in _event_buttons:
		shown.append(button.text.trim_suffix("  ›"))
	if titles == shown:
		return
	for old in _events_box.get_children():
		_events_box.remove_child(old)
		old.queue_free()
	_event_buttons.clear()
	for index in range(waiting.size()):
		var button := Button.new()
		button.text = "%s  ›" % titles[index]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
		button.pressed.connect(open_event.bind(index))
		_events_box.add_child(button)
		_event_buttons.append(button)


func _scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	return scroll


func _column(scroll: ScrollContainer) -> VBoxContainer:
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
	return column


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
