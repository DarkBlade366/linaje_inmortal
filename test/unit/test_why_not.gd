extends GutTest
## A dimmed button says why it cannot be pressed.

var line: WhyNot
var button: Button


func before_each() -> void:
	line = WhyNot.new()
	add_child_autofree(line)
	button = Button.new()
	add_child_autofree(button)


func _release() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	return click


func test_a_dimmed_button_tells_its_reason_when_touched() -> void:
	WhyNot.attach(button, func() -> String: return "Faltan piedras: tienes 5 de 15.")
	button.disabled = true
	button.gui_input.emit(_release())
	assert_eq(line.words(), "Faltan piedras: tienes 5 de 15.")


func test_a_button_that_can_be_pressed_says_nothing() -> void:
	WhyNot.attach(button, func() -> String: return "no")
	button.gui_input.emit(_release())
	assert_eq(line.words(), "")


func test_only_the_release_tells_not_the_press() -> void:
	WhyNot.attach(button, func() -> String: return "no")
	button.disabled = true
	var press := _release()
	press.pressed = true
	button.gui_input.emit(press)
	assert_eq(line.words(), "")
	var touch := InputEventScreenTouch.new()
	touch.pressed = false
	button.gui_input.emit(touch)
	assert_eq(line.words(), "no", "a finger lifted on a phone tells too")


func test_the_reason_is_asked_at_the_moment_of_the_touch() -> void:
	var stones := [5]
	WhyNot.attach(button, func() -> String: return WhyNot.short_of("piedras", stones[0], 15))
	button.disabled = true
	stones[0] = 9
	button.gui_input.emit(_release())
	assert_eq(line.words(), "Faltan piedras: tienes 9 de 15.")


func test_no_reason_shows_nothing_and_the_line_fades_away() -> void:
	WhyNot.attach(button, func() -> String: return "")
	button.disabled = true
	button.gui_input.emit(_release())
	assert_eq(line.words(), "")
	line.say("Ya está en esa tarea.")
	assert_eq(line.words(), "Ya está en esa tarea.")
	line._process(WhyNot.STAY + 0.1)
	assert_eq(line.words(), "", "gone after a while")


func test_short_of_rounds_what_is_had_down_and_what_is_needed_up() -> void:
	assert_eq(WhyNot.short_of("hierbas", 4.9, 5.2), "Faltan hierbas: tienes 4 de 6.")


func test_hushed_it_goes_at_once() -> void:
	line.say("Faltan piedras: tienes 4 de 15.")
	line.hush()
	assert_eq(line.words(), "")
