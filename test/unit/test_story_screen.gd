extends GutTest
## The story screen: a touch anywhere turns the page, "Saltar" ends it.

var screen: StoryScreen
var ended: int = 0


func before_each() -> void:
	ended = 0
	screen = StoryScreen.new()
	screen.pages = Story.load_from_file("res://data/story.json").opening
	screen.given_name = "Xin"
	screen.family_name = "Zhao"
	screen.finished.connect(func() -> void: ended += 1)
	add_child_autofree(screen)


func _click(pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = pressed
	screen._gui_input(click)


func _touch(pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = pressed
	screen._gui_input(touch)


func test_it_opens_on_the_first_page_with_its_picture() -> void:
	assert_eq(screen.page_number(), 1)
	assert_eq(screen.picture.picture, "funeral")
	assert_string_contains(screen.page_text(), "la familia Zhao")
	assert_eq(screen.hint_text(), StoryScreen.HINT_NEXT)


func test_lifting_a_click_turns_the_page_but_pressing_does_not() -> void:
	_click(true)
	assert_eq(screen.page_number(), 1)
	_click(false)
	assert_eq(screen.page_number(), 2)
	assert_eq(screen.picture.picture, "hall_heir")


func test_lifting_a_finger_turns_the_page() -> void:
	_touch(true)
	assert_eq(screen.page_number(), 1)
	_touch(false)
	assert_eq(screen.page_number(), 2)


func test_other_buttons_of_the_mouse_do_nothing() -> void:
	_click(false, MOUSE_BUTTON_RIGHT)
	_click(false, MOUSE_BUTTON_WHEEL_DOWN)
	assert_eq(screen.page_number(), 1)


func test_each_page_shows_its_own_picture_and_the_last_invites_to_begin() -> void:
	var shown: Array[String] = []
	for page in 6:
		shown.append(screen.picture.picture)
		if page < 5:
			_click(false)
	assert_eq(shown, ["funeral", "hall_heir", "hall", "qi_lamp", "hall", "shen_messenger"])
	assert_eq(screen.page_number(), 6)
	assert_eq(screen.hint_text(), StoryScreen.HINT_LAST)
	assert_eq(ended, 0)
	_click(false)
	assert_eq(ended, 1, "a touch on the last page ends the story")
	_click(false)
	assert_eq(ended, 1, "and only once")


func test_skip_ends_the_story_once_from_any_page() -> void:
	_click(false)
	screen.skip_button.pressed.emit()
	assert_eq(ended, 1)
	screen.skip_button.pressed.emit()
	_click(false)
	assert_eq(ended, 1)


func test_skip_is_a_word_that_answers_like_every_other() -> void:
	assert_eq(screen.skip_button.text, "Saltar")
	assert_true(screen.skip_button.has_meta("answers"))


func test_the_first_page_shows_its_lamps_as_they_are() -> void:
	screen.free()
	screen = StoryScreen.new()
	screen.pages = Story.load_from_file("res://data/story.json").opening
	screen.first_page = 5
	add_child_autofree(screen)
	assert_eq(screen.page_number(), 5)
	assert_eq(screen.picture.lean(), 1.0, "a story opened at page 5 does not wait for the flame to lean")
	assert_eq(screen.picture.lit(), 1.0)


func test_the_picture_takes_the_top_and_the_text_goes_below() -> void:
	var holder := Control.new()
	holder.size = Vector2(720, 1280)
	add_child_autofree(holder)
	screen.reparent(holder)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await wait_process_frames(2)
	assert_almost_eq(screen.picture.position.y, 0.0, 0.5)
	assert_almost_eq(screen.picture.size.x, 720.0, 0.5)
	assert_between(screen.picture.size.y / 1280.0, StoryScreen.PICTURE_SHARE - 0.05, StoryScreen.PICTURE_SHARE + 0.05)
	assert_gt(screen._text.get_global_rect().position.y, screen.picture.get_global_rect().end.y - 1.0)
