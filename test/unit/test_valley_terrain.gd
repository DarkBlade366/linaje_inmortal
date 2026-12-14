extends GutTest
## The valley's ground: flat under every building and at the bridge's ends,
## level along the water, below the water in the river and the lake and
## above it on the banks; water only there; mountains behind, none in front.

const L := preload("res://src/world/valley_layout.gd")

var terrain: ValleyTerrain


func before_all() -> void:
	terrain = ValleyTerrain.new()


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


func test_the_ground_is_flat_under_every_building() -> void:
	for s in L.sites():
		for p in _grid(s.rect().grow(ValleyTerrain.PAD_FLAT), 0.5):
			if s.distance(p) > ValleyTerrain.PAD_FLAT:
				continue
			assert_almost_eq(terrain.height(p), s.rise, 0.001, "%s not flat at %s" % [s.name, p])
			if absf(terrain.height(p) - s.rise) > 0.001:
				return


func test_the_bridge_lands_on_level_ground_and_has_its_bed_beneath() -> void:
	for side in [-1.0, 1.0]:
		for along in [L.BRIDGE_LAND, L.BRIDGE_HALF]:
			for across in [-L.BRIDGE_WIDE, 0.0, L.BRIDGE_WIDE]:
				var p: Vector2 = L.BRIDGE + Vector2(across, side * along)
				assert_almost_eq(terrain.height(p), 0.0, 0.001, "bridge ground at %s" % p)
	assert_almost_eq(terrain.height(L.BRIDGE), L.BED_Y, 0.001)
	for dz in [-L.RIVER_HALF, 0.0, L.RIVER_HALF]:
		assert_lt(terrain.height(L.BRIDGE + Vector2(0, dz)), L.WATER_Y, "no water under the arch at %s" % dz)


func test_the_river_and_lake_lie_under_water_and_their_banks_above() -> void:
	var line := L.river()
	var checked := 0
	for i in line.size() - 1:
		for k in 10:
			var p := line[i].lerp(line[i + 1], k / 10.0)
			if L.outside(p) > 0.0:
				continue
			checked += 1
			assert_lt(terrain.height(p), L.WATER_Y, "river bed above the water at %s" % p)
			var across := (line[i + 1] - line[i]).normalized().orthogonal()
			for side in [-1.0, 1.0]:
				var bank: Vector2 = p + across * side * (L.RIVER_HALF + L.RIVER_BANK + 0.5)
				if L.water_dist(bank) < L.RIVER_BANK:
					continue
				assert_gt(terrain.height(bank), L.WATER_Y + 0.5, "bank too low at %s" % bank)
	assert_gt(checked, 50, "the river barely crosses the floor")
	assert_lt(terrain.height(L.LAKE), L.WATER_Y)
	for k in 16:
		var a := TAU * k / 16
		var rim := L.LAKE + Vector2(cos(a), sin(a)) * (L.lake_radius(Vector2(cos(a), sin(a))) + L.RIVER_BANK + 0.5)
		if L.water_dist(rim) < L.RIVER_BANK:
			continue  # where the river flows in or out
		assert_gt(terrain.height(rim), L.WATER_Y + 0.5, "lake rim too low at %s" % rim)


func test_the_ground_is_level_along_the_water() -> void:
	for p in [Vector2(10, -1), Vector2(-12, 8), L.LAKE + Vector2(0, -(L.LAKE_R + L.RIVER_BANK + 2.0))]:
		assert_almost_eq(terrain.ground(p), 0.0, 0.001, "not level at %s" % p)


func test_past_the_floor_the_land_sinks_under_the_clouds() -> void:
	# Nothing out there rises to the lowest cloud layer, anywhere round.
	var lowest: float = ValleyClouds.LAYERS[0][0]
	for k in 72:
		var a := TAU * k / 72
		var dir := Vector2(cos(a), sin(a))
		for e in [1.05, 1.15, 1.3, 1.6]:
			var p: Vector2 = L.FLOOR_CENTRE + dir * L.FLOOR_RADII * float(e)
			assert_lt(terrain.height(p), lowest, "at %s" % p)
			if float(e) >= ValleyClouds.WHOLE + ValleyClouds.WOBBLE:
				assert_eq(ValleyClouds.cover(p), 1.0, "and it is under the clouds at %s" % p)
	assert_lt(terrain.height(Vector2(0, -100)), -15.0, "far out it is deep down")


func test_the_water_runs_on_under_the_clouds() -> void:
	# Each end of the river: where it leaves the floor its water goes on until
	# the clouds hide it whole.
	var r := L.river()
	for end in [[r[0], r[1]], [r[-1], r[-2]]]:
		var p: Vector2 = end[0]
		var inward: Vector2 = (end[1] - end[0]).normalized()
		# Walk in from the end until the floor's edge.
		while L.outside(p) > 0.0:
			p += inward
		# Out past the edge the water still runs while the cover is not whole.
		var q := p
		while ValleyClouds.cover(q) < 1.0:
			assert_lt(terrain.height(q), L.WATER_Y, "the bed is under the water at %s" % q)
			q -= inward * 0.5


