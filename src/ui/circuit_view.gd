class_name CircuitView
extends Control
## The body figure with the circuit of points and the qi pulse.
## It only draws and reports touches; the rules live in [CircuitRunner].

signal point_tapped(index: int)
## The finger is resting on the centre of the figure (calm mode).
signal centre_held(seconds: float)

const POINT_RADIUS := 26.0
const TOUCH_RADIUS := 52.0
const CENTRE_RADIUS := 70.0
const FLASH_SECONDS := 0.6

const COLOR_BODY := Color(0.36, 0.42, 0.50, 0.55)
const COLOR_POINT := Color(0.55, 0.62, 0.72)
const COLOR_NEXT := Color(0.98, 0.80, 0.35)
const COLOR_PULSE := Color(0.55, 0.90, 1.0)
const COLOR_TEXT := Color(0.92, 0.94, 0.97)
const FLASH_COLORS := {
	TouchResult.Judgment.PERFECT: Color(0.50, 0.95, 0.60),
	TouchResult.Judgment.GOOD: Color(0.98, 0.85, 0.40),
	TouchResult.Judgment.MISS: Color(0.95, 0.45, 0.45),
}
const FLASH_TEXTS := {
	TouchResult.Judgment.PERFECT: "Perfecto",
	TouchResult.Judgment.GOOD: "Bien",
	TouchResult.Judgment.MISS: "Fallo",
}

## Number of points of the circuit. 0 hides it.
var points: int = 0
var running: bool = false
var next_point: int = 0
## 0 leaving the previous point, 1 arriving at the next one.
var progress: float = 0.0
var hint: String = ""

var _holding_centre: bool = false
var _flash_point: int = -1
var _flash_judgment: TouchResult.Judgment = TouchResult.Judgment.IGNORED
var _flash_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _holding_centre:
		centre_held.emit(delta)
	queue_redraw()


## Shows the judgment of a point for a moment.
func flash(point_index: int, judgment: TouchResult.Judgment) -> void:
	_flash_point = point_index
	_flash_judgment = judgment
	_flash_left = FLASH_SECONDS


## Where a point is drawn, inside this control.
func point_position(index: int) -> Vector2:
	var centre := size / 2.0
	var radius_x := minf(size.x * 0.36, 250.0)
	var radius_y := size.y * 0.40
	var angle := -PI / 2.0 + TAU * index / maxi(points, 1)
	return centre + Vector2(cos(angle) * radius_x, sin(angle) * radius_y)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not click.pressed:
		_holding_centre = false
		return
	for index in range(points):
		if click.position.distance_to(point_position(index)) <= TOUCH_RADIUS:
			point_tapped.emit(index)
			return
	if click.position.distance_to(size / 2.0) <= CENTRE_RADIUS:
		_holding_centre = true


func _draw() -> void:
	_draw_body()
	if points == 0:
		return
	for index in range(points):
		var is_next := running and index == next_point
		draw_arc(point_position(index), POINT_RADIUS, 0.0, TAU, 40, COLOR_NEXT if is_next else COLOR_POINT, 4.0, true)
	if running:
		_draw_pulse()
	_draw_flash()
	if hint != "":
		_draw_centred_text(hint, size / 2.0 + Vector2(0, CENTRE_RADIUS + 44), 22, COLOR_TEXT)


func _draw_body() -> void:
	var centre := size / 2.0
	var unit := size.y * 0.09
	draw_circle(centre + Vector2(0, -unit * 2.6), unit * 0.62, COLOR_BODY)
	draw_line(centre + Vector2(0, -unit * 1.9), centre + Vector2(0, unit * 1.0), COLOR_BODY, unit * 0.9)
	draw_line(centre + Vector2(-unit * 1.6, -unit * 0.9), centre + Vector2(unit * 1.6, -unit * 0.9), COLOR_BODY, unit * 0.34)
	draw_line(centre + Vector2(0, unit * 1.0), centre + Vector2(-unit * 1.1, unit * 3.0), COLOR_BODY, unit * 0.4)
	draw_line(centre + Vector2(0, unit * 1.0), centre + Vector2(unit * 1.1, unit * 3.0), COLOR_BODY, unit * 0.4)
	draw_arc(centre, CENTRE_RADIUS, 0.0, TAU, 48, COLOR_NEXT if _holding_centre else COLOR_BODY, 3.0, true)


func _draw_pulse() -> void:
	var previous := (next_point - 1 + points) % points
	var travelled := clampf(progress, 0.0, 1.0)
	var position := point_position(previous).lerp(point_position(next_point), travelled)
	draw_circle(position, 13.0, COLOR_PULSE)
	# A ring that closes in on the next point: touch when it meets the point.
	var ring := POINT_RADIUS + (1.0 - travelled) * 46.0
	draw_arc(point_position(next_point), ring, 0.0, TAU, 40, Color(COLOR_NEXT, 0.6), 2.0, true)


func _draw_flash() -> void:
	if _flash_left <= 0.0 or _flash_point < 0 or _flash_point >= points:
		return
	var color: Color = FLASH_COLORS.get(_flash_judgment, COLOR_TEXT)
	color.a = _flash_left / FLASH_SECONDS
	draw_circle(point_position(_flash_point), POINT_RADIUS - 4.0, color)
	_draw_centred_text(FLASH_TEXTS.get(_flash_judgment, ""), point_position(_flash_point) + Vector2(0, -POINT_RADIUS - 12), 22, color)


func _draw_centred_text(text: String, position: Vector2, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, position - Vector2(width / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
