extends GutTest
## The valley put together: ground, water, every building at its level on
## its pad, the bridge turned and grown without its booth ground, the trees
## and small pieces on the ground; what the loader lacks is reported, not
## made up.

const L := preload("res://src/world/valley_layout.gd")

var loads: Array[String] = []


## Stand-in models: an empty node with the named children a real one has.
func _fake(model: String) -> Node3D:
	loads.append(model)
	var root := Node3D.new()
	root.name = model
	var kids: Array = []
	if model == "trees" or model == "props":
		for k in ValleyPieces.SIZES:
			if (model == "trees") == String(k).begins_with("tree_"):
				kids.append(k)
	elif model == "bridge":
		kids = ["bridge_body", "bridge_ring", "site_stream", "site_banks"]
	else:
		kids = [model + "_walls"]
	for k in kids:
		var c := Node3D.new()
		c.name = k
		c.position = Vector3(5, 0, 5)  # where the booth had it; must not carry over
		root.add_child(c)
	return root


func _small() -> ValleyTerrain:
	return ValleyTerrain.new(L.BRIDGE - Vector2(10, 10), L.BRIDGE + Vector2(10, 10), 1.0)


func _world(state: GameState, loader: Callable) -> ValleyWorld:
	var w := ValleyWorld.new()
	add_child_autofree(w)
	w.build(state, loader, "", _small())
	return w


func before_each() -> void:
	loads.clear()


func test_it_has_ground_water_buildings_and_decor() -> void:
	var w := _world(GameState.new(), _fake)
	for n in ["Ground", "Water", "Buildings", "Decor"]:
		assert_not_null(w.get_node_or_null(n), n)
	assert_gt(w.get_node("Water").mesh.get_surface_count(), 0, "the bridge's patch has water")
	assert_eq(w.missing, [] as Array[String])


func test_each_building_is_the_model_of_its_level_on_its_pad() -> void:
	var s := GameState.new()
	s.vein_level = 3
	s.meditation_level = 2
	s.hall_repaired = true
	var w := _world(s, _fake)
	var b := w.get_node("Buildings")
	for site in L.sites():
		var model := ValleyPieces.building_model(site.name, s)
		var piece := b.get_node_or_null(model) as Node3D
		assert_not_null(piece, model)
		if piece == null:
			continue
		assert_eq(piece.position, Vector3(site.centre.x, site.rise, site.centre.y), model)
		assert_almost_eq(piece.rotation.y, 0.0, 0.0001, model)
	assert_not_null(b.get_node_or_null("vein_3"))
	assert_not_null(b.get_node_or_null("meditation_2"))
	assert_not_null(b.get_node_or_null("hall_repaired"))
	assert_null(b.get_node_or_null("hall_damaged"))


func test_the_bridge_spans_the_river_grown_and_without_its_booth_ground() -> void:
	var w := _world(GameState.new(), _fake)
	var bridge := w.get_node("Buildings/bridge") as Node3D
	assert_eq(bridge.position, Vector3(L.BRIDGE.x, 0.0, L.BRIDGE.y))
	assert_almost_eq(bridge.scale.x, L.BRIDGE_SCALE, 0.0001)
	# The model's length (its x) now runs along z, across the river.
	var along := bridge.basis * Vector3.RIGHT
	assert_almost_eq(absf(along.normalized().z), 1.0, 0.0001)
	assert_not_null(bridge.get_node_or_null("bridge_body"))
	assert_null(bridge.get_node_or_null("site_stream"))
	assert_null(bridge.get_node_or_null("site_banks"))


func test_decor_stands_on_the_ground_where_the_plan_puts_it() -> void:
	var w := _world(GameState.new(), _fake)
	var decor := w.get_node("Decor").get_children()
	assert_eq(decor.size(), ValleyPieces.decor().size())
	var i := 0
	for p in ValleyPieces.decor():
		var n := decor[i] as Node3D
		i += 1
		assert_true(String(n.name).begins_with(p.node), "%s is %s" % [n.name, p.node])
		assert_almost_eq(n.position.x, p.at.x, 0.0001)
		assert_almost_eq(n.position.z, p.at.y, 0.0001)
		assert_almost_eq(n.position.y, w.terrain.height(p.at), 0.0001, "%s not on the ground" % p.node)
		assert_almost_eq(rad_to_deg(n.rotation.y), wrapf(p.yaw, -180.0, 180.0), 0.01, p.node)


func test_each_model_is_loaded_once_and_let_go_after() -> void:
	_world(GameState.new(), _fake)
	for m in loads:
		assert_eq(loads.count(m), 1, "%s loaded more than once" % m)
	assert_true(loads.has("trees"))
	assert_true(loads.has("props"))



func test_the_buildings_go_up_again_alone_at_a_new_level() -> void:
	var state := GameState.new()
	var w := _world(state, _fake)
	var ground := w.get_node("Ground")
	var decor := w.get_node("Decor")
	state.vein_level = 3
	loads.clear()
	w.rebuild_buildings(state)
	assert_same(w.get_node("Ground"), ground)
	assert_same(w.get_node("Decor"), decor)
	assert_not_null(w.get_node("Buildings").get_node_or_null("vein_3"))
	assert_null(w.get_node("Buildings").get_node_or_null("vein_1"))
	assert_eq(loads, ["vein_3"], "only the new level's model is read; the others were kept")


func test_a_missing_model_or_node_is_reported_and_skipped() -> void:
	var lacking := func(model: String) -> Node3D:
		if model == "storehouse":
			return null
		var root := _fake(model)
		if model == "props":
			root.get_node("prop_shrine").free()
		return root
	var w := _world(GameState.new(), lacking)
	assert_true(w.missing.has("storehouse"))
	assert_true(w.missing.has("props/prop_shrine"))
	assert_null(w.get_node("Buildings").get_node_or_null("storehouse"))
	# Everything else is still there.
	assert_not_null(w.get_node("Buildings").get_node_or_null("house_family"))
	assert_gt(w.get_node("Decor").get_child_count(), 0)


func test_the_glb_loader_gives_null_for_a_file_that_is_not_there() -> void:
	var load := ValleyWorld.glb_loader("user://nowhere")
	assert_null(load.call("hall_repaired"))


func test_a_building_is_copied_as_it_stands_for_its_card() -> void:
	var s := GameState.new()
	s.vein_level = 2
	var w := _world(s, _fake)
	var copy := w.building_copy("vein", s)
	assert_not_null(copy)
	if copy == null:
		return
	assert_eq(String(copy.name), "vein_2", "the model of the level it has reached")
	assert_eq(copy.transform, Transform3D.IDENTITY, "at no place and no turn, to float alone")
	assert_null(copy.get_parent(), "a copy, not the one standing in the valley")
	assert_not_null(copy.get_node_or_null("vein_2_walls"), "with all its parts")
	assert_not_null(w.get_node("Buildings").get_node_or_null("vein_2"), "the valley keeps its own")
	copy.free()


func test_no_copy_of_a_site_that_is_not_a_building_or_not_up() -> void:
	var s := GameState.new()
	var w := _world(s, _fake)
	assert_null(w.building_copy("nowhere", s))
	var bare := ValleyWorld.new()
	add_child_autofree(bare)
	assert_null(bare.building_copy("vein", s), "nothing built yet")
