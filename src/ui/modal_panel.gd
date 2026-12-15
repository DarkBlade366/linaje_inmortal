class_name ModalPanel
extends Control
## A message over the whole screen, with one or two buttons. Panels asked for
## while another is open wait their turn.
##
## It is a card of dark wood with a gold rim: a picture on top when it has
## one (a painted icon, or a face), the title in the display letters, a thin
## line, the words, and wooden buttons. What a person says (see [method
## say]) is written in italics.

signal closed

var _queue: Array[Dictionary] = []
## The side of the round picture on top.
const PICTURE := 112.0
const WIDTH := 620.0

var _title: Label
var _body: Label
# The body again, for words with the fist of Power drawn in them (Words.FIST).
var _rich_body: RichTextLabel
var _picture: IconDisc
var _buttons: HBoxContainer
# Choices of a menu, one under the other.
var _choices: VBoxContainer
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
	box.name = "Card"
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_stylebox_override("panel", card_box())
	center.add_child(box)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	box.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)

	_picture = IconDisc.new("", "", PICTURE)
	_picture.name = "Picture"
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.custom_minimum_size = Vector2(PICTURE, PICTURE)
	_picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_picture.visible = false
	column.add_child(_picture)

	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_override("font", Style.display())
	_title.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_title.add_theme_color_override("font_color", Style.CREAM_GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)

	var rule := HSeparator.new()
	var rule_line := StyleBoxLine.new()
	rule_line.color = Color(Style.GOLD, 0.35)
	rule_line.thickness = 2
	rule.add_theme_stylebox_override("separator", rule_line)
	column.add_child(rule)

	_body = Label.new()
	_body.name = "Body"
	_body.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	_body.add_theme_color_override("font_color", Style.CREAM)
	_body.add_theme_constant_override("line_spacing", 8)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_body)

	_rich_body = RichTextLabel.new()
	_rich_body.name = "RichBody"
	_rich_body.bbcode_enabled = true
	_rich_body.fit_content = true
	_rich_body.scroll_active = false
	_rich_body.add_theme_font_size_override("normal_font_size", Style.SIZE_BODY)
	_rich_body.add_theme_color_override("default_color", Style.CREAM)
	_rich_body.add_theme_constant_override("line_separation", 8)
	_rich_body.visible = false
	column.add_child(_rich_body)

	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 16)
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_buttons)

	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 12)
	column.add_child(_choices)


func is_open() -> bool:
	return visible


func title_text() -> String:
	return _title.text


func body_text() -> String:
	return _body.text


## Whether a picture is shown on top, and which: an icon's name or a face.
func picture_shown() -> Variant:
	if not _picture.visible:
		return null
	return _picture.face if _picture.face != null else _picture.picture


## Whether the body draws the fist of Power in place of Words.FIST.
func draws_fist() -> bool:
	return _rich_body.visible


## Whether the words are what someone says (in italics).
func is_speech() -> bool:
	return _body.get_theme_font("font") == Style.italic()


## Shows a message with a single button that closes it. [param picture] is a
## painted icon's name or a face, shown on top.
func notice(title: String, body: String, button: String = "Continuar", picture: Variant = null) -> void:
	ask(title, body, button, Callable(), "", true, picture)


## Shows what someone says: their picture on top, their name, and their
## words in italics.
func say(who: String, words: String, picture: Variant = null, button: String = "Cerrar") -> void:
	_queue.append({
		"title": who, "body": words, "accept": button, "on_accept": Callable(),
		"decline": "", "accept_enabled": true, "picture": picture, "speech": true,
	})
	if not visible:
		_show_next()


## Shows a message with a main button that runs [param on_accept], and an
## optional second button that only closes it.
func ask(title: String, body: String, accept: String, on_accept: Callable, decline: String = "", accept_enabled: bool = true, picture: Variant = null) -> void:
	_queue.append({
		"title": title, "body": body, "accept": accept, "on_accept": on_accept,
		"decline": decline, "accept_enabled": accept_enabled, "picture": picture,
	})
	if not visible:
		_show_next()


## Shows a menu: one button per choice, one under the other. Each choice is
## {"text": String, "action": Callable}; any of them closes the menu after
## its action runs. An empty [param body] is not shown. A menu with no choice
## could never be closed: it is not shown.
func choose(title: String, body: String, choices: Array[Dictionary]) -> void:
	if choices.is_empty():
		return
	_queue.append({"title": title, "body": body, "choices": choices})
	if not visible:
		_show_next()


## The texts of the buttons of the open panel, in the order they are shown.
func button_texts() -> PackedStringArray:
	var texts := PackedStringArray()
	for button in _current_buttons:
		texts.append(button.text)
	return texts


## Presses the button of the open panel that says [param text]. False when
## no such button is shown.
func press_text(text: String) -> bool:
	if not visible:
		return false
	for button in _current_buttons:
		if button.text == text and not button.disabled:
			button.pressed.emit()
			return true
	return false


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
	var fist: bool = (panel["body"] as String).contains(Words.FIST)
	_body.visible = panel["body"] != "" and not fist
	_rich_body.visible = fist
	if fist:
		var side := roundi(Style.SIZE_BODY * PowerTag.ICON_SCALE)
		var drawn := "[img=%dx%d]%s[/img]" % [side, side, GameIcons.FOLDER + PowerTag.ICON + ".png"]
		_rich_body.text = (panel["body"] as String).replace("[", "[lb]").replace(Words.FIST, drawn)
	_show_picture(panel.get("picture"))
	var speech: bool = panel.get("speech", false)
	if speech:
		_body.add_theme_font_override("font", Style.italic())
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		_body.remove_theme_font_override("font")
		_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if panel.has("choices"):
		for choice: Dictionary in panel["choices"]:
			var choice_button := _button(choice["text"], choice.get("action", Callable()), true)
			choice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_current_buttons.append(choice_button)
			_choices.add_child(choice_button)
		visible = true
		SoundBoard.cue("panel")
		return
	if panel["decline"] != "":
		_current_buttons.append(_button(panel["decline"], Callable(), true))
	_current_buttons.append(_button(panel["accept"], panel["on_accept"], panel["accept_enabled"]))
	for button in _current_buttons:
		_buttons.add_child(button)
	visible = true
	SoundBoard.cue("panel")


func _show_picture(picture: Variant) -> void:
	_picture.visible = picture != null and (picture is Texture2D or (picture is String and GameIcons.has(picture)))
	_picture.face = picture as Texture2D if picture is Texture2D else null
	_picture.picture = picture if picture is String else ""


## The card: dark wood with a gold rim and a deep shadow.
static func card_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.97)
	box.border_color = Color(Style.GOLD, 0.65)
	box.set_border_width_all(2)
	box.set_corner_radius_all(22)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 28
	return box


func _button(text: String, action: Callable, enabled: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = not enabled
	button.custom_minimum_size = Vector2(200, 72)
	Style.wood_button(button, Style.SIZE_BODY)
	button.pressed.connect(func() -> void:
		if action.is_valid():
			action.call()
		_show_next()
	)
	return button
