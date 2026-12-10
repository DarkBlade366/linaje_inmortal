extends GutTest
## The painted picture of the title and what moves in it.

const LOOP := TitleScenery.DUEL_LOOP
const FRAME := 1.0 / 60.0
## Enough rounds of the duel to see what chance does.
const ROUNDS := 40

var scenery: TitleScenery


func before_each() -> void:
	scenery = TitleScenery.new()
	scenery.size = Vector2(720, 1280)
	add_child_autofree(scenery)


# --- The painting -------------------------------------------------------------

func test_the_painting_and_every_figure_load() -> void:
	assert_not_null(scenery.picture.texture)
	var on_screen := scenery.picture.texture.get_size() * scenery.picture.scale
	assert_almost_eq(on_screen, TitleScenery.PICTURE_SIZE, Vector2.ONE * 0.5, "drawn at the size of the painting, whatever its files")
	assert_gte(scenery.picture.texture.get_width(), int(TitleScenery.PICTURE_SIZE.x), "never smaller than Gemini gave it")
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
	await wait_process_frames(3)
	assert_gt(scenery.seconds, before)


func test_every_light_and_outline_is_inside_the_painting() -> void:
	var painting := Rect2(Vector2.ZERO, TitleScenery.PICTURE_SIZE)
	for spot in TitleScenery.LANTERNS + TitleScenery.MEDITATORS + TitleScenery.WATERFALL + TitleScenery.PAVILION:
		assert_true(painting.has_point(spot), str(spot))
	assert_true(painting.has_point(TitleScenery.DOOR))


func test_the_copy_of_the_pavilion_lies_exactly_over_the_painting() -> void:
	assert_eq(scenery.pavilion.texture, scenery.picture.texture)
	for corner in scenery.pavilion.polygon.size():
		assert_almost_eq(scenery.pavilion.uv[corner] * TitleScenery.texel(), scenery.pavilion.polygon[corner], Vector2.ONE * 0.01, "each corner shows its own spot of the painting")
	assert_gt(scenery.pavilion.get_index(), 0)


func test_the_pavilion_outline_holds_the_lanterns_and_the_door() -> void:
	var outline := PackedVector2Array(TitleScenery.PAVILION)
	assert_true(Geometry2D.is_point_in_polygon(TitleScenery.DOOR, outline))
	for lantern in TitleScenery.LANTERNS:
		assert_true(Geometry2D.is_point_in_polygon(lantern, outline), str(lantern))


# --- Lights -----------------------------------------------------------------------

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


func test_the_painted_stars_are_in_the_high_sky_and_the_sparks_rise_above_the_pavilion() -> void:
	for star in TitleScenery.PAINTED_STARS:
		assert_lt(star.y, 240.0, str(star))
	var roof_top := 492.0
	for spark in TitleScenery.PAINTED_SPARKS:
		assert_lt(spark.y, roof_top, "above the roof: " + str(spark))
		assert_between(spark.x, 320.0, 480.0, "over the pavilion: " + str(spark))


func test_painted_lights_twinkle_each_at_its_own_pace() -> void:
	var lights := TitleScenery.PAINTED_STARS.size() + TitleScenery.PAINTED_SPARKS.size()
	var at_once := 0
	for light in lights:
		var lowest := 1.0
		var highest := 0.0
		for step in 400:
			var shine := TitleScenery.twinkle(light, step * 0.05)
			assert_between(shine, 0.0, 1.0)
			lowest = minf(lowest, shine)
			highest = maxf(highest, shine)
		assert_lt(lowest, 0.05, "light %d dims" % light)
		assert_gt(highest, 0.9, "and shines")
		if TitleScenery.twinkle(light, 3.0) > 0.8:
			at_once += 1
	assert_lt(at_once, lights / 2, "they do not all shine together")


