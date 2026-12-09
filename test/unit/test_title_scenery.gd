extends GutTest
## The painted picture of the title and what moves in it.

const LOOP := TitleScenery.DUEL_LOOP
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
		var biggest := maxf(data[7], data[8])
		var half_width: float = load(TitleScenery.FOLDER + data[0] + ".png").get_width() / 2.0 * biggest
		assert_gt(TitleScenery.FLYER_MARGIN, half_width, "the figure is wholly outside when it wraps")
		var reach: float = TitleScenery.FLYER_SWAY + absf(biggest - 1.0) * TitleScenery.FLYER_DROP + absf(minf(data[7], data[8]) - 1.0) * TitleScenery.FLYER_DROP
		var time := 0.0
		while time < data[2]:
			var spot := TitleScenery.flyer_position(flyer, time)
			assert_between(spot.y, data[1] - reach, data[1] + reach)
			assert_between(spot.x, -TitleScenery.FLYER_MARGIN, TitleScenery.PICTURE_SIZE.x + TitleScenery.FLYER_MARGIN)
			time += 0.25


func test_flyers_grow_as_they_come_closer_and_shrink_as_they_fly_away() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var crossing: float = data[2]
		var sizes: Array[float] = []
		var time := 0.0
		while time < crossing:
			var size := TitleScenery.flyer_size(flyer, time)
			assert_between(size, minf(data[7], data[8]), maxf(data[7], data[8]))
			sizes.append(size)
			time += 0.25
		assert_gt(sizes.max() - sizes.min(), 0.25, "flyer %d changes size on the way" % flyer)
		assert_between(sizes.min(), 0.5, 1.0, "never tiny")
		assert_between(sizes.max(), 0.9, 1.3, "never huge")
		# Closer means lower: a bigger flyer is drawn further down.
		var left_edge := TitleScenery.flyer_position(flyer, _time_at(flyer, 0.25))
		var right_edge := TitleScenery.flyer_position(flyer, _time_at(flyer, 0.75))
		var grows_right: bool = data[8] > data[7]
		var sway_left := sin(0.25 * TAU * 1.5 + flyer) * TitleScenery.FLYER_SWAY
		var sway_right := sin(0.75 * TAU * 1.5 + flyer) * TitleScenery.FLYER_SWAY
		assert_eq((right_edge.y - sway_right) > (left_edge.y - sway_left), grows_right, "flyer %d" % flyer)


func test_flyers_fly_the_way_they_look() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var here := TitleScenery.flyer_position(flyer, 0.5)
		var then := TitleScenery.flyer_position(flyer, 0.6)
		assert_eq(signf(then.x - here.x), float(data[4]), "flyer %d flies its way" % flyer)
		assert_eq(TitleScenery.flyer_facing(flyer) * int(data[5]), int(data[4]), "and looks where it flies")


func test_cranes_cross_without_popping_in() -> void:
	for crane in TitleScenery.CRANES.size():
		var data: Array = TitleScenery.CRANES[crane]
		for figure: String in [TitleScenery.WINGS_UP, TitleScenery.WINGS_DOWN]:
			var half_width: float = load(TitleScenery.FOLDER + figure + ".png").get_width() / 2.0 * data[4]
			assert_gt(TitleScenery.CRANE_MARGIN, half_width)
		var time := 0.0
		while time < data[1]:
			var spot := TitleScenery.crane_position(crane, time)
			assert_between(spot.y, data[0] - 6.0, data[0] + 6.0)
			assert_between(spot.x, -TitleScenery.CRANE_MARGIN, TitleScenery.PICTURE_SIZE.x + TitleScenery.CRANE_MARGIN)
			time += 0.1


func test_a_wingbeat_goes_up_folds_down_folds_and_up_again() -> void:
	var seen: Array[String] = []
	var time := 0.0
	var beat := TitleScenery.WINGBEAT
	while time < beat:
		var wings := TitleScenery.crane_wings(0, time)
		var shape: String = wings["figure"]
		if seen.is_empty() or seen.back() != shape:
			seen.append(shape)
		time += beat / 200.0
	# Crane 0 starts its beat at the start: up, down, up.
	assert_eq(seen, [TitleScenery.WINGS_UP, TitleScenery.WINGS_DOWN, TitleScenery.WINGS_UP] as Array[String])


