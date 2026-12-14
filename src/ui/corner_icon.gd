class_name CornerIcon
extends Button
## The button in the top right corner, as a drawn icon in a dark circle with a
## gold ring, like the cross of the windows: the gear of the settings outside
## the game, three bars for the menu inside it. It answers touches like the
## words do. Its name stays as the tooltip.

enum Kind { GEAR, MENU }

const SIZE := 56.0
const RADIUS := 24.0
const TEETH := 8
## The gear: inside and outside of its teeth, and its hole, as shares of the
## ring's radius.
const GEAR_INNER := 0.42
const GEAR_OUTER := 0.6
const GEAR_HOLE := 0.2
const NAMES := {Kind.GEAR: "Ajustes", Kind.MENU: "Menú"}

var kind: Kind = Kind.GEAR:
	set(value):
		kind = value
		tooltip_text = NAMES[kind]
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	focus_mode = Control.FOCUS_ALL
	text = ""
	tooltip_text = NAMES[kind]
	WindowFrame.plain(self)
	WordAnswer.attach(self)
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		change.connect(queue_redraw)


func _draw() -> void:
	var c := size / 2.0
	var bright := (is_hovered() or has_focus()) and not disabled
	if kind == Kind.MENU:
		# Inside the game, a wooden disc like the round menu's flame.
		NavBar.draw_disc(self, c, RADIUS + 4.0, bright)
		for bar in menu_bars(c, RADIUS):
			draw_line(bar[0], bar[1], Style.CREAM, 3.0, true)
		return
	draw_circle(c, RADIUS, Color(Style.NIGHT, 0.6))
	draw_arc(c, RADIUS, 0, TAU, 40, Style.GOLD if bright else Color(Style.GOLD_DEEP, 0.8), 1.5, true)
	draw_colored_polygon(gear_outline(c, RADIUS), Style.GOLD)
	draw_circle(c, RADIUS * GEAR_HOLE, Style.NIGHT)


## The outline of the gear around that centre: TEETH square teeth on a round
## body.
static func gear_outline(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var inner := radius * GEAR_INNER
	var outer := radius * GEAR_OUTER
	var step := TAU / TEETH
	for i in TEETH:
		var at := i * step
		# Body, then a tooth a little narrower at its tip than at its foot.
		for corner: Array in [[0.0, inner], [0.18, inner], [0.24, outer], [0.76, outer], [0.82, inner]]:
			var angle := at + step * float(corner[0])
			points.append(centre + Vector2.from_angle(angle) * float(corner[1]))
	return points


## The three bars of the menu, each a pair of points.
static func menu_bars(centre: Vector2, radius: float) -> Array:
	var half := radius * 0.45
	var gap := radius * 0.3
	var bars := []
	for i: int in [-1, 0, 1]:
		var y: float = centre.y + i * gap
		bars.append([Vector2(centre.x - half, y), Vector2(centre.x + half, y)])
	return bars
