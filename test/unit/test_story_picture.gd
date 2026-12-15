extends GutTest
## The painted scenes of the opening story, made of layers, and what moves in
## them.

const SIZES: Array[Vector2] = [Vector2(720, 768), Vector2(720, 300), Vector2(400, 1200), Vector2(1600, 700)]

var picture: StoryPicture
var story: Story


func before_each() -> void:
	story = Story.load_from_file("res://data/story.json")
	picture = StoryPicture.new()
	picture.size = Vector2(720, 768)
	add_child_autofree(picture)


func _page(picture_key: String, lamp := StoryPage.Lamp.OUT, old := StoryPage.OldLamp.HIDDEN) -> StoryPage:
	var page := StoryPage.new()
	page.picture = picture_key
	page.lamp = lamp
	page.old_lamp = old
	return page


func _inside(point: Vector2, view: Rect2) -> bool:
	return view.grow(-10.0).has_point(point)


# --- the pieces ------------------------------------------------------------------

func test_every_scene_has_its_plate_with_the_shape_of_the_painting() -> void:
	for key: String in StoryPage.PICTURE_KEYS:
		assert_true(StoryPicture.PLATES.has(key), "%s has a plate" % key)
		var texture := picture.texture(StoryPicture.PLATES[key])
		assert_not_null(texture, key)
		if texture == null:
			continue
		var ratio := float(texture.get_width()) / texture.get_height()
		assert_almost_eq(ratio, StoryPicture.PAINTING.x / StoryPicture.PAINTING.y, 0.01, key)


func test_every_figure_has_its_piece_and_stands_in_the_painting() -> void:
	for key: String in StoryPicture.FIGURES:
		for figure: Array in StoryPicture.FIGURES[key]:
			assert_not_null(picture.texture(figure[0]), figure[0])
			var box: Rect2 = figure[1]
			assert_between(box.position.x, -box.size.x * 0.5, StoryPicture.PAINTING.x, "%s in %s" % [figure[0], key])
			assert_lt(box.position.y, StoryPicture.PAINTING.y, "%s in %s" % [figure[0], key])
			assert_gte(figure[2], 1.0, "nothing stands behind the plate")


func test_a_figure_keeps_the_shape_of_its_piece() -> void:
	for key: String in StoryPicture.FIGURES:
		for figure: Array in StoryPicture.FIGURES[key]:
			var texture := picture.texture(figure[0])
			var box: Rect2 = figure[1]
			var piece := float(texture.get_width()) / texture.get_height()
			assert_almost_eq(box.size.x / box.size.y, piece, 0.03, "%s in %s not stretched" % [figure[0], key])


func test_the_hand_rests_where_it_was_cut_from() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(StoryPicture.FOLDER + "hand.json"))
	assert_eq(StoryPicture.HAND_RECT, Rect2(raw[0], raw[1], raw[2], raw[3]))
	var texture := picture.texture("hand")
	assert_almost_eq(float(texture.get_width()) / texture.get_height(),
			StoryPicture.HAND_RECT.size.x / StoryPicture.HAND_RECT.size.y, 0.02, "not stretched")


func test_the_flames_and_the_hand_have_their_pieces() -> void:
	for piece: String in ["flame_lamp", "flame_old", "hand", "hall_lights", "lamp_lights"]:
		assert_not_null(picture.texture(piece), piece)


func test_every_page_of_the_opening_has_a_scene() -> void:
	assert_gt(story.opening.size(), 0)
	for page in story.opening:
		assert_true(page.picture in StoryPage.PICTURE_KEYS, page.picture)


func test_the_night_page_has_what_the_spark_says() -> void:
	var nights := story.opening.filter(func(page: StoryPage) -> bool: return page.picture == "night")
	assert_eq(nights.size(), 1)
	assert_gt((nights[0] as StoryPage).spark.size(), 0)


# --- the view ------------------------------------------------------------------

