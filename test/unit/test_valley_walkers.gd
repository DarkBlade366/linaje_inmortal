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


# Steps the walkers for this many seconds, calling `each` after every step.
func _run(seconds: float, each: Callable = Callable()) -> void:
	for i in int(seconds * 10):
		walkers.step(0.1)
		if each.is_valid():
			each.call()


func test_someone_starts_at_what_they_do_then_goes_on_to_the_next() -> void:
	var w := walkers.add()
	assert_false(w.moving(), "already at it")
	assert_ne(w.place, "")
	var first := w.place
	var first_spot := w.spot
	w.wait = 0.0
	walkers.step(0.1)
	assert_true(w.moving() or w.place != first or w.spot != first_spot, "set off for the next thing")
	for i in 3000:
		walkers.step(0.1)
		if not w.moving():
			break
	assert_false(w.moving(), "got there within five minutes")
	var s: ValleyPlaces.Spot = walkers.spots(w.place)[w.spot]
	assert_lt(w.at.distance_to(s.entry if w.inside else s.at), 0.8, "at its spot, give or take the push apart")
	assert_gt(w.wait, 0.0)


func test_walking_keeps_its_speed_and_faces_its_way() -> void:
	var w := walkers.add()
	for i in 100:
		w.wait = 0.0
		walkers.step(0.0001)
		if w.moving() and w.route.size() > 3:
			break
	assert_true(w.moving())
	var before := w.at
	walkers.step(0.5)
	assert_almost_eq(before.distance_to(w.at), w.speed * 0.5, 0.05, "no jumps")
	assert_gt(w.facing.dot((w.at - before).normalized()), 0.99)


func test_walkers_keep_to_their_lane_off_the_middle() -> void:
	var w := walkers.add("gate")
	# From out of the valley to the storehouse: a long way along the paths.
	w.wait = 0.0
	walkers.step(0.0001)
	assert_eq(w.place, "storehouse")
	var offs := []
	for i in 2000:
		walkers.step(0.1)
		if not w.moving():
			break
		if w.next > 1 and w.next < w.route.size() - 1:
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
	for job: String in ["", "fields", "vein"]:
		one.add(job)
		two.add(job)
	for i in 600:
		one.step(0.1)
		two.step(0.1)
	for k in 3:
		assert_eq(one.walkers[k].at, two.walkers[k].at)
		assert_eq(one.walkers[k].pose, two.walkers[k].pose)


# --- what people do ----------------------------------------------------------

func test_every_spot_is_free_ground_reached_in_a_clear_line() -> void:
	for place: String in ValleyPlaces.PLACES:
		var all := walkers.spots(place)
		assert_gt(all.size(), 0, "%s has spots" % place)
		for s: ValleyPlaces.Spot in all:
			if place != "gate":
				assert_true(ValleyPlaces.open_ground(s.at), "%s spot %s is free" % [place, s.at])
				assert_true(ValleyPlaces.clear_line(s.entry, s.at), "%s spot %s reached clear" % [place, s.at])
			assert_almost_eq(s.facing.length(), 1.0, 0.001)


func test_free_ground_keeps_out_of_buildings_the_mound_water_and_decor() -> void:
	for site: String in ValleyPlaces.SOLID:
		assert_false(ValleyPlaces.open_ground(L.site(site).rect().get_center()), "inside %s" % site)
	assert_false(ValleyPlaces.open_ground(L.LAKE), "in the lake")
	assert_false(ValleyPlaces.open_ground(L.BRIDGE), "on the bridge")
	var tree := ValleyPieces.decor()[0]
	assert_false(ValleyPlaces.open_ground(tree.at), "on a %s" % tree.node)
	assert_false(ValleyPlaces.open_ground(Vector2(0, 60)), "off the valley's floor")
	assert_true(ValleyPlaces.open_ground(L.site("meditation").rect().get_center()), "the meditation ground is open")


