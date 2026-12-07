class_name FamilyScreen
extends Control
## The family: the list of relatives and, when one is chosen, their sheet.
## The flame is never written here: it is the one thing the player has to
## find out.

const SHEET_NONE := 0
## How many lines of history the sheet shows.
const HISTORY_SHOWN := 6

var _game: Game
var _table: RealmTable
var _family_rules: FamilyRules
var _cultivation: Cultivation
var _tasks_stage: int

var _list: ScrollContainer
var _sheet: ScrollContainer
var _title: Label
var _subtitle: Label
var _standing: Label
var _rows: Dictionary[int, Button] = {}
var _row_stage: Dictionary[int, Label] = {}
var _row_bar: Dictionary[int, ProgressBar] = {}
var _row_note: Dictionary[int, Label] = {}
var _row_report: Dictionary[int, Label] = {}
var _shown_id: int = SHEET_NONE
var _back_button: Button
var _sheet_name: Label
var _sheet_role: Label
var _sheet_stage: Label
var _sheet_bar: ProgressBar
var _sheet_qi: Label
var _sheet_state: Label
var _sheet_facts: Label
var _sheet_traits: Label
var _sheet_lamp: Label
var _elder_box: VBoxContainer
var _elder_text: Label
var _talk_button: Button
var _pact_button: Button
var _elder_note: Label
## Set by whoever shows this screen, to ask before something that cannot be undone.
var panel: ModalPanel
## What the elders say. Loaded with the screen.
var talks := TalkLines.load_from_file()
var _sheet_history: Label
var _recognize_button: Button
var _recognize_note: Label
var _sheet_task: Label
var _task_buttons: Dictionary[int, Button] = {}
var _heal_button: Button
var _bath_button: Button
var _request_box: VBoxContainer
var _request_text: Label
var _grant_button: Button
var _request_note: Label


func _init(game: Game, table: RealmTable, rules: GameRules, family_rules: FamilyRules) -> void:
	_game = game
	_table = table
	_family_rules = family_rules
	_cultivation = Cultivation.new(table, rules)
	_tasks_stage = rules.unlock_progress[Unlocks.Feature.TASKS]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_list()
	_build_sheet()
	close_member()
	refresh()


# --- what the player does ---------------------------------------------------

## Opens the sheet of that relative. Does nothing when there is no such one.
func open_member(id: int) -> void:
	if _game.state.member(id) == null:
		return
	_shown_id = id
	_list.visible = false
	_sheet.visible = true
	_sheet.scroll_vertical = 0
	refresh()


func close_member() -> void:
	_shown_id = SHEET_NONE
	_sheet.visible = false
	_list.visible = true


## Id of the relative whose sheet is open, or [constant SHEET_NONE].
func shown_member() -> int:
	return _shown_id


func row(id: int) -> Button:
	return _rows.get(id)


func row_count() -> int:
	return _rows.size()


## Everything written on the open sheet, for whoever needs to read it whole.
func sheet_text() -> String:
	if _shown_id == SHEET_NONE:
		return ""
	var parts: PackedStringArray = []
	for label: Label in [_sheet_name, _sheet_role, _sheet_stage, _sheet_qi, _sheet_state, _sheet_facts, _sheet_task, _sheet_traits, _sheet_lamp, _sheet_history]:
		if label.visible and not label.text.is_empty():
			parts.append(label.text)
	return "\n".join(parts)


func row_text(id: int) -> String:
	if not _rows.has(id):
		return ""
	var parts: PackedStringArray = [_rows[id].text, _row_stage[id].text, _row_note[id].text]
	if _row_report[id].visible:
		parts.append(_row_report[id].text)
	return "\n".join(parts)


# --- drawing the state ------------------------------------------------------

