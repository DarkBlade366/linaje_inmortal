class_name ResourceBar
extends Control
## The bar at the top of the game: what the family has, as small rounded chips,
## each with its painted icon and its amount. The right end is left free for
## the menu button in the corner.

const HEIGHT := 68
const BACK := Color(Color("07090c"), 0.85)
const CHIP_BACK := Color("12161d")
const CHIP_HEIGHT := 40.0
const CHIP_GAP := 10.0
const ICON_SIDE := 28.0
const LEFT := 18.0
## What is shown, in order: the icon of each and how to read it from the game.
const KINDS: Array[String] = ["stones", "herbs", "roots", "pills"]

var _amounts: Dictionary[String, Label] = {}


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(CHIP_GAP))
	row.position = Vector2(LEFT, (HEIGHT - CHIP_HEIGHT) / 2.0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for kind: String in KINDS:
		row.add_child(_chip(kind))


## The amount of each kind in [param state], as the bar writes it.
static func amount(state: GameState, kind: String) -> String:
	match kind:
		"stones":
			return Format.whole(floorf(state.stones))
		"herbs":
			return Format.whole(floorf(state.herbs))
		"roots":
			return Format.whole(state.roots)
		"pills":
			return Format.whole(state.support_pills)
	return ""


## Writes what the family has now.
func show_state(state: GameState) -> void:
	for kind: String in KINDS:
		var words := amount(state, kind)
		if _amounts[kind].text != words:
			_amounts[kind].text = words


func amount_text(kind: String) -> String:
	return _amounts[kind].text if _amounts.has(kind) else ""


func _chip(kind: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(0, CHIP_HEIGHT)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = CHIP_BACK
	box.border_color = Color(Style.GOLD, 0.22)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(CHIP_HEIGHT / 2.0))
	box.content_margin_left = 8
	box.content_margin_right = 16
	chip.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)
	var picture := GameIcons.view(kind)
	picture.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var words := Label.new()
	words.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	words.add_theme_color_override("font_color", Style.INK)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.custom_minimum_size = Vector2(28, 0)
	row.add_child(words)
	_amounts[kind] = words
	return chip


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(Style.GOLD, 0.18), 1.0)
