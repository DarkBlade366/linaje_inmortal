extends GutTest
## The valley's plan: every piece on the floor, none on another, none in the
## water or on a path; the bridge crosses the whole river, its ends on land.

const L := preload("res://src/world/valley_layout.gd")
## Paths are about 2 m wide.
const PATH_HALF := 1.0


func _corners(r: Rect2) -> Array[Vector2]:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


## Points over a rectangle, every `step` metres, edges included.
func _grid(r: Rect2, step: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var x := r.position.x
	while x <= r.end.x + 0.001:
		var z := r.position.y
		while z <= r.end.y + 0.001:
			out.append(Vector2(x, z))
			z += step
		x += step
	return out


## Points along a line, every `step` metres.
func _along(line: PackedVector2Array, step: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in line.size() - 1:
		var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / step))
		for k in n + 1:
			out.append(line[i].lerp(line[i + 1], float(k) / n))
	return out


func _all_sites() -> Array[ValleyLayout.Site]:
	var out := L.sites()
	out.append(L.bridge_site())
	return out


func test_every_building_has_one_site_with_a_footprint() -> void:
	var names: Array[String] = []
	for s in L.sites():
		assert_false(names.has(s.name), "%s twice" % s.name)
		names.append(s.name)
		assert_gt(s.hi.x, s.lo.x, s.name)
		assert_gt(s.hi.y, s.lo.y, s.name)
	for wanted in ["hall", "meditation", "vein", "storehouse", "fields", "house"]:
		assert_true(names.has(wanted), "no site for %s" % wanted)
	assert_null(L.site("nowhere"))
	assert_eq(L.site("vein").name, "vein")


func test_every_site_lies_on_the_valley_floor() -> void:
	for s in _all_sites():
		for c in _corners(s.rect()):
			assert_eq(L.outside(c), 0.0, "%s corner %s off the floor" % [s.name, c])


func test_no_site_overlaps_another() -> void:
	var all := _all_sites()
	for i in all.size():
		for j in range(i + 1, all.size()):
			var gap := all[i].rect().grow(1.0)
			assert_false(gap.intersects(all[j].rect()), "%s and %s overlap" % [all[i].name, all[j].name])


func test_no_building_is_in_the_water_or_on_its_banks() -> void:
	for s in L.sites():
		for p in _grid(s.rect(), 0.5):
			assert_gt(L.water_dist(p), L.RIVER_BANK + 1.0, "%s at %s is too near the water" % [s.name, p])
			if L.water_dist(p) <= L.RIVER_BANK + 1.0:
				return


func test_the_lake_and_its_banks_lie_on_the_floor() -> void:
	for k in 32:
		var a := TAU * k / 32
		var p := L.LAKE + Vector2(cos(a), sin(a)) * (L.lake_radius(Vector2(cos(a), sin(a))) + L.RIVER_BANK)
		assert_eq(L.outside(p), 0.0, "lake bank at %s off the floor" % p)


func test_the_bridge_stands_on_the_river_square_to_it() -> void:
	assert_almost_eq(L.river_dist(L.BRIDGE), 0.0, 0.05)
	var flow := L.river_tangent(L.BRIDGE)
	# The bridge spans along z; the water must flow along x under it.
	assert_almost_eq(absf(flow.dot(Vector2(0, 1))), 0.0, sin(deg_to_rad(5.0)))
	# The river keeps that heading along the whole bridge's width and more.
	for dx in [-4.0, -2.0, 2.0, 4.0]:
		assert_almost_eq(absf(L.river_tangent(L.BRIDGE + Vector2(dx, 0)).dot(Vector2(0, 1))), 0.0, 0.05)