func refresh() -> void:
	_title.text = "Familia %s" % _game.state.family_name
	_subtitle.text = "Cabeza de familia: %s · %d parientes" % [_game.state.player_full_name(), _game.state.family.size()]
	_standing.text = "Poder de la familia: %s" % Words.marks(_game.family_power())
	if _game.is_open(Unlocks.Feature.ELDERS):
		_standing.text += "\n" + Words.authority(_game.authority())
	for member in _game.state.family:
		if not _rows.has(member.id):
			continue
		_row_stage[member.id].text = Words.stage_line(member, _table)
		if member.cultivates and member.is_working():
			_row_stage[member.id].text += "  ·  %s" % Words.task_doing(member.task)
		_row_note[member.id].text = _state_text(member, " · ")
		_row_note[member.id].visible = not _row_note[member.id].text.is_empty()
		_fill_bar(_row_bar[member.id], member)
		# The list only carries a report that says something; the sheet also
		# says when there is none yet.
		var known := _game.progress_verdict(member.id) != FamilyRules.Verdict.UNKNOWN
		_row_report[member.id].text = _report_text(member) if known else ""
		_row_report[member.id].visible = not _row_report[member.id].text.is_empty()
	if _shown_id != SHEET_NONE:
		_refresh_sheet(_game.state.member(_shown_id))


func _refresh_sheet(member: FamilyMember) -> void:
	if member == null:
		close_member()
		return
	var character := member.character
	_sheet_name.text = _full_name(member)
	_sheet_role.text = "%s · %s" % [Words.role(member), Words.years(member.age)]
	_sheet_stage.text = Words.stage_line(member, _table)
	_fill_bar(_sheet_bar, member)
	var cost := _cultivation.stage_cost(character)
	_sheet_qi.visible = member.cultivates
	if cost > 0:
		_sheet_qi.text = "%s / %s de qi" % [Format.whole(floorf(character.qi)), Format.whole(cost)]
	else:
		_sheet_qi.text = "Ya no avanza."
	_sheet_state.text = _state_text(member, "\n")
	_sheet_state.visible = not _sheet_state.text.is_empty()
	var facts: PackedStringArray = []
	facts.append("Raíz espiritual: %s" % (Words.talent(character.talent) if member.talent_known else "sin revelar"))
	if member.cultivates:
		facts.append("Fundamento: %d" % roundi(character.foundation()))
		facts.append("Poder: %s" % Words.marks(_game.power_of(member.id)))
	facts.append("Lealtad: %d" % roundi(member.loyalty))
	if not _report_text(member).is_empty():
		facts.append("Informe: %s" % _report_text(member))
	_sheet_facts.text = "\n".join(facts)
	var traits: PackedStringArray = []
	for one in member.traits:
		traits.append("%s. %s" % [Words.trait_name(member, one), Words.trait_meaning(one)])
	_sheet_traits.text = "\n\n".join(traits)
	_refresh_tasks(member)
	_refresh_elder(member)
	_refresh_request(member)
	_heal_button.visible = character.is_injured()
	_heal_button.text = "Curar su lesión con %s hierbas" % Format.whole(_game.heal_cost())
	_heal_button.disabled = _game.heal_refusal(member.id) != TaskRules.Refusal.NONE
	_bath_button.visible = _game.is_open(Unlocks.Feature.BATHS) and member.cultivates
	_bath_button.disabled = _game.bath_refusal(member.id) != TaskRules.Refusal.NONE
	if member.bath_seconds_left > 0.0:
		_bath_button.text = "En el baño medicinal: queda %s (qi + %s)" % [Format.duration(member.bath_seconds_left), Format.percent(_game.bath_bonus())]
	else:
		_bath_button.text = "Darle un baño medicinal: %s hierbas, qi + %s durante %s" % [Format.whole(_game.bath_cost()), Format.percent(_game.bath_bonus()), Format.duration(_game.bath_seconds())]
	if _game.state.hall_repaired:
		_sheet_lamp.text = "Su lámpara arde %s en el Salón." % Words.lamp(_family_rules.lamp_of(character.flame)).to_lower()
	else:
		_sheet_lamp.text = "Su lámpara arde en el Salón, pero está en tan mal estado que no se distingue cuánto."
	var lines: PackedStringArray = []
	for index in range(member.history.size() - 1, maxi(member.history.size() - 1 - HISTORY_SHOWN, -1), -1):
		lines.append(Words.flame_note(member, member.history[index]))
	_sheet_history.text = "\n".join(lines) if not lines.is_empty() else "Todavía no ha pasado nada que la cambie."
	var refusal := _game.recognition_refusal(member.id)
	_recognize_button.disabled = refusal != Flames.Refusal.NONE
	_recognize_note.text = Words.recognition_refusal(refusal)
	_recognize_note.visible = not _recognize_note.text.is_empty()


