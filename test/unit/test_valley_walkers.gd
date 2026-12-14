extends GutTest
## Where the valley's people walk: from door to door along the paths, over
## the bridge, never in the water nor through a building.

const L := preload("res://src/world/valley_layout.gd")

var walkers: ValleyWalkers


func before_each() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	walkers = ValleyWalkers.new(rng)


func _length(way: PackedVector2Array) -> float:
	var n := 0.0
	for i in way.size() - 1:
		n += way[i].distance_to(way[i + 1])
	return n


func test_every_door_reaches_every_other() -> void:
	for a: String in ValleyWalkers.DOORS:
		for b: String in ValleyWalkers.DOORS:
			if a == b:
				continue
			var way := walkers.way(ValleyWalkers.DOORS[a], ValleyWalkers.DOORS[b])
			assert_gt(way.size(), 1, "%s to %s" % [a, b])
			assert_lt(way[0].distance_to(ValleyWalkers.DOORS[a]), 0.5, "starts at %s" % a)
			assert_lt(way[-1].distance_to(ValleyWalkers.DOORS[b]), 0.5, "ends at %s" % b)
			# No way wanders far: at most three times the straight line, plus the bridge.
			assert_lt(_length(way), 3.0 * ValleyWalkers.DOORS[a].distance_to(ValleyWalkers.DOORS[b]) + 40.0,
				"%s to %s goes round about" % [a, b])


func test_the_river_is_crossed_only_on_the_bridge() -> void:
	# The home is south of the river, the hall north of it.
	var way := walkers.way(ValleyWalkers.DOORS["house"], ValleyWalkers.DOORS["hall"])
	var on_bridge := false
	for i in way.size() - 1:
		for k in 21:
			var p := way[i].lerp(way[i + 1], k / 20.0)
			if ValleyWalkers.deck_height(p) != null:
				on_bridge = true
				continue
			assert_gt(L.water_dist(p), 0.0, "in the water at %s" % p)
	assert_true(on_bridge, "it crosses on the bridge")


func test_no_way_goes_through_a_building() -> void:
	for a: String in ValleyWalkers.DOORS:
		for b: String in ValleyWalkers.DOORS:
			if a == b:
				continue
			var way := walkers.way(ValleyWalkers.DOORS[a], ValleyWalkers.DOORS[b])
			for i in way.size() - 1:
				for k in 21:
					var p := way[i].lerp(way[i + 1], k / 20.0)
					for s in L.sites():
						# Its own doors lie on a building's edge: a metre inside is still the door.
						assert_false(s.rect().grow(-1.0).has_point(p), "%s to %s goes through %s at %s" % [a, b, s.name, p])


func test_the_bridge_deck_rises_to_its_crown_and_meets_the_banks() -> void:
	var crown: float = ValleyWalkers.deck_height(L.BRIDGE)
	assert_almost_eq(crown, 1.15 * L.BRIDGE_SCALE, 0.001)
	var end: float = ValleyWalkers.deck_height(L.BRIDGE + Vector2(0, L.BRIDGE_HALF - 0.01))
	assert_lt(end, 0.1, "the ends meet the ground")
	assert_null(ValleyWalkers.deck_height(L.BRIDGE + Vector2(L.BRIDGE_WIDE + 0.1, 0)), "beside it is not on it")
	assert_null(ValleyWalkers.deck_height(Vector2(30, 30)))


func test_someone_waits_then_walks_to_another_door_and_stops_there() -> void:
	var w := walkers.add("hall")
	w.wait = 0.5
	walkers.step(0.4)
	assert_false(w.moving(), "still waiting")
	walkers.step(0.2)
	assert_true(w.moving(), "set off")
	var going := w.going_to
	assert_ne(going, "hall")
	for i in 3000:
		walkers.step(0.1)
		if not w.moving():
			break
	assert_false(w.moving(), "arrived within five minutes")
	assert_eq(w.stands_at, going)
	assert_lt(w.at.distance_to(ValleyWalkers.DOORS[going] + ValleyWalkers._spot_offset(going, w.spot)), 0.01, "at its spot by the door")
	assert_between(w.wait, ValleyWalkers.WAIT.x, ValleyWalkers.WAIT.y)


