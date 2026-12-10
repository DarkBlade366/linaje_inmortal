extends GutTest
## The painted pictures of the opening story and what moves in them.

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


func _box_in_cutter(name: String) -> Rect2:
	var source := FileAccess.get_file_as_string("res://tools/art/cut_story.py")
	var found := RegEx.create_from_string(name + r" = \((\d+), (\d+), (\d+), (\d+)\)").search(source)
	assert_not_null(found, "%s is in the cutter" % name)
	if found == null:
		return Rect2()
	var left := float(found.get_string(1))
	var top := float(found.get_string(2))
	return Rect2(left, top, float(found.get_string(3)) - left, float(found.get_string(4)) - top)


func test_every_picture_has_its_file_with_the_shape_of_the_painting() -> void:
	for key: String in StoryPage.PICTURE_KEYS:
		var texture := picture.texture(key)
		assert_not_null(texture, key)
		var ratio := float(texture.get_width()) / texture.get_height()
		assert_almost_eq(ratio, StoryPicture.PAINTING.x / StoryPicture.PAINTING.y, 0.002, key)


func test_the_cut_pieces_have_the_size_of_their_boxes() -> void:
	var texels := picture.texture("hall").get_width() / StoryPicture.PAINTING.x
	assert_eq(Vector2(picture.texture("old_flame").get_size()), StoryPicture.OLD_FLAME_BOX.size * texels)
	assert_eq(Vector2(picture.texture("old_window").get_size()), StoryPicture.OLD_FLAME_BOX.size * texels)
	assert_eq(Vector2(picture.texture("head_lit").get_size()), StoryPicture.HEAD_BOX.size * texels)


func test_the_boxes_are_the_same_as_in_the_cutter() -> void:
	assert_eq(_box_in_cutter("OLD_FLAME_BOX"), StoryPicture.OLD_FLAME_BOX)
	assert_eq(_box_in_cutter("HEAD_BOX"), StoryPicture.HEAD_BOX)


func test_every_page_of_the_opening_has_a_picture() -> void:
	assert_eq(story.opening.size(), 6)
	var shown: Array[String] = []
	for page in story.opening:
		assert_has(StoryPage.PICTURE_KEYS, page.picture)
		shown.append(page.picture)
	assert_eq(shown, ["funeral", "hall_heir", "hall", "qi_lamp", "hall", "shen_messenger"])


func test_the_view_never_leaves_the_painting() -> void:
	var whole := Rect2(Vector2.ZERO, StoryPicture.PAINTING)
	for page in story.opening:
		for view_size in SIZES:
			for time: float in [0.0, 3.0, 7.0, StoryPicture.PAN_SECONDS, 60.0]:
				var view := StoryPicture.view_rect(view_size, page.pan, page.zoom, time)
				assert_true(whole.grow(0.01).encloses(view), "%s at %s, %.0f s: %s" % [page.picture, view_size, time, view])
				assert_almost_eq(view.size.x / view.size.y, view_size.x / view_size.y, 0.001, "the view keeps the shape of the screen")


func test_the_view_travels_from_where_the_page_starts_to_where_it_ends_and_stays() -> void:
	var view_size := Vector2(720, 768)
	var pan := Vector2(0.3, 0.95)
	var start := StoryPicture.view_rect(view_size, pan, Vector2.ONE, 0.0)
	var travel := StoryPicture.PAINTING.y - start.size.y
	assert_almost_eq(start.position.y, 0.3 * travel, 0.01)
	var end := StoryPicture.view_rect(view_size, pan, Vector2.ONE, StoryPicture.PAN_SECONDS)
	assert_almost_eq(end.position.y, 0.95 * travel, 0.01)
	assert_eq(StoryPicture.view_rect(view_size, pan, Vector2.ONE, 100.0), end)


func test_the_travel_starts_and_stops_softly_and_never_goes_back() -> void:
	assert_eq(StoryPicture.travel(0.0), 0.0)
	assert_eq(StoryPicture.travel(StoryPicture.PAN_SECONDS), 1.0)
	assert_eq(StoryPicture.travel(-3.0), 0.0)
	var before := 0.0
	var time := 0.0
	while time <= StoryPicture.PAN_SECONDS:
		var now := StoryPicture.travel(time)
		assert_true(now >= before, "never goes back at %.2f s" % time)
		assert_lt(now - before, 0.01, "no jump at %.2f s" % time)
		before = now
		time += 1.0 / 60.0
	assert_lt(StoryPicture.travel(0.5), 0.01, "starts softly")


func test_the_page_where_the_flame_leans_draws_near_the_altar() -> void:
	var page := story.opening[4]
	assert_eq(page.old_lamp, StoryPage.OldLamp.LEANING)
	var start := StoryPicture.view_rect(Vector2(720, 768), page.pan, page.zoom, 0.0)
	var end := StoryPicture.view_rect(Vector2(720, 768), page.pan, page.zoom, StoryPicture.PAN_SECONDS)
	assert_lt(end.size.x, start.size.x * 0.7, "closer at the end")
	assert_true(end.has_point(StoryPicture.OLD_FIRE), "the ancient flame stays in view")
	assert_true(end.has_point(StoryPicture.HEAD_FIRE), "and so does the new lamp")


func test_a_view_with_no_room_shows_the_whole_painting_and_does_not_break() -> void:
	assert_eq(StoryPicture.view_rect(Vector2.ZERO, Vector2(0.5, 0.5), Vector2.ONE, 1.0), Rect2(Vector2.ZERO, StoryPicture.PAINTING))