# What an elder demands and the ways to win them over. Hidden until the
# player can deal with the elders.
func _refresh_elder(member: FamilyMember) -> void:
	_elder_box.visible = member.elder != FamilyMember.Elder.NONE and _game.is_open(Unlocks.Feature.ELDERS)
	if not _elder_box.visible:
		return
	var rules := _game.authority_rules()
	var lines: PackedStringArray = []
	lines.append(Words.standing(_game.elder_standing(member.id)))
	lines.append("Exige %d de autoridad. Tienes %d." % [roundi(_game.elder_demand(member.id)), roundi(_game.authority().total())])
	lines.append("")
	if member.role == FamilyMember.Role.UNCLE:
		lines.append(("Demostración: ya alcanzaste su etapa, y exige %d menos." if member.demonstrated else "Demostración: cuando alcances su etapa exigirá %d menos.") % roundi(rules.demonstration))
	if member.elder == FamilyMember.Elder.HIGHER_UNCLE:
		match member.pact:
			FamilyMember.Pact.NONE:
				lines.append("Pacto: quiere encargarse de la vena y quedarse ahí. Mientras se cumpla exigirá %d menos." % roundi(rules.pact))
			FamilyMember.Pact.KEPT:
				lines.append("Pacto en pie: cuida la vena y exige %d menos. Darle otra tarea lo rompe para siempre." % roundi(rules.pact))
			FamilyMember.Pact.BROKEN:
				lines.append("Rompiste el pacto: exige %d más." % roundi(rules.pact_broken))
	if member.elder == FamilyMember.Elder.GREAT_UNCLE:
		if _game.shares_goal(member.id):
			lines.append("Meta compartida: ve al linaje levantarse, y exige %d menos." % roundi(rules.shared_goal))
		else:
			lines.append("Meta compartida: con el Salón reparado y tú en la etapa %d, exigirá %d menos." % [rules.shared_goal_stage, roundi(rules.shared_goal)])
	lines.append("Favor: te debe uno, y eso sube tu autoridad ante todos." if member.favor_owed else "Favor: si le curas una lesión con hierbas o le das los materiales de su ruptura, te lo deberá.")
	if member.wait_demand > 0.0:
		lines.append("Espera: aguardó sus materiales sin obedecerte, y exige %d más." % roundi(member.wait_demand))
	if member.surpassed:
		lines.append("Rompió el reino sin obedecerte: exige %d más." % roundi(rules.surpassed))
	lines.append("Vínculo: %d conversaciones. Cada %d exige %d menos, hasta %d. Ahora: %d menos." % [member.talks, rules.talks_per_step, roundi(rules.bond_step), roundi(rules.bond_max), roundi(_game.elder_bond(member.id))])
	_elder_text.text = "\n".join(lines)
	var talk := _game.talk_refusal(member.id)
	_talk_button.disabled = talk != Elders.Refusal.NONE
	var pact := _game.pact_refusal(member.id)
	_pact_button.visible = member.elder == FamilyMember.Elder.HIGHER_UNCLE and member.pact == FamilyMember.Pact.NONE
	_pact_button.disabled = pact != Elders.Refusal.NONE
	var notes: PackedStringArray = []
	for why: Elders.Refusal in [talk, pact]:
		if not Words.elder_refusal(why).is_empty():
			notes.append(Words.elder_refusal(why))
	_elder_note.text = " ".join(notes)
	_elder_note.visible = not notes.is_empty()