func test_the_bridge_crosses_the_whole_river_and_lands_on_dry_ground() -> void:
	# The bed fits inside the arch, and the banks end before the deck does.
	assert_true(L.RIVER_HALF <= L.ARCH_HALF, "the bed is wider than the arch")
	assert_true(L.RIVER_HALF + L.RIVER_BANK < L.BRIDGE_LAND, "the deck lands in the water")
	for side in [-1.0, 1.0]:
		var land: Vector2 = L.BRIDGE + Vector2(0, side * L.BRIDGE_LAND)
		assert_gt(L.water_dist(land), L.RIVER_BANK, "deck end %s not on dry ground" % land)
		var end: Vector2 = L.BRIDGE + Vector2(0, side * L.BRIDGE_HALF)
		assert_gt(L.water_dist(end), L.RIVER_BANK, "approach %s not on dry ground" % end)
	# Right under the middle, there is water.
	assert_lt(L.water_dist(L.BRIDGE), 0.0)


func test_a_path_reaches_each_end_of_the_bridge() -> void:
	for side in [-1.0, 1.0]:
		var end: Vector2 = L.BRIDGE + Vector2(0, side * L.BRIDGE_HALF)
		var found := false
		for line in L.paths():
			found = found or line[0].distance_to(end) < 0.3 or line[line.size() - 1].distance_to(end) < 0.3
		assert_true(found, "no path reaches the bridge end at %s" % end)


func test_no_path_goes_into_the_water() -> void:
	for line in L.paths():
		for p in _along(line, 0.5):
			if L.outside(p) > 0.0:
				continue
			assert_gt(L.water_dist(p), L.RIVER_BANK + PATH_HALF - 1.0, "path at %s runs into the water" % p)
			if L.water_dist(p) <= L.RIVER_BANK + PATH_HALF - 1.0:
				return


func test_no_path_cuts_through_a_building() -> void:
	for line in L.paths():
		for p in _along(line, 0.5):
			for s in _all_sites():
				var inner := s.rect().grow(-0.3)
				assert_false(inner.has_point(p), "path at %s crosses %s" % [p, s.name])
				if inner.has_point(p):
					return


func test_a_path_comes_to_the_front_of_every_building() -> void:
	for s in L.sites():
		var best := INF
		var at := Vector2.ZERO
		for line in L.paths():
			for p in _along(line, 0.25):
				if s.distance(p) < best:
					best = s.distance(p)
					at = p
		assert_lt(best, 1.0, "no path comes to %s" % s.name)
		# It arrives at the front (the side facing +z, towards the camera).
		assert_gt(at.y, s.centre.y + s.hi.y - 0.5, "the path reaches %s from behind or the side" % s.name)


func test_distance_helpers_at_their_edges() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(10, 0)])
	assert_eq(L.dist_to(line, Vector2(5, 0)), 0.0)
	assert_eq(L.dist_to(line, Vector2(-3, 4)), 5.0)
	assert_eq(L.dist_to(PackedVector2Array([Vector2(1, 1)]), Vector2(0, 0)), INF)
	assert_eq(L.ss(0.0, 1.0, -1.0), 0.0)
	assert_eq(L.ss(0.0, 1.0, 2.0), 1.0)
	assert_eq(L.ss(1.0, 0.0, 2.0), 0.0, "a reversed range falls")
	var s := ValleyLayout.Site.new("x", Vector2(0, 0), Vector2(-1, -1), Vector2(1, 1))
	assert_eq(s.distance(Vector2(0.5, 0.5)), 0.0)
	assert_eq(s.distance(Vector2(4, 5)), 5.0)
	assert_lt(L.water_dist(L.LAKE), 0.0)
	assert_eq(L.outside(L.FLOOR_CENTRE), 0.0)
	assert_gt(L.outside(Vector2(200, 0)), 1.0)


func test_the_lake_shore_wanders_but_stays_near_its_radius() -> void:
	var lo := INF
	var hi := 0.0
	for k in 64:
		var a := TAU * k / 64
		var r := L.lake_radius(Vector2(cos(a), sin(a)))
		lo = minf(lo, r)
		hi = maxf(hi, r)
	assert_gt(hi - lo, L.LAKE_R * 0.2, "the shore is still a circle")
	assert_gt(lo, L.LAKE_R * 0.7)
	assert_lt(hi, L.LAKE_R * 1.3)