func test_the_lit_lanterns_glow_where_the_painting_has_fire() -> void:
	for key: String in StoryPicture.LIT_LANTERNS:
		var image := picture.texture(key).get_image()
		var texels := image.get_width() / StoryPicture.PAINTING.x
		for fire: Vector2 in StoryPicture.LIT_LANTERNS[key]:
			var colour := image.get_pixelv(Vector2i(fire * texels))
			assert_gt(colour.r, 0.75, "%s %s is bright" % [key, fire])
			assert_gt(colour.r, colour.b + 0.2, "%s %s is warm" % [key, fire])


func test_a_page_comes_out_of_the_dark() -> void:
	assert_eq(StoryPicture.darkness(0.0), 1.0)
	assert_between(StoryPicture.darkness(StoryPicture.FADE_SECONDS / 2.0), 0.4, 0.6)
	assert_eq(StoryPicture.darkness(StoryPicture.FADE_SECONDS), 0.0)
	assert_eq(StoryPicture.darkness(30.0), 0.0)


func test_the_rain_falls_through_the_picture_and_comes_back() -> void:
	for index in StoryPicture.RAIN_DROPS:
		var before := StoryPicture.rain_drop(index, 0.0)
		var time := 0.0
		while time < StoryPicture.RAIN_SECONDS * 2.0:
			time += 1.0 / 60.0
			var now := StoryPicture.rain_drop(index, time)
			assert_between(now.x, -100.0, StoryPicture.PAINTING.x + 100.0)
			assert_between(now.y, -60.0, StoryPicture.PAINTING.y + 20.0)
			if now.y < before.y:
				assert_gt(before.y, StoryPicture.PAINTING.y - 40.0, "a drop only goes back up from the bottom")
			before = now
	assert_eq(StoryPicture.rain_drop(3, 1.25), StoryPicture.rain_drop(3, 1.25 + StoryPicture.RAIN_SECONDS), "it repeats")


func test_the_incense_smoke_rises_from_the_tip_and_fades_at_both_ends() -> void:
	for index in StoryPicture.SMOKE_PUFFS:
		for step in 40:
			var puff := StoryPicture.smoke_puff(index, step * 0.37)
			var at: Vector2 = puff["at"]
			assert_true(at.y <= StoryPicture.INCENSE_TIP.y + 0.01, "it rises")
			assert_between(float(puff["strength"]), 0.0, 0.56)
	var born := StoryPicture.smoke_puff(0, 0.0)
	assert_eq(born["at"], StoryPicture.INCENSE_TIP)
	assert_almost_eq(float(born["strength"]), 0.0, 0.001, "a puff is born unseen")


func test_the_qi_flows_from_the_palm_into_the_flame() -> void:
	assert_eq(StoryPicture.qi_point(0.0), StoryPicture.QI_PATH[0])
	assert_eq(StoryPicture.qi_point(1.0), StoryPicture.QI_PATH[-1])
	assert_eq(StoryPicture.qi_point(2.0), StoryPicture.QI_PATH[-1])
	var before := StoryPicture.qi_point(0.0)
	for step in range(1, 101):
		var now := StoryPicture.qi_point(step / 100.0)
		assert_lt(before.distance_to(now), 20.0, "the thread does not jump")
		before = now
	for index in StoryPicture.QI_MOTES:
		assert_between(StoryPicture.qi_mote(index, 5.5), 0.0, 1.0)


func test_the_account_is_written_inside_the_scroll_and_always_the_same() -> void:
	var strokes := StoryPicture.scroll_strokes()
	assert_gt(strokes.size(), 20, "there is writing")
	for stroke in strokes:
		for point in stroke:
			assert_true(StoryPicture.SCROLL.grow(1.5).has_point(point), "%s inside the scroll" % point)
	assert_eq(StoryPicture.scroll_strokes(), strokes, "the same every time")
	assert_true(StoryPicture.SCROLL.encloses(StoryPicture.seal_rect()), "the seal is on the scroll")


func test_the_new_lamp_lights_and_the_ancient_flame_leans_a_little_at_a_time() -> void:
	picture.show_page(_page("hall", StoryPage.Lamp.OUT, StoryPage.OldLamp.STILL), true)
	assert_eq(picture.lit(), 0.0)
	assert_eq(picture.lean(), 0.0)
	picture.show_page(_page("hall", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING))
	assert_eq(picture.lit(), 0.0, "not at once")
	await wait_process_frames(10)
	assert_between(picture.lit(), 0.01, 0.99, "lighting")
	assert_between(picture.lean(), 0.01, 0.99, "leaning")


func test_a_page_shown_settled_shows_the_lamps_as_they_end() -> void:
	picture.show_page(_page("hall", StoryPage.Lamp.LIT, StoryPage.OldLamp.LEANING), true)
	assert_eq(picture.lit(), 1.0)
	assert_eq(picture.lean(), 1.0)


func test_the_flame_leans_only_when_the_page_says_so() -> void:
	picture.show_page(_page("hall", StoryPage.Lamp.LIT, StoryPage.OldLamp.STILL), true)
	await wait_process_frames(10)
	assert_eq(picture.lean(), 0.0)


func test_a_new_page_starts_its_travel_and_its_fade_again() -> void:
	picture.show_page(_page("funeral"), true)
	picture.seconds = 9.0
	picture.show_page(_page("hall_heir"))
	assert_eq(picture.seconds, 0.0)
	assert_eq(picture.picture, "hall_heir")


func test_the_picture_does_not_catch_touches() -> void:
	assert_eq(picture.mouse_filter, Control.MOUSE_FILTER_IGNORE)
