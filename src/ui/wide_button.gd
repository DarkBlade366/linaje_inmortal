class_name WideButton
extends Button
## A wide button of the valley's wood: a painted icon on the left, a title in
## the display letters and, under it, a short line saying what it gives or
## costs. Dimmed, it can still be read but not pressed.

const HEIGHT := 92.0
const ICON := 60.0
const TITLE_SIZE := 22

## The words in large.
var title := "":
	set(value):
		title = value
		tooltip_text = value
		if _title != null:
			_title.text = value
## The line under the title, or "" for none.
var says := "":
	set(value):
		says = value
		if _says != null:
			_says.text = value
			_says.visible = not value.is_empty()
## The painted icon (GameIcons), or "" for none.
var picture := "":
	set(value):
		picture = value
		if _picture != null:
			_show_picture()
## A person's own face in place of the painted icon, or null for the icon.
var face: Texture2D = null:
	set(value):
		face = value
		if _picture != null:
			_show_picture()

var _title: Label
var _says: Label
var _picture: TextureRect


func _init(icon_name := "", words := "", line := "") -> void:
	text = ""
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, HEIGHT)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(Style.WOOD, 0.9 if state != "disabled" else 0.3)
		if state == "hover":
			box.bg_color = Style.WOOD.lightened(0.1)
		elif state == "pressed":
			box.bg_color = Style.WOOD.darkened(0.15)
		box.border_color = Style.WOOD_EDGE if state != "disabled" else Color(Style.WOOD_EDGE, 0.3)
		box.set_border_width_all(2)
		box.set_corner_radius_all(18)
		add_theme_stylebox_override(state, box)
	var row := HBoxContainer.new()
	row.name = "Line"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	# Long words wrap to more lines: the button grows to hold them.
	row.minimum_size_changed.connect(func() -> void:
		custom_minimum_size.y = maxf(HEIGHT, row.get_combined_minimum_size().y + 16.0))
	_picture = TextureRect.new()
	_picture.name = "Picture"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.custom_minimum_size = Vector2(ICON, ICON)
	_picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_picture)
	var words_box := VBoxContainer.new()
	words_box.name = "Words"
	words_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words_box.alignment = BoxContainer.ALIGNMENT_CENTER
	words_box.add_theme_constant_override("separation", 2)
	words_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words_box)
	_title = _label(words_box, TITLE_SIZE, Style.CREAM_GOLD)
	_title.name = "Title"
	_title.add_theme_font_override("font", Style.display())
	_says = _label(words_box, Style.SIZE_TINY, Style.CREAM)
	_says.name = "Says"
	title = words
	says = line
	picture = icon_name


## Its words, title and line, as one would read them.
func words() -> String:
	return title if says.is_empty() else "%s · %s" % [title, says]


func _label(box: Container, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	return label


## What shows on the left: the face if there is one, else the painted icon.
func shown_picture() -> Texture2D:
	return _picture.texture if _picture.visible else null


func _show_picture() -> void:
	if face != null:
		_picture.texture = face
	else:
		_picture.texture = GameIcons.texture(picture) if GameIcons.has(picture) else null
	_picture.visible = _picture.texture != null