func test_the_wings_change_painting_only_when_folded_so_the_beat_is_smooth() -> void:
	for crane in TitleScenery.CRANES.size():
		var before := TitleScenery.crane_wings(crane, 0.0)
		var time := 0.002
		while time < TitleScenery.WINGBEAT * 3.0:
			var now := TitleScenery.crane_wings(crane, time)
			assert_between(now["open"], TitleScenery.FOLDED, 1.0)
			if now["figure"] != before["figure"]:
				assert_lt(now["open"], TitleScenery.FOLDED + 0.02, "crane %d swaps at %.3f only when folded" % [crane, time])
				assert_lt(before["open"], TitleScenery.FOLDED + 0.02)
			assert_lt(absf(now["open"] - before["open"]), 0.05, "no jump in the wings")
			before = now
			time += 0.002


func test_the_wings_open_fully_both_up_and_down() -> void:
	var widest := {}
	var time := 0.0
	while time < TitleScenery.WINGBEAT:
		var wings := TitleScenery.crane_wings(2, time)
		widest[wings["figure"]] = maxf(widest.get(wings["figure"], 0.0), wings["open"])
		time += 0.005
	assert_gt(widest[TitleScenery.WINGS_UP], 0.98)
	assert_gt(widest[TitleScenery.WINGS_DOWN], 0.98)


func test_every_crane_painting_knows_where_its_body_runs() -> void:
	for figure: String in [TitleScenery.WINGS_UP, TitleScenery.WINGS_DOWN]:
		assert_true(TitleScenery.BODY_LINE.has(figure))
		assert_between(TitleScenery.BODY_LINE[figure], 0.0, 1.0)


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


func test_the_duel_repeats_every_loop() -> void:
	for time: float in [0.0, 1.3, 2.9, 4.7, 6.8, 9.5, 12.5, 15.9]:
		var now := TitleScenery.duel(time)
		var later := TitleScenery.duel(time + LOOP)
		assert_almost_eq(now["left"], later["left"], Vector2.ONE * 0.01, str(time))
		assert_almost_eq(now["right"], later["right"], Vector2.ONE * 0.01, str(time))
		assert_eq(now["slash"], later["slash"])


func test_fighters_never_change_sides_and_always_face_each_other() -> void:
	var time := 0.0
	while time < LOOP:
		var now := TitleScenery.duel(time)
		assert_gt(now["right"].x - now["left"].x, 30.0, "apart and in order at %.2f" % time)
		assert_eq(now["left_faces"], 1)
		assert_eq(now["right_faces"], -1)
		time += 0.02


func test_fighters_never_jump_from_one_spot_to_another() -> void:
	var before := TitleScenery.duel(0.0)
	var time := FRAME
	while time < LOOP * 2.0:
		var now := TitleScenery.duel(time)
		for side: String in ["left", "right"]:
			assert_lt(now[side].distance_to(before[side]), 6.0, "%s at %.3f" % [side, time])
		before = now
		time += FRAME


func test_fighters_stay_on_the_terrace_without_big_jumps() -> void:
	var time := 0.0
	while time < LOOP:
		var now := TitleScenery.duel(time)
		for side: String in ["left", "right"]:
			var feet: Vector2 = now[side]
			assert_between(feet.x, 470.0, 630.0, "%s at %.2f" % [side, time])
			assert_between(feet.y, TitleScenery.DUEL_CENTRE.y - 18.0, TitleScenery.DUEL_CENTRE.y + 4.0, "%s at %.2f" % [side, time])
		time += 0.02


func test_they_move_around_the_terrace_not_only_on_the_spot() -> void:
	var lowest := INF
	var highest := -INF
	var time := 0.0
	while time < LOOP:
		var middle: float = (TitleScenery.duel(time)["left"].x + TitleScenery.duel(time)["right"].x) / 2.0
		lowest = minf(lowest, middle)
		highest = maxf(highest, middle)
		time += 0.05
	assert_gt(highest - lowest, 30.0, "the pair travels across the terrace")


func test_every_kind_of_exchange_happens_and_both_attack() -> void:
	var kinds := {}
	var attackers := {}
	for move: Array in TitleScenery.MOVES:
		kinds[move[2]] = true
		attackers[move[1]] = true
	assert_eq(kinds.keys().size(), 4)
	assert_eq(attackers.keys().size(), 2)


