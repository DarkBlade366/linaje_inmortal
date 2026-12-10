extends GutTest
## The "Partidas" screen on its own: one card per slot, what each shows and
## what touching it does.

var screen: SlotsScreen
var played: Array[int] = []
var started: Array[int] = []
var erased: Array[int] = []


func _slot_summary(slot: int, status: SlotSummary.Status, who: String = "", stage: int = 0, saved_at: float = 0.0) -> SlotSummary:
	var summary := SlotSummary.new()
	summary.slot = slot
	summary.status = status
	summary.player_name = who
	summary.stage = stage
	summary.saved_at = saved_at
	return summary


func _open(summaries: Array[SlotSummary], current: int = 0, now: float = 10000.0) -> void:
	screen = SlotsScreen.new()
	screen.summaries = summaries
	screen.current = current
	screen.now = now
	screen.play_pressed.connect(func(slot: int) -> void: played.append(slot))
	screen.start_pressed.connect(func(slot: int) -> void: started.append(slot))
	screen.erase_pressed.connect(func(slot: int) -> void: erased.append(slot))
	add_child_autofree(screen)


func _usual() -> void:
	played.clear()
	started.clear()
	erased.clear()
	_open([
		_slot_summary(1, SlotSummary.Status.READY, "Zhao Mei", 4, 10000.0 - 7200.0),
		_slot_summary(2, SlotSummary.Status.READY, "Wang Lan", 1, 10000.0 - 30.0),
		_slot_summary(3, SlotSummary.Status.EMPTY),
	] as Array[SlotSummary], 1)


func before_each() -> void:
	_usual()


func test_each_slot_has_its_card_over_the_darkened_picture() -> void:
	assert_eq(screen.cards.size(), 3)
	assert_is(screen.get_child(0), TitleScenery, "the picture of the title behind")
	assert_is(screen.get_child(1), ColorRect, "darkened")
	assert_almost_eq((screen.get_child(1) as ColorRect).color.a, MenuFrame.SHADE, 0.001)


func test_a_card_with_a_game_shows_who_where_and_when_with_its_lamp_lit() -> void:
	assert_eq(screen.line_text(1), "Zhao Mei")
	assert_eq(screen.detail_text(1), "Etapa 4", "without the table of realms only the stage is known")
	assert_string_contains(screen.when_text(1), "Jugada hace 2 h")
	assert_eq(screen.when_text(2), "Jugada hace un momento")
	assert_eq((screen.lamps[1] as SoulLamp).burning, 1.0)


func test_a_free_card_has_its_lamp_out_and_offers_to_begin() -> void:
	assert_eq(screen.line_text(3), "Libre")
	assert_string_contains(screen.detail_text(3), "esperando un linaje")
	assert_eq(screen.when_text(3), "")
	assert_eq((screen.lamps[3] as SoulLamp).burning, 0.0)
	assert_true(screen.start_buttons.has(3))
	assert_false(screen.play_buttons.has(3))
	assert_false(screen.erase_buttons.has(3), "nothing to erase")


func test_the_last_game_played_stands_out_and_says_so() -> void:
	assert_true(screen.is_highlighted(1))
	assert_false(screen.is_highlighted(2))
	assert_false(screen.is_highlighted(3))


func test_no_card_stands_out_when_no_game_is_open() -> void:
	_open([_slot_summary(1, SlotSummary.Status.READY, "Zhao Mei", 1)] as Array[SlotSummary], 0)
	assert_false(screen.is_highlighted(1))


func test_touching_a_card_does_its_main_action() -> void:
	screen.press_card(2)
	assert_eq(played, [2] as Array[int])
	screen.press_card(3)
	assert_eq(started, [3] as Array[int])
	assert_eq(erased, [] as Array[int], "touching a card never erases")


func test_a_card_acts_when_the_touch_is_lifted_not_when_it_lands() -> void:
	var card := screen.cards[2] as PanelContainer
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	card.gui_input.emit(down)
	assert_eq(played, [] as Array[int])
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	card.gui_input.emit(up)
	assert_eq(played, [2] as Array[int])
	var finger := InputEventScreenTouch.new()
	finger.pressed = false
	card.gui_input.emit(finger)
	assert_eq(played, [2, 2] as Array[int])


func test_a_right_click_on_a_card_does_nothing() -> void:
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.pressed = false
	(screen.cards[1] as PanelContainer).gui_input.emit(up)
	assert_eq(played, [] as Array[int])


func test_the_words_of_a_card_do_what_they_say() -> void:
	(screen.play_buttons[1] as Button).pressed.emit()
	(screen.erase_buttons[2] as Button).pressed.emit()
	(screen.start_buttons[3] as Button).pressed.emit()
	assert_eq(played, [1] as Array[int])
	assert_eq(erased, [2] as Array[int])
	assert_eq(started, [3] as Array[int])


func test_a_damaged_slot_can_be_begun_again_or_erased_and_a_newer_one_touched_not_at_all() -> void:
	_open([
		_slot_summary(1, SlotSummary.Status.DAMAGED),
		_slot_summary(2, SlotSummary.Status.NEWER_VERSION),
		_slot_summary(3, SlotSummary.Status.RECOVERED, "Li Mei", 2, 9000.0),
	] as Array[SlotSummary])
	assert_eq(screen.line_text(1), "Partida dañada")
	assert_true(screen.start_buttons.has(1))
	assert_true(screen.erase_buttons.has(1))
	assert_eq(screen.line_text(2), "De una versión más nueva")
	assert_false(screen.start_buttons.has(2))
	assert_false(screen.play_buttons.has(2))
	assert_false(screen.erase_buttons.has(2))
	played.clear()
	started.clear()
	screen.press_card(2)
	assert_eq(played.size() + started.size(), 0, "a newer game cannot be touched")
	assert_string_contains(screen.when_text(3), "recuperada del respaldo")
	assert_eq((screen.lamps[2] as SoulLamp).burning, 0.0)


func test_back_is_at_the_top_and_answers_touches() -> void:
	var back_pressed := [false]
	screen.back_pressed.connect(func() -> void: back_pressed[0] = true)
	assert_string_contains(screen.back_button.text, "Volver")
	assert_true(screen.back_button.has_meta("answers"))
	assert_eq(screen.back_button.get_theme_color("font_color"), Style.GOLD, "as bright as the gear of the corner")
	screen.back_button.pressed.emit()
	assert_true(back_pressed[0])
	await wait_process_frames(2)
	for card: PanelContainer in screen.cards.values():
		assert_lt(screen.back_button.get_global_rect().position.y, card.get_global_rect().position.y)


func test_every_word_on_the_cards_answers_touches() -> void:
	for buttons: Dictionary in [screen.play_buttons, screen.start_buttons, screen.erase_buttons]:
		for button: Button in buttons.values():
			assert_true(button.has_meta("answers"), button.text)