# A relative at the peak of the realm asks for the materials to break through.
func _refresh_request(member: FamilyMember) -> void:
	_request_box.visible = _game.asks_breakthrough(member)
	if not _request_box.visible:
		return
	var lines: PackedStringArray = []
	lines.append("Completó la última etapa y te pide los materiales de la ruptura: %s piedras y %d raíces de niebla, los mismos que pide la tuya. La intentaría ahora mismo." % [Format.whole(_game.breakthrough_cost_stones(member.id)), _game.breakthrough_cost_roots(member.id)])
	lines.append("Sus posibilidades dependen de su llama, su fundamento y su raíz. Si falla se pierden las piedras y %d de las raíces, y se lleva una lesión." % _game.breakthrough_roots_lost(member.id))
	if member.waiting_days == 0:
		lines.append("Cada día entero de espera le pesa en la llama.")
	else:
		lines.append("Lleva %s esperando, y cada uno le pesa en la llama." % ("1 día" if member.waiting_days == 1 else "%d días" % member.waiting_days))
	if member.elder != FamilyMember.Elder.NONE:
		var rules := _game.authority_rules()
		if not member.favor_owed:
			lines.append("Dárselos es un favor que te deberá.")
		if _game.elder_standing(member.id) != Elders.Standing.OBEYS:
			lines.append("Como todavía no te obedece, cada día de espera exigirá %d más, hasta %d; y si lo logra, %d más." % [roundi(rules.wait_per_day), roundi(rules.wait_max), roundi(rules.surpassed)])
	_request_text.text = "\n".join(lines)
	var refusal := _game.breakthrough_refusal(member.id)
	_grant_button.disabled = refusal != BreakthroughResult.Refusal.NONE
	_request_note.text = Words.breakthrough_refusal(refusal)
	_request_note.visible = not _request_note.text.is_empty()


## Gives the relative of the open sheet the materials, asking first when
## there is a panel to ask with.
func grant_shown() -> void:
	if _shown_id == SHEET_NONE or _game.breakthrough_refusal(_shown_id) != BreakthroughResult.Refusal.NONE:
		return
	var id := _shown_id
	if panel == null:
		_grant(id)
		return
	panel.ask("Darle los materiales", "Se gastan %s piedras y, según salga, de %d a %d raíces de niebla. Lo intenta en este momento y no se puede deshacer." % [Format.whole(_game.breakthrough_cost_stones(id)), _game.breakthrough_roots_lost(id), _game.breakthrough_cost_roots(id)], "Dárselos", _grant.bind(id), "Que espere")


func _grant(id: int) -> void:
	var member := _game.state.member(id)
	var result := _game.grant_breakthrough(id)
	refresh()
	if result.was_attempted():
		SoundBoard.cue("breakthrough_won" if result.success else "breakthrough_lost")
	if not result.was_attempted() or panel == null:
		return
	var who := _full_name(member)
	if result.success:
		var text := "%s rompió el límite del reino: la familia tiene a alguien más en %s. Todos lo vieron." % [who, _realm_name(member)]
		if result.root_forged:
			text += "\n\nSu raíz espiritual se forjó de nuevo: ahora es %s." % Words.talent(member.character.talent)
		panel.notice("Ruptura lograda", text, "Cerrar")
		return
	var text := "El qi de %s se dispersó antes de asentarse. Se perdieron %s piedras y %d de las raíces de niebla, y carga con una lesión." % [who, Format.whole(result.stones_spent), result.roots_spent]
	if result.injury.dropped_stage:
		text += "\n\nEra su tercera lesión seguida: bajó una etapa."
	else:
		text += "\n\nCuando se cure volverá a pedirlo."
	panel.notice("Ruptura fallida", text, "Cerrar")


