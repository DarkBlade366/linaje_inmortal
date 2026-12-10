extends GutTest
## The card of the chapter between the opening story and the game.

var card: ChapterCard
var ended: int = 0


func before_each() -> void:
	ended = 0
	card = ChapterCard.new()
	card.finished.connect(func() -> void: ended += 1)
	add_child_autofree(card)


func _lift(event: InputEvent) -> void:
	card._gui_input(event)


func test_it_names_the_chapter() -> void:
	assert_eq(card.number_label.text, "Capítulo 1")
	assert_eq(card.name_label.text, "El valle")


func test_the_words_come_out_of_the_dark_smoothly_and_stay() -> void:
	assert_almost_eq(ChapterCard.shown(0.0), 0.0, 0.001)
	assert_almost_eq(ChapterCard.shown(ChapterCard.RISE_SECONDS), 1.0, 0.001)
	assert_almost_eq(ChapterCard.shown(ChapterCard.SHOW_SECONDS), 1.0, 0.001, "they stay out")
	assert_almost_eq(ChapterCard.shown(-1.0), 0.0, 0.001)
	var last := 0.0
	for step in range(1, 61):
		var now := ChapterCard.shown(ChapterCard.RISE_SECONDS * step / 60.0)
		assert_true(now >= last, "never goes back")
		assert_lt(now - last, 0.05, "no jump")
		last = now


func test_the_words_rise_into_place() -> void:
	await wait_process_frames(1)
	assert_gt(card._centre.position.y, 0.0, "below their place at first")
	await wait_seconds(ChapterCard.RISE_SECONDS + 0.2)
	assert_almost_eq(card._centre.position.y, 0.0, 0.01, "in place once out")


func test_the_words_are_fully_out_before_the_card_ends() -> void:
	assert_lt(ChapterCard.RISE_SECONDS, ChapterCard.SHOW_SECONDS, "the words are fully seen before the card ends")


func test_it_ends_by_itself_once() -> void:
	await wait_seconds(ChapterCard.SHOW_SECONDS - 0.5)
	assert_eq(ended, 0, "not before its time")
	await wait_seconds(0.8)
	assert_eq(ended, 1)
	await wait_seconds(0.3)
	assert_eq(ended, 1, "and only once")


func test_lifting_a_click_or_a_finger_ends_it_but_pressing_does_not() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	_lift(press)
	assert_eq(ended, 0)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	_lift(right)
	assert_eq(ended, 0, "other buttons do nothing")
	var touch := InputEventScreenTouch.new()
	touch.pressed = false
	_lift(touch)
	assert_eq(ended, 1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	_lift(click)
	assert_eq(ended, 1, "only once")


func test_it_covers_the_screen_and_takes_the_touches() -> void:
	assert_eq(card.mouse_filter, Control.MOUSE_FILTER_STOP)
	var dark := card.get_child(0) as ColorRect
	assert_eq(dark.color, Style.NIGHT)