func test_a_shooting_star_crosses_the_high_sky_now_and_then() -> void:
	var seen := 0
	var turns := 30
	for turn in turns:
		var crossed := false
		var time := turn * TitleScenery.SHOOTING_EVERY
		while time < (turn + 1) * TitleScenery.SHOOTING_EVERY:
			var star := TitleScenery.shooting_star(time)
			if star["active"]:
				crossed = true
				var head: Vector2 = star["head"]
				var tail: Vector2 = star["tail"]
				assert_between(head.y, 0.0, 330.0, "in the high sky")
				assert_between(head.x, -60.0, TitleScenery.PICTURE_SIZE.x + 60.0)
				assert_gte(head.y, tail.y, "it falls")
				assert_between(star["brightness"], 0.0, 1.0)
			time += 0.05
		if crossed:
			seen += 1
	assert_between(seen, 12, 28, "often, but not every time")


func test_a_shooting_star_lasts_a_moment_and_is_the_same_for_the_same_time() -> void:
	for turn in 30:
		var lit := 0
		var time := turn * TitleScenery.SHOOTING_EVERY
		while time < (turn + 1) * TitleScenery.SHOOTING_EVERY:
			if TitleScenery.shooting_star(time)["active"]:
				lit += 1
			time += 0.05
		assert_lte(lit * 0.05, TitleScenery.SHOOTING_SECONDS + 0.06)
	assert_eq(TitleScenery.shooting_star(40.3), TitleScenery.shooting_star(40.3))


func test_shooting_stars_fall_in_different_places() -> void:
	var places := {}
	for turn in 30:
		var time := turn * TitleScenery.SHOOTING_EVERY
		while time < (turn + 1) * TitleScenery.SHOOTING_EVERY:
			var star := TitleScenery.shooting_star(time)
			if star["active"]:
				places[int(star["tail"].x / 50.0)] = true
				break
			time += 0.05
	assert_gt(places.size(), 4)


# --- Flyers -----------------------------------------------------------------------

func test_flyers_come_back_in_a_loop() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var crossing: float = TitleScenery.FLYERS[flyer][3]
		for time: float in [0.0, 1.3, 7.7, 250.0]:
			var now := TitleScenery.flyer_at(flyer, time)
			var later := TitleScenery.flyer_at(flyer, time + crossing)
			assert_almost_eq(Vector2(now.x, now.y), Vector2(later.x, later.y), Vector2.ONE * 0.05, "flyer %d at %s" % [flyer, time])


func test_flyers_start_and_end_wholly_outside_the_picture() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var width: float = TitleScenery.figure_size(data[0]).x
		for end: Vector3 in [data[1], data[2]]:
			var outside := end.x + width / 2.0 * end.z < 0.0 or end.x - width / 2.0 * end.z > TitleScenery.PICTURE_SIZE.x
			assert_true(outside, "flyer %d ends at %s" % [flyer, end])


func test_flyers_fly_on_a_slant_not_flat() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var rise := absf(data[2].y - data[1].y)
		assert_gt(rise, 60.0, "flyer %d climbs or dives across the picture" % flyer)


func test_going_up_is_going_away_and_going_down_is_coming_closer() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var goes_down: bool = data[2].y > data[1].y
		var grows: bool = data[2].z > data[1].z
		assert_eq(grows, goes_down, "flyer %d" % flyer)
	for crane in TitleScenery.CRANES.size():
		var data: Array = TitleScenery.CRANES[crane]
		assert_eq(data[1].z > data[0].z, data[1].y > data[0].y, "crane %d" % crane)


func test_flyers_change_size_without_exaggerating() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		assert_gt(absf(data[2].z - data[1].z), 0.25, "flyer %d changes size on the way" % flyer)
		for end: Vector3 in [data[1], data[2]]:
			assert_between(end.z, 0.4, 1.3)


func test_flyers_look_where_they_fly() -> void:
	for flyer in TitleScenery.FLYERS.size():
		var data: Array = TitleScenery.FLYERS[flyer]
		var here := TitleScenery.flyer_at(flyer, 0.5)
		var then := TitleScenery.flyer_at(flyer, 0.6)
		var going := signf(then.x - here.x)
		assert_eq(going, signf(data[2].x - data[1].x))
		assert_eq(TitleScenery.flyer_facing(flyer) * int(data[5]), int(going), "flyer %d looks where it flies" % flyer)


