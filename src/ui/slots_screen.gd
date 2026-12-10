class_name SlotsScreen
extends Control
## The three save slots, one card each over the darkened picture: a lamp
## (lit where a lineage plays), who plays there, how far and when, and what
## can be done there. Touching anywhere on a card does its main action.

signal play_pressed(slot: int)
signal start_pressed(slot: int)
signal erase_pressed(slot: int)
signal back_pressed

const SIZE_NAME := 30
const SIZE_PLACE := 19
const SIZE_WHEN := 16
const SIZE_SLOT := 15
const SIZE_ACTION := 30
const SIZE_ERASE := 18

## What each slot holds, in order. Set before the screen is shown.
var summaries: Array[SlotSummary] = []
## The slot whose game is open now (the last one played), or 0.
var current: int = 0
## For the names of the realms.
var table: RealmTable
## Now, for "jugada hace…".
var now: float = 0.0

var back_button: Button
## Each slot's card, lamp and buttons, by slot number. A slot has only the
## buttons it offers.
var cards: Dictionary = {}
var lamps: Dictionary = {}
var play_buttons: Dictionary = {}
var start_buttons: Dictionary = {}
var erase_buttons: Dictionary = {}
var _lines: Dictionary = {}
var _details: Dictionary = {}
var _whens: Dictionary = {}
var _highlight_box := MenuFrame.card_box(true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuFrame.backdrop(self)
	var column := MenuFrame.page(self)
	back_button = MenuFrame.back_button(column)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	MenuFrame.heading(column, "Partidas")
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 26)
	column.add_child(gap)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 22)
	column.add_child(list)
	for summary in summaries:
		_add_slot(list, summary)


## The big line of a slot: who plays there, or what is wrong with it.
func line_text(slot: int) -> String:
	return (_lines[slot] as Label).text if _lines.has(slot) else ""


## The line under it: where the lineage is, or what can be done.
func detail_text(slot: int) -> String:
	return (_details[slot] as Label).text if _details.has(slot) else ""


## When the game of a slot was last played.
func when_text(slot: int) -> String:
	return (_whens[slot] as Label).text if _whens.has(slot) else ""


## Whether a slot's card stands out as the last one played.
func is_highlighted(slot: int) -> bool:
	return cards.has(slot) and (cards[slot] as PanelContainer).get_theme_stylebox("panel") == _highlight_box


## What touching a card does: the action of its main button, or nothing.
func press_card(slot: int) -> void:
	if play_buttons.has(slot):
		play_pressed.emit(slot)
	elif start_buttons.has(slot):
		start_pressed.emit(slot)


func _add_slot(list: VBoxContainer, summary: SlotSummary) -> void:
	var slot := summary.slot
	var playable := summary.is_playable()
	var highlighted := slot == current and playable

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _highlight_box if highlighted else MenuFrame.card_box(false))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(_on_card_input.bind(slot))
	list.add_child(card)
	cards[slot] = card

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	var lamp := SoulLamp.new()
	lamp.burning = 1.0 if playable else 0.0
	lamp.custom_minimum_size = Vector2(84, 120)
	row.add_child(lamp)
	lamps[slot] = lamp

	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var heading := "RANURA %d" % slot
	if highlighted:
		heading += "  ·  ÚLTIMA JUGADA"
	MenuFrame.text(words, heading, SIZE_SLOT, Style.GOLD if highlighted else Style.GOLD_DEEP, Style.display())

	var line := ""
	var detail := ""
	var when := ""
	match summary.status:
		SlotSummary.Status.EMPTY:
			line = "Libre"
			detail = "Una lámpara apagada, esperando un linaje."
		SlotSummary.Status.READY, SlotSummary.Status.RECOVERED:
			line = summary.player_name
			detail = _place(summary)
			when = _when(summary)
			if summary.status == SlotSummary.Status.RECOVERED:
				when += " · recuperada del respaldo"
		SlotSummary.Status.DAMAGED:
			line = "Partida dañada"
			detail = "No se puede leer. Al empezar aquí se apartan sus archivos, sin borrarlos."
		SlotSummary.Status.NEWER_VERSION:
			line = "De una versión más nueva"
			detail = "Actualiza el juego para continuarla."
	_lines[slot] = MenuFrame.text(words, line, SIZE_NAME if playable else SIZE_NAME - 2, Style.INK if playable else Style.INK_DIM, Style.bold() if playable else Style.italic())
	_details[slot] = MenuFrame.text(words, detail, SIZE_PLACE if playable else SIZE_WHEN, Style.DULL_GOLD if playable else Style.INK_FAINT)
	if when != "":
		_whens[slot] = MenuFrame.text(words, when, SIZE_WHEN, Style.INK_FAINT)

	var actions := VBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	actions.custom_minimum_size = Vector2(130, 0)
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(actions)
	if playable:
		play_buttons[slot] = MenuFrame.word(actions, "Jugar", SIZE_ACTION, Style.GOLD)
		(play_buttons[slot] as Button).pressed.connect(func() -> void: play_pressed.emit(slot))
	if summary.status == SlotSummary.Status.EMPTY or summary.status == SlotSummary.Status.DAMAGED:
		start_buttons[slot] = MenuFrame.word(actions, "Empezar", SIZE_ACTION, Style.GOLD)
		(start_buttons[slot] as Button).pressed.connect(func() -> void: start_pressed.emit(slot))
	if playable or summary.status == SlotSummary.Status.DAMAGED:
		erase_buttons[slot] = MenuFrame.word(actions, "Borrar", SIZE_ERASE, Style.INK_DIM)
		(erase_buttons[slot] as Button).pressed.connect(func() -> void: erase_pressed.emit(slot))


# A touch on the card, outside its words, does its main action: on release,
# like a button.
func _on_card_input(event: InputEvent, slot: int) -> void:
	var released := false
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		released = click.button_index == MOUSE_BUTTON_LEFT and not click.pressed
	elif event is InputEventScreenTouch:
		released = not (event as InputEventScreenTouch).pressed
	if released:
		press_card(slot)


func _place(summary: SlotSummary) -> String:
	return place_of(summary, table)


func _when(summary: SlotSummary) -> String:
	return when_of(summary, now)


## Where the lineage of a slot is: "Temple del Cuerpo, etapa 3".
static func place_of(summary: SlotSummary, realms: RealmTable) -> String:
	var realm := realms.realm(summary.realm_order) if realms != null else null
	return "%s, etapa %d" % [realm.name, summary.stage] if realm != null else "Etapa %d" % summary.stage


## When a slot was last played, from that moment: "Jugada hace 2 h".
static func when_of(summary: SlotSummary, at: float) -> String:
	var away := at - summary.saved_at
	if away < 60.0:
		return "Jugada hace un momento"
	return "Jugada hace " + Format.duration(away)
