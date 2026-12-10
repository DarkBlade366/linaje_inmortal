extends GutTest
## "¿Quién eres?" on its own: the names, why they cannot be used, and the
## lamp that lights before the story.

var screen: NewGameScreen
var chosen: Array = []
var went_back := 0


func before_each() -> void:
	chosen = []
	went_back = 0
	screen = NewGameScreen.new()
	screen.names_chosen.connect(func(given: String, family: String) -> void: chosen.append([given, family]))
	screen.back_pressed.connect(func() -> void: went_back += 1)
	add_child_autofree(screen)
	screen.set_names("Mei", "Zhao")


func test_it_sits_over_the_darkened_picture() -> void:
	assert_is(screen.get_child(0), TitleScenery)
	assert_is(screen.get_child(1), ColorRect)


func test_the_full_name_is_written_as_it_is_typed_family_first() -> void:
	assert_eq(screen.preview.text, "Zhao Mei")
	screen.given_field.text = "Lan"
	screen.given_field.text_changed.emit("Lan")
	assert_eq(screen.preview.text, "Zhao Lan")
	assert_eq(screen.problem_label.text, "")
	assert_false(screen.problem_label.visible)
	assert_false(screen.begin_button.disabled)
	assert_true(screen.begin_glow.visible, "a line of light under the words")


func test_it_says_which_name_is_missing() -> void:
	screen.set_names("Mei", "")
	assert_eq(screen.problem_text(), "Falta el apellido.")
	screen.set_names("", "Zhao")
	assert_eq(screen.problem_text(), "Falta el nombre.")
	screen.set_names("  ", "  ")
	assert_eq(screen.problem_text(), "Falta el apellido. Falta el nombre.")
	assert_true(screen.problem_label.visible)
	assert_eq(screen.preview.text, NewGameScreen.WAITING)
	assert_true(screen.begin_button.disabled)
	assert_false(screen.begin_glow.visible)


func test_it_says_which_name_has_something_that_is_not_a_letter() -> void:
	screen.set_names("M3i", "Zhao")
	assert_eq(screen.problem_text(), "El nombre solo admite letras, hasta %d." % GameState.NAME_MAX_LENGTH)
	screen.set_names("Mei", "Zh@o")
	assert_eq(screen.problem_text(), "El apellido solo admite letras, hasta %d." % GameState.NAME_MAX_LENGTH)


func test_each_field_shows_whether_its_name_can_be_used() -> void:
	screen.set_names("M3i", "Zhao")
	assert_true(screen.field_looks_fine(screen.family_field))
	assert_false(screen.field_looks_fine(screen.given_field))
	var line := screen.given_field.get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(line.border_color, Style.EMBER)
	assert_eq((screen.family_field.get_theme_stylebox("normal") as StyleBoxFlat).border_color, Style.GOLD)


func test_names_that_cannot_be_used_light_nothing() -> void:
	screen.set_names("", "Zhao")
	screen.submit()
	assert_false(screen.is_lighting())
	assert_eq(screen.lamp.burning, 0.0)
	assert_eq(chosen, [])


func test_the_lamp_starts_out() -> void:
	assert_eq(screen.lamp.burning, 0.0)


func test_beginning_lights_the_lamp_and_the_names_are_chosen_once_it_burns() -> void:
	screen.begin_button.pressed.emit()
	assert_true(screen.is_lighting())
	assert_eq(chosen, [], "not before the lamp burns")
	assert_true(screen.begin_button.disabled, "it cannot be pressed twice")
	assert_false(screen.given_field.editable, "the names stay as they were")
	await wait_seconds(NewGameScreen.LIGHT_SECONDS / 2.0)
	assert_between(screen.lamp.burning, 0.05, 0.99, "lighting")
	assert_eq(chosen, [])
	await wait_seconds(NewGameScreen.LIGHT_SECONDS / 2.0 + 0.15)
	assert_eq(screen.lamp.burning, 1.0)
	assert_eq(chosen, [["Mei", "Zhao"]])
	assert_false(screen.is_lighting())


func test_a_touch_while_it_lights_makes_it_burn_at_once() -> void:
	screen.submit()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	screen._input(touch)
	assert_eq(screen.lamp.burning, 1.0)
	assert_eq(chosen, [["Mei", "Zhao"]])
	await wait_seconds(NewGameScreen.LIGHT_SECONDS + 0.1)
	assert_eq(chosen.size(), 1, "and the names are chosen only once")


func test_pressing_again_while_it_lights_chooses_only_once() -> void:
	screen.submit()
	screen.submit()
	screen.finish_lighting()
	screen.finish_lighting()
	screen.submit()
	assert_eq(chosen.size(), 1)


func test_the_names_go_cleaned() -> void:
	screen.set_names("  Mei ", " Zhao")
	screen.submit()
	screen.finish_lighting()
	assert_eq(chosen, [["Mei", "Zhao"]])


func test_a_touch_does_nothing_while_it_is_not_lighting() -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	screen._input(touch)
	assert_eq(chosen, [])
	assert_eq(screen.lamp.burning, 0.0)


func test_back_goes_back_but_not_while_the_lamp_lights() -> void:
	screen.back_button.pressed.emit()
	assert_eq(went_back, 1)
	screen.submit()
	screen.back_button.pressed.emit()
	assert_eq(went_back, 1, "the lineage is already being born")


func test_another_name_cannot_be_asked_for_while_it_lights() -> void:
	screen.submit()
	assert_true(screen.suggest_button.disabled)


func test_every_word_answers_touches() -> void:
	for button: Button in [screen.back_button, screen.suggest_button, screen.begin_button]:
		assert_true(button.has_meta("answers"), button.text)


func test_the_fields_are_side_by_side_and_family_comes_first() -> void:
	await wait_process_frames(2)
	var family := screen.family_field.get_global_rect()
	var given := screen.given_field.get_global_rect()
	assert_almost_eq(family.position.y, given.position.y, 1.0)
	assert_lt(family.position.x, given.position.x)
	assert_lt(given.end.y, 1280.0 / 2.0 + 120.0, "high enough for the keyboard of a phone not to hide them")