func test_the_view_never_leaves_the_painting() -> void:
	var whole := Rect2(Vector2.ZERO, StoryPicture.PAINTING)
	for size in SIZES:
		for page in story.opening:
			for time in [0.0, 3.0, 7.0, 14.0, 40.0]:
				var view := StoryPicture.view_rect(size, page.pan, page.zoom, time)
				assert_true(whole.grow(0.01).encloses(view), "%s at %s, %s s" % [page.picture, size, time])


func test_the_view_travels_from_where_the_page_starts_to_where_it_ends_and_stays() -> void:
	var size := Vector2(720, 768)
	var start := StoryPicture.view_rect(size, Vector2(0.1, 0.9), Vector2.ONE, 0.0)
	var end := StoryPicture.view_rect(size, Vector2(0.1, 0.9), Vector2.ONE, StoryPicture.PAN_SECONDS)
	assert_lt(start.position.y, end.position.y)
	assert_eq(StoryPicture.view_rect(size, Vector2(0.1, 0.9), Vector2.ONE, 99.0), end)


func test_the_travel_starts_and_stops_softly_and_never_goes_back() -> void:
	assert_eq(StoryPicture.travel(0.0), 0.0)
	assert_eq(StoryPicture.travel(StoryPicture.PAN_SECONDS), 1.0)
	var last := 0.0
	for step in 50:
		var now := StoryPicture.travel(step * StoryPicture.PAN_SECONDS / 49.0)
		assert_gte(now, last)
		last = now
	assert_lt(StoryPicture.travel(0.5), 0.5 / StoryPicture.PAN_SECONDS, "it starts softly")


func test_a_view_with_no_room_shows_the_whole_painting_and_does_not_break() -> void:
	assert_eq(StoryPicture.view_rect(Vector2.ZERO, Vector2(0.5, 0.5), Vector2.ONE, 1.0), Rect2(Vector2.ZERO, StoryPicture.PAINTING))


func test_the_altar_page_shows_both_lamps_while_the_spark_goes_down() -> void:
	var altar: StoryPage = story.opening.filter(func(page: StoryPage) -> bool: return page.picture == "old_lamp")[0]
	var from := StoryPicture.SPARK_LEAVES_AT
	for time in [from, from + StoryPicture.SPARK_FLIGHT * 0.5, from + StoryPicture.SPARK_FLIGHT]:
		var view := StoryPicture.view_rect(Vector2(720, 768), altar.pan, altar.zoom, time)
		assert_true(_inside(StoryPicture.ALTAR_OLD_FIRE, view), "the ancient flame in view at %s s" % time)
		assert_true(_inside(StoryPicture.ALTAR_HEAD_FIRE, view), "the new lamp in view at %s s" % time)


func test_nearer_figures_slide_further_as_the_view_travels() -> void:
	picture.show_page(_page("hall_heir"))
	assert_eq(picture.depth_shift(1.3), Vector2.ZERO, "nothing has moved yet")
	var page := _page("hall_heir")
	page.pan = Vector2(0.1, 0.9)
	picture.show_page(page)
	picture.seconds = StoryPicture.PAN_SECONDS
	assert_eq(picture.depth_shift(1.0), Vector2.ZERO, "what stands with the plate moves with it")
	var near := picture.depth_shift(1.3)
	var nearer := picture.depth_shift(1.6)
	assert_lt(near.y, 0.0, "the view went down, what is near slides up past the plate")
	assert_lt(nearer.y, near.y)


func test_a_page_comes_out_of_the_dark() -> void:
	assert_eq(StoryPicture.darkness(0.0), 1.0)
	assert_eq(StoryPicture.darkness(StoryPicture.FADE_SECONDS), 0.0)
	assert_between(StoryPicture.darkness(StoryPicture.FADE_SECONDS / 2.0), 0.4, 0.6)


