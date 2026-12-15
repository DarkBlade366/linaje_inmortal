class_name GuideMark
extends Control
## A soft gold ring that pulses around what the guide spark speaks of. It is
## drawn over everything and never takes a touch.

const RIM := Color(1.0, 0.82, 0.42)
const GROW := 10.0
const PULSE_SPEED := 3.0

## What it rings, in its parent's space.
var target := Rect2()
var _clock := 0.0


func _init() -> void:
	name = "GuideMark"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


## Rings [param rect].
func show_around(rect: Rect2) -> void:
	target = rect
	visible = true
	queue_redraw()


## How strong the ring shines now, 0.5 to 1.
func pulse() -> float:
	return 0.75 + 0.25 * sin(_clock * PULSE_SPEED)


func _process(delta: float) -> void:
	if visible:
		_clock += delta
		queue_redraw()


func _draw() -> void:
	if not visible or not target.has_area():
		return
	var ring := target.grow(GROW)
	var radius := minf(22.0, minf(ring.size.x, ring.size.y) * 0.5)
	var strength := pulse()
	for layer in 3:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.set_corner_radius_all(int(radius + layer * 4))
		box.set_border_width_all(3 if layer == 0 else 2)
		box.border_color = Color(RIM, strength * (0.95 if layer == 0 else 0.3 / layer))
		box.anti_aliasing = true
		draw_style_box(box, ring.grow(layer * 4.0))
