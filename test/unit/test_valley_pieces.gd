extends GutTest
## What stands in the valley: each building with the model of its level, the
## bridge turned across the river, and trees and small pieces that keep off
## the buildings, the paths, the water and each other.

const L := preload("res://src/world/valley_layout.gd")
const PATH_HALF := 1.0


func _state(vein: int, fields: int, meditation: int, hall: bool) -> GameState:
	var s := GameState.new()
	s.vein_level = vein
	s.fields_level = fields
	s.meditation_level = meditation
	s.hall_repaired = hall
	return s


func test_each_building_shows_the_model_of_its_level() -> void:
	var s := _state(2, 3, 1, true)
	assert_eq(ValleyPieces.building_model("vein", s), "vein_2")
	assert_eq(ValleyPieces.building_model("fields", s), "fields_3")
	assert_eq(ValleyPieces.building_model("meditation", s), "meditation_1")
	assert_eq(ValleyPieces.building_model("hall", s), "hall_repaired")
	assert_eq(ValleyPieces.building_model("storehouse", s), "storehouse")
	assert_eq(ValleyPieces.building_model("house", s), "house_family")
	assert_eq(ValleyPieces.building_model("nowhere", s), "")


func test_a_new_game_shows_the_damaged_hall_and_the_unbuilt_meditation_place() -> void:
	var s := GameState.new()
	assert_eq(ValleyPieces.building_model("hall", s), "hall_damaged")
	assert_eq(ValleyPieces.building_model("meditation", s), "meditation_0")
	assert_eq(ValleyPieces.building_model("vein", s), "vein_1")
	assert_eq(ValleyPieces.building_model("fields", s), "fields_1")


func test_levels_out_of_range_are_held_to_the_models_there_are() -> void:
	var low := _state(0, -2, -1, false)
	assert_eq(ValleyPieces.building_model("vein", low), "vein_1")
	assert_eq(ValleyPieces.building_model("fields", low), "fields_1")
	assert_eq(ValleyPieces.building_model("meditation", low), "meditation_0")
	var high := _state(9, 4, 7, true)
	assert_eq(ValleyPieces.building_model("vein", high), "vein_3")
	assert_eq(ValleyPieces.building_model("fields", high), "fields_3")
	assert_eq(ValleyPieces.building_model("meditation", high), "meditation_3")


func test_every_building_stands_on_its_site_and_the_bridge_across_the_river() -> void:
	var placed := ValleyPieces.buildings(GameState.new())
	assert_eq(placed.size(), L.sites().size() + 1)
	for s in L.sites():
		var found := false
		for p in placed:
			if p.model == ValleyPieces.building_model(s.name, GameState.new()):
				found = true
				assert_eq(p.at, s.centre, s.name)
				assert_eq(p.rise, s.rise, s.name)
				assert_eq(p.yaw, 0.0, "%s faces the camera" % s.name)
				assert_eq(p.node, "")
		assert_true(found, "no model for %s" % s.name)
	var bridge: ValleyPieces.Placed = placed[placed.size() - 1]
	assert_eq(bridge.model, "bridge")
	assert_eq(bridge.at, L.BRIDGE)
	assert_eq(absf(bridge.yaw), 90.0, "turned to span along z")
	assert_eq(bridge.scale, L.BRIDGE_SCALE)


func test_every_decor_piece_has_its_sizes_and_model() -> void:
	for p in ValleyPieces.decor():
		assert_true(ValleyPieces.SIZES.has(p.node), p.node)
		assert_gt(p.foot, 0.0, p.node)
		assert_true(p.crown >= p.foot, p.node)
		assert_eq(p.model, "trees" if p.node.begins_with("tree_") else "props")


func test_decor_stands_on_the_floor_off_the_water_and_the_paths() -> void:
	for p in ValleyPieces.decor():
		assert_eq(L.outside(p.at), 0.0, "%s at %s off the floor" % [p.node, p.at])
		assert_gt(L.water_dist(p.at), L.RIVER_BANK + p.foot, "%s at %s in the water" % [p.node, p.at])
		assert_gt(L.path_dist(p.at), PATH_HALF + p.foot, "%s at %s on a path" % [p.node, p.at])


func test_no_decor_hangs_over_a_building_or_the_bridge() -> void:
	var sites := L.sites()
	sites.append(L.bridge_site())
	for p in ValleyPieces.decor():
		for s in sites:
			assert_gt(s.distance(p.at), p.crown, "%s at %s over %s" % [p.node, p.at, s.name])


func test_no_decor_stands_on_another() -> void:
	var all := ValleyPieces.decor()
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a: ValleyPieces.Placed = all[i]
			var b: ValleyPieces.Placed = all[j]
			var d := a.at.distance_to(b.at)
			if _in_a_row(a, b):
				continue
			# Crowns may touch; neither crown may reach the other's foot.
			assert_gt(d, maxf(a.crown + b.foot, b.crown + a.foot), "%s at %s and %s at %s" % [a.node, a.at, b.node, b.at])


func test_there_is_every_kind_of_tree_and_piece() -> void:
	var kinds := {}
	for p in ValleyPieces.decor():
		kinds[p.node] = true
	for k in ValleyPieces.SIZES:
		assert_true(kinds.has(k), "no %s in the valley" % k)


## Two lengths of fence joined end to end along their line.
func _in_a_row(a: ValleyPieces.Placed, b: ValleyPieces.Placed) -> bool:
	if a.node != "prop_fence" or b.node != "prop_fence" or a.yaw != b.yaw:
		return false
	var along := Vector2.RIGHT.rotated(-deg_to_rad(a.yaw))
	var d := b.at - a.at
	return absf(absf(d.dot(along)) - ValleyPieces.FENCE_LENGTH) < 0.01 and absf(d.cross(along)) < 0.01


func test_fence_lengths_join_end_to_end_without_gaps_or_overlaps() -> void:
	var fences: Array[ValleyPieces.Placed] = []
	for p in ValleyPieces.decor():
		if p.node == "prop_fence":
			fences.append(p)
	assert_gt(fences.size(), 1)
	for i in fences.size() - 1:
		assert_true(_in_a_row(fences[i], fences[i + 1]), "fence %d and %d are not end to end" % [i, i + 1])
	var a := ValleyPieces.Placed.new("props", "prop_fence", Vector2.ZERO)
	assert_false(_in_a_row(a, ValleyPieces.Placed.new("props", "prop_fence", Vector2(3.0, 0))), "overlapping")
	assert_false(_in_a_row(a, ValleyPieces.Placed.new("props", "prop_fence", Vector2(3.5, 0.5))), "out of line")
	assert_false(_in_a_row(a, ValleyPieces.Placed.new("props", "prop_fence", Vector2(3.5, 0), 90.0)), "turned")
	assert_false(_in_a_row(a, ValleyPieces.Placed.new("props", "prop_shrine", Vector2(3.5, 0))), "not a fence")
