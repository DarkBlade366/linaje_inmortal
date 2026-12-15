class_name ImpulseRing
extends Control
## The impulse of guided cultivation as a small round gauge: a faint ring that
## fills in gold, the impulse written in the middle; the overpower past the
## full bar as a bright ring round it.

const RING := Color(1.0, 0.95, 0.85, 0.22)
const WIDTH := 5.0
const OVER := Color("fff1c4")

## From 0 to 1.
var value := 0.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()
## The overpower past the full bar, from 0 to 1.
var over := 0.0:
	set(v):
		over = clampf(v, 0.0, 1.0)
		queue_redraw()
## The number written in the middle.
var words := "":
	set(v):
		words = v
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(64, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - WIDTH
	draw_arc(centre, radius, 0.0, TAU, 64, RING, WIDTH, true)
	if value > 0.0:
		draw_arc(centre, radius, -PI * 0.5, -PI * 0.5 + TAU * value, 64, Style.GOLD, WIDTH, true)
	if over > 0.0:
		Style.draw_glow(self, centre, radius + WIDTH * 2.0, Style.GOLD, 0.8 * over)
		draw_arc(centre, radius + WIDTH + 1.0, -PI * 0.5, -PI * 0.5 + TAU * over, 64, OVER, 3.0, true)
	var font := Style.bold()
	var fs := Style.SIZE_SMALL
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	draw_string(font, centre + Vector2(-w * 0.5, fs * 0.35), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Style.CREAM)