func test_over_the_pavilion_a_flyer_is_wholly_far_or_wholly_close() -> void:
	# Whoever crosses the pavilion never changes between behind and in front
	# while over it: no popping through the roof.
	for flyer in TitleScenery.FLYERS.size():
		var crossing: float = TitleScenery.FLYERS[flyer][3]
		var seen := {}
		var time := 0.0
		while time < crossing:
			if _over_pavilion(flyer, time):
				seen[TitleScenery.flyer_is_close(flyer, time)] = true
			time += 0.02
		assert_lte(seen.size(), 1, "flyer %d" % flyer)


func test_a_far_flyer_passes_behind_the_pavilion_and_a_close_one_in_front() -> void:
	var behind := false
	var in_front := false
	for flyer in TitleScenery.FLYERS.size():
		var crossing: float = TitleScenery.FLYERS[flyer][3]
		var time := 0.0
		while time < crossing:
			if _over_pavilion(flyer, time):
				if TitleScenery.flyer_is_close(flyer, time):
					in_front = true
				else:
					behind = true
			time += 0.05
	assert_true(behind, "one passes behind the roof")
	assert_true(in_front, "one passes in front of it")


func test_the_far_and_close_layers_sit_around_the_pavilion() -> void:
	assert_lt(scenery.far_layer.get_index(), scenery.pavilion.get_index(), "the far ones are drawn before the pavilion")
	assert_gt(scenery.close_layer.get_index(), scenery.pavilion.get_index(), "the close ones after it")


# --- Cranes ------------------------------------------------------------------------

func test_cranes_cross_without_popping_in_and_loop() -> void:
	for crane in TitleScenery.CRANES.size():
		var data: Array = TitleScenery.CRANES[crane]
		for figure: String in [TitleScenery.WINGS_UP, TitleScenery.WINGS_DOWN]:
			var half_width: float = TitleScenery.figure_size(figure).x / 2.0
			for end: Vector3 in [data[0], data[1]]:
				assert_true(end.x + half_width * end.z < 0.0 or end.x - half_width * end.z > TitleScenery.PICTURE_SIZE.x)
		var now := TitleScenery.crane_at(crane, 3.0)
		var later := TitleScenery.crane_at(crane, 3.0 + data[2])
		assert_almost_eq(Vector2(now.x, now.y), Vector2(later.x, later.y), Vector2.ONE * 0.05)


func test_cranes_fly_on_a_slant_and_look_where_they_fly() -> void:
	for crane in TitleScenery.CRANES.size():
		var data: Array = TitleScenery.CRANES[crane]
		assert_gt(absf(data[1].y - data[0].y), 40.0)
		var here := TitleScenery.crane_at(crane, 1.0)
		var then := TitleScenery.crane_at(crane, 1.2)
		assert_eq(int(signf(then.x - here.x)), TitleScenery.crane_facing(crane))


func test_a_wingbeat_goes_up_folds_down_folds_and_up_again() -> void:
	var seen: Array[String] = []
	var time := 0.0
	var beat := TitleScenery.WINGBEAT
	while time < beat:
		var shape: String = TitleScenery.crane_wings(0, time)["figure"]
		if seen.is_empty() or seen.back() != shape:
			seen.append(shape)
		time += beat / 200.0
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


# --- The duel ----------------------------------------------------------------------

func test_the_duel_is_the_same_for_the_same_moment() -> void:
	for time: float in [0.0, 5.5, 33.3, 160.2]:
		assert_eq(TitleScenery.duel(time), TitleScenery.duel(time))


func test_each_round_draws_its_own_exchanges() -> void:
	var different := 0
	for round_number in range(1, ROUNDS):
		if TitleScenery.duel_moves(round_number) != TitleScenery.duel_moves(0):
			different += 1
	assert_gt(different, ROUNDS - 5, "rounds are not all alike")


func test_exchanges_never_overlap_and_fit_in_their_round() -> void:
	for round_number in ROUNDS:
		var moves := TitleScenery.duel_moves(round_number)
		assert_gt(moves.size(), 3, "round %d has enough blows" % round_number)
		var previous_end := 0.0
		for move: Array in moves:
			assert_gte(move[0], previous_end, "round %d" % round_number)
			previous_end = move[0] + TitleScenery.MOVE_SECONDS[move[2]]
		assert_lte(previous_end, LOOP)


