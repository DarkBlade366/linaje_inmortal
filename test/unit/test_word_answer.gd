extends GutTest
## How a button of words answers touches, wherever it is used.

var word: Button


func before_each() -> void:
	word = Style.word_button("Jugar", 30, Style.GOLD)
	add_child_autofree(word)
	WordAnswer.attach(word)


func test_it_grows_and_lights_under_the_pointer_and_settles_when_it_leaves() -> void:
	word.mouse_entered.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE * WordAnswer.HOVER_SCALE, Vector2.ONE * 0.01)
	assert_gt(word.self_modulate.r, 1.0)
	word.mouse_exited.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE, Vector2.ONE * 0.01)
	assert_eq(word.self_modulate, Color.WHITE)


func test_it_sinks_and_flashes_while_pressed() -> void:
	word.button_down.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE * WordAnswer.PRESS_SCALE, Vector2.ONE * 0.01)
	assert_gt(word.self_modulate.r, WordAnswer.HOVER_LIGHT.r - 0.01)


func test_chosen_with_the_keys_it_answers_too() -> void:
	word.focus_entered.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE * WordAnswer.HOVER_SCALE, Vector2.ONE * 0.01)


func test_it_grows_from_its_middle() -> void:
	await wait_process_frames(2)
	assert_almost_eq(word.pivot_offset, word.size / 2.0, Vector2.ONE * 0.01)


func test_a_word_that_cannot_be_pressed_does_not_answer_but_settles() -> void:
	word.disabled = true
	word.mouse_entered.emit()
	word.button_down.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_eq(word.scale, Vector2.ONE)
	word.disabled = false
	word.mouse_entered.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	word.disabled = true
	word.mouse_exited.emit()
	await wait_seconds(WordAnswer.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE, Vector2.ONE * 0.01, "it never stays grown")


func test_attaching_twice_answers_once() -> void:
	var before := word.mouse_entered.get_connections().size()
	WordAnswer.attach(word)
	assert_eq(word.mouse_entered.get_connections().size(), before)


func test_the_action_is_not_delayed() -> void:
	var pressed := [false]
	word.pressed.connect(func() -> void: pressed[0] = true)
	word.pressed.emit()
	assert_true(pressed[0])


func test_a_button_let_go_off_the_screen_says_nothing() -> void:
	var button := Button.new()
	add_child_autofree(button)
	WordAnswer.attach(button)
	remove_child(button)
	button.button_up.emit()
	assert_push_error_count(0)
	assert_eq(button.scale, Vector2.ONE)
	button.free()
