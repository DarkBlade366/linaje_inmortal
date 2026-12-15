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
const FLASH_LABEL_WIDTH := 200.0
## The dark of the points and the road, and the halo round them.
const LAMP_FACE := Color(0.07, 0.05, 0.04, 0.82)
const LAMP_SHADE := Color(0.0, 0.0, 0.0, 0.4)

const FLASH_COLORS := {
	TouchResult.Judgment.PERFECT: Style.JADE,
	TouchResult.Judgment.GOOD: Style.GOLD,
	TouchResult.Judgment.MISS: Style.EMBER,
	TouchResult.Judgment.UNTOUCHED: Style.INK_DIM,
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
## Impulse from 0 to 1: how brightly the centre of the figure burns.
var warmth: float = 0.0
## Whether to draw the seated figure in ink: not when a 3D one sits there.
var draw_body := true

var _holding_centre: bool = false
var _hint_label: Label
var _flash_label: Label
var _flash_point: int = -1
var _flash_judgment: TouchResult.Judgment = TouchResult.Judgment.IGNORED
var _flash_left: float = 0.0
# Qi the touch brought, shown under the word. Below zero, nothing is shown.
var _flash_qi: float = -1.0
var _flash_overflowed: bool = false


func _ready() -> void:
	# Taps it does not use (drags) fall through to what lies under it.
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Texts are labels, not strings drawn by hand: a font size that is only
	# ever drawn by hand comes out as blocks.
	_hint_label = _text_label()
	_hint_label.add_theme_color_override("font_color", Style.INK_DIM)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flash_label = _text_label()
	_flash_label.size = Vector2(FLASH_LABEL_WIDTH, 0)


func _text_label() -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", Style.italic())
	label.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _process(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	_hint_label.text = hint
	_place_flash_label()
	if _holding_centre:
		centre_held.emit(delta)
	queue_redraw()


## Shows the judgment of a point for a moment and, when [param qi] is not
## negative, the qi gathered since the touch before. [param overflowed] marks
## a touch that overflowed a full bar.
func flash(point_index: int, judgment: TouchResult.Judgment, qi: float = -1.0, overflowed: bool = false) -> void:
	_flash_point = point_index
	_flash_judgment = judgment
	_flash_qi = qi
	_flash_overflowed = overflowed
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
			accept_event()
			return
	if click.position.distance_to(size / 2.0) <= CENTRE_RADIUS:
		_holding_centre = true
		accept_event()


func _draw() -> void:
	if draw_body:
		_draw_figure()
	_draw_centre()
	if points == 0:
		return
	_draw_path()
	for index in range(points):
		_draw_lamp(point_position(index), running and index == next_point)
	if running:
		_draw_pulse()
	_draw_flash()


# A seated figure in thin ink, its belly on the centre of the control.
func _draw_figure() -> void:
	var centre := size / 2.0
	var unit := size.y * 0.085
	var fill := Color(Style.INK, 0.07)
	var line := Color(Style.INK, 0.30)
	var legs := _oval(centre + Vector2(0, unit * 1.55), unit * 2.5, unit * 0.8)
	var torso := PackedVector2Array()
	for corner: Vector2 in [
		Vector2(-0.4, -2.3), Vector2(0.4, -2.3), Vector2(1.1, -2.05), Vector2(1.45, -1.6),
		Vector2(1.3, -0.4), Vector2(1.05, 1.0), Vector2(-1.05, 1.0), Vector2(-1.3, -0.4),
		Vector2(-1.45, -1.6), Vector2(-1.1, -2.05),
	]:
		torso.append(centre + corner * unit)
	var head := _oval(centre + Vector2(0, -unit * 2.95), unit * 0.62, unit * 0.68)
	for shape: PackedVector2Array in [legs, torso, head]:
		draw_colored_polygon(shape, fill)
		draw_polyline(_closed(shape), line, 2.0, true)
	for side: float in [-1.0, 1.0]:
		var arm := PackedVector2Array([
			centre + Vector2(side * unit * 1.45, -unit * 1.5), centre + Vector2(side * unit * 1.95, -unit * 0.2),
			centre + Vector2(side * unit * 1.75, unit * 0.9), centre + Vector2(side * unit * 1.35, unit * 1.3),
		])
		draw_polyline(arm, line, 2.0, true)


# The place the finger rests in calm mode. It burns with the impulse.
func _draw_centre() -> void:
	var centre := size / 2.0
	var breath := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1400.0)
	Style.draw_glow(self, centre, CENTRE_RADIUS * (1.1 + 0.9 * warmth), Style.GOLD, 0.6 + 2.4 * warmth + 0.3 * breath)
	var ring := Style.GOLD if _holding_centre else Color(Style.INK, 0.28 + 0.12 * breath)
	draw_arc(centre, CENTRE_RADIUS, 0.0, TAU, 64, ring, 2.0, true)
	draw_circle(centre, 5.0 + 9.0 * warmth, Color(Style.GOLD, 0.35 + 0.65 * warmth))


# The road the pulse follows from lamp to lamp.
func _draw_path() -> void:
	var road := PackedVector2Array()
	for index in range(points + 1):
		road.append(point_position(index % points))
	# A dark road under a thin golden one: it reads over any cloth.
	draw_polyline(road, LAMP_SHADE, 5.0, true)
	draw_polyline(road, Color(Style.GOLD, 0.45), 1.5, true)


# Each point is a dark lacquer disc with a golden rim and a small star in the
# middle, so it shows over light and bright clothes alike.
func _draw_lamp(at: Vector2, lit: bool) -> void:
	if lit:
		Style.draw_glow(self, at, POINT_RADIUS * 2.6, Style.GOLD, 1.6)
	draw_circle(at, POINT_RADIUS + 4.0, LAMP_SHADE)
	draw_circle(at, POINT_RADIUS, LAMP_FACE)
	draw_arc(at, POINT_RADIUS, 0.0, TAU, 48, Style.GOLD if lit else Color(Style.GOLD, 0.75), 3.5 if lit else 2.5, true)
	draw_arc(at, POINT_RADIUS - 6.0, 0.0, TAU, 40, Color(Style.GOLD, 0.25), 1.0, true)
	var star := 9.0 if lit else 7.0
	var tip := Style.PULSE if lit else Color(Style.GOLD, 0.85)
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, -star), at + Vector2(star * 0.3, -star * 0.3), at + Vector2(star, 0), at + Vector2(star * 0.3, star * 0.3),
		at + Vector2(0, star), at + Vector2(-star * 0.3, star * 0.3), at + Vector2(-star, 0), at + Vector2(-star * 0.3, -star * 0.3),
	]), tip)