func test_who_attacks_is_drawn_so_one_may_attack_several_times_running() -> void:
	var repeats := 0
	var turns := 0
	var attacks := {0: 0, 1: 0}
	for round_number in ROUNDS:
		var moves := TitleScenery.duel_moves(round_number)
		for index in moves.size():
			attacks[moves[index][1]] += 1
			if index > 0:
				if moves[index][1] == moves[index - 1][1]:
					repeats += 1
				else:
					turns += 1
	assert_gt(repeats, 20, "the same one attacks again")
	assert_gt(turns, 20, "and they also take turns")
	assert_gt(attacks[0], 60)
	assert_gt(attacks[1], 60)


func test_the_answer_does_not_copy_the_attack() -> void:
	var answers := {}
	for round_number in ROUNDS:
		var moves := TitleScenery.duel_moves(round_number)
		for index in range(1, moves.size()):
			if moves[index][1] != moves[index - 1][1] and moves[index - 1][2] == "double":
				answers[moves[index][2]] = true
	assert_gt(answers.size(), 1, "a double cut is answered in more than one way")


func test_every_kind_of_exchange_is_drawn() -> void:
	var kinds := {}
	for round_number in ROUNDS:
		for move: Array in TitleScenery.duel_moves(round_number):
			kinds[move[2]] = true
	assert_eq(kinds.keys().size(), TitleScenery.MOVE_SECONDS.size())


func test_fighters_never_change_sides_and_always_face_each_other() -> void:
	var time := 0.0
	while time < LOOP * 4.0:
		var now := TitleScenery.duel(time)
		assert_gt(now["right"].x - now["left"].x, 30.0, "apart and in order at %.2f" % time)
		assert_eq(now["left_faces"], 1)
		assert_eq(now["right_faces"], -1)
		time += 0.02


func test_fighters_never_jump_from_one_spot_to_another() -> void:
	var before := TitleScenery.duel(0.0)
	var time := FRAME
	while time < LOOP * 4.0:
		var now := TitleScenery.duel(time)
		for side: String in ["left", "right"]:
			assert_lt(now[side].distance_to(before[side]), 6.0, "%s at %.3f" % [side, time])
		before = now
		time += FRAME


func test_fighters_stay_on_the_terrace_without_big_jumps() -> void:
	var time := 0.0
	while time < LOOP * 4.0:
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
		var now := TitleScenery.duel(time)
		var middle: float = (now["left"].x + now["right"].x) / 2.0
		lowest = minf(lowest, middle)
		highest = maxf(highest, middle)
		time += 0.05
	assert_gt(highest - lowest, 30.0, "the pair travels across the terrace")


func test_each_exchange_starts_and_ends_at_rest() -> void:
	for kind: String in TitleScenery.MOVE_SECONDS:
		var start := TitleScenery.duel_move(kind, 0.0)
		var end := TitleScenery.duel_move(kind, TitleScenery.MOVE_SECONDS[kind] - 0.0001)
		for key: String in ["reach", "back", "shift"]:
			assert_almost_eq(start[key], 0.0, 0.02, "%s starts at rest (%s)" % [kind, key])
			assert_almost_eq(end[key], 0.0, 0.02, "%s ends at rest (%s)" % [kind, key])


func test_a_lunge_is_a_thrust_that_ends_in_a_clash_between_them() -> void:
	var found := _first("lunge")
	var start: float = found[0]
	var during := TitleScenery.duel(start + 0.2)
	assert_eq(during["slash"], found[1])
	assert_eq(during["cut"], "thrust", "a lunge stabs straight ahead")
	assert_eq(during["sparks"], 0.0, "no sparks before the hit")
	var hit := TitleScenery.duel(start + 0.41)
	assert_eq(hit["slash"], -1)
	assert_gt(hit["sparks"], 0.9)
	assert_between(hit["spark_at"].x, hit["left"].x, hit["right"].x, "the swords meet between them")


