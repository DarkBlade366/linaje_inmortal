extends GutTest
## A round button of the valley's wood with a painted icon and no words: the
## way back to the valley, the groups of the force's rail.


func _disc(icon := "valley", words := "Volver al valle", side := 60.0) -> IconDisc:
	var d := IconDisc.new(icon, words, side)
	add_child_autofree(d)
	return d


func test_it_shows_its_icon_with_no_words_and_its_name_as_help() -> void:
	var d := _disc()
	assert_eq(d.text, "", "no words on the disc")
	assert_eq(d.tooltip_text, "Volver al valle")
	assert_eq(d.icon_view.texture, GameIcons.texture("valley"))
	assert_eq(d.custom_minimum_size, Vector2(60, 60))


func test_its_icon_sits_in_the_middle_of_the_disc() -> void:
	var d := _disc()
	await wait_frames(2)
	var middle := d.icon_view.position + d.icon_view.size / 2.0
	assert_almost_eq(middle.x, d.size.x / 2.0, 0.5)
	assert_almost_eq(middle.y, d.size.y / 2.0, 0.5)
	assert_almost_eq(d.icon_view.size.x, 60.0 * IconDisc.ICON_SHARE, 0.01)


func test_a_new_picture_takes_the_place_of_the_old() -> void:
	var d := _disc()
	d.picture = "elders"
	assert_eq(d.find_children("*", "TextureRect", true, false).size(), 1, "the old one is let go at once")
	assert_eq(d.icon_view.texture, GameIcons.texture("elders"))


func test_an_unknown_picture_leaves_the_disc_bare() -> void:
	var d := _disc("nothing_painted")
	assert_null(d.icon_view)
	assert_eq(d.find_children("*", "TextureRect", true, false).size(), 0)


func test_it_carries_a_count_and_a_ring_when_chosen() -> void:
	var d := _disc("elders", "Mayores", 54.0)
	assert_eq(d.count, 0)
	assert_false(d.lit)
	d.count = 3
	d.lit = true
	assert_eq(d.count, 3)
	assert_true(d.lit)


func test_pressing_it_is_heard() -> void:
	var d := _disc()
	watch_signals(d)
	d.pressed.emit()
	assert_signal_emitted(d, "pressed")
