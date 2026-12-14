extends GutTest
## The valley's people on the map, with stand-in figures: where they stand,
## which way they face and what they play.

const L := preload("res://src/world/valley_layout.gd")

var terrain: ValleyTerrain
var played: Array = []


func before_all() -> void:
	# The whole valley's ground, coarse: only heights are read.
	terrain = ValleyTerrain.new(Vector2(-60, -60), Vector2(60, 60), 2.0)
	terrain.build()


func before_each() -> void:
	played = []


func _people(n: int) -> ValleyPeople:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var p := ValleyPeople.new(terrain, rng, func(f: Node3D, anim: String) -> void: played.append([f, anim]))
	add_child_autofree(p)
	var people := []
	for i in n:
		people.append({"n": i})
	p.add_people(people, func(person: Dictionary) -> Node3D:
		var f := Node3D.new()
		f.name = "P%d" % person.n
		return f)
	return p


func test_each_person_gets_a_figure_at_what_they_do_in_its_pose() -> void:
	var p := _people(8)
	assert_eq(p.figures.size(), 8)
	assert_eq(p.get_child_count(), 8)
	assert_eq(played.size(), 8)
	for i in 8:
		var w: ValleyWalkers.Walker = p.walkers.walkers[i]
		var s: ValleyPlaces.Spot = p.walkers.spots(w.place)[w.spot]
		assert_lt(w.at.distance_to(s.entry if w.inside else s.at), 0.01, "at its spot")
		assert_almost_eq(p.figures[i].position.y, terrain.height(w.at), 0.001, "on the ground")
		assert_eq(p.figures[i].visible, not w.inside, "seen unless inside")
		assert_eq(played[i][1], w.pose, "in the pose of what they do")


func test_a_person_given_no_figure_is_left_out() -> void:
	var rng := RandomNumberGenerator.new()
	var p := ValleyPeople.new(terrain, rng, func(_f: Node3D, _a: String) -> void: pass)
	add_child_autofree(p)
	p.add_people([{"n": 0}, {"n": 1}, {"n": 2}], func(person: Dictionary) -> Node3D:
		return null if person.n == 1 else Node3D.new())
	assert_eq(p.figures.size(), 2)
	assert_eq(p.walkers.walkers.size(), 2)


func test_walking_plays_walk_faces_the_way_and_stops_in_the_next_pose() -> void:
	var p := _people(1)
	var w: ValleyWalkers.Walker = p.walkers.walkers[0]
	for k in 50:
		w.wait = 0.0
		p.advance(0.0001)
		if w.moving() and w.route.size() > 3:
			break
	assert_true(w.moving())
	played.clear()
	p._playing[0] = ""
	p.advance(0.05)
	assert_eq(played, [[p.figures[0], "carry" if w.carrying else "walk"]])
	for i in 40:
		p.advance(0.05)
	var f := p.figures[0]
	var forward := f.basis.z
	assert_gt(Vector2(forward.x, forward.z).normalized().dot(w.facing), 0.95, "faces where it goes")
	assert_eq(played.size(), 1, "walk is not started again every frame")
	for i in 6000:
		p.advance(0.1)
		if not w.moving():
			break
	assert_eq(played[-1], [f, w.pose])
	assert_eq(f.visible, not w.inside)


func test_on_the_bridge_they_walk_on_its_deck() -> void:
	var p := _people(1)
	p.walkers.walkers[0].inside = false
	var w: ValleyWalkers.Walker = p.walkers.walkers[0]
	# From the home to the hall: over the river.
	w.route = p.walkers.way(ValleyWalkers.DOORS["house"], ValleyWalkers.DOORS["hall"])
	w.next = 1
	w.place = "hall"
	w.spot = 0
	w._then = ["idle", false, 30.0]
	var highest := -INF
	for i in 6000:
		p.advance(0.1)
		if ValleyWalkers.deck_height(w.at) != null:
			highest = maxf(highest, p.figures[0].position.y)
		if not w.moving():
			break
	assert_false(w.moving(), "got there")
	assert_gt(highest, 1.0, "up on the arch, not in the water under it")