func test_a_new_page_starts_its_travel_and_its_fade_again() -> void:
	picture.show_page(story.opening[0])
	picture.seconds = 9.0
	picture.show_page(story.opening[1])
	assert_eq(picture.seconds, 0.0)
	assert_eq(StoryPicture.darkness(picture.seconds), 1.0)


func test_the_picture_does_not_catch_touches() -> void:
	assert_eq(picture.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(picture.spark.mouse_filter, Control.MOUSE_FILTER_IGNORE)


# --- the hall's lights -------------------------------------------------------------

func test_the_hall_has_its_lights_the_ancient_lamp_first() -> void:
	var lights := picture.hall_lights()
	assert_gt(lights.size(), 4)
	assert_true(lights[StoryPicture.OLD_LIGHT].has_point(StoryPicture.HALL_OLD_FIRE), "the first light is the ancient lamp")
	for index in range(1, lights.size()):
		assert_false(lights[index].has_point(StoryPicture.HALL_OLD_FIRE))


func test_before_the_heir_every_lamp_of_the_living_burns() -> void:
	for index in range(1, 9):
		assert_eq(StoryPicture.light_share("hall_heir", index, 0.0), 1.0)


func test_in_the_hall_the_lamps_light_one_after_another() -> void:
	assert_eq(StoryPicture.light_share("hall", 1, 0.0), 0.0, "dark when the page shows")
	var time := StoryPicture.LIGHTS_FROM + StoryPicture.LIGHT_SECONDS * 0.5
	assert_gt(StoryPicture.light_share("hall", 1, time), StoryPicture.light_share("hall", 3, time),
			"the first is further along than the third")
	assert_eq(StoryPicture.light_share("hall", 8, 30.0), 1.0, "all lit in the end")
	var last := 0.0
	for step in 40:
		var now := StoryPicture.light_share("hall", 2, step * 0.2)
		assert_gte(now, last, "a lamp never goes out again")
		last = now


func test_other_scenes_light_no_lamps_of_the_hall() -> void:
	for key in ["funeral", "qi_lamp", "old_lamp", "night", "shen_messenger"]:
		assert_eq(StoryPicture.light_share(key, 1, 10.0), 0.0, key)


# --- the funeral and the gate ------------------------------------------------------

func test_the_rain_falls_through_the_picture_and_comes_back() -> void:
	var first := StoryPicture.rain_drop(3, 0.0)
	var later := StoryPicture.rain_drop(3, 0.01)
	assert_gt(later.y, first.y, "it falls")
	var top := StoryPicture.rain_drop(3, 0.0)
	var round_trip := StoryPicture.rain_drop(3, StoryPicture.RAIN_SECONDS)
	assert_almost_eq(round_trip.y, top.y, 0.01, "it comes back at the same height")
	for index in 30:
		var drop := StoryPicture.rain_drop(index, index * 0.37)
		assert_between(drop.y, -60.0, StoryPicture.PAINTING.y + 20.0)


func test_it_rains_on_the_funeral_and_stops_at_the_gate() -> void:
	assert_eq(StoryPicture.rain_strength("funeral", 0.0), 1.0)
	assert_eq(StoryPicture.rain_strength("funeral", 30.0), 1.0)
	assert_eq(StoryPicture.rain_strength("shen_messenger", 0.0), 1.0)
	assert_between(StoryPicture.rain_strength("shen_messenger", StoryPicture.RAIN_STOPS_SECONDS / 2.0), 0.3, 0.7)
	assert_eq(StoryPicture.rain_strength("shen_messenger", StoryPicture.RAIN_STOPS_SECONDS), 0.0)
	for key in ["hall", "hall_heir", "qi_lamp", "old_lamp", "night"]:
		assert_eq(StoryPicture.rain_strength(key, 1.0), 0.0, "no rain inside: " + key)


func test_the_incense_smoke_rises_from_the_tip_and_fades_at_both_ends() -> void:
	var born: Dictionary = StoryPicture.smoke_puff(0, 0.0)
	assert_almost_eq((born["at"] as Vector2).y, StoryPicture.INCENSE_TIP.y, 0.5)
	assert_almost_eq(born["strength"], 0.0, 0.01)
	var risen: Dictionary = StoryPicture.smoke_puff(0, StoryPicture.SMOKE_SECONDS * 0.5)
	assert_lt((risen["at"] as Vector2).y, StoryPicture.INCENSE_TIP.y - 40.0)
	assert_gt(risen["strength"], 0.4)


func test_the_mist_drifts_slowly_and_comes_back() -> void:
	assert_eq(StoryPicture.fog_drift(0.0), 0.0)
	assert_between(StoryPicture.fog_drift(1.0), 0.1, 30.0, "it drifts slowly")
	assert_almost_eq(StoryPicture.fog_drift(StoryPicture.FOG_SECONDS), 0.0, 0.01, "and comes back")
	assert_not_null(picture.texture("fog"))


func test_mist_lies_only_over_the_valley_outside() -> void:
	for key: String in StoryPicture.FOG_THICKNESS:
		assert_true(key in ["funeral", "shen_messenger"], key)
	for key in ["hall", "hall_heir", "qi_lamp", "old_lamp", "night"]:
		assert_false(StoryPicture.FOG_THICKNESS.has(key), "no mist inside: " + key)


# --- the hand, the qi and the new lamp ---------------------------------------------------

func test_the_hand_comes_in_from_the_side_and_stops_softly() -> void:
	assert_eq(StoryPicture.hand_offset(0.0), StoryPicture.HAND_FROM)
	assert_eq(StoryPicture.hand_offset(StoryPicture.HAND_SECONDS), Vector2.ZERO)
	assert_eq(StoryPicture.hand_offset(9.0), Vector2.ZERO)
	var last := StoryPicture.HAND_FROM.length() + 1.0
	for step in 20:
		var now := StoryPicture.hand_offset(step * StoryPicture.HAND_SECONDS / 19.0).length()
		assert_lt(now, last, "it keeps coming")
		last = now


func test_the_qi_flows_from_under_the_palm_into_the_wick() -> void:
	assert_true(StoryPicture.HAND_RECT.grow(20.0).has_point(StoryPicture.qi_point(0.0)), "it starts under the hand")
	assert_lt(StoryPicture.qi_point(1.0).distance_to(StoryPicture.LAMP_WICK), 15.0, "it ends at the wick")
	assert_lt(StoryPicture.qi_point(0.0).y, StoryPicture.qi_point(0.5).y)
	assert_lt(StoryPicture.qi_point(0.5).y, StoryPicture.qi_point(1.0).y)


func test_the_qi_flows_once_the_hand_is_there_and_stops_when_the_lamp_lights() -> void:
	assert_eq(StoryPicture.qi_strength(0.0), 0.0)
	assert_eq(StoryPicture.qi_strength(StoryPicture.QI_FROM), 0.0)
	assert_eq(StoryPicture.qi_strength((StoryPicture.QI_FROM + StoryPicture.QI_LIGHTS_AT) / 2.0 + 0.3), 1.0)
	assert_eq(StoryPicture.qi_strength(StoryPicture.QI_LIGHTS_AT + 2.0), 0.0)


func test_the_lamp_given_qi_lights_only_when_the_qi_reaches_it() -> void:
	assert_false(StoryPicture.lamp_wanted("qi_lamp", StoryPage.Lamp.LIT, 0.0))
	assert_false(StoryPicture.lamp_wanted("qi_lamp", StoryPage.Lamp.LIT, StoryPicture.QI_LIGHTS_AT - 0.1))
	assert_true(StoryPicture.lamp_wanted("qi_lamp", StoryPage.Lamp.LIT, StoryPicture.QI_LIGHTS_AT))
	assert_false(StoryPicture.lamp_wanted("qi_lamp", StoryPage.Lamp.OUT, 99.0))
	assert_true(StoryPicture.lamp_wanted("hall", StoryPage.Lamp.LIT, 0.0), "elsewhere as the page says")
	assert_false(StoryPicture.lamp_wanted("hall", StoryPage.Lamp.OUT, 0.0))


func test_the_lamp_given_qi_starts_dark_even_when_shown_settled() -> void:
	picture.show_page(_page("qi_lamp", StoryPage.Lamp.LIT), true)
	assert_eq(picture.lit(), 0.0)


func test_the_new_lamp_lights_and_the_ancient_flame_leans_a_little_at_a_time() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_between(picture.lit(), 0.0001, 0.999)
	assert_between(picture.lean(), 0.0001, 0.999)


func test_a_page_shown_settled_shows_the_lamps_as_they_end() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING), true)
	assert_eq(picture.lit(), 1.0)
	assert_eq(picture.lean(), 1.0)


