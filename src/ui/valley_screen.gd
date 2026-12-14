class_name ValleyScreen
extends Control
## The valley of the family: its events, the Shen and the buildings that can
## be improved with stones. What it keeps is in the storehouse.

const Building := BuildingRules.Building

var _game: Game
var _rules: GameRules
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
var _shen_box: VBoxContainer
var _shen_text: Label
var _stream_pay: Button
var _stream_face: Button
var _stream_dig: Button
var _debt_part: Button
var _debt_all: Button
var _duel_button: Button
## Set by whoever shows this screen, to ask before what cannot be undone
## and to tell how it went.
var panel: ModalPanel
## The 3D map, when the valley is shown as one.
var map: ValleyMap
var _map_button: Button


func _init(game: Game, rules: GameRules) -> void:
	_game = game
	_rules = rules


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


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
	if _game.improve(building) == BuildingRules.Refusal.NONE:
		SoundBoard.cue("coins")
	refresh()


func refresh() -> void:
	_refresh_events()
	_refresh_shen()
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


# --- the Shen: the stream, the debt and the duel -------------------------------

## What the valley says about the Shen, or "" when there is nothing to say.
func shen_text() -> String:
	return _shen_text.text if _shen_box.visible else ""


func stream_buttons() -> Array[Button]:
	return [_stream_pay, _stream_face, _stream_dig]


func debt_buttons() -> Array[Button]:
	return [_debt_part, _debt_all]


func duel_button() -> Button:
	return _duel_button


func _refresh_shen() -> void:
	var state := _game.state
	var stream := _game.stream()
	var duel := _game.duel_kind()
	var lines: PackedStringArray = []
	if stream == ChapterRules.Stream.DIVERTED:
		lines.append("Los Shen tienen desviado el arroyo: los campos dan la mitad hasta que el agua vuelva.")
	elif stream == ChapterRules.Stream.DIGGING:
		lines.append("Se abre otro cauce desde el manantial alto: faltan %s. Hasta entonces los campos dan la mitad." % Format.duration(state.stream_seconds_left))
	if state.debt > 0.0:
		lines.append("Les debes %s piedras.%s" % [Format.whole(state.debt), " %s exige el pago o la vena." % Words.HEIR if duel == Chapter.Duel.FOR_THE_DEBT else ""])
	elif duel == Chapter.Duel.REVENGE:
		lines.append("La deuda está saldada: les pagaste %s piedras. Puedes retar a %s para recuperarlas." % [Format.whole(state.debt_paid), Words.HEIR])
	_shen_box.visible = not lines.is_empty()
	_shen_text.text = "\n".join(lines)
	var diverted := stream == ChapterRules.Stream.DIVERTED
	for button in stream_buttons():
		button.visible = diverted
	_stream_pay.text = "Pagarles %s piedras para que abran el dique" % Format.whole(_game.stream_pay_cost())
	_stream_pay.disabled = state.stones < _game.stream_pay_cost()
	_stream_face.text = "Plantarte ante el dique  (sale bien el %s)" % Format.percent(_game.stream_chance().total)
	_stream_dig.text = "Abrir otro cauce: sin gasto ni riesgo, tarda %s h de juego" % Format.whole(_game.stream_dig_hours())
	var installment := minf(_game.debt_installment(), state.debt)
	_debt_part.visible = state.debt > installment
	_debt_part.text = "Abonar %s piedras" % Format.whole(installment)
	_debt_part.disabled = _game.debt_refusal(installment) != Chapter.Refusal.NONE
	_debt_all.visible = state.debt > 0.0
	_debt_all.text = "Pagar las %s piedras que faltan" % Format.whole(state.debt)
	_debt_all.disabled = _game.debt_refusal() != Chapter.Refusal.NONE
	_duel_button.visible = duel != Chapter.Duel.NONE
	_duel_button.text = ("Retar a %s por la deuda" if duel == Chapter.Duel.FOR_THE_DEBT else "Retar a %s para recuperar lo pagado") % Words.HEIR


func pay_stream() -> void:
	if _game.pay_stream() == Chapter.Refusal.NONE:
		SoundBoard.cue("coins")
		_tell("El arroyo vuelve", "Los Shen cuentan las piedras dos veces y abren el dique. El agua llega a los campos esa misma tarde.")
	refresh()


func dig_stream() -> void:
	if _game.dig_stream() == Chapter.Refusal.NONE:
		_tell("Otro cauce", "La familia sube al manantial alto con palas y cuerdas. El agua nueva tardará en llegar, pero no le deberá nada a nadie.")
	refresh()


## Stands before the dam, asking first when there is a panel to ask with.
func face_shen() -> void:
	if _game.stream_refusal() != Chapter.Refusal.NONE:
		return
	if panel == null:
		_face_shen()
		return
	var chance := _game.stream_chance()
	var lines: PackedStringArray = ["Probabilidad de que cedan: %s" % Format.percent(chance.total), ""]
	lines.append_array(Words.contest(chance, "Los hombres de los Shen"))
	lines.append("")
	lines.append("Cada pariente con la tarea de guardar el valle te suma fuerza. Si sale mal, quedarás con una lesión y el dique seguirá ahí.")
	panel.ask("Plantarte ante el dique", "\n".join(lines), "Ir", _face_shen, "Todavía no")


func _face_shen() -> void:
	var result := _game.face_shen()
	refresh()
	if not result.was_fought():
		return
	SoundBoard.cue("duel_won" if result.won else "duel_lost")
	if result.won:
		_tell("El arroyo vuelve", "Te plantas ante el dique y no te mueves. El capataz mira a los tuyos, mira a los suyos, y manda quitar las piedras.\n\nLa familia lo recordará: tu trato sube.")
	else:
		_tell("El dique sigue ahí", "No ceden, y la cosa acaba a golpes. Vuelves con una lesión y el arroyo sigue desviado.\n\nPuedes volver a intentarlo.")


