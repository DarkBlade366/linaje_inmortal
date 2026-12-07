class_name LampCell
extends Button
## One lamp of the Hall with the name of whose it is.

const HEIGHT := 190

## How strongly the flame is drawn, 0 to 1.
var burning: float = 0.4
## False while the Hall is too run-down to tell how this lamp burns.
var clear: bool = false:
	set(value):
		clear = value
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", Style.INK if clear else Style.INK_DIM)
var owner_name: String = ""
# Each lamp flickers on its own beat.
var beat: float = 0.0

var _name_label: Label


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Style.make_plain(self)
	_name_label = Label.new()
	_name_label.text = owner_name
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_name_label.add_theme_color_override("font_color", Style.INK if clear else Style.INK_DIM)
	_name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name_label.offset_top = -34
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var seconds := Time.get_ticks_msec() / 1000.0 + beat
	var base := Vector2(size.x / 2.0, size.y - 48)
	var color := Style.GOLD if clear else Style.DULL_GOLD
	Style.draw_lamp(self, base, 1.0, burning, color, 0.0, seconds, 1.0 if clear else 0.6)