func test_the_flame_leans_only_when_the_page_says_so() -> void:
	picture.show_page(_page("hall", StoryPage.Lamp.LIT, StoryPage.OldLamp.STILL), true)
	assert_eq(picture.lean(), 0.0)


# --- the spark ------------------------------------------------------------------

func test_the_spark_waits_until_the_ancient_flame_has_leant() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	picture.seconds = StoryPicture.SPARK_LEAVES_AT - 0.2
	await get_tree().process_frame
	assert_false(picture.spark.visible)


func test_the_spark_leaves_the_ancient_flame_and_goes_into_the_new_lamp() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	picture.seconds = StoryPicture.SPARK_LEAVES_AT
	await get_tree().process_frame
	assert_true(picture.spark.visible)
	assert_true(picture.spark.flying)
	assert_lt(picture.spark.point.distance_to(picture.to_screen(StoryPicture.ALTAR_OLD_FIRE)), 30.0, "from the ancient flame")
	picture.spark.place_at(picture.to_screen(StoryPicture.ALTAR_HEAD_FIRE))
	picture.seconds = StoryPicture.SPARK_LEAVES_AT + StoryPicture.SPARK_FLIGHT + 0.05
	await get_tree().process_frame
	assert_false(picture.spark.visible, "gone into the new lamp")
	assert_gt(picture.flare(), 0.5, "which flares")
	picture.seconds += 3.0
	assert_eq(picture.flare(), 0.0, "and settles")


