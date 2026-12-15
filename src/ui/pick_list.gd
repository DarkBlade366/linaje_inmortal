class_name PickList
extends Button
## A pill that says what is chosen (its picture, its words, how many and a
## small arrow) and, touched, drops a wooden list of every choice over the
## screen, each with its picture and how many; touching one chooses it and
## folds the list away, touching outside only folds it. The family's groups
## and the ranking's realms use it.
##
## A choice is a dictionary: "key", "words", "icon" (GameIcons, may be "")
## and "count" (-1 shows none).

signal picked(key: String)

const PILL_ICON := 34
const ROW_ICON := 44
const ROW_HEIGHT := 64.0
const LIST_WIDTH := 440.0
const FILL := Color(0.16, 0.1, 0.06, 0.92)
const LIST_FILL := Color("2a1a0e")

var choices: Array = []
var chosen := ""
var popup: PopupPanel

var _rows: VBoxContainer
var _row_buttons := {}
var _counts := {}
var _arrow := "  ▾"


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_theme_constant_override("icon_max_width", PILL_ICON)
	add_theme_constant_override("h_separation", 10)
	add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, _box(FILL, Style.WOOD_EDGE if state.begins_with("hover") or state == "pressed" else Color(Style.WOOD_EDGE, 0.55), 24, 14))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, Style.CREAM)
	custom_minimum_size = Vector2(0, 52)
	pressed.connect(open)

	popup = PopupPanel.new()
	popup.name = "Choices"
	popup.add_theme_stylebox_override("panel", _box(LIST_FILL, Style.WOOD_EDGE, 18, 8))
	add_child(popup)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	popup.add_child(_rows)


## Sets the choices and the one chosen. Built again only when they change:
## the screens refresh every frame, and rebuilt rows would lose the touch.
func set_choices(list: Array, key: String) -> void:
	var same_rows := list.size() == choices.size()
	if same_rows:
		for i in list.size():
			var a: Dictionary = list[i]
			var b: Dictionary = choices[i]
			if a["key"] != b["key"] or a["words"] != b["words"] or a.get("icon", "") != b.get("icon", ""):
				same_rows = false
				break
	choices = list.duplicate(true)
	if not same_rows:
		_build_rows()
	for each: Dictionary in choices:
		_counts[each["key"]] = int(each.get("count", -1))
	_show(key)


## Chooses one by its key, as a touch on its row would.
func choose(key: String) -> void:
	popup.hide()
	if key == chosen or not _row_buttons.has(key):
		return
	_show(key)
	picked.emit(key)


## Drops the list under the pill.
func open() -> void:
	if choices.is_empty():
		return
	var width := maxf(size.x, LIST_WIDTH)
	var height := choices.size() * (ROW_HEIGHT + 4.0) + 16.0
	var where := get_global_transform_with_canvas() * Vector2(0, size.y + 6)
	popup.popup(Rect2i(Vector2i(where), Vector2i(int(width), int(height))))


func is_open() -> bool:
	return popup.visible


func row(key: String) -> Button:
	return _row_buttons.get(key)


## The words a row shows: its words and, when there is one, how many.
func row_words(key: String) -> String:
	var button: Button = _row_buttons.get(key)
	if button == null:
		return ""
	var count: Label = button.get_node("Line/Count")
	return "%s %s" % [button.get_meta("words"), count.text] if count.text != "" else String(button.get_meta("words"))


func _show(key: String) -> void:
	chosen = key
	var each := _choice(key)
	if each.is_empty():
		text = ""
		icon = null
		return
	var count := int(_counts.get(key, -1))
	text = "%s%s%s" % [each["words"], " · %d" % count if count >= 0 else "", _arrow]
	icon = GameIcons.texture(each["icon"]) if GameIcons.has(String(each.get("icon", ""))) else null
	for row_key: String in _row_buttons:
		var button: Button = _row_buttons[row_key]
		var lit: bool = row_key == key
		var line_count: Label = button.get_node("Line/Count")
		var n := int(_counts.get(row_key, -1))
		line_count.text = str(n) if n >= 0 else ""
		var words: Label = button.get_node("Line/Words")
		words.add_theme_color_override("font_color", Style.CREAM_GOLD if lit else Style.CREAM)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var rim := Style.GOLD if lit else (Color(Style.WOOD_EDGE, 0.5) if state == "hover" else Color(0, 0, 0, 0))
			button.add_theme_stylebox_override(state, _box(Color(Style.WOOD, 0.35) if lit else Color(0, 0, 0, 0), rim, 14, 10))


func _choice(key: String) -> Dictionary:
	for each: Dictionary in choices:
		if each["key"] == key:
			return each
	return {}


func _build_rows() -> void:
	for old in _rows.get_children():
		old.free()
	_row_buttons.clear()
	for each: Dictionary in choices:
		var key := String(each["key"])
		var button := Button.new()
		button.name = "Choice_" + key.validate_node_name()
		button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = String(each["words"])
		button.set_meta("words", String(each["words"]))
		button.pressed.connect(choose.bind(key))
		var line := HBoxContainer.new()
		line.name = "Line"
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 10
		line.offset_right = -14
		line.add_theme_constant_override("separation", 12)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(line)
		var picture := TextureRect.new()
		picture.custom_minimum_size = Vector2(ROW_ICON, ROW_ICON)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if GameIcons.has(String(each.get("icon", ""))):
			picture.texture = GameIcons.texture(each["icon"])
		line.add_child(picture)
		var words := Label.new()
		words.name = "Words"
		words.text = String(each["words"])
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.clip_text = true
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_theme_font_override("font", Style.display())
		words.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(words)
		var count := Label.new()
		count.name = "Count"
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		count.add_theme_color_override("font_color", Color(Style.CREAM, 0.7))
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(count)
		_rows.add_child(button)
		_row_buttons[key] = button


static func _box(fill: Color, rim: Color, radius: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = rim
	box.set_border_width_all(2 if rim.a > 0.0 else 0)
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin
	box.content_margin_right = margin + 4
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box
