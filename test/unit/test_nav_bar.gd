extends GutTest
## The places behind one small round button at the bottom right of the map:
## touching it unfolds them, each a smaller round button with its icon and
## its name; choosing one folds them away. A place shows only once it is
## open; a number in ember marks what waits, summed on the folded button.

var bar: NavBar
var chosen: Array[String] = []
var refused: Array[String] = []


func before_each() -> void:
	var holder := Control.new()
	holder.size = Vector2(720, 1100)
	add_child_autofree(holder)
	bar = NavBar.new()
	holder.add_child(bar)
	bar.add_place("valley", "Valle", true)
	bar.add_place("cultivation", "Cultivo", true)
	bar.add_place("family", "Familia", false)
	chosen.clear()
	refused.clear()
	bar.place_chosen.connect(func(id: String) -> void: chosen.append(id))
	bar.closed_place_touched.connect(func(id: String) -> void: refused.append(id))


func test_every_icon_of_the_game_exists() -> void:
	for icon: String in GameIcons.NAMES:
		var texture := GameIcons.texture(icon)
		assert_not_null(texture, icon)
		if texture != null:
			assert_gt(texture.get_width(), 64, icon)
			assert_gt(texture.get_height(), 64, icon)


func test_an_unknown_icon_is_none() -> void:
	assert_false(GameIcons.has("dragon"))
	assert_null(GameIcons.texture("dragon"))


func test_it_starts_folded_with_only_its_round_button() -> void:
	assert_false(bar.unfolded)
	assert_true(bar.menu.visible)
	for id in ["valley", "cultivation", "family"]:
		assert_false(bar.place(id).visible, id)


func test_touching_the_round_button_unfolds_the_open_places_and_again_folds_them() -> void:
	bar.menu.pressed.emit()
	assert_true(bar.unfolded)
	assert_true(bar.place("valley").visible)
	assert_true(bar.place("cultivation").visible)
	assert_false(bar.place("family").visible, "not open: not there, no lock")
	bar.menu.pressed.emit()
	assert_false(bar.unfolded)
	assert_false(bar.place("valley").visible)


func test_choosing_a_place_folds_the_menu() -> void:
	bar.set_unfolded(true)
	bar.place("cultivation").pressed.emit()
	assert_eq(bar.current(), "cultivation")
	assert_eq(chosen, ["cultivation"] as Array[String])
	assert_false(bar.unfolded)


func test_each_place_shows_its_icon_and_its_name_and_no_button_words() -> void:
	var place := bar.place("valley")
	assert_eq(place.text, "")
	assert_eq(place.name_label.text, "Valle")
	assert_eq(place.tooltip_text, "Valle")
	assert_eq(place.icon_view.texture, GameIcons.texture("valley"))
	assert_eq(bar.title("valley"), "Valle")
	assert_eq(bar.title("nowhere"), "")


func test_the_place_chosen_is_gold_and_in_full_colour() -> void:
	bar.choose("valley")
	var place := bar.place("valley")
	assert_eq(bar.current(), "valley")
	assert_eq(place.name_label.get_theme_color("font_color"), NavBar.LOOK_CURRENT["colour"])
	assert_ne(NavBar.LOOK_CURRENT["colour"], NavBar.LOOK_OPEN["colour"], "it stands out from the others")
	assert_eq(GameIcons.grey_of(place.icon_view), 0.0)
	assert_eq(GameIcons.light_of(place.icon_view), 1.0)
	assert_true(place.current)
	assert_false(bar.place("cultivation").current)


func test_a_place_not_on_screen_is_still_clear_to_read() -> void:
	bar.choose("valley")
	var open := bar.place("cultivation")
	assert_eq(open.name_label.get_theme_color("font_color"), NavBar.LOOK_OPEN["colour"])
	assert_lt(GameIcons.grey_of(open.icon_view), 0.3)
	assert_gt(GameIcons.light_of(open.icon_view), 0.8)


func test_a_place_that_is_not_open_refuses_to_open() -> void:
	assert_false(bar.shown("family"))
	bar.choose("valley")
	bar.choose("family")
	assert_eq(bar.current(), "valley")
	assert_eq(refused, ["family"] as Array[String])


func test_a_place_that_opens_appears_and_can_be_chosen() -> void:
	bar.set_open("family", true)
	bar.set_unfolded(true)
	assert_true(bar.place("family").visible)
	bar.choose("family")
	assert_eq(bar.current(), "family")
	bar.set_open("family", false)
	bar.set_unfolded(true)
	assert_false(bar.place("family").visible, "closed again, it goes")


func test_a_place_kept_out_never_shows_but_can_be_chosen_by_code() -> void:
	bar.hide_place("valley")
	bar.set_unfolded(true)
	assert_false(bar.place("valley").visible)
	bar.set_badge("valley", 3)
	assert_eq(bar.badge_text("valley"), "")
	assert_eq(bar.waiting(), 0, "nor on the round button")
	bar.choose("valley")
	assert_eq(bar.current(), "valley")