func _draw_pulse() -> void:
	var previous := (next_point - 1 + points) % points
	var from := point_position(previous)
	var to := point_position(next_point)
	var travelled := clampf(progress, 0.0, 1.0)
	draw_line(from, from.lerp(to, travelled), Color(Style.GOLD, 0.35), 2.0, true)
	for step in range(5, 0, -1):
		var behind := maxf(travelled - step * 0.035, 0.0)
		draw_circle(from.lerp(to, behind), 9.0 - step, Color(Style.GOLD, 0.10 * (6 - step)))
	var position := from.lerp(to, travelled)
	Style.draw_glow(self, position, 34.0, Style.GOLD, 2.2)
	draw_circle(position, 9.0, Style.PULSE)
	# A ring that closes in on the next lamp: touch when it meets the lamp.
	var ring := POINT_RADIUS + (1.0 - travelled) * 46.0
	draw_arc(to, ring, 0.0, TAU, 48, Color(Style.GOLD, 0.25 + 0.5 * travelled), 2.0, true)


func _draw_flash() -> void:
	if not _is_flashing():
		return
	var color := flash_color()
	var fade := _flash_left / FLASH_SECONDS
	var at := point_position(_flash_point)
	Style.draw_glow(self, at, POINT_RADIUS * (3.2 - fade), color, 2.0 * fade)
	draw_arc(at, POINT_RADIUS + (1.0 - fade) * 22.0, 0.0, TAU, 48, Color(color, fade), 2.5, true)


## What the label over the last judged point says.
func flash_text() -> String:
	var word: String = FLASH_TEXTS.get(_flash_judgment, "")
	if _flash_overflowed:
		word += " · desborde"
	if _flash_qi < 0.0:
		return word
	return "%s\n+%s qi" % [word, Format.decimal(_flash_qi)]


## Colour of the last judgment: gold when the touch overflowed a full bar.
func flash_color() -> Color:
	if _flash_overflowed:
		return Style.GOLD
	return FLASH_COLORS.get(_flash_judgment, Style.INK)


func _is_flashing() -> bool:
	return _flash_left > 0.0 and _flash_point >= 0 and _flash_point < points


# The word of the judgment rises from its lamp and fades.
func _place_flash_label() -> void:
	_flash_label.visible = _is_flashing()
	if not _flash_label.visible:
		return
	var fade := _flash_left / FLASH_SECONDS
	var color := flash_color()
	_flash_label.text = flash_text()
	_flash_label.add_theme_color_override("font_color", Color(color, fade))
	var above := point_position(_flash_point) + Vector2(0, -POINT_RADIUS - 44.0 - (1.0 - fade) * 10.0)
	_flash_label.position = above - Vector2(FLASH_LABEL_WIDTH / 2.0, 0)


func _oval(centre: Vector2, radius_x: float, radius_y: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for step in range(40):
		var angle := TAU * step / 40.0
		shape.append(centre + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return shape


func _closed(shape: PackedVector2Array) -> PackedVector2Array:
	var closed := shape.duplicate()
	closed.append(shape[0])
	return closed