func test_someone_free_does_many_things_and_sleeps_at_home() -> void:
	var w := walkers.add()
	var places := {}
	var poses := {}
	var slept := {}
	_run(3600.0, func() -> void:
		if not w.moving():
			places[w.place] = true
			if w.inside:
				slept[w.place] = true
			else:
				poses[w.pose] = true)
	assert_gte(places.size(), 5, "an hour of many places: %s" % [places.keys()])
	assert_true(places.has("meditation"))
	assert_true(poses.has("meditate"))
	assert_true(slept.has("house"), "goes inside the house now and then")
	assert_false(places.has("vein") or places.has("fields") or places.has("gate"), "no work that is not theirs")


func test_the_player_meditates_more_than_the_rest() -> void:
	var player := walkers.add("", true)
	var other := walkers.add()
	var time := {player: 0.0, other: 0.0}
	_run(7200.0, func() -> void:
		for w: ValleyWalkers.Walker in [player, other]:
			if not w.moving() and w.pose == "meditate":
				time[w] += 0.1)
	assert_gt(time[player], time[other] * 1.3, "%s against %s" % [time[player], time[other]])


func test_a_vein_worker_kneels_at_the_vein_and_carries_to_the_storehouse() -> void:
	var w := walkers.add("vein")
	var seen := {"at_vein": 0.0, "carried": false}
	var spots := {}
	_run(3600.0, func() -> void:
		if not w.moving() and w.place == "vein":
			seen.at_vein += 0.1
			spots[w.spot] = true
			if w.pose != "kneel":
				seen.other_pose = w.pose
		if w.moving() and w.carrying:
			seen.carried = true
		if not w.place in ["vein", "storehouse", "house"]:
			seen.elsewhere = w.place)
	assert_gt(seen.at_vein, 3600.0 * 0.5, "most of the time at the vein")
	assert_true(seen.carried, "walks carrying to the storehouse")
	assert_false(seen.has("other_pose"), "kneels at the vein")
	assert_false(seen.has("elsewhere"), "only the vein, the storehouse and home")
	assert_gt(spots.size(), 1, "moves from one spot of the vein to another")


func test_a_field_worker_harvests_waters_and_plants() -> void:
	var w := walkers.add("fields")
	var poses := {}
	_run(3600.0, func() -> void:
		if not w.moving() and w.place == "fields":
			poses[w.pose] = true)
	assert_eq(poses.keys().size(), 3, "%s" % [poses.keys()])


func test_who_goes_to_the_mountains_leaves_and_comes_back_carrying() -> void:
	var w := walkers.add("gate")
	var seen := {"out": 0.0, "brought": false}
	_run(1800.0, func() -> void:
		if w.inside:
			seen.out += 0.1
			if w.place != "gate":
				seen.inside_at = w.place
		if w.moving() and w.carrying and w.place == "storehouse":
			seen.brought = true)
	assert_gt(seen.out, 0.0, "out of the valley a while")
	assert_false(seen.has("inside_at"), "out only by the gate")
	assert_true(seen.brought, "back with what they found, to the storehouse")


func test_the_guard_stands_by_the_bridge_arms_folded() -> void:
	var w := walkers.add("guard")
	var poses := {}
	_run(600.0, func() -> void:
		if not w.moving() and w.place == "guard":
			poses[w.pose] = true)
	assert_eq(poses.keys(), ["arms"])
	assert_true(w.place in ["guard", "house"])


func test_a_new_job_is_taken_up_after_what_they_are_doing() -> void:
	var w := walkers.add()
	w.work = "fields"
	w.wait = 0.0
	_run(600.0)
	assert_true(w.place in ["fields", "storehouse", "house"], "now works the fields: %s" % w.place)


func test_two_never_hold_the_same_spot() -> void:
	for i in 14:
		walkers.add(["", "vein", "fields"][i % 3])
	_run(1200.0, func() -> void:
		var seen := {}
		for w in walkers.walkers:
			var key := "%s/%d" % [w.place, w.spot]
			if w.place != "gate":
				assert_false(seen.has(key), "%s held twice" % key)
			seen[key] = true)