func test_a_figure_that_tells_its_pace_walks_at_it() -> void:
	var rng := RandomNumberGenerator.new()
	var p := ValleyPeople.new(terrain, rng, func(_f: Node3D, _a: String) -> void: pass)
	add_child_autofree(p)
	p.add_people([{}, {}], func(_person: Dictionary) -> Node3D:
		var f := Node3D.new()
		if p.figures.is_empty():
			f.set_meta("walk_speed", 0.6)
		return f)
	assert_almost_eq(p.walkers.walkers[0].speed, 0.6, 0.0001)
	assert_between(p.walkers.walkers[1].speed, ValleyWalkers.SPEED * 0.85, ValleyWalkers.SPEED * 1.15, "else its own pace")


# --- made in the background ----------------------------------------------------

func _later(n: int, slow_ms := 0) -> ValleyPeople:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var p := ValleyPeople.new(terrain, rng, func(_f: Node3D, _a: String) -> void: pass)
	add_child_autofree(p)
	var people := []
	for i in n:
		people.append({"n": i, "id": i + 10})
	p.add_people_later(people, func(person: Dictionary) -> Node3D:
		if slow_ms > 0:
			OS.delay_msec(slow_ms)
		if person.n == 2:
			return null
		var f := Node3D.new()
		f.name = "P%d" % person.n
		return f)
	return p


func test_figures_made_in_the_background_all_step_out_in_order() -> void:
	var p := _later(5)
	p.finish_loading()
	assert_false(p.loading())
	assert_eq(p.figures.size(), 4, "the one given no figure is left out")
	var ids := p.figures.map(func(f: Node3D) -> int: return f.get_meta("person_id"))
	assert_eq(ids, [10, 11, 13, 14], "in the order given")
	for f in p.figures:
		assert_true(f.is_inside_tree())


func test_the_frames_put_them_out_as_they_are_ready() -> void:
	var p := _later(4, 5)
	assert_true(p.loading(), "still making them")
	assert_eq(p.figures.size(), 0, "nothing out before the first frame")
	var frames := 0
	while p.loading() and frames < 300:
		await get_tree().process_frame
		frames += 1
	assert_false(p.loading(), "done within 300 frames")
	assert_eq(p.figures.size(), 3)


func test_one_steps_out_each_frame() -> void:
	var p := _later(4)
	assert_eq(p.figures.size(), 0, "nothing made yet")
	await get_tree().process_frame
	assert_eq(p.figures.size(), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(p.figures.size(), 3, "four frames, four made, one gave no figure")
	assert_false(p.loading())


func test_adding_later_again_waits_for_the_first_batch() -> void:
	var p := _later(3)
	p.add_people_later([{"n": 7, "id": 99}], func(_x: Dictionary) -> Node3D: return Node3D.new())
	p.finish_loading()
	assert_eq(p.figures.size(), 3, "two of the first three and the new one")
	assert_eq(p.figures[-1].get_meta("person_id"), 99)


func test_nobody_steps_out_until_ready_says_so() -> void:
	var rng := RandomNumberGenerator.new()
	var p := ValleyPeople.new(terrain, rng, func(_f: Node3D, _a: String) -> void: pass)
	add_child_autofree(p)
	var open := [false]
	p.add_people_later([{"n": 0}, {"n": 1}], func(_x: Dictionary) -> Node3D: return Node3D.new(),
		func() -> bool: return open[0])
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(p.figures.size(), 0, "held back")
	open[0] = true
	await get_tree().process_frame
	assert_eq(p.figures.size(), 1)
	p.finish_loading()
	assert_eq(p.figures.size(), 2)


func test_who_goes_inside_is_not_seen_until_they_come_out() -> void:
	var p := _people(1)
	var w: ValleyWalkers.Walker = p.walkers.walkers[0]
	var seen := {}
	for i in 36000:
		p.advance(0.1)
		if not w.moving():
			seen[w.inside] = true
			assert_eq(p.figures[0].visible, not w.inside)
		if seen.size() == 2:
			break
	assert_eq(seen.size(), 2, "both inside and out within an hour")