func test_no_spark_leaves_a_flame_that_does_not_lean() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.STILL))
	picture.seconds = StoryPicture.SPARK_LEAVES_AT + 1.0
	await get_tree().process_frame
	assert_false(picture.spark.visible)
	assert_eq(picture.flare(), 0.0)


func test_at_night_the_spark_comes_out_and_says_its_lines_in_order() -> void:
	var page := _page("night", StoryPage.Lamp.LIT, StoryPage.OldLamp.STILL)
	page.spark = ["Uno.", "Dos."] as Array[String]
	picture.show_page(page)
	picture.seconds = StoryPicture.NIGHT_SPARK_AT
	await get_tree().process_frame
	assert_true(picture.spark.visible)
	assert_false(picture.spark.speaking, "it floats out before it speaks")
	picture.seconds = StoryPicture.NIGHT_FIRST_LINE_AT
	await get_tree().process_frame
	assert_eq(picture.spark.line_label.text, "Uno.")
	picture.spark.hush()
	picture.seconds += StoryPicture.NIGHT_LINE_GAP + 0.01
	await get_tree().process_frame
	assert_eq(picture.spark.line_label.text, "Dos.")
	picture.spark.hush()
	picture.seconds += 5.0
	await get_tree().process_frame
	assert_false(picture.spark.speaking, "nothing more to say")