func pay_debt(all: bool) -> void:
	var amount := 0.0 if all else minf(_game.debt_installment(), _game.state.debt)
	var paid := _game.pay_debt(amount) == Chapter.Refusal.NONE
	if paid:
		SoundBoard.cue("coins")
	if paid and _game.state.debt <= 0.0:
		_tell("Deuda saldada", "Los Shen reciben la última piedra sin dar las gracias. La familia ya no les debe nada.")
	refresh()


## Asks the heir for a duel, asking the player first when there is a panel.
func duel() -> void:
	var kind := _game.duel_kind()
	if kind == Chapter.Duel.NONE:
		return
	if panel == null:
		_duel()
		return
	var chance := _game.duel_chance()
	var lines: PackedStringArray = ["Probabilidad de ganar: %s" % Format.percent(chance.total), ""]
	lines.append_array(Words.contest(chance, Words.HEIR))
	lines.append("")
	if kind == Chapter.Duel.FOR_THE_DEBT:
		lines.append("Si ganas, la deuda queda saldada. Si pierdes, quedarás con una lesión y la deuda subirá %s piedras. Podrás volver a retarlo." % Format.whole(_game.duel_loss_debt()))
	else:
		lines.append("Si ganas, recuperas las %s piedras que pagaste. Si pierdes, quedarás con una lesión. Podrás volver a retarlo." % Format.whole(_game.state.debt_paid))
	lines.append("Un baño medicinal en curso y alguien de tus tíos que te obedezca te dan ventaja.")
	panel.ask("Duelo con %s" % Words.HEIR, "\n".join(lines), "Retarlo", _duel, "Todavía no")


func _duel() -> void:
	var result := _game.duel()
	refresh()
	if not result.was_fought():
		return
	SoundBoard.cue("duel_won" if result.won else "duel_lost")
	if not result.won:
		var lost := "%s te deja en el suelo delante de todo el valle. Quedas con una lesión." % Words.HEIR
		if result.debt_added > 0.0:
			lost += "\n\nLa deuda sube %s piedras." % Format.whole(result.debt_added)
		if result.injury.dropped_stage:
			lost += "\n\nEs tu tercera lesión seguida: has bajado una etapa."
		_tell("Duelo perdido", lost)
	elif result.kind == Chapter.Duel.FOR_THE_DEBT:
		_tell("Duelo ganado", "%s cae de rodillas delante de todo el valle. Se levanta, se sacude el polvo y dice lo que tiene que decir: los %s ya no deben nada." % [Words.HEIR, _game.state.family_name])
	else:
		_tell("Duelo ganado", "%s cae de rodillas delante de todo el valle. Esa tarde un criado de los Shen deja en tu puerta %s piedras, sin una palabra." % [Words.HEIR, Format.whole(result.stones_back)])


func _tell(title: String, body: String) -> void:
	if panel != null:
		panel.notice(title, body)


func _gives_line(building: BuildingRules.Building, level: int) -> String:
	match building:
		Building.VEIN:
			return "Puestos para cuidar la vena: %d. Cada nivel da uno más." % _game.task_slots(FamilyMember.Task.VEIN)
		Building.FIELDS:
			var dry := " Sin el arroyo dan la mitad." if _game.fields_share() < 1.0 else ""
			return "Puestos para trabajar los campos: %d. Cada nivel da uno más.%s" % [_game.task_slots(FamilyMember.Task.FIELDS), dry]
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
	_shen_box = VBoxContainer.new()
	_shen_box.add_theme_constant_override("separation", 6)
	column.add_child(_shen_box)
	_space(_shen_box, 14)
	_label(_shen_box, Style.SIZE_SMALL, Style.GOLD).text = "Los Shen"
	_rule(_shen_box)
	_shen_text = _label(_shen_box, Style.SIZE_SMALL)
	_stream_pay = _shen_button(pay_stream)
	_stream_face = _shen_button(face_shen)
	_stream_dig = _shen_button(dig_stream)
	_debt_part = _shen_button(pay_debt.bind(false))
	_debt_all = _shen_button(pay_debt.bind(true))
	_duel_button = _shen_button(duel)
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
	if map != null:
		map.visible = false
		_map_button.visible = false
	_event_view.visible = true
	_event_view.scroll_vertical = 0
	_show_event()


## Goes back to the valley.
func close_event() -> void:
	_shown = null
	_event_view.visible = false
	_main.visible = true
	refresh()


## Shows the valley as the 3D map, with its list a touch away.
func use_map(valley_map: ValleyMap) -> void:
	map = valley_map
	map.visible = false
	add_child(map)
	map.list_asked.connect(show_list)
	_map_button = Button.new()
	_map_button.text = "Ver el mapa"
	_map_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_map_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_map_button.offset_left = -220
	_map_button.offset_right = -16
	_map_button.offset_top = 16
	_map_button.offset_bottom = 70
	_map_button.visible = false
	_map_button.pressed.connect(show_map)
	add_child(_map_button)


## With a map, shows it in place of the list; without one, nothing changes.
func show_map() -> void:
	if map == null or _shown != null:
		return
	map.ensure_built()
	map.refresh()
	map.visible = true
	_map_button.visible = false
	_main.visible = false


## Shows the list of events and buildings in place of the map.
func show_list() -> void:
	if map == null:
		return
	map.visible = false
	map.close_card()
	_map_button.visible = true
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


func _shen_button(action: Callable) -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	button.pressed.connect(action)
	_shen_box.add_child(button)
	return button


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