func test_the_badge_shows_how_many_things_wait_and_goes_at_zero() -> void:
	bar.set_badge("valley", 2)
	assert_eq(bar.badge("valley"), 2)
	assert_eq(bar.badge_text("valley"), "2")
	assert_eq(bar.place("valley").mark.count, 2)
	bar.set_badge("valley", 0)
	assert_eq(bar.badge_text("valley"), "")
	assert_eq(bar.place("valley").mark.count, 0)


func test_folded_the_round_button_carries_what_waits_everywhere() -> void:
	bar.set_badge("valley", 2)
	bar.set_badge("cultivation", 1)
	bar.set_badge("family", 5)
	assert_eq(bar.waiting(), 3, "a closed place's count is not there yet")
	assert_eq(bar.menu.mark.count, 3)
	bar.set_unfolded(true)
	assert_eq(bar.menu.mark.count, 0, "unfolded, each place says its own")


func test_a_badge_never_goes_below_zero_and_shows_99_plus_above() -> void:
	bar.set_badge("valley", -3)
	assert_eq(bar.badge("valley"), 0)
	bar.set_badge("valley", 140)
	assert_eq(bar.badge_text("valley"), "99+")


func test_a_closed_place_keeps_its_badge_until_it_opens() -> void:
	bar.set_badge("family", 1)
	assert_eq(bar.badge_text("family"), "")
	assert_eq(bar.place("family").mark.count, 0)
	bar.set_open("family", true)
	assert_eq(bar.badge_text("family"), "1")
	assert_eq(bar.place("family").mark.count, 1)


func test_unknown_places_are_ignored() -> void:
	bar.set_badge("nowhere", 3)
	bar.set_open("nowhere", true)
	bar.choose("nowhere")
	assert_eq(bar.badge("nowhere"), 0)
	assert_eq(bar.current(), "")
	assert_eq(chosen.size() + refused.size(), 0)


func test_pressing_a_place_answers_the_touch() -> void:
	assert_true(bar.place("cultivation").has_meta("answers"))
	assert_true(bar.menu.has_meta("answers"))


func test_pressing_the_place_on_screen_goes_home() -> void:
	bar.home = "valley"
	bar.choose("cultivation")
	bar.place("cultivation").pressed.emit()
	assert_eq(bar.current(), "valley")


func test_it_stands_small_at_the_bottom_right_and_unfolds_upwards() -> void:
	await wait_physics_frames(2)
	var holder := bar.get_parent() as Control
	var folded := bar.get_rect()
	assert_almost_eq(folded.end.x, holder.size.x - NavBar.MARGIN, 1.0, "at the right edge")
	assert_almost_eq(folded.end.y, holder.size.y - NavBar.MARGIN, 1.0, "at the bottom")
	assert_lt(folded.size.x, 80.0, "folded, only a small round button")
	assert_lt(folded.size.y, 80.0)
	bar.set_unfolded(true)
	await wait_physics_frames(2)
	var open := bar.get_rect()
	assert_almost_eq(open.end.y, holder.size.y - NavBar.MARGIN, 1.0, "still at the bottom")
	var menu := bar.menu.get_global_rect()
	# "valley" was added first: it stands nearest the round button.
	var a := bar.place("valley").get_global_rect()
	var b := bar.place("cultivation").get_global_rect()
	assert_lt(a.end.y, menu.position.y + 1.0, "the places above the round button")
	assert_lt(b.end.y, a.position.y + 1.0, "the first added nearest it")
	assert_almost_eq(a.end.x, menu.end.x, 1.0, "their discs in a line with it")
	assert_lt(open.size.x, holder.size.x * 0.35, "leaving the map free")


func test_a_badge_sits_on_its_own_disc() -> void:
	bar.set_badge("valley", 4)
	bar.set_unfolded(true)
	await wait_physics_frames(2)
	var place := bar.place("valley")
	# On its disc's rim, up and to the right: its middle on the place's own button.
	assert_true(place.get_global_rect().has_point(place.mark.get_global_rect().get_center()))
	var above := bar.place("cultivation")
	assert_false(place.mark.get_global_rect().intersects(above.get_global_rect()), "clear of the place above")


func test_folded_the_round_button_shows_the_lineages_flame_and_unfolded_a_cross() -> void:
	assert_eq(bar.menu.flame.texture, GameIcons.texture("flame"))
	bar.menu.queue_redraw()
	await wait_frames(2)
	assert_true(bar.menu.flame.visible)
	bar.set_unfolded(true)
	await wait_frames(2)
	assert_false(bar.menu.flame.visible, "a cross instead, to fold them away")


func test_the_place_on_screen_is_left_out_of_the_list() -> void:
	bar.choose("cultivation")
	bar.set_unfolded(true)
	assert_false(bar.place("cultivation").visible, "no need to go where you already are")
	assert_true(bar.place("valley").visible)
	bar.choose("valley")
	bar.set_unfolded(true)
	assert_true(bar.place("cultivation").visible)
	assert_false(bar.place("valley").visible)
