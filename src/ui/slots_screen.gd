class_name SlotsScreen
extends Control
## The three save slots, one under the other: who plays in each and how far
## they are, with what can be done there.

signal play_pressed(slot: int)
signal start_pressed(slot: int)
signal erase_pressed(slot: int)
signal back_pressed

## What each slot holds, in order. Set before the screen is shown.
var summaries: Array[SlotSummary] = []
## The slot whose game is open now, or 0.
var current: int = 0
## For the names of the realms.
var table: RealmTable
## Now, for "jugada hace…".
var now: float = 0.0

var back_button: Button
## Buttons of each slot, by slot number. A slot has only the ones it offers.
var play_buttons: Dictionary = {}
var start_buttons: Dictionary = {}
var erase_buttons: Dictionary = {}
var _lines: Dictionary = {}
var _details: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	margin.add_theme_constant_override("margin_top", 110)
	margin.add_theme_constant_override("margin_bottom", 90)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)
	_label(column, "Partidas", 44, Style.GOLD, Style.display())
	_space(column, 40)
	for index in summaries.size():
		if index > 0:
			column.add_child(_rule())
		_add_slot(column, summaries[index])
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	back_button = _word(column, "Volver", 25, Style.INK_DIM)
	back_button.pressed.connect(func() -> void: back_pressed.emit())


## The big line of a slot: who plays there, or what is wrong with it.
func line_text(slot: int) -> String:
	return (_lines[slot] as Label).text if _lines.has(slot) else ""


## The small line under it: where, and when it was played.
func detail_text(slot: int) -> String:
	return (_details[slot] as Label).text if _details.has(slot) else ""


func _add_slot(column: VBoxContainer, summary: SlotSummary) -> void:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 2)
	column.add_child(block)
	_space(block, 18)
	var heading := "Ranura %d" % summary.slot
	if summary.slot == current and summary.is_playable():
		heading += " · la que juegas"
	_label(block, heading, Style.SIZE_TINY, Style.INK_FAINT, Style.regular())
	var line := ""
	var detail := ""
	match summary.status:
		SlotSummary.Status.EMPTY:
			line = "Libre"
		SlotSummary.Status.READY, SlotSummary.Status.RECOVERED:
			line = summary.player_name
			detail = _where(summary)
			if summary.status == SlotSummary.Status.RECOVERED:
				detail += " · recuperada del respaldo"
		SlotSummary.Status.DAMAGED:
			line = "Partida dañada"
			detail = "No se puede leer. Al empezar aquí se apartan sus archivos, sin borrarlos."
		SlotSummary.Status.NEWER_VERSION:
			line = "De una versión más nueva"
			detail = "Actualiza el juego para continuarla."
	var playable := summary.is_playable()
	_lines[summary.slot] = _label(block, line, 30, Style.INK if playable else Style.INK_DIM, Style.display() if playable else Style.italic())
	if detail != "":
		_details[summary.slot] = _label(block, detail, 18, Style.INK_DIM, Style.italic())
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 40)
	block.add_child(actions)
	var slot := summary.slot
	if playable:
		play_buttons[slot] = _word(actions, "Jugar", 26, Style.GOLD)
		(play_buttons[slot] as Button).pressed.connect(func() -> void: play_pressed.emit(slot))
	if summary.status == SlotSummary.Status.EMPTY or summary.status == SlotSummary.Status.DAMAGED:
		start_buttons[slot] = _word(actions, "Empezar aquí", 26, Style.GOLD)
		(start_buttons[slot] as Button).pressed.connect(func() -> void: start_pressed.emit(slot))
	if playable or summary.status == SlotSummary.Status.DAMAGED:
		erase_buttons[slot] = _word(actions, "Borrar", 20, Color(Style.EMBER, 0.85))
		(erase_buttons[slot] as Button).pressed.connect(func() -> void: erase_pressed.emit(slot))
	_space(block, 14)


func _where(summary: SlotSummary) -> String:
	var realm := table.realm(summary.realm_order) if table != null else null
	var place := "%s, etapa %d" % [realm.name, summary.stage] if realm != null else "Etapa %d" % summary.stage
	var away := now - summary.saved_at
	if away < 60.0:
		return place + " · jugada hace un momento"
	return place + " · jugada hace " + Format.duration(away)


func _rule() -> Control:
	var rule := ColorRect.new()
	rule.color = Color(Style.INK_FAINT, 0.5)
	rule.custom_minimum_size = Vector2(0, 1)
	return rule


func _word(parent: Control, text: String, font_size: int, color: Color) -> Button:
	var button := Style.word_button(text, font_size, color, false)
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