func test_nobody_ever_walks_inside_another() -> void:
	for i in 14:
		walkers.add(["", "vein", "fields"][i % 3])
	var closest := {"d": INF}
	_run(600.0, func() -> void:
		var ws := walkers.walkers
		for a in ws.size():
			for b in range(a + 1, ws.size()):
				if not ws[a].inside and not ws[b].inside:
					closest.d = minf(closest.d, ws[a].at.distance_to(ws[b].at)))
	assert_gt(closest.d, ValleyWalkers.GAP * 0.8, "never inside each other")


func test_nobody_stands_still_where_they_may_not() -> void:
	for i in 14:
		walkers.add(["", "vein", "fields", "guard", "hall", "house", "gate"][i % 7])
	_run(1200.0, func() -> void:
		for w in walkers.walkers:
			if not w.moving() and not w.inside:
				# The push apart may move someone a little off their spot.
				var s: ValleyPlaces.Spot = walkers.spots(w.place)[w.spot]
				assert_lt(w.at.distance_to(s.at), 0.8, "%s near its spot" % w.place))


func test_who_meditates_sits_together_from_the_middle_out() -> void:
	var mid := L.site("meditation").centre
	var all := walkers.spots("meditation")
	for k in range(1, all.size()):
		assert_true((all[k] as ValleyPlaces.Spot).at.distance_to(mid) >= (all[k - 1] as ValleyPlaces.Spot).at.distance_to(mid))
	var a := walkers._take_spot(walkers.add(), "meditation")
	var b := walkers._take_spot(walkers.add(), "meditation")
	assert_true(a in [0, 1] and b in [0, 1] and a != b, "the two nearest the middle: %d, %d" % [a, b])


# --- getting out of each other's way ----------------------------------------------

# Someone set walking along these points (their lane given), to stand at the
# end a long while.
func _walking(points: Array, lane: float, speed := ValleyWalkers.SPEED) -> ValleyWalkers.Walker:
	var w := walkers.add()
	w.route = PackedVector2Array(points)
	w.at = w.route[0]
	w.next = 1
	w.lane = lane
	w.speed = speed
	w.inside = false
	w._then = ["idle", false, 1000.0]
	return w


# Runs until both have stopped (or a minute), giving the closest they came.
func _closest_until_still(a: ValleyWalkers.Walker, b: ValleyWalkers.Walker) -> float:
	var closest := INF
	for i in 600:
		walkers.step(0.1)
		closest = minf(closest, a.at.distance_to(b.at))
		if not a.moving() and not b.moving():
			break
	return closest


func test_two_coming_head_on_step_aside_and_pass() -> void:
	# The same middle of the path, no lanes: they would walk into each other.
	var a := _walking([Vector2(20, -12.5), Vector2(30, -12.5)], 0.0)
	var b := _walking([Vector2(30, -12.5), Vector2(20, -12.5)], 0.0)
	var closest := _closest_until_still(a, b)
	assert_false(a.moving() or b.moving(), "both got through")
	assert_gt(closest, ValleyWalkers.GAP * 0.9, "they passed, not through each other: %s" % closest)
	assert_lt(a.at.distance_to(Vector2(30, -12.5)), 0.6)
	assert_lt(b.at.distance_to(Vector2(20, -12.5)), 0.6)


func test_someone_standing_in_the_way_is_walked_round_not_shoved() -> void:
	var still := walkers.add()
	still.route = PackedVector2Array()
	still.next = 0
	still.inside = false
	still.wait = 1000.0
	still.at = Vector2(25, -12.5)
	var w := _walking([Vector2(20, -12.5), Vector2(30, -12.5)], 0.0)
	var closest := _closest_until_still(w, still)
	assert_false(w.moving(), "got past")
	assert_eq(still.at, Vector2(25, -12.5), "the one standing did not move")
	assert_gt(closest, ValleyWalkers.GAP * 0.9, "went round them: %s" % closest)


