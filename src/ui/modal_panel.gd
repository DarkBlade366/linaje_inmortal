class_name ModalPanel
extends Control
## A message over the whole screen, with one or two buttons. Panels asked for
## while another is open wait their turn.

signal closed

var _queue: Array[Dictionary] = []
var _title: Label
var _body: Label
var _buttons: HBoxContainer
# Buttons of the open panel: the main one last. Buttons of earlier panels
# stay hidden in the row until the engine frees them at the end of the frame.
var _current_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var shade := ColorRect.new()
	shade.color = Color(Style.NIGHT, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_stylebox_override("panel", Style.sheet())
	center.add_child(box)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	box.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	margin.add_child(column)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_title.add_theme_color_override("font_color", Style.GOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)

	_body = Label.new()
	_body.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	_body.add_theme_constant_override("line_spacing", 8)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_body)

	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 16)
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(_buttons)


func is_open() -> bool:
	return visible


func title_text() -> String:
	return _title.text


func body_text() -> String:
	return _body.text


## Shows a message with a single button that closes it.
func notice(title: String, body: String, button: String = "Continuar") -> void:
	ask(title, body, button, Callable())


## Shows a message with a main button that runs [param on_accept], and an
## optional second button that only closes it.
func ask(title: String, body: String, accept: String, on_accept: Callable, decline: String = "", accept_enabled: bool = true) -> void:
	_queue.append({
		"title": title, "body": body, "accept": accept, "on_accept": on_accept,
		"decline": decline, "accept_enabled": accept_enabled,
	})
	if not visible:
		_show_next()


## Presses the main button of the open panel (false = the second button).
func press(accept: bool = true) -> void:
	if not visible:
		return
	if _current_buttons.is_empty():
		return
	var button := _current_buttons[-1] if accept else _current_buttons[0]
	if not button.disabled:
		button.pressed.emit()


func _show_next() -> void:
	for old_button in _current_buttons:
		old_button.visible = false
		old_button.queue_free()
	_current_buttons.clear()
	if _queue.is_empty():
		visible = false
		closed.emit()
		return
	var panel: Dictionary = _queue.pop_front()
	_title.text = panel["title"]
	_body.text = panel["body"]
	if panel["decline"] != "":
		_current_buttons.append(_button(panel["decline"], Callable(), true))
	_current_buttons.append(_button(panel["accept"], panel["on_accept"], panel["accept_enabled"]))
	for button in _current_buttons:
		_buttons.add_child(button)
	visible = true
	SoundBoard.cue("panel")


func _button(text: String, action: Callable, enabled: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.custom_minimum_size = Vector2(200, 72)
	button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	button.pressed.connect(func() -> void:
		if action.is_valid():
			action.call()
		_show_next()
	)
	return button