func test_exchanges_never_overlap_and_fit_in_the_loop() -> void:
	var previous_end := 0.0
	for move: Array in TitleScenery.MOVES:
		assert_gte(move[0], previous_end, "a move starts after the last one ends")
		previous_end = move[0] + TitleScenery.MOVE_SECONDS[move[2]]
	assert_lte(previous_end, LOOP)


func test_each_exchange_ends_where_it_started() -> void:
	for kind: String in TitleScenery.MOVE_SECONDS:
		var start := TitleScenery.duel_move(kind, 0.0)
		var end := TitleScenery.duel_move(kind, TitleScenery.MOVE_SECONDS[kind] - 0.0001)
		for key: String in ["reach", "back", "shift"]:
			assert_almost_eq(start[key], 0.0, 0.02, "%s starts at rest (%s)" % [kind, key])
			assert_almost_eq(end[key], 0.0, 0.02, "%s ends at rest (%s)" % [kind, key])


func test_a_lunge_slashes_then_the_swords_clash_between_them() -> void:
	var start: float = TitleScenery.MOVES[0][0]
	var during := TitleScenery.duel(start + 0.2)
	assert_eq(during["slash"], 0)
	assert_eq(during["sparks"], 0.0, "no sparks before the hit")
	var hit := TitleScenery.duel(start + 0.41)
	assert_eq(hit["slash"], -1)
	assert_gt(hit["sparks"], 0.9)
	assert_between(hit["spark_at"].x, hit["left"].x, hit["right"].x, "the swords meet between them")
	assert_eq(TitleScenery.duel(start + 0.4 + TitleScenery.SPARK_SECONDS + 0.01)["sparks"], 0.0)


func test_a_feint_never_clashes_and_the_other_flinches() -> void:
	var biggest_back := 0.0
	var since := 0.0
	while since < TitleScenery.MOVE_SECONDS["feint"]:
		var now := TitleScenery.duel_move("feint", since)
		assert_eq(now["sparks"], 0.0)
		assert_eq(now["slash"], -1.0)
		biggest_back = maxf(biggest_back, now["back"])
		since += 0.01
	assert_gt(biggest_back, 4.0)


func test_a_double_cut_clashes_twice() -> void:
	assert_eq(_clashes("double"), 2)
	assert_eq(_clashes("press"), 2)
	assert_eq(_clashes("lunge"), 1)


func test_a_press_pushes_both_towards_the_one_who_gives_way() -> void:
	var start: float = -1.0
	var side := -1
	for move: Array in TitleScenery.MOVES:
		if move[2] == "press":
			start = move[0]
			side = move[1]
	var calm := TitleScenery.duel(start)
	var pushed := TitleScenery.duel(start + 1.2)
	var towards := 1.0 if side == 0 else -1.0
	var defender: String = "right" if side == 0 else "left"
	assert_gt((pushed[defender].x - calm[defender].x) * towards, TitleScenery.PRESS * 0.6)


func test_the_attacker_steps_in_and_the_other_steps_back() -> void:
	var start: float = TitleScenery.MOVES[0][0]
	var calm := TitleScenery.duel(start)
	var lunge := TitleScenery.duel(start + 0.399)
	assert_gt(lunge["left"].x - calm["left"].x, TitleScenery.LUNGE * 0.7, "the one on the left lunges right")
	assert_gt(lunge["right"].x, calm["right"].x, "the other is pushed back")


func _clashes(kind: String) -> int:
	var count := 0
	var was := 0.0
	var since := 0.0
	while since < TitleScenery.MOVE_SECONDS[kind]:
		var sparks: float = TitleScenery.duel_move(kind, since)["sparks"]
		if sparks > 0.9 and was <= 0.9:
			count += 1
		was = sparks
		since += 0.005
	return count


## The moment a flyer is at `along` of its crossing (0 left edge, 1 right edge).
func _time_at(flyer: int, along: float) -> float:
	var data: Array = TitleScenery.FLYERS[flyer]
	var crossing: float = data[2]
	var offset: float = data[3]
	var wanted := along if data[4] > 0 else 1.0 - along
	return fposmod(wanted - offset, 1.0) * crossing