func test_behind_someone_slower_they_follow() -> void:
	var slow := _walking([Vector2(20, -12.5), Vector2(32, -12.5)], 0.0, 0.5)
	var fast := _walking([Vector2(18.5, -12.5), Vector2(32, -12.5)], 0.0, 1.2)
	var closest := INF
	for i in 300:
		walkers.step(0.1)
		if fast.moving() and slow.moving():
			closest = minf(closest, fast.at.distance_to(slow.at))
	assert_gt(closest, ValleyWalkers.GAP * 0.9, "never into the back of them: %s" % closest)


func test_on_the_bridge_each_keeps_to_its_side() -> void:
	var north := L.BRIDGE - Vector2(0, L.BRIDGE_HALF + 1.0)
	var south := L.BRIDGE + Vector2(0, L.BRIDGE_HALF + 1.0)
	var a := _walking([north, L.BRIDGE - Vector2(0, L.BRIDGE_HALF), L.BRIDGE + Vector2(0, L.BRIDGE_HALF), south], 0.9)
	var b := _walking([south, L.BRIDGE + Vector2(0, L.BRIDGE_HALF), L.BRIDGE - Vector2(0, L.BRIDGE_HALF), north], 0.9)
	var closest := INF
	for i in 400:
		walkers.step(0.1)
		closest = minf(closest, a.at.distance_to(b.at))
		for w: ValleyWalkers.Walker in [a, b]:
			if ValleyWalkers.deck_height(w.at) != null and absf(w.at.y - L.BRIDGE.y) < L.BRIDGE_HALF - 0.5:
				assert_lt(absf(w.at.x - L.BRIDGE.x), L.BRIDGE_WIDE - ValleyPlaces.RAIL_BODY + 0.01, "off the railings")
		var on_a := ValleyWalkers.deck_height(a.at) != null
		var on_b := ValleyWalkers.deck_height(b.at) != null
		if on_a and on_b and absf(a.at.y - b.at.y) < 1.5:
			assert_ne(signf(a.at.x - L.BRIDGE.x), signf(b.at.x - L.BRIDGE.x), "each on its own side of the deck")
	assert_gt(closest, ValleyWalkers.GAP * 0.9, "they crossed without touching: %s" % closest)
	assert_false(a.moving() or b.moving(), "both crossed")


func test_nobody_steps_aside_onto_something_or_gets_stuck() -> void:
	for i in 14:
		walkers.add(["", "vein", "fields", "guard", "hall", "house", "gate"][i % 7])
	var still_for := {}
	var last := {}
	_run(1200.0, func() -> void:
		for k in walkers.walkers.size():
			var w := walkers.walkers[k]
			if w.inside or not w.moving():
				still_for[k] = 0.0
				continue
			# Off free ground only on its own way (a path may brush a wall's corner).
			if not ValleyPlaces.walkable(w.at):
				var on_way := L.dist_to(w.route, w.at) < 0.5
				if not on_way:
					still_for["off %d" % k] = w.at
			still_for[k] = still_for.get(k, 0.0) + 0.1 if last.get(k, Vector2.INF).distance_to(w.at) < 0.001 else 0.0
			if still_for[k] > 5.0:
				still_for["stuck %d" % k] = w.at
			last[k] = w.at)
	var bad := still_for.keys().filter(func(k: Variant) -> bool: return k is String)
	assert_eq(bad, [], "%s" % [bad.map(func(k: String) -> String: return "%s %s" % [k, still_for[k]])])


func test_walkable_ground() -> void:
	assert_true(ValleyPlaces.walkable(L.BRIDGE), "the bridge's deck")
	assert_false(ValleyPlaces.walkable(L.BRIDGE + Vector2(L.BRIDGE_WIDE - 0.1, 0)), "its railing")
	assert_false(ValleyPlaces.walkable(L.LAKE), "the lake")
	assert_false(ValleyPlaces.walkable(L.site("hall").rect().get_center()), "the hall")
	assert_false(ValleyPlaces.walkable(ValleyPieces.decor()[0].at), "a %s" % ValleyPieces.decor()[0].node)
	assert_true(ValleyPlaces.walkable(ValleyWalkers.DOORS["gate"]), "the way out by the gate")
