class_name MessageButton
extends Button
## The round wooden button of the notices, next to the menu's: a speech
## bubble drawn in cream, and the count of what is unread on its rim.

const SIZE := 56.0
const RADIUS := 28.0

var mark: NavBar.Badge


func _init() -> void:
	name = "MessageButton"
	custom_minimum_size = Vector2(SIZE, SIZE)
	focus_mode = Control.FOCUS_ALL
	text = ""
	tooltip_text = "Avisos"
	WindowFrame.plain(self)
	WordAnswer.attach(self)
	mark = NavBar.Badge.new()
	add_child(mark)
	for change: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		change.connect(queue_redraw)


## Shows how many notices are unread; none, no mark.
func set_count(count: int) -> void:
	if mark.count == count:
		return
	mark.count = count
	mark.queue_redraw()


func count() -> int:
	return mark.count


func _draw() -> void:
	var c := size / 2.0
	NavBar.draw_disc(self, c, RADIUS, is_hovered() or has_focus())
	draw_colored_polygon(bubble_outline(c, RADIUS), Style.CREAM)
	# Three dots of talk inside it.
	for i: int in [-1, 0, 1]:
		draw_circle(c + Vector2(i * RADIUS * 0.22, -RADIUS * 0.08), RADIUS * 0.07, Style.WOOD)
	mark.position = c + Vector2(RADIUS * 0.7, -RADIUS * 0.7) - mark.size / 2.0


## A rounded speech bubble around centre, with its tail at the lower left.
static func bubble_outline(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var middle := centre + Vector2(0, -radius * 0.08)
	var half := Vector2(radius * 0.5, radius * 0.34)
	var steps := 28
	for i in steps:
		var a := TAU * i / steps
		var at := middle + Vector2(cos(a) * half.x, sin(a) * half.y)
		points.append(at)
		# The tail comes out between two points of the lower left.
		if i == int(steps * 0.30):
			points.append(middle + Vector2(-half.x * 0.55, half.y * 1.55))
	return points
