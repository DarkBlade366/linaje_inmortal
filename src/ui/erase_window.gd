class_name EraseWindow
extends Control
## Asks before erasing a game, in a window like the settings: the lamp of the
## game, who plays there, how far and when, a warning in ember, and two words,
## "Conservar" and "Borrar". Erasing puts the lamp out first; then the game is
## erased. It closes, keeping the game, with "Conservar", the cross, a touch
## outside the window or Escape.

signal confirmed(slot: int)

const OPEN_SECONDS := 0.18
const CLOSE_SECONDS := 0.12
## The window grows from this size as it opens.
const OPEN_FROM := 0.94
const WINDOW_WIDTH := 620.0
const LAMP_HEIGHT := 150.0
## How long the lamp takes to go out before the game is erased.
const GOING_OUT_SECONDS := 0.6
const WARNING := "Se borrará con todo su progreso. No se puede deshacer."
const DAMAGED_NAME := "Partida dañada"

var slot: int = 0
var lamp: SoulLamp
var name_label: Label
var place_label: Label
var when_label: Label
var warning_label: Label
var keep_button: Button
var erase_button: Button
var close_button: Button
var window: PanelContainer
var shade: ColorRect

var _open := false
var _erasing := false
var _tween: Tween
var _lamp_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	shade = ColorRect.new()
	shade.color = Color(Style.NIGHT, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_on_shade_input)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	window = PanelContainer.new()
	window.custom_minimum_size = Vector2(WINDOW_WIDTH, 0)
	window.add_theme_stylebox_override("panel", WindowFrame.box())
	window.resized.connect(func() -> void: window.pivot_offset = window.size / 2.0)
	center.add_child(window)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	window.add_child(column)

	var parts := WindowFrame.header(column, "Borrar partida")
	close_button = parts["cross"] as Button
	close_button.pressed.connect(close)

	lamp = SoulLamp.new()
	lamp.custom_minimum_size = Vector2(0, LAMP_HEIGHT)
	column.add_child(lamp)

	name_label = MenuFrame.text(column, "", Style.SIZE_HEADING, Style.INK, Style.bold(), true)
	place_label = MenuFrame.text(column, "", Style.SIZE_BODY, Style.DULL_GOLD, null, true)
	when_label = MenuFrame.text(column, "", Style.SIZE_SMALL, Style.INK_FAINT, null, true)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	column.add_child(gap)
	warning_label = MenuFrame.text(column, WARNING, Style.SIZE_BODY, Style.EMBER, null, true)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 72)
	column.add_child(buttons)
	keep_button = MenuFrame.word(buttons, "Conservar", Style.SIZE_MAIN_BUTTON, Style.GOLD)
	keep_button.pressed.connect(close)
	erase_button = MenuFrame.word(buttons, "Borrar", Style.SIZE_MAIN_BUTTON, Style.EMBER)
	erase_button.pressed.connect(_on_erase)


func is_open() -> bool:
	return _open


## Whether the lamp is going out, the game about to be erased.
func is_erasing() -> bool:
	return _erasing


## Asks about the game of that slot, read in summary, with where it is and when
## it was played as the slot cards put it.
func open(chosen: int, summary: SlotSummary, place: String, when: String) -> void:
	slot = chosen
	_erasing = false
	if _lamp_tween != null:
		_lamp_tween.kill()
	var playable := summary.is_playable()
	name_label.text = summary.player_name if playable else DAMAGED_NAME
	place_label.text = "Ranura %d · %s" % [chosen, place if playable else "No se puede leer"]
	when_label.text = when if playable else ""
	when_label.visible = when_label.text != ""
	lamp.burning = 1.0 if playable else 0.0
	for button: Button in [keep_button, erase_button, close_button]:
		button.disabled = false
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_animate(1.0, 1.0, OPEN_SECONDS, Vector2.ONE * OPEN_FROM, 0.0)


## Closes, keeping the game. Not while the lamp is going out: by then the
## game is being erased.
func close() -> void:
	if not _open or _erasing:
		return
	_shut()


## Puts the lamp out at once and erases, as when it has gone out by itself.
func finish_erasing() -> void:
	if not _erasing:
		return
	_erasing = false
	if _lamp_tween != null:
		_lamp_tween.kill()
	lamp.burning = 0.0
	_shut()
	confirmed.emit(slot)


func _on_erase() -> void:
	if not _open or _erasing:
		return
	_erasing = true
	for button: Button in [keep_button, erase_button, close_button]:
		button.disabled = true
	if lamp.burning <= 0.0:
		finish_erasing()
		return
	_lamp_tween = create_tween()
	_lamp_tween.tween_property(lamp, "burning", 0.0, GOING_OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_lamp_tween.tween_callback(finish_erasing)


func _shut() -> void:
	_open = false
	# Fading away it no longer takes touches: what is under it is free.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_animate(0.0, OPEN_FROM, CLOSE_SECONDS, Vector2.ONE, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _on_shade_input(event: InputEvent) -> void:
	if WindowFrame.touches_outside(event):
		close()


func _animate(alpha: float, scale_to: float, seconds: float, scale_from: Vector2, alpha_from: float) -> void:
	if _tween != null:
		_tween.kill()
	modulate.a = alpha_from
	window.scale = scale_from
	shade.mouse_filter = Control.MOUSE_FILTER_STOP if _open else Control.MOUSE_FILTER_IGNORE
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", alpha, seconds)
	_tween.tween_property(window, "scale", Vector2.ONE * scale_to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if alpha == 0.0:
		_tween.chain().tween_callback(func() -> void: visible = false)