func grant_button() -> Button:
	return _grant_button


## What the open sheet says about the breakthrough that relative asks for,
## or "" when they ask for none.
func request_text() -> String:
	return _request_text.text if _request_box.visible else ""


func request_note() -> String:
	return _request_note.text if _request_box.visible and _request_note.visible else ""


func _realm_name(member: FamilyMember) -> String:
	var realm := _table.realm(member.character.realm_order)
	return realm.name if realm != null else "el reino siguiente"


# What the progress report says of that relative, once it is open and they
# can still advance.
func _report_text(member: FamilyMember) -> String:
	if not member.cultivates or not _game.is_open(Unlocks.Feature.PROGRESS_REPORT):
		return ""
	if _cultivation.stage_cost(member.character) == 0 or _cultivation.is_at_realm_peak(member.character):
		return ""
	return Words.verdict(_game.progress_verdict(member.id))


## Has the day's conversation with the elder of the open sheet.
func talk_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	var member := _game.state.member(_shown_id)
	if _game.talk(_shown_id) == Elders.Refusal.NONE and panel != null:
		panel.notice(_full_name(member), talks.line(member.elder, member.talks), "Cerrar")
	refresh()


## Agrees the pact of the vein with the elder of the open sheet.
func pact_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	_game.make_pact(_shown_id)
	refresh()


func talk_button() -> Button:
	return _talk_button


func pact_button() -> Button:
	return _pact_button


## What the open sheet says about dealing with that elder, or "" when it
## says nothing.
func elder_text() -> String:
	return _elder_text.text if _elder_box.visible else ""


func elder_note() -> String:
	return _elder_note.text if _elder_box.visible and _elder_note.visible else ""


## The line under the title: the family's power and, once it shows, the
## player's authority.
func standing_text() -> String:
	return _standing.text


func _refresh_tasks(member: FamilyMember) -> void:
	var tasks_open := _game.is_open(Unlocks.Feature.TASKS)
	if not member.cultivates:
		_sheet_task.text = "Todavía no puede trabajar."
	elif not tasks_open:
		_sheet_task.text = "%s. %s

Podrás repartir las tareas en la etapa %d." % [Words.task_doing(member.task), Words.task_meaning(member.task), _tasks_stage]
	else:
		var note := "" if not member.is_working() else " Mientras tanto cultiva a la mitad."
		_sheet_task.text = "%s. %s%s" % [Words.task_doing(member.task), Words.task_meaning(member.task), note]
	for task: int in _task_buttons:
		var button := _task_buttons[task]
		var which := task as FamilyMember.Task
		button.visible = tasks_open and member.cultivates
		var slots := _game.task_slots(which)
		var places := "" if slots == TaskRules.UNLIMITED else "  (%d de %d)" % [_game.state.count_on(which), slots]
		var mark := "●  " if member.task == which else "○  "
		button.text = "%s%s%s" % [mark, Words.task(which), places]
		button.disabled = member.task == which or _game.task_refusal(member.id, which) != TaskRules.Refusal.NONE
		# The task they have reads as chosen, not as unavailable.
		button.add_theme_color_override("font_disabled_color", Style.GOLD if member.task == which else Style.INK_FAINT)
		button.tooltip_text = Words.refusal(_game.task_refusal(member.id, which))


## Gives the relative of the open sheet that task.
func choose_task(task: FamilyMember.Task) -> void:
	if _shown_id == SHEET_NONE:
		return
	if panel != null and _game.would_break_pact(_shown_id, task) and _game.task_refusal(_shown_id, task) == TaskRules.Refusal.NONE:
		var id := _shown_id
		var rules := _game.authority_rules()
		var warning := "Tiene tu palabra de que seguiría en la vena. Si le das otra tarea, el pacto se rompe para siempre: exigirá %d más y perderás %d de trato." % [roundi(rules.pact_broken), roundi(rules.broken_pact_dealing)]
		panel.ask("Romper el pacto", warning, "Darle otra tarea", func() -> void:
			_game.assign_task(id, task)
			refresh(), "Dejar la vena como está")
		return
	_game.assign_task(_shown_id, task)
	refresh()


