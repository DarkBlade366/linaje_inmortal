class_name ResourceBar
extends Control
## The bar at the top of the game: what the family has, as small rounded chips,
## each with its painted icon and its amount, floating over the screen with no
## band behind them. The right end is left free for the menu button in the
## corner.

const HEIGHT := 68
## The chips are dark glass: the map shows faintly through them.
const CHIP_FILL := Color(Color("1a0f08"), 0.45)
const CHIP_RIM := Color(Color("fff4de"), 0.35)
const CHIP_WORDS := Color("fff4de")
const CHIP_HEIGHT := 40.0
const CHIP_GAP := 10.0
const ICON_SIDE := 28.0
const LEFT := 18.0
## What is shown, in order: the icon of each and how to read it from the game.
const KINDS: Array[String] = ["stones", "herbs", "roots", "pills"]

## The power of the whole force was touched: the path of cultivation opens.
signal power_pressed

var _amounts: Dictionary[String, Label] = {}
var _chips: Dictionary[String, Control] = {}
## The power of the whole force, last of the chips, with the fist of Power:
## a touch opens its ranking.
var power_chip: Button


func _init() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(CHIP_GAP))
	row.position = Vector2(LEFT, (HEIGHT - CHIP_HEIGHT) / 2.0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for kind: String in KINDS:
		row.add_child(_chip(kind))
	power_chip = Button.new()
	power_chip.name = "Power"
	power_chip.custom_minimum_size = Vector2(0, CHIP_HEIGHT)
	power_chip.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	power_chip.icon = GameIcons.texture(PowerTag.ICON)
	power_chip.add_theme_constant_override("icon_max_width", int(ICON_SIDE))
	power_chip.add_theme_constant_override("h_separation", 6)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		power_chip.add_theme_color_override(state, Style.CREAM_GOLD)
	var glass := _glass()
	glass.content_margin_left = 10
	for state: String in ["normal", "hover", "pressed", "focus"]:
		power_chip.add_theme_stylebox_override(state, glass)
	power_chip.pressed.connect(func() -> void: power_pressed.emit())
	row.add_child(power_chip)


## The chip of a kind ("stones", "herbs", "roots", "pills" or "power"), or
## null: the guide spark points at it.
func chip(kind: String) -> Control:
	return power_chip if kind == "power" else _chips.get(kind)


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


## Writes the power of the whole force: the fist and the number.
func show_power(marks: int) -> void:
	var words := Format.whole(marks)
	if power_chip.text != words:
		power_chip.text = words


## Writes what the family has now.
func show_state(state: GameState) -> void:
	for kind: String in KINDS:
		var words := amount(state, kind)
		if _amounts[kind].text != words:
			_amounts[kind].text = words


# Dark glass with a cream rim and a soft shadow, to read over clouds and grass alike.
static func _glass() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = CHIP_FILL
	box.border_color = CHIP_RIM
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	box.set_corner_radius_all(int(CHIP_HEIGHT / 2.0))
	box.content_margin_left = 8
	box.content_margin_right = 16
	return box


func amount_text(kind: String) -> String:
	return _amounts[kind].text if _amounts.has(kind) else ""


func _chip(kind: String) -> PanelContainer:
	var chip := PanelContainer.new()
	_chips[kind] = chip
	chip.custom_minimum_size = Vector2(0, CHIP_HEIGHT)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", _glass())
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
	words.add_theme_color_override("font_color", CHIP_WORDS)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.custom_minimum_size = Vector2(28, 0)
	row.add_child(words)
	_amounts[kind] = words
	return chip

