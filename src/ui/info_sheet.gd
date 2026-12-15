class_name InfoSheet
extends Control
## A sheet of figures over the screen, with the veil of the cards: a title,
## then one row for each thing, its name on the left with a short line under
## it saying what it is, its value on the right in gold; and, when there is
## one, a total set apart at the foot.

signal closed

const VEIL := Color(0.07, 0.045, 0.03, 0.95)
const ROW_GAP := 18
## How big a row's picture is.
const ICON_SIDE := 52.0

var title: Label
var subtitle: Label
var rows_box: VBoxContainer
var total_box: VBoxContainer
var total_name: Label
var total_value: Label
var close_button: Button


func _init() -> void:
	name = "InfoSheet"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


## Shows the sheet. Each row is {"icon", "name", "value", "note"} (the icon
## and the note may be left out); the total, {"name", "value"}, or empty for none.
func open(heading: String, rows: Array, total: Dictionary = {}, under_heading := "") -> void:
	title.text = heading
	subtitle.text = under_heading
	subtitle.visible = under_heading != ""
	for old in rows_box.get_children():
		rows_box.remove_child(old)
		old.queue_free()
	for row: Dictionary in rows:
		rows_box.add_child(_row(row))
	total_box.visible = not total.is_empty()
	total_name.text = String(total.get("name", ""))
	total_value.text = String(total.get("value", ""))
	visible = true


func close() -> void:
	var was := visible
	visible = false
	if was:
		closed.emit()


## Everything the sheet says, top to bottom, one line each (for tests).
func text() -> String:
	var lines := PackedStringArray([title.text])
	if subtitle.visible:
		lines.append(subtitle.text)
	for row in rows_box.get_children():
		var parts := PackedStringArray()
		for label in row.find_children("*", "Label", true, false):
			if (label as Label).text != "":
				parts.append((label as Label).text)
		lines.append(" · ".join(parts))
	if total_box.visible:
		lines.append("%s: %s" % [total_name.text, total_value.text])
	return "\n".join(lines)


func row_count() -> int:
	return rows_box.get_child_count()


## A row with an "icon" carries that painted picture at its left, so what it
## is about is seen before it is read.
func _row(row: Dictionary) -> Control:
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_name := String(row.get("icon", ""))
	if GameIcons.has(icon_name):
		var picture := GameIcons.view(icon_name)
		picture.name = "Icon"
		picture.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		outer.add_child(picture)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	box.add_child(line)
	var what := _label(line, Style.SIZE_BODY, Style.CREAM)
	what.text = String(row.get("name", ""))
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := _label(line, Style.SIZE_BODY, Style.CREAM_GOLD)
	value.add_theme_font_override("font", Style.bold())
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	value.text = String(row.get("value", ""))
	var note := _label(box, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	note.text = String(row.get("note", ""))
	note.visible = note.text != ""
	return outer


func _build() -> void:
	var veil := ColorRect.new()
	veil.color = VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 40
	column.offset_right = -40
	# Clear of the close button at the top right.
	column.offset_top = 84
	# Clear of the round way back to the valley at the bottom left.
	column.offset_bottom = -(NavBar.MARGIN + NavBar.MENU_DISC + 16)
	column.add_theme_constant_override("separation", 14)
	add_child(column)

	title = _label(column, Style.SIZE_HEADING, Style.CREAM_GOLD)
	title.add_theme_font_override("font", Style.display())
	subtitle = _label(column, Style.SIZE_SMALL, Color(Style.CREAM, 0.7))
	var rule := ColorRect.new()
	rule.color = Color(Style.WOOD_EDGE, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(rule)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", ROW_GAP)
	scroll.add_child(rows_box)

	total_box = VBoxContainer.new()
	total_box.add_theme_constant_override("separation", 10)
	column.add_child(total_box)
	var foot_rule := ColorRect.new()
	foot_rule.color = Color(Style.GOLD, 0.5)
	foot_rule.custom_minimum_size = Vector2(0, 2)
	total_box.add_child(foot_rule)
	var total_line := HBoxContainer.new()
	total_box.add_child(total_line)
	total_name = _label(total_line, Style.SIZE_LARGE, Style.CREAM)
	total_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_value = _label(total_line, Style.SIZE_HEADING, Style.GOLD)
	total_value.add_theme_font_override("font", Style.bold())
	total_value.autowrap_mode = TextServer.AUTOWRAP_OFF

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	close_button.tooltip_text = "Cerrar"
	close_button.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		close_button.add_theme_color_override(state, Style.CREAM)
	close_button.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
	close_button.add_theme_constant_override("outline_size", 8)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -84
	close_button.offset_right = -16
	close_button.offset_top = 66
	close_button.offset_bottom = 134
	Style.make_plain(close_button)
	close_button.pressed.connect(close)
	add_child(close_button)


func _label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
