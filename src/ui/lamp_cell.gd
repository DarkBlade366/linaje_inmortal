class_name LampCell
extends Button
## One lamp of the Hall with the name of whose it is, and their round face
## in the corner. The lamp is painted (dim, steady or bright, by how it
## burns) over a soft glow that flickers; while the Hall is too run-down to
## tell how it burns, smoke drifts over it.

const HEIGHT := 190
## The side of the face in the corner.
const FACE := 46.0
## The share of the cell the smoke covers, from the top.
const SMOKE_SHARE := 0.62
## The share of the cell's height the painted lamp takes.
const LAMP_SHARE := 0.52
## The painted lamp of each brightness, as drawn burning goes up: below
## DIM_BELOW it is dim, below BRIGHT_FROM steady, then bright.
const DIM_BELOW := 0.6
const BRIGHT_FROM := 0.9

## How strongly the flame is drawn, 0 to 1.
var burning: float = 0.4:
	set(value):
		burning = value
		if lamp_view != null:
			lamp_view.texture = GameIcons.texture(lamp_icon(value))
## False while the Hall is too run-down to tell how this lamp burns.
var clear: bool = false:
	set(value):
		clear = value
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", Style.INK if clear else Style.INK_DIM)
		if smoke != null:
			smoke.visible = not clear
var owner_name: String = ""
## Its size: the height of a lamp, and no set width (it fills its column)
## unless one is given.
var cell_size := Vector2(0, HEIGHT)
# Each lamp flickers on its own beat.
var beat: float = 0.0
## Their face (or the bust of their group, until it is taken).
var face_disc: IconDisc
var smoke: TextureRect
var lamp_view: TextureRect

var _name_label: Label


func _ready() -> void:
	custom_minimum_size = cell_size
	if cell_size.x <= 0.0:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Style.make_plain(self)
	lamp_view = TextureRect.new()
	lamp_view.name = "Lamp"
	lamp_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lamp_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lamp_view.texture = GameIcons.texture(lamp_icon(burning))
	lamp_view.anchor_right = 1.0
	lamp_view.anchor_top = 0.84 - LAMP_SHARE
	lamp_view.anchor_bottom = 0.80
	lamp_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lamp_view)
	smoke = GameIcons.view("smoke")
	smoke.name = "Smoke"
	smoke.modulate = Color(1, 1, 1, 0.8)
	smoke.anchor_right = 1.0
	smoke.anchor_bottom = SMOKE_SHARE
	smoke.offset_left = 14
	smoke.offset_right = -14
	smoke.offset_top = 8
	smoke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	smoke.visible = not clear
	add_child(smoke)
	_name_label = Label.new()
	_name_label.text = owner_name
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_name_label.add_theme_color_override("font_color", Style.INK if clear else Style.INK_DIM)
	_name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name_label.offset_top = -34
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)
	if face_disc == null:
		face_disc = IconDisc.new("", "", FACE)
	face_disc.name = "Face"
	face_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_disc.position = Vector2(4, 4)
	add_child(face_disc)


func _process(_delta: float) -> void:
	queue_redraw()


## The painted lamp for a flame drawn this strongly.
static func lamp_icon(strength: float) -> String:
	if strength < DIM_BELOW:
		return "lamp_dim"
	return "lamp" if strength < BRIGHT_FROM else "lamp_bright"


# A soft glow behind the flame, flickering on the lamp's own beat; brighter
# the stronger it burns.
func _draw() -> void:
	var seconds := Time.get_ticks_msec() / 1000.0 + beat
	var flicker := 0.85 + 0.15 * sin(seconds * 5.3) * sin(seconds * 2.1 + 1.0)
	var centre := Vector2(size.x / 2.0, size.y * (0.84 - LAMP_SHARE * 0.7))
	var color := Style.GOLD if clear else Style.DULL_GOLD
	Style.draw_glow(self, centre, size.y * 0.35 * (0.6 + burning * 0.5), color, burning * flicker * 1.6)
