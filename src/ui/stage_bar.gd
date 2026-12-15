class_name StageBar
extends Control
## How far the stage has come: a slim track of dark glass with a golden fill
## that a soft gleam runs along, a small diamond at each end.

const TRACK := Color(0.06, 0.05, 0.04, 0.55)
const RIM := Color(1.0, 0.95, 0.85, 0.35)
const FILL_DARK := Color("b9782a")
const FILL_LIGHT := Color("f6d27a")
## Seconds the gleam takes from one end to the other.
const GLEAM_SECONDS := 2.6
const DIAMOND := 6.0

## From 0 (just started) to 1 (full).
var value := 0.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(0, 18)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if value > 0.0 and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var h := size.y * 0.55
	var left := DIAMOND * 2.0
	var track := Rect2(Vector2(left, (size.y - h) * 0.5), Vector2(size.x - left * 2.0, h))
	var round_box := StyleBoxFlat.new()
	round_box.bg_color = TRACK
	round_box.border_color = RIM
	round_box.set_border_width_all(1)
	round_box.set_corner_radius_all(int(h * 0.5))
	draw_style_box(round_box, track)
	if value > 0.0:
		var fill := Rect2(track.position + Vector2(2, 2), Vector2(maxf((track.size.x - 4) * value, h - 4), track.size.y - 4))
		var glow := StyleBoxFlat.new()
		glow.bg_color = FILL_DARK.lerp(FILL_LIGHT, 0.55)
		glow.set_corner_radius_all(int(fill.size.y * 0.5))
		draw_style_box(glow, fill)
		# The upper half lighter, like light on lacquer.
		var shine := Rect2(fill.position, Vector2(fill.size.x, fill.size.y * 0.45))
		draw_rect(shine.grow_individual(-fill.size.y * 0.3, 0, -fill.size.y * 0.3, 0), Color(1, 1, 1, 0.18))
		# The gleam running along the fill.
		var t := fmod(Time.get_ticks_msec() / 1000.0, GLEAM_SECONDS) / GLEAM_SECONDS
		var x := fill.position.x + fill.size.x * t
		var wide := fill.size.y * 3.0
		var gleam := PackedVector2Array([
			Vector2(maxf(x - wide, fill.position.x), fill.position.y), Vector2(x, fill.position.y),
			Vector2(x, fill.end.y), Vector2(maxf(x - wide, fill.position.x), fill.end.y),
		])
		draw_polygon(gleam, PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)]))
	for x: float in [DIAMOND, size.x - DIAMOND]:
		_diamond(Vector2(x, size.y * 0.5), FILL_LIGHT if (x < size.x * 0.5 and value > 0.0) or value >= 1.0 else RIM)


func _diamond(at: Vector2, colour: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(0, -DIAMOND), at + Vector2(DIAMOND * 0.8, 0), at + Vector2(0, DIAMOND), at + Vector2(-DIAMOND * 0.8, 0),
	]), colour)