func test_a_new_page_puts_the_spark_away() -> void:
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	picture.seconds = StoryPicture.SPARK_LEAVES_AT
	await get_tree().process_frame
	picture.show_page(_page("shen_messenger", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	assert_false(picture.spark.visible)
	assert_false(picture.spark.speaking)


# --- the sounds -----------------------------------------------------------------

func _board() -> SoundBoard:
	var board := SoundBoard.new()
	add_child_autofree(board)
	return board


func test_the_rain_is_heard_as_hard_as_it_falls() -> void:
	var board := _board()
	picture.show_page(_page("funeral"))
	picture._process(0.1)
	assert_eq(board.ambience_track, StoryPicture.RAIN_SOUND, "it rains at the funeral")
	assert_almost_eq(board.ambience_level, StoryPicture.RAIN_VOLUME, 0.001, "soft, under the words")
	picture.show_page(_page("shen_messenger"))
	picture._process(StoryPicture.RAIN_STOPS_SECONDS * 0.5)
	assert_almost_eq(board.ambience_level, 0.5 * StoryPicture.RAIN_VOLUME, 0.01, "softer as it stops at the gate")
	picture._process(StoryPicture.RAIN_STOPS_SECONDS)
	assert_eq(board.ambience_track, "", "stopped")
	picture.show_page(_page("funeral"))
	picture._process(0.1)
	picture.visible = false
	picture._process(0.1)
	assert_eq(board.ambience_track, "", "a hidden story is not heard")


func test_leaving_the_story_stops_the_rain() -> void:
	var board := _board()
	picture.show_page(_page("funeral"))
	picture._process(0.1)
	remove_child(picture)
	assert_eq(board.ambience_track, "")
	add_child(picture)


func test_the_new_lamp_crackles_once_as_the_qi_reaches_it() -> void:
	var board := _board()
	picture.show_page(_page("qi_lamp", StoryPage.Lamp.LIT))
	picture._process(StoryPicture.QI_LIGHTS_AT - 0.1)
	assert_false(board.heard.has("lamp_crackle"), "not before the qi arrives")
	picture._process(0.2)
	picture._process(1.0)
	assert_eq(board.heard.count("lamp_crackle"), 1)


func test_the_spark_chimes_as_it_comes_out() -> void:
	var board := _board()
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	picture._process(StoryPicture.SPARK_LEAVES_AT - 0.1)
	assert_false(board.heard.has("spark_chime"))
	picture._process(0.2)
	picture._process(0.5)
	assert_eq(board.heard.count("spark_chime"), 1, "once, as it leaves the ancient flame")
	picture.show_page(_page("night"))
	picture._process(StoryPicture.NIGHT_SPARK_AT + 0.1)
	assert_eq(board.heard.count("spark_chime"), 2, "and again when it comes out at night")


func test_at_night_each_line_stays_until_a_touch_moves_it_on() -> void:
	var page := _page("night", StoryPage.Lamp.LIT, StoryPage.OldLamp.STILL)
	page.spark = ["Uno.", "Dos."] as Array[String]
	picture.show_page(page)
	assert_true(picture.take_touch(), "a touch before it comes out brings it out")
	assert_true(picture.spark.visible)
	assert_eq(picture.spark.line_label.text, "Uno.", "and it speaks right away")
	picture.seconds += 0.01
	await get_tree().process_frame
	assert_eq(picture.spark.line_label.text, "Uno.", "still the first")
	picture.seconds += 60.0
	picture.spark._process(60.0)
	assert_true(picture.spark.speaking, "a line does not go away on its own")
	assert_true(picture.take_touch())
	assert_eq(picture.spark.line_label.text, "Dos.")
	assert_eq(picture.lines_said(), 2)
	assert_false(picture.take_touch(), "the last one is out: the touch is for the page")


func test_on_a_page_where_the_spark_says_nothing_a_touch_is_for_the_page() -> void:
	picture.show_page(_page("funeral"))
	assert_false(picture.take_touch())
	picture.show_page(_page("old_lamp", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	assert_false(picture.take_touch())
