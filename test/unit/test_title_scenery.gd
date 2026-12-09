extends GutTest
## The painted picture of the title and what moves in it.

const LOOP := TitleScenery.DUEL_CYCLE * 2.0
const FRAME := 1.0 / 60.0

var scenery: TitleScenery


func before_each() -> void:
	scenery = TitleScenery.new()
	scenery.size = Vector2(720, 1280)
	add_child_autofree(scenery)


func test_the_painting_and_every_figure_load() -> void:
	assert_not_null(scenery.picture.texture)
	assert_eq(scenery.picture.texture.get_size(), TitleScenery.PICTURE_SIZE)
	for figure in TitleScenery.FIGURES:
		assert_not_null(load(TitleScenery.FOLDER + figure + ".png"), figure)


func test_the_painting_covers_the_whole_screen() -> void:
	var covered := TitleScenery.PICTURE_SIZE * scenery.picture_scale()
	assert_gte(covered.x, 720.0 - 0.01)
	assert_gte(covered.y, 1280.0 - 0.01)


func test_nothing_of_the_picture_takes_a_touch() -> void:
	assert_eq(scenery.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(scenery.shade.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_shade_darkens_only_the_lower_part_where_the_menu_is() -> void:
	assert_almost_eq(scenery.shade.anchor_top, 0.55, 0.001)
	assert_eq(scenery.shade.anchor_bottom, 1.0)


func test_the_picture_moves_with_time() -> void:
	var before := scenery.seconds
	await wait_frames(3)
	assert_gt(scenery.seconds, before)


func test_flyers_cross_the_whole_sky_and_come_back_in_a_loop() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var crossing: float = data[2]
		for time: float in [0.0, 1.3, 7.7, 250.0]:
			assert_almost_eq(TitleScenery.flyer_position(flyer, time), TitleScenery.flyer_position(flyer, time + crossing), Vector2.ONE * 0.01, "flyer %d at %s" % [flyer, time])


func test_flyers_stay_at_their_height_and_never_pop_in_inside_the_picture() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var half_width: float = load(TitleScenery.FOLDER + data[0] + ".png").get_width() / 2.0
		assert_gt(TitleScenery.FLYER_MARGIN, half_width, "the figure is wholly outside when it wraps")
		var time := 0.0
		while time < data[2]:
			var spot := TitleScenery.flyer_position(flyer, time)
			assert_between(spot.y, data[1] - TitleScenery.FLYER_SWAY, data[1] + TitleScenery.FLYER_SWAY)
			assert_between(spot.x, -TitleScenery.FLYER_MARGIN, TitleScenery.PICTURE_SIZE.x + TitleScenery.FLYER_MARGIN)
			time += 0.25


func test_flyers_fly_the_way_they_look() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var here := TitleScenery.flyer_position(flyer, 0.5)
		var then := TitleScenery.flyer_position(flyer, 0.6)
		assert_eq(signf(then.x - here.x), float(data[4]), "flyer %d flies its way" % flyer)
		assert_eq(TitleScenery.flyer_facing(flyer) * int(data[5]), int(data[4]), "and looks where it flies")


func test_cranes_flap_and_cross_without_popping_in() -> void:
	for crane in TitleScenery.CRANES.size():
		var data: Array = TitleScenery.CRANES[crane]
		var half_width: float = load(TitleScenery.FOLDER + data[0] + ".png").get_width() / 2.0
		assert_gt(TitleScenery.CRANE_MARGIN, half_width)
		var time := 0.0
		var flaps: Array[float] = []
		while time < data[2]:
			var flap := TitleScenery.crane_flap(crane, time)
			assert_between(flap, 0.55, 1.0)
			flaps.append(flap)
			var spot := TitleScenery.crane_position(crane, time)
			assert_between(spot.y, data[1] - 6.0, data[1] + 8.0)
			assert_between(spot.x, -TitleScenery.CRANE_MARGIN, TitleScenery.PICTURE_SIZE.x + TitleScenery.CRANE_MARGIN)
			time += 0.1
		assert_lt(flaps.min(), 0.6, "the wings close")
		assert_gt(flaps.max(), 0.95, "and open")


func test_those_who_meditate_breathe_with_their_glow() -> void:
	for meditator in TitleScenery.MEDITATORS.size():
		var lowest := 1.0
		var highest := 0.0
		for step in 120:
			var glow := TitleScenery.aura(meditator, step * 0.1)
			lowest = minf(lowest, glow)
			highest = maxf(highest, glow)
		assert_between(lowest, 0.35, 0.45)
		assert_between(highest, 0.9, 1.0)


func test_lanterns_flicker_but_never_go_out() -> void:
	for lantern in TitleScenery.LANTERNS.size():
		for step in 200:
			assert_between(scenery.lantern(lantern, step * 0.05), 0.7, 1.0)


func test_every_light_and_glow_is_inside_the_painting() -> void:
	var painting := Rect2(Vector2.ZERO, TitleScenery.PICTURE_SIZE)
	for spot in TitleScenery.LANTERNS + TitleScenery.MEDITATORS + TitleScenery.WATERFALL:
		assert_true(painting.has_point(spot), str(spot))
	assert_true(painting.has_point(TitleScenery.DOOR))


func test_the_duel_starts_with_each_fighter_on_its_painted_side() -> void:
	var now := TitleScenery.duel(0.0)
	assert_lt(now["left"].x, now["right"].x)
	assert_eq(now["left_faces"], 1)
	assert_eq(now["right_faces"], -1)


func test_the_duel_repeats_every_two_exchanges() -> void:
	for time: float in [0.0, 1.3, 2.9, 4.7, 5.2, 8.8, 11.9]:
		var now := TitleScenery.duel(time)
		var later := TitleScenery.duel(time + LOOP)
		assert_almost_eq(now["left"], later["left"], Vector2.ONE * 0.01, str(time))
		assert_almost_eq(now["right"], later["right"], Vector2.ONE * 0.01, str(time))
		assert_eq(now["slash"], later["slash"])


func test_fighters_change_sides_after_each_exchange() -> void:
	var after_one := TitleScenery.duel(TitleScenery.DUEL_CYCLE + 0.1)
	assert_gt(after_one["left"].x, after_one["right"].x, "fighter_left is now on the right")
	assert_eq(after_one["left_faces"], -1)
	assert_eq(after_one["right_faces"], 1)
	var after_two := TitleScenery.duel(LOOP + 0.1)
	assert_lt(after_two["left"].x, after_two["right"].x, "and back again")


func test_fighters_never_jump_from_one_spot_to_another() -> void:
	var before := TitleScenery.duel(0.0)
	var time := FRAME
	while time < LOOP * 2.0:
		var now := TitleScenery.duel(time)
		for side: String in ["left", "right"]:
			assert_lt(now[side].distance_to(before[side]), 6.0, "%s at %.3f" % [side, time])
		before = now
		time += FRAME


func test_fighters_stay_on_the_terrace() -> void:
	var time := 0.0
	while time < LOOP:
		var now := TitleScenery.duel(time)
		for side: String in ["left", "right"]:
			var feet: Vector2 = now[side]
			assert_between(feet.x, TitleScenery.DUEL_LEFT.x - 15.0, TitleScenery.DUEL_RIGHT.x + 15.0)
			assert_between(feet.y, TitleScenery.DUEL_RIGHT.y - TitleScenery.LEAP_HEIGHT - 10.0, TitleScenery.DUEL_LEFT.y + 1.0)
		time += 0.05


func test_outside_the_leap_they_face_each_other_and_never_overlap() -> void:
	var time := 0.0
	while time < LOOP:
		var t := fposmod(time, TitleScenery.DUEL_CYCLE)
		if t < TitleScenery.LEAP_START or t > TitleScenery.LEAP_START + TitleScenery.LEAP_SECONDS:
			var now := TitleScenery.duel(time)
			var left: Vector2 = now["left"]
			var right: Vector2 = now["right"]
			assert_gt(absf(left.x - right.x), 20.0, "apart at %.2f" % time)
			assert_eq(now["left_faces"], 1 if left.x < right.x else -1, "fighter_left faces the other at %.2f" % time)
			assert_eq(now["right_faces"], 1 if right.x < left.x else -1, "fighter_right faces the other at %.2f" % time)
		time += 0.05


func test_each_attack_slashes_then_the_swords_clash() -> void:
	for attack: Array in TitleScenery.ATTACKS:
		var start: float = attack[0]
		var during := TitleScenery.duel(start + TitleScenery.ATTACK_SECONDS / 2.0)
		assert_eq(during["slash"], attack[1], "the attacker of the first exchange slashes")
		assert_between(during["slash_progress"], 0.4, 0.6)
		assert_eq(during["sparks"], 0.0, "no sparks before the hit")
		var hit := TitleScenery.duel(start + TitleScenery.ATTACK_SECONDS + 0.01)
		assert_eq(hit["slash"], -1)
		assert_gt(hit["sparks"], 0.9)
		var spark_at: Vector2 = hit["spark_at"]
		assert_between(spark_at.x, minf(hit["left"].x, hit["right"].x), maxf(hit["left"].x, hit["right"].x), "the swords meet between them")
		var over := TitleScenery.duel(start + TitleScenery.ATTACK_SECONDS + TitleScenery.SPARK_SECONDS + 0.01)
		assert_eq(over["sparks"], 0.0)


func test_both_fighters_attack_in_every_loop_and_only_one_at_a_time() -> void:
	var slashed := {}
	var time := 0.0
	while time < LOOP:
		var now := TitleScenery.duel(time)
		if now["slash"] != -1:
			slashed[now["slash"]] = slashed.get(now["slash"], 0) + 1
		time += 0.05
	assert_eq(slashed.keys().size(), 2, "fighter_left and fighter_right both slash")


func test_the_attacker_steps_in_and_the_other_steps_back() -> void:
	var calm := TitleScenery.duel(TitleScenery.ATTACKS[0][0])
	var lunge := TitleScenery.duel(TitleScenery.ATTACKS[0][0] + TitleScenery.ATTACK_SECONDS - 0.01)
	assert_gt(lunge["left"].x - calm["left"].x, TitleScenery.LUNGE * 0.7, "the one on the left lunges right")
	assert_gt(lunge["right"].x, calm["right"].x, "the other is pushed back")