func test_walking_keeps_its_speed_and_faces_its_way() -> void:
	var w := walkers.add("house")
	w.wait = 0.0
	walkers.step(0.0001)
	var before := w.at
	walkers.step(0.5)
	assert_almost_eq(before.distance_to(w.at), w.speed * 0.5, 0.05, "no jumps")
	assert_gt(w.facing.dot((w.at - before).normalized()), 0.99)


func test_walkers_keep_to_their_lane_off_the_middle() -> void:
	var w := walkers.add("house")
	w.wait = 0.0
	walkers.step(0.0001)
	var offs := []
	for i in 200:
		walkers.step(0.1)
		if not w.moving():
			break
		# Off the middle of its own way (which may run along a link, not a drawn path).
		offs.append(L.dist_to(w.route, w.at))
	offs.sort()
	assert_almost_eq(float(offs[offs.size() / 2]), absf(w.lane), 0.25, "most of the way on its lane")
	assert_lt(absf(w.lane), 1.0, "a lane stays on the path")


func test_the_same_seed_walks_the_same() -> void:
	var a := RandomNumberGenerator.new()
	a.seed = 3
	var b := RandomNumberGenerator.new()
	b.seed = 3
	var one := ValleyWalkers.new(a)
	var two := ValleyWalkers.new(b)
	for d: String in ["hall", "fields", "vein"]:
		one.add(d)
		two.add(d)
	for i in 300:
		one.step(0.1)
		two.step(0.1)
	for k in 3:
		assert_eq(one.walkers[k].at, two.walkers[k].at)


func test_a_worker_goes_to_work_and_mostly_stays_there() -> void:
	var w := walkers.add("house", "vein")
	w.wait = 0.0
	var seen := {}
	var at_work := 0.0
	for i in 60000:
		walkers.step(0.1)
		if not w.moving() and not w.stands_at.is_empty():
			seen[w.stands_at] = true
			if w.stands_at == "vein":
				at_work += 0.1
	assert_true(seen.has("vein"))
	assert_true(seen.has("storehouse"), "carries what it gathers to the storehouse")
	assert_false(seen.has("hall"), "goes nowhere else but home")
	assert_gt(at_work, 6000.0 * 0.5, "most of the time at work")


func test_someone_without_gatherings_never_carries_to_the_storehouse() -> void:
	var w := walkers.add("house", "hall")
	w.wait = 0.0
	for i in 30000:
		walkers.step(0.1)
		assert_ne(w.going_to, "storehouse")


func test_nobody_ever_walks_inside_another() -> void:
	# Fourteen people, all working at the same place, crossing on the way.
	for i in 14:
		walkers.add(["house", "hall", "fields"][i % 3], "vein" if i % 2 == 0 else "fields")
	for w in walkers.walkers:
		w.wait = 0.0
	var closest := INF
	for i in 4000:
		walkers.step(0.1)
		for a in walkers.walkers.size():
			for b in range(a + 1, walkers.walkers.size()):
				closest = minf(closest, walkers.walkers[a].at.distance_to(walkers.walkers[b].at))
	assert_gt(closest, ValleyWalkers.GAP * 0.8, "never inside each other")


func test_people_stand_by_a_door_outside_its_building() -> void:
	for door: String in ValleyWalkers.DOOR_SITES:
		var site := L.site(ValleyWalkers.DOOR_SITES[door])
		for k in 18:
			var p: Vector2 = ValleyWalkers.DOORS[door] + ValleyWalkers._spot_offset(door, ValleyWalkers._spot_for(k))
			assert_false(site.rect().grow(-0.3).has_point(p), "%s spot %d inside at %s" % [door, k, p])
			assert_gt(L.water_dist(p), 0.0, "%s spot %d in the water" % [door, k])
