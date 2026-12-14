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


func test_each_person_gets_a_figure_by_a_door_standing_idle() -> void:
	var p := _people(8)
	assert_eq(p.figures.size(), 8)
	assert_eq(p.get_child_count(), 8)
	for i in 8:
		var w: ValleyWalkers.Walker = p.walkers.walkers[i]
		var door: String = ValleyPeople.START[i % ValleyPeople.START.size()]
		var spot: Vector2 = ValleyWalkers.DOORS[door] + ValleyWalkers._spot_offset(door, w.spot)
		assert_lt(w.at.distance_to(spot), ValleyWalkers.GAP, "at its spot by the door, give or take the push apart")
		assert_almost_eq(p.figures[i].position.y, terrain.height(w.at), 0.001, "on the ground")
	assert_eq(played.size(), 8)
	for e: Array in played:
		assert_eq(e[1], "idle")


func test_a_person_given_no_figure_is_left_out() -> void:
	var rng := RandomNumberGenerator.new()
	var p := ValleyPeople.new(terrain, rng, func(_f: Node3D, _a: String) -> void: pass)
	add_child_autofree(p)
	p.add_people([{"n": 0}, {"n": 1}, {"n": 2}], func(person: Dictionary) -> Node3D:
		return null if person.n == 1 else Node3D.new())
	assert_eq(p.figures.size(), 2)
	assert_eq(p.walkers.walkers.size(), 2)


func test_walking_plays_walk_faces_the_way_and_stops_with_idle() -> void:
	var p := _people(1)
	var w: ValleyWalkers.Walker = p.walkers.walkers[0]
	w.wait = 0.0
	played.clear()
	p.advance(0.05)
	assert_true(w.moving())
	assert_eq(played, [[p.figures[0], "walk"]])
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
	assert_eq(played[-1], [f, "idle"])


func test_on_the_bridge_they_walk_on_its_deck() -> void:
	var p := _people(1)
	var w: ValleyWalkers.Walker = p.walkers.walkers[0]
	# From the home to the hall: over the river.
	w.route = p.walkers.way(ValleyWalkers.DOORS["house"], ValleyWalkers.DOORS["hall"])
	w.next = 1
	w.going_to = "hall"
	w.stands_at = ""
	var highest := -INF
	for i in 6000:
		p.advance(0.1)
		if ValleyWalkers.deck_height(w.at) != null:
			highest = maxf(highest, p.figures[0].position.y)
		if not w.moving():
			break
	assert_eq(w.stands_at, "hall")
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
