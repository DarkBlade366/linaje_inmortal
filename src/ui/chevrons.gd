class_name Chevrons
extends Control
## Two thin chevrons, », drawn rather than written: the fonts of the game draw
## them small and thin. Still, they mark "Saltar ››"; moving, they slide a
## little to the right and back under a page of the story, to say that a touch
## goes on.

## How far they slide and how many times a second, when they move.
const SLIDE := 5.0
const BEATS := 1.1
## The share of the height each chevron opens to, and the gap between them.
const OPEN := 0.36
const GAP := 0.42

var colour: Color = Style.GOLD
var line_width: float = 3.0
## Whether they slide, or stay still.
var moving: bool = false
var seconds: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not moving or not is_visible_in_tree():
		seconds = 0.0
		return
	seconds += delta
	queue_redraw()


## How far right they are at a time: 0 at rest, SLIDE at the furthest.
static func shift(time: float) -> float:
	return SLIDE * 0.5 * (1.0 - cos(time * BEATS * TAU))


## The two chevrons in a box of that height, from its left edge: each one is
## three points, top, tip and bottom.
static func strokes(height: float, from_x: float) -> Array[PackedVector2Array]:
	var half := height * OPEN
	var middle := height / 2.0
	var lines: Array[PackedVector2Array] = []
	for i in 2:
		var left := from_x + i * height * GAP
		lines.append(PackedVector2Array([Vector2(left, middle - half), Vector2(left + half, middle), Vector2(left, middle + half)]))
	return lines


## The width the two chevrons take at that height.
static func width_for(height: float) -> float:
	return height * (GAP + OPEN)


func _draw() -> void:
	var from_x := size.x - width_for(size.y) - SLIDE - line_width
	if moving:
		from_x += shift(seconds)
	for stroke in strokes(size.y, from_x):
		draw_polyline(stroke, colour, line_width, true)
