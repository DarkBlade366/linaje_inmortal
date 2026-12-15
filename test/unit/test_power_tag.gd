extends GutTest
## The power as the screens show it: the number and the fist of Power.


func _tag(font_size: int = Style.SIZE_SMALL) -> PowerTag:
	var tag := PowerTag.new(font_size, Style.CREAM_GOLD)
	add_child_autofree(tag)
	return tag


func test_the_power_icon_is_one_of_the_games_icons() -> void:
	assert_true(GameIcons.has("power"))
	var picture := GameIcons.texture("power")
	assert_not_null(picture, "assets/icons/power.png loads")
	assert_eq(maxi(picture.get_width(), picture.get_height()), 160, "the side of every icon")


func test_the_number_then_the_fist() -> void:
	var tag := _tag()
	tag.show_power(363)
	assert_eq(tag.text, "363")
	assert_eq(tag.get_child(0), tag.words, "the number first")
	assert_eq(tag.get_child(1), tag.picture, "the fist after it")
	assert_eq(tag.picture.texture, GameIcons.texture("power"))
	assert_false(tag.text.contains("marcas"), "the fist stands for the word")


func test_large_numbers_are_written_as_everywhere() -> void:
	var tag := _tag()
	tag.show_power(12345)
	assert_eq(tag.text, "12.345")
	tag.show_power(0)
	assert_eq(tag.text, "0", "no power still shows a number")


func test_words_can_go_before_the_number() -> void:
	var tag := _tag()
	tag.show_power(40, "Poder de la fuerza: ")
	assert_eq(tag.text, "Poder de la fuerza: 40")
	tag.show_power(41)
	assert_eq(tag.text, "41", "without words, only the number")


func test_the_fist_follows_the_size_of_the_letters() -> void:
	var small := _tag(Style.SIZE_TINY)
	var large := _tag(Style.SIZE_BODY)
	assert_eq(small.picture.custom_minimum_size, Vector2.ONE * roundf(Style.SIZE_TINY * PowerTag.ICON_SCALE))
	assert_gt(large.picture.custom_minimum_size.x, small.picture.custom_minimum_size.x)
	assert_eq(small.words.get_theme_font_size("font_size"), Style.SIZE_TINY)


func test_it_never_takes_a_touch() -> void:
	var tag := _tag()
	assert_eq(tag.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(tag.words.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(tag.picture.mouse_filter, Control.MOUSE_FILTER_IGNORE)