func test_other_cuts_sweep() -> void:
	for kind: String in ["double", "press"]:
		var found := _first(kind)
		var time: float = found[0] + (0.1 if kind == "double" else 0.25)
		var now := TitleScenery.duel(time)
		assert_eq(now["slash"], found[1], kind)
		assert_eq(now["cut"], "sweep", kind)


func test_the_lunge_reaches_far() -> void:
	var found := _first("lunge")
	var calm := TitleScenery.duel(found[0])
	var deep := TitleScenery.duel(found[0] + 0.399)
	var attacker: String = "left" if found[1] == 0 else "right"
	assert_gt(absf(deep[attacker].x - calm[attacker].x), TitleScenery.LUNGE * 0.7)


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


func test_double_cuts_and_presses_clash_twice_and_a_lunge_once() -> void:
	assert_eq(_clashes("double"), 2)
	assert_eq(_clashes("press"), 2)
	assert_eq(_clashes("lunge"), 1)


func test_a_press_pushes_both_towards_the_one_who_gives_way() -> void:
	var found := _first("press")
	var calm := TitleScenery.duel(found[0])
	var pushed := TitleScenery.duel(found[0] + 1.2)
	var towards := 1.0 if found[1] == 0 else -1.0
	var defender: String = "right" if found[1] == 0 else "left"
	assert_gt((pushed[defender].x - calm[defender].x) * towards, TitleScenery.PRESS * 0.6)


# --- The two who talk on the path ------------------------------------------------

func test_the_talkers_are_drawn_from_boxes_as_big_as_their_cuts() -> void:
	for talker: String in TitleScenery.TALKERS:
		var box: Rect2 = TitleScenery.TALKERS[talker]
		assert_almost_eq(TitleScenery.figure_size(talker), box.size, Vector2.ONE * 0.01, talker + " is laid where it was painted")
	assert_eq(TitleScenery.figure_size(TitleScenery.GESTURE), TitleScenery.figure_size("talker_left"), "both poses share one box")
	assert_has(TitleScenery.FIGURES, TitleScenery.GESTURE)


func test_the_talkers_stand_side_by_side_without_overlapping() -> void:
	var left: Rect2 = TitleScenery.TALKERS["talker_left"]
	var right: Rect2 = TitleScenery.TALKERS["talker_right"]
	assert_false(left.intersects(right), "neither carries a piece of the other")
	assert_lt(left.end.x, right.position.x + 3.0)
	assert_almost_eq(left.end.y, right.end.y, 6.0, "both stand on the same path")


func test_talk_is_the_same_for_the_same_moment() -> void:
	assert_eq(TitleScenery.talk(37.3), TitleScenery.talk(37.3))
	assert_eq(TitleScenery.talk_gestures(5), TitleScenery.talk_gestures(5))


func test_each_round_of_talk_has_its_own_gestures() -> void:
	var different := 0
	for round_number in range(1, ROUNDS):
		if TitleScenery.talk_gestures(round_number) != TitleScenery.talk_gestures(0):
			different += 1
	assert_gt(different, ROUNDS / 2, "not the same talk over and over")


func test_gestures_never_overlap_and_leave_room_for_the_nod_in_their_round() -> void:
	var lengths := {}
	for round_number in ROUNDS:
		var gestures := TitleScenery.talk_gestures(round_number)
		assert_gte(gestures.size(), 1, "someone always says something")
		var free_from := 0.0
		for gesture: Array in gestures:
			var start: float = gesture[0]
			var length: float = gesture[1]
			assert_gte(start, free_from, "round %d: starts after the last nod" % round_number)
			assert_between(length, TitleScenery.GESTURE_SECONDS.x, TitleScenery.GESTURE_SECONDS.y)
			lengths[snappedf(length, 0.1)] = true
			free_from = start + length + TitleScenery.NOD_DELAY + TitleScenery.NOD_SECONDS
		assert_lte(free_from, TitleScenery.TALK_LOOP, "round %d: the last nod ends inside it" % round_number)
	assert_gt(lengths.size(), 3, "gestures do not all last the same")


