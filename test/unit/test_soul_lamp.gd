extends GutTest
## The official lamp: the two cut pictures and how the lamp draws them.

var lamp: SoulLamp


func before_each() -> void:
	lamp = SoulLamp.new()
	lamp.size = Vector2(120, 160)
	add_child_autofree(lamp)


func _alpha_at(texture: Texture2D, at: Vector2i) -> float:
	return texture.get_image().get_pixelv(at).a


func test_both_pictures_exist_and_have_the_same_size() -> void:
	var unlit := SoulLamp.unlit_picture()
	var lit := SoulLamp.lit_picture()
	assert_not_null(unlit)
	assert_not_null(lit)
	assert_eq(unlit.get_size(), lit.get_size())


func test_the_white_around_the_lamp_is_cut_away_and_the_lamp_stays() -> void:
	for texture: Texture2D in [SoulLamp.unlit_picture(), SoulLamp.lit_picture()]:
		var last := Vector2i(texture.get_width() - 1, texture.get_height() - 1)
		for corner: Vector2i in [Vector2i.ZERO, Vector2i(last.x, 0), Vector2i(0, last.y), last]:
			assert_eq(_alpha_at(texture, corner), 0.0, "corner %s" % corner)
		var middle := Vector2i(texture.get_width() / 2, int(texture.get_height() * SoulLamp.FIRE_AT.y))
		assert_eq(_alpha_at(texture, middle), 1.0, "the glass where the fire burns")


func test_both_pictures_share_one_shape_so_lighting_moves_nothing() -> void:
	var unlit := SoulLamp.unlit_picture().get_image()
	var lit := SoulLamp.lit_picture().get_image()
	var differing := 0
	for y in range(0, unlit.get_height(), 4):
		for x in range(0, unlit.get_width(), 4):
			if absf(unlit.get_pixel(x, y).a - lit.get_pixel(x, y).a) > 0.01:
				differing += 1
	assert_eq(differing, 0)


func test_the_lit_glass_is_brighter_than_the_unlit_glass() -> void:
	var at := Vector2i(SoulLamp.unlit_picture().get_width() / 2, int(SoulLamp.unlit_picture().get_height() * SoulLamp.FIRE_AT.y))
	var unlit := SoulLamp.unlit_picture().get_image().get_pixelv(at)
	var lit := SoulLamp.lit_picture().get_image().get_pixelv(at)
	assert_gt(lit.get_luminance(), unlit.get_luminance() + 0.2)


func test_burning_stays_between_out_and_fully_lit() -> void:
	lamp.burning = 1.7
	assert_eq(lamp.burning, 1.0)
	lamp.burning = -0.3
	assert_eq(lamp.burning, 0.0)
	lamp.burning = 0.4
	assert_almost_eq(lamp.burning, 0.4, 0.0001)


func test_the_flicker_stays_in_its_range_and_never_jumps() -> void:
	var low := 10.0
	var high := 0.0
	var before := SoulLamp.flicker(0.0)
	var time := 0.0
	while time < 60.0:
		time += 1.0 / 60.0
		var now := SoulLamp.flicker(time)
		assert_between(now, SoulLamp.FLICKER_LOW, SoulLamp.FLICKER_HIGH)
		if absf(now - before) > 0.03:
			fail_test("the fire jumped at %.2f s: %.3f to %.3f" % [time, before, now])
			return
		before = now
		low = minf(low, now)
		high = maxf(high, now)
	assert_gt(high - low, 0.08, "the fire does flicker")


func test_the_lamp_keeps_its_shape_in_a_tall_control() -> void:
	lamp.size = Vector2(120, 400)
	var area := lamp.picture_area()
	var picture := SoulLamp.unlit_picture().get_size()
	assert_almost_eq(area.size.x / area.size.y, picture.x / picture.y, 0.001)
	assert_almost_eq(area.size.x, 120.0, 0.001)
	assert_almost_eq(area.position.y, (400.0 - area.size.y) / 2.0, 0.001, "centred")


func test_the_lamp_keeps_its_shape_in_a_wide_control() -> void:
	lamp.size = Vector2(500, 100)
	var area := lamp.picture_area()
	var picture := SoulLamp.unlit_picture().get_size()
	assert_almost_eq(area.size.x / area.size.y, picture.x / picture.y, 0.001)
	assert_almost_eq(area.size.y, 100.0, 0.001)
	assert_almost_eq(area.position.x, (500.0 - area.size.x) / 2.0, 0.001, "centred")


func test_a_lamp_with_no_room_draws_nothing_and_does_not_break() -> void:
	lamp.size = Vector2.ZERO
	assert_eq(lamp.picture_area().size, Vector2.ZERO)
	lamp.queue_redraw()
	await wait_process_frames(2)
	assert_true(is_instance_valid(lamp))


func test_the_fire_only_flickers_while_the_lamp_burns() -> void:
	lamp.burning = 0.0
	lamp.seconds = 0.0
	await wait_process_frames(3)
	assert_eq(lamp.seconds, 0.0)
	lamp.burning = 1.0
	await wait_process_frames(3)
	assert_gt(lamp.seconds, 0.0)


func test_the_lamp_does_not_catch_touches() -> void:
	assert_eq(lamp.mouse_filter, Control.MOUSE_FILTER_IGNORE)