## Heals the relative of the open sheet with herbs.
func heal_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.heal(_shown_id) == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	refresh()


## Gives the relative of the open sheet a medicinal bath.
func bathe_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.bathe(_shown_id) == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	refresh()


## Recognises the relative of the open sheet before the family.
func recognize_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.recognize(_shown_id) == Flames.Refusal.NONE:
		SoundBoard.cue("recognize")
	refresh()


func recognize_button() -> Button:
	return _recognize_button


func recognize_note() -> String:
	return _recognize_note.text if _recognize_note.visible else ""


## The lines of history written on the open sheet, latest first.
func history_text() -> String:
	return _sheet_history.text


func task_button(task: FamilyMember.Task) -> Button:
	return _task_buttons.get(task)


func heal_button() -> Button:
	return _heal_button


func bath_button() -> Button:
	return _bath_button


# What is happening to a relative right now, when it is worth telling.
func _state_text(member: FamilyMember, separator: String) -> String:
	var parts: PackedStringArray = []
	var character := member.character
	if not member.cultivates:
		return ""
	if character.is_injured():
		parts.append("Lesión: %s" % Format.duration(character.injury_seconds_left))
	if _game.asks_breakthrough(member):
		parts.append("Pide los materiales para romper el reino")
	elif _cultivation.is_at_realm_peak(character):
		parts.append("En la cima del reino: pedirá la ruptura cuando se cure")
	elif _cultivation.stage_cost(character) > 0:
		match _family_rules.mood_of(character.pace):
			FamilyRules.Mood.BOTTLENECK:
				parts.append("Pasa por un cuello de botella")
			FamilyRules.Mood.INSIGHT:
				parts.append("Tuvo una iluminación")
	return separator.join(parts)


func _fill_bar(bar: ProgressBar, member: FamilyMember) -> void:
	var cost := _cultivation.stage_cost(member.character)
	bar.visible = member.cultivates and cost > 0
	if bar.visible:
		bar.max_value = cost
		bar.value = member.character.qi


func _full_name(member: FamilyMember) -> String:
	return ("%s %s" % [_game.state.family_name, member.character.name]).strip_edges()


# --- building the screen ----------------------------------------------------

func _build_list() -> void:
	_list = _scroll()
	var column := _column(_list)
	_title = _label(column, Style.SIZE_TITLE)
	_subtitle = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	_standing = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	var group := ""
	for member in _game.state.family:
		if Words.role_group(member.role) != group:
			group = Words.role_group(member.role)
			_space(column, 10)
			_label(column, Style.SIZE_SMALL, Style.GOLD).text = group
			_rule(column)
		_build_row(column, member)


func _build_row(column: VBoxContainer, member: FamilyMember) -> void:
	var button := Button.new()
	button.text = "%s  ·  %s, %s  ›" % [_full_name(member), Words.role(member).to_lower(), Words.years(member.age)]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	Style.make_plain(button)
	button.add_theme_color_override("font_color", Style.INK)
	button.pressed.connect(open_member.bind(member.id))
	column.add_child(button)
	_rows[member.id] = button
	_row_stage[member.id] = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	_row_bar[member.id] = _bar(column, 5)
	_row_note[member.id] = _label(column, Style.SIZE_TINY, Style.EMBER)
	_row_report[member.id] = _label(column, Style.SIZE_TINY, Style.INK_DIM)
	_space(column, 6)