## A small piece of ground, to test the meshes without building all of it.
func _patch(centre: Vector2, half: float) -> ValleyTerrain:
	var t := ValleyTerrain.new(centre - Vector2(half, half), centre + Vector2(half, half), 1.0)
	t.build()
	return t


func test_the_built_grid_matches_the_heights() -> void:
	var t := _patch(L.BRIDGE, 6.0)
	assert_eq(t.heights.size(), t.nx * t.nz)
	assert_eq(t.nx, 13)
	for p in [t.at(0, 0), t.at(5, 7), t.at(12, 12)]:
		assert_almost_eq(t.sample(p), t.height(p), 0.0001)
	# Between grid points it blends; off the grid it holds the edge.
	var mid := (t.at(3, 3) + t.at(4, 3)) * 0.5
	assert_almost_eq(t.sample(mid), (t.heights[3 * t.nx + 3] + t.heights[3 * t.nx + 4]) * 0.5, 0.0001)
	assert_almost_eq(t.sample(t.at(0, 0) - Vector2(5, 5)), t.heights[0], 0.0001)


func test_the_ground_mesh_has_a_vertex_per_point_and_upward_normals() -> void:
	var t := _patch(Vector2(20, 20), 4.0)
	var m := t.mesh()
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert_eq(verts.size(), t.nx * t.nz)
	assert_eq(idx.size(), (t.nx - 1) * (t.nz - 1) * 6)
	for n in normals:
		assert_almost_eq(n.length(), 1.0, 0.001)
		assert_gt(n.y, 0.0)


func test_water_lies_only_over_the_river_and_the_lake() -> void:
	var at_bridge := _patch(L.BRIDGE, 8.0).water_mesh()
	assert_eq(at_bridge.get_surface_count(), 1, "no water at the bridge")
	var verts: PackedVector3Array = at_bridge.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in verts:
		assert_almost_eq(v.y, L.WATER_Y, 0.0001)
		assert_lt(L.water_dist(Vector2(v.x, v.z)), L.RIVER_BANK + 1.5, "water away from the river at %s" % v)
	# It spans the river from bank to bank under the bridge.
	var reach := 0.0
	for v in verts:
		if absf(v.x - L.BRIDGE.x) < 1.0:
			reach = maxf(reach, absf(v.z - L.BRIDGE.y))
	assert_gt(reach, L.RIVER_HALF)
	assert_lt(reach, L.BRIDGE_LAND)
	# Far from any water, even where the ground rolls low, there is none.
	assert_eq(_patch(Vector2(20, 30), 6.0).water_mesh().get_surface_count(), 0)
	assert_eq(_patch(Vector2(-20, -40), 6.0).water_mesh().get_surface_count(), 0)


# --- the baked ground ---------------------------------------------------------

func test_the_baked_ground_matches_the_worked_out_one() -> void:
	var baked := ValleyTerrain.baked()
	assert_not_null(baked, "assets/world/valley_terrain.res is there")
	if baked == null:
		return
	var fresh := ValleyTerrain.new()
	fresh.build()
	assert_eq([baked.lo, baked.hi, baked.cell, baked.nx, baked.nz], [fresh.lo, fresh.hi, fresh.cell, fresh.nx, fresh.nz])
	var worst := 0.0
	for k in fresh.heights.size():
		worst = maxf(worst, absf(fresh.heights[k] - baked.heights[k]))
	assert_lt(worst, 0.0001, "bake it again: godot --headless --path . -s tools/bake_valley_terrain.gd")
	var water := fresh.water_mesh()
	assert_eq(baked.water_mesh().get_surface_count(), water.get_surface_count())
	if water.get_surface_count() > 0:
		assert_eq(baked.water_mesh().surface_get_array_len(0), water.surface_get_array_len(0), "the same water")
	assert_eq(baked.mesh().surface_get_array_len(0), fresh.nx * fresh.nz, "a vertex per grid point")


func test_no_bake_where_there_is_none() -> void:
	assert_null(ValleyTerrain.baked("res://no/such/bake.res"))


func test_a_baked_terrain_answers_heights_as_the_worked_out_one() -> void:
	var baked := ValleyTerrain.baked()
	if baked == null:
		return
	for p: Vector2 in [Vector2(0, -20), Vector2(-2, 1), Vector2(30, 10)]:
		assert_almost_eq(baked.sample(p), baked.height(p), 0.3, "%s" % p)
