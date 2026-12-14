extends GutTest
## The sea of clouds round the valley: it hides all that is past the floor,
## the river's two ends too, and never a building.

const L := preload("res://src/world/valley_layout.gd")


func test_no_building_is_under_the_clouds() -> void:
	for s in L.sites():
		var r := s.rect()
		for c in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
			assert_eq(ValleyClouds.cover(c), 0.0, "%s at %s" % [s.name, c])


func test_the_bridge_and_the_lake_are_clear() -> void:
	assert_eq(ValleyClouds.cover(L.BRIDGE), 0.0)
	assert_eq(ValleyClouds.cover(L.LAKE), 0.0)


func test_both_ends_of_the_river_are_hidden() -> void:
	var r := L.river()
	assert_eq(ValleyClouds.cover(r[0]), 1.0, "where it comes from")
	assert_eq(ValleyClouds.cover(r[-1]), 1.0, "where it goes")


func test_the_cover_grows_steadily_outwards() -> void:
	for k in 24:
		var dir := Vector2(cos(TAU * k / 24), sin(TAU * k / 24))
		var last := -1.0
		for i in 40:
			var c := ValleyClouds.cover(L.FLOOR_CENTRE + dir * L.FLOOR_RADII * (0.8 + i * 0.01))
			assert_true(c >= last, "it never thins going out")
			last = c
		assert_eq(last, 1.0, "whole by then")


func test_the_layers_stack_upwards_and_reach_less_far_in() -> void:
	for k in ValleyClouds.LAYERS.size() - 1:
		assert_lt(ValleyClouds.LAYERS[k][0], ValleyClouds.LAYERS[k + 1][0])
		assert_lt(ValleyClouds.LAYERS[k][1], ValleyClouds.LAYERS[k + 1][1])


func test_the_world_has_them() -> void:
	var w := ValleyWorld.new()
	add_child_autofree(w)
	var g := ValleyTerrain.new(L.BRIDGE - Vector2(4, 4), L.BRIDGE + Vector2(4, 4), 2.0)
	w.build(GameState.new(), func(_m: String) -> Node3D: return null, "", g)
	var clouds := w.get_node("Clouds")
	assert_eq(clouds.get_child_count(), ValleyClouds.LAYERS.size())
