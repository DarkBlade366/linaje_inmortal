extends GutTest
## The bar at the bottom: painted icons with their names, the place on screen
## in gold, the others faded, the closed ones asleep with a lock, and a number
## in ember on the places that ask for attention.

var bar: NavBar
var chosen: Array[String] = []
var refused: Array[String] = []


func before_each() -> void:
	bar = NavBar.new()
	bar.size = Vector2(720, NavBar.HEIGHT)
	add_child_autofree(bar)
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
	assert_eq(chosen, ["valley"] as Array[String])
	assert_eq(place.name_label.get_theme_color("font_color"), Style.GOLD)
	assert_eq(GameIcons.grey_of(place.icon_view), 0.0)
	assert_eq(GameIcons.light_of(place.icon_view), 1.0)
	assert_true(place.current)


func test_the_place_chosen_is_bigger_than_the_others() -> void:
	bar.choose("valley")
	await wait_physics_frames(2)
	assert_gt(bar.place("valley").icon_view.size.x, bar.place("cultivation").icon_view.size.x)


func test_an_open_place_not_on_screen_is_faded_but_not_asleep() -> void:
	bar.choose("valley")
	var open := bar.place("cultivation")
	var closed := bar.place("family")
	assert_eq(open.name_label.get_theme_color("font_color"), Style.INK_DIM)
	assert_gt(GameIcons.grey_of(open.icon_view), 0.0)
	assert_lt(GameIcons.light_of(open.icon_view), 1.0)
	assert_gt(GameIcons.grey_of(closed.icon_view), GameIcons.grey_of(open.icon_view))
	assert_lt(GameIcons.light_of(closed.icon_view), GameIcons.light_of(open.icon_view))
	assert_eq(closed.name_label.get_theme_color("font_color"), Style.INK_FAINT)


func test_a_closed_place_shows_a_lock_and_refuses_to_open() -> void:
	bar.choose("valley")
	bar.choose("family")
	assert_true(bar.place("family").mark.locked)
	assert_false(bar.place("valley").mark.locked)
	assert_eq(bar.current(), "valley")
	assert_eq(refused, ["family"] as Array[String])
	assert_eq(chosen, ["valley"] as Array[String])


func test_a_place_that_opens_loses_its_lock_and_can_be_chosen() -> void:
	bar.set_open("family", true)
	assert_false(bar.place("family").mark.locked)
	bar.choose("family")
	assert_eq(bar.current(), "family")


func test_the_badge_shows_how_many_things_wait_and_goes_at_zero() -> void:
	bar.set_badge("valley", 2)
	assert_eq(bar.badge("valley"), 2)
	assert_eq(bar.badge_text("valley"), "2")
	assert_eq(bar.place("valley").mark.count, 2)
	bar.set_badge("valley", 0)
	assert_eq(bar.badge_text("valley"), "")
	assert_eq(bar.place("valley").mark.count, 0)


func test_a_badge_never_goes_below_zero_and_shows_99_plus_above() -> void:
	bar.set_badge("valley", -3)
	assert_eq(bar.badge("valley"), 0)
	bar.set_badge("valley", 140)
	assert_eq(bar.badge_text("valley"), "99+")


func test_a_closed_place_hides_its_badge_until_it_opens() -> void:
	bar.set_badge("family", 1)
	assert_eq(bar.badge("family"), 1)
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


func test_pressing_a_place_chooses_it_and_it_answers_the_touch() -> void:
	bar.place("cultivation").pressed.emit()
	assert_eq(bar.current(), "cultivation")
	assert_true(bar.place("cultivation").has_meta("answers"))


func test_the_places_share_the_width_of_the_bar() -> void:
	await wait_physics_frames(2)
	var width := bar.place("valley").size.x
	assert_almost_eq(width, 720.0 / 3.0, 1.0)
	assert_almost_eq(bar.place("family").size.x, width, 1.0)


func test_the_looks_go_from_awake_to_asleep() -> void:
	var current := NavBar.look(true, true)
	var open := NavBar.look(false, true)
	var closed := NavBar.look(false, false)
	assert_lt(current["grey"], open["grey"])
	assert_lt(open["grey"], closed["grey"])
	assert_gt(current["light"], open["light"])
	assert_gt(open["light"], closed["light"])
	assert_eq(NavBar.look(true, false), current)