func test_a_gesture_fades_in_holds_and_fades_out() -> void:
	var gesture: Array = TitleScenery.talk_gestures(0)[0]
	var start: float = gesture[0]
	var length: float = gesture[1]
	var fade := TitleScenery.GESTURE_FADE
	assert_eq(TitleScenery.talk(start - 0.05)["gesture"], 0.0, "not before")
	assert_almost_eq(TitleScenery.talk(start + fade / 2.0)["gesture"], 0.5, 0.01, "fading in")
	assert_eq(TitleScenery.talk(start + length / 2.0)["gesture"], 1.0, "held")
	assert_almost_eq(TitleScenery.talk(start + length - fade / 2.0)["gesture"], 0.5, 0.01, "fading out")
	assert_eq(TitleScenery.talk(start + length + 0.05)["gesture"], 0.0, "never left half way")


func test_the_one_who_listens_nods_after_each_gesture_and_never_during_it() -> void:
	for round_number in 5:
		for gesture: Array in TitleScenery.talk_gestures(round_number):
			var start: float = round_number * TitleScenery.TALK_LOOP + gesture[0]
			var ends: float = start + gesture[1]
			assert_eq(TitleScenery.talk(start + gesture[1] / 2.0)["nod"], 0.0, "listens still while the other speaks")
			var nod_middle: float = ends + TitleScenery.NOD_DELAY + TitleScenery.NOD_SECONDS / 2.0
			assert_almost_eq(TitleScenery.talk(nod_middle)["nod"], 1.0, 0.01, "nods once the other is done")
			assert_eq(TitleScenery.talk(ends + TitleScenery.NOD_DELAY + TitleScenery.NOD_SECONDS + 0.05)["nod"], 0.0)


func test_talk_never_jumps_even_from_one_round_to_the_next() -> void:
	var before := TitleScenery.talk(0.0)
	var time := FRAME
	while time < TitleScenery.TALK_LOOP * 3.0:
		var now := TitleScenery.talk(time)
		for key: String in ["gesture", "nod"]:
			assert_between(float(now[key]), 0.0, 1.0)
			assert_lt(absf(now[key] - before[key]), FRAME / TitleScenery.GESTURE_FADE + 0.01, "%s at %.2f" % [key, time])
		for key: String in ["left_breath", "right_breath"]:
			assert_almost_eq(float(now[key]), 1.0, TitleScenery.BREATH + 0.0001)
			assert_lt(absf(now[key] - before[key]), 0.001, "%s at %.2f" % [key, time])
		before = now
		time += FRAME


func test_the_two_breathe_out_of_step() -> void:
	var apart := 0
	for step in 40:
		var now := TitleScenery.talk(step * 0.25)
		if absf(now["left_breath"] - now["right_breath"]) > TitleScenery.BREATH * 0.5:
			apart += 1
	assert_gt(apart, 5)


# --- Helpers -------------------------------------------------------------------------

## The first exchange of that kind in the first round: its start (in seconds
## from the very beginning) and who attacks.
func _first(kind: String) -> Array:
	for round_number in ROUNDS:
		for move: Array in TitleScenery.duel_moves(round_number):
			if move[2] == kind:
				return [round_number * LOOP + move[0], move[1]]
	fail_test("no %s in %d rounds" % [kind, ROUNDS])
	return [0.0, 0]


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


## Whether the drawn figure of a flyer touches the outline of the pavilion.
func _over_pavilion(flyer: int, time: float) -> bool:
	var data: Array = TitleScenery.FLYERS[flyer]
	var spot := TitleScenery.flyer_at(flyer, time)
	var figure: Vector2 = TitleScenery.figure_size(data[0]) * spot.z
	var box := PackedVector2Array([
		Vector2(spot.x - figure.x / 2.0, spot.y - figure.y / 2.0), Vector2(spot.x + figure.x / 2.0, spot.y - figure.y / 2.0),
		Vector2(spot.x + figure.x / 2.0, spot.y + figure.y / 2.0), Vector2(spot.x - figure.x / 2.0, spot.y + figure.y / 2.0),
	])
	return not Geometry2D.intersect_polygons(box, PackedVector2Array(TitleScenery.PAVILION)).is_empty()