func _build_sheet() -> void:
	_sheet = _scroll()
	var column := _column(_sheet)
	_back_button = Button.new()
	_back_button.text = "‹  Familia"
	_back_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_back_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(_back_button)
	_back_button.pressed.connect(close_member)
	column.add_child(_back_button)
	_sheet_name = _label(column, Style.SIZE_TITLE)
	_sheet_role = _label(column, Style.SIZE_BODY, Style.GOLD)
	_rule(column)
	_sheet_stage = _label(column, Style.SIZE_BODY)
	_sheet_bar = _bar(column, 10)
	_sheet_qi = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	_sheet_state = _label(column, Style.SIZE_SMALL, Style.EMBER)
	_heal_button = Button.new()
	_heal_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_heal_button.pressed.connect(heal_shown)
	column.add_child(_heal_button)
	_bath_button = Button.new()
	_bath_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_bath_button.pressed.connect(bathe_shown)
	column.add_child(_bath_button)
	_request_box = VBoxContainer.new()
	_request_box.add_theme_constant_override("separation", 6)
	column.add_child(_request_box)
	_space(_request_box, 8)
	_label(_request_box, Style.SIZE_SMALL, Style.GOLD).text = "Pide romper el reino"
	_rule(_request_box)
	_request_text = _label(_request_box, Style.SIZE_SMALL)
	_grant_button = Button.new()
	_grant_button.text = "Darle los materiales"
	_grant_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_grant_button.pressed.connect(grant_shown)
	_request_box.add_child(_grant_button)
	_request_note = _label(_request_box, Style.SIZE_TINY, Style.INK_DIM)
	_space(column, 14)
	_sheet_facts = _label(column, Style.SIZE_BODY)
	_space(column, 14)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Tarea"
	_rule(column)
	_sheet_task = _label(column, Style.SIZE_BODY)
	for task in range(FamilyMember.Task.size()):
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		Style.make_plain(button)
		button.add_theme_color_override("font_color", Style.INK)
		button.add_theme_color_override("font_disabled_color", Style.INK_FAINT)
		button.pressed.connect(choose_task.bind(task))
		column.add_child(button)
		_task_buttons[task] = button
	_space(column, 14)
	_elder_box = VBoxContainer.new()
	_elder_box.add_theme_constant_override("separation", 6)
	column.add_child(_elder_box)
	_label(_elder_box, Style.SIZE_SMALL, Style.GOLD).text = "Trato"
	_rule(_elder_box)
	_elder_text = _label(_elder_box, Style.SIZE_SMALL)
	_talk_button = Button.new()
	_talk_button.text = "Conversar"
	_talk_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_talk_button.pressed.connect(talk_shown)
	_elder_box.add_child(_talk_button)
	_pact_button = Button.new()
	_pact_button.text = "Proponer el pacto de la vena"
	_pact_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_pact_button.pressed.connect(pact_shown)
	_elder_box.add_child(_pact_button)
	_elder_note = _label(_elder_box, Style.SIZE_TINY, Style.INK_DIM)
	_space(_elder_box, 14)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Carácter"
	_rule(column)
	_sheet_traits = _label(column, Style.SIZE_BODY)
	_space(column, 14)
	_label(column, Style.SIZE_SMALL, Style.GOLD).text = "Llama"
	_rule(column)
	_sheet_lamp = _label(column, Style.SIZE_SMALL, Style.INK_DIM)
	_sheet_history = _label(column, Style.SIZE_SMALL)
	_space(column, 6)
	_recognize_button = Button.new()
	_recognize_button.text = "Reconocer ante la familia"
	_recognize_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_recognize_button.pressed.connect(recognize_shown)
	column.add_child(_recognize_button)
	_recognize_note = _label(column, Style.SIZE_TINY, Style.INK_DIM)


func back_button() -> Button:
	return _back_button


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


func _bar(column: VBoxContainer, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	column.add_child(bar)
	return bar


func _rule(column: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(Style.GOLD, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	column.add_child(line)


func _space(column: VBoxContainer, height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	column.add_child(gap)
