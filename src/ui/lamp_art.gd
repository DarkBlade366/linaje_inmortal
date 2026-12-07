class_name LampArt
extends Control
## The Hall of Lamps, drawn: a row of small lamps, the lamp of the head of
## the family in front, and the old lamp at the back.

const SMALL_LAMPS := 6
## Which of the small lamps burn: those of the living.
const BURNING := [true, false, true, true, false, true]

## The lamp of the head of the family.
var lamp: StoryPage.Lamp = StoryPage.Lamp.OUT
var old_lamp: StoryPage.OldLamp = StoryPage.OldLamp.HIDDEN

# Both go from 0 to 1 a little at a time, so changes are seen happening.
var _lit: float = 0.0
var _lean: float = 0.0
var _old_shown: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_lit = move_toward(_lit, 1.0 if lamp == StoryPage.Lamp.LIT else 0.0, delta * 0.9)
	_lean = move_toward(_lean, 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0, delta * 0.5)
	_old_shown = move_toward(_old_shown, 0.0 if old_lamp == StoryPage.OldLamp.HIDDEN else 1.0, delta * 0.7)
	queue_redraw()


## Shows the lamps as they are, without waiting for them to change.
func settle() -> void:
	_lit = 1.0 if lamp == StoryPage.Lamp.LIT else 0.0
	_lean = 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0
	_old_shown = 0.0 if old_lamp == StoryPage.OldLamp.HIDDEN else 1.0
	queue_redraw()


func _draw() -> void:
	var floor_y := size.y * 0.60
	draw_line(Vector2(size.x * 0.06, floor_y), Vector2(size.x * 0.94, floor_y), Color(Style.INK, 0.18), 1.5, true)
	var seconds := Time.get_ticks_msec() / 1000.0
	# The old lamp, at the back: higher, larger, a paler flame.
	if _old_shown > 0.0:
		var back := Vector2(size.x * 0.5, floor_y - size.y * 0.22)
		Style.draw_lamp(self, back, 1.5, _old_shown, Style.OLD_FLAME, -_lean * 0.55, seconds * 0.7, _old_shown)
	for index in range(SMALL_LAMPS):
		var share := (index + 0.5) / SMALL_LAMPS
		var at := Vector2(size.x * (0.12 + 0.76 * share), floor_y)
		Style.draw_lamp(self, at, 0.62, 1.0 if BURNING[index] else 0.0, Style.GOLD, 0.0, seconds + index * 1.7, 0.55)
	# The lamp of the head of the family, in front and to one side, so the old
	# flame has somewhere to lean towards.
	Style.draw_lamp(self, Vector2(size.x * 0.30, size.y * 0.97), 1.15, _lit, Style.GOLD, 0.0, seconds * 1.3, 1.0)
