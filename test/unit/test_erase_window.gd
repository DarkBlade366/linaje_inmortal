extends GutTest
## The window that asks before erasing a game.

var window: EraseWindow
var confirmed: Array[int] = []


func before_each() -> void:
	confirmed.clear()
	window = EraseWindow.new()
	window.confirmed.connect(func(slot: int) -> void: confirmed.append(slot))
	add_child_autofree(window)


func _game(status: SlotSummary.Status = SlotSummary.Status.READY) -> SlotSummary:
	var summary := SlotSummary.new()
	summary.slot = 2
	summary.status = status
	if summary.is_playable():
		summary.player_name = "Zhao Mei"
		summary.realm_order = 1
		summary.stage = 3
		summary.saved_at = 1000.0
	return summary


func _open(status: SlotSummary.Status = SlotSummary.Status.READY) -> void:
	window.open(2, _game(status), "Temple del Cuerpo, etapa 3", "Jugada hace 2 h")


func _press_outside() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	window._on_shade_input(click)


func test_it_starts_hidden_and_closed() -> void:
	assert_false(window.visible)
	assert_false(window.is_open())


func test_it_shows_the_game_with_its_lamp_lit_and_the_warning() -> void:
	_open()
	assert_true(window.is_open())
	assert_true(window.visible)
	assert_eq(window.name_label.text, "Zhao Mei")
	assert_eq(window.place_label.text, "Ranura 2 · Temple del Cuerpo, etapa 3")
	assert_eq(window.when_label.text, "Jugada hace 2 h")
	assert_true(window.when_label.visible)
	assert_eq(window.lamp.burning, 1.0)
	assert_eq(window.warning_label.text, EraseWindow.WARNING)
	assert_eq(window.warning_label.get_theme_color("font_color"), Style.EMBER, "the warning is in ember")


func test_a_recovered_game_shows_like_a_ready_one() -> void:
	_open(SlotSummary.Status.RECOVERED)
	assert_eq(window.name_label.text, "Zhao Mei")
	assert_eq(window.lamp.burning, 1.0)


func test_a_damaged_game_shows_with_its_lamp_out_and_no_time() -> void:
	window.open(1, _game(SlotSummary.Status.DAMAGED), "", "")
	assert_eq(window.name_label.text, EraseWindow.DAMAGED_NAME)
	assert_eq(window.place_label.text, "Ranura 1 · No se puede leer")
	assert_false(window.when_label.visible)
	assert_eq(window.lamp.burning, 0.0)


func test_the_two_words_answer_and_erase_is_ember_keep_gold() -> void:
	_open()
	assert_eq(window.keep_button.text, "Conservar")
	assert_eq(window.erase_button.text, "Borrar")
	assert_true(window.keep_button.has_meta("answers"))
	assert_true(window.erase_button.has_meta("answers"))
	assert_eq(window.erase_button.get_theme_color("font_color"), Style.EMBER)
	assert_eq(window.keep_button.get_theme_color("font_color"), Style.GOLD)


func test_keep_the_cross_outside_and_escape_all_close_without_erasing() -> void:
	var ways: Array[Callable] = [
		func() -> void: window.keep_button.pressed.emit(),
		func() -> void: window.close_button.pressed.emit(),
		_press_outside,
		func() -> void:
			var escape := InputEventAction.new()
			escape.action = "ui_cancel"
			escape.pressed = true
			window._unhandled_input(escape),
	]
	for way in ways:
		_open()
		way.call()
		assert_false(window.is_open())
	await wait_seconds(EraseWindow.CLOSE_SECONDS + 0.2)
	assert_false(window.visible, "faded away")
	assert_eq(confirmed, [] as Array[int], "nothing erased")


func test_releasing_outside_does_not_close() -> void:
	_open()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	window._on_shade_input(click)
	assert_true(window.is_open())


func test_erasing_puts_the_lamp_out_first_then_confirms_once() -> void:
	_open()
	window.erase_button.pressed.emit()
	assert_true(window.is_erasing())
	assert_eq(confirmed, [] as Array[int], "not before the lamp is out")
	assert_true(window.erase_button.disabled)
	assert_true(window.keep_button.disabled)
	await wait_seconds(EraseWindow.GOING_OUT_SECONDS * 0.5)
	assert_between(window.lamp.burning, 0.01, 0.99, "going out, not at once")
	await wait_seconds(EraseWindow.GOING_OUT_SECONDS * 0.5 + 0.2)
	assert_eq(window.lamp.burning, 0.0)
	assert_eq(confirmed, [2] as Array[int])
	assert_false(window.is_open())
	window.finish_erasing()
	window.erase_button.pressed.emit()
	assert_eq(confirmed, [2] as Array[int], "only once")


func test_while_the_lamp_goes_out_it_cannot_be_called_off() -> void:
	_open()
	window.erase_button.pressed.emit()
	window.close()
	_press_outside()
	window.keep_button.pressed.emit()
	assert_true(window.is_open(), "the game is already being erased")
	window.finish_erasing()
	assert_eq(confirmed, [2] as Array[int])


func test_pressing_erase_twice_starts_it_once() -> void:
	_open()
	window.erase_button.pressed.emit()
	window.erase_button.pressed.emit()
	window.finish_erasing()
	assert_eq(confirmed, [2] as Array[int])


func test_a_damaged_game_is_erased_at_once_since_its_lamp_is_out() -> void:
	window.open(1, _game(SlotSummary.Status.DAMAGED), "", "")
	window.erase_button.pressed.emit()
	assert_eq(confirmed, [1] as Array[int])
	assert_false(window.is_open())


func test_opening_again_after_erasing_starts_fresh() -> void:
	_open()
	window.erase_button.pressed.emit()
	window.finish_erasing()
	_open()
	assert_false(window.is_erasing())
	assert_false(window.erase_button.disabled)
	assert_eq(window.lamp.burning, 1.0)


func test_finishing_when_nothing_is_being_erased_does_nothing() -> void:
	_open()
	window.finish_erasing()
	assert_true(window.is_open())
	assert_eq(confirmed, [] as Array[int])
