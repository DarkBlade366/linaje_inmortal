class_name PowerTag
extends HBoxContainer
## A power as the screens show it: the number and, right after it, the painted
## fist of Power in place of the word "marcas", sized to the letters. Words can
## go before the number ("Poder de la fuerza: 363 ✊").

const ICON := "power"
## How tall the fist is against the size of the letters.
const ICON_SCALE := 1.25

## What the tag reads, without the fist (for tests and for rows read as text).
var text: String:
	get:
		return words.text

var words: Label
var picture: TextureRect


func _init(font_size: int = Style.SIZE_SMALL, colour: Color = Style.CREAM_GOLD) -> void:
	add_theme_constant_override("separation", maxi(2, roundi(font_size * 0.2)))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	words = Label.new()
	words.add_theme_font_size_override("font_size", font_size)
	words.add_theme_color_override("font_color", colour)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(words)
	picture = GameIcons.view(ICON)
	var side := roundf(font_size * ICON_SCALE)
	picture.custom_minimum_size = Vector2(side, side)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(picture)


## Writes [param power], with [param before] ahead of the number.
func show_power(power: int, before: String = "") -> void:
	var line := before + Format.whole(power)
	if words.text != line:
		words.text = line
