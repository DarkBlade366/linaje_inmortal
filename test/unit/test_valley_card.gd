extends GutTest
## The card over the whole map: the map shows through its veil, its model
## floats above (turning round, or swaying for a person), its words below;
## closing it lets the model go and says so once.

var card: ValleyCard


func before_each() -> void:
	card = ValleyCard.new()
	card.size = Vector2(720, 1100)
	add_child_autofree(card)


func _box(size: Vector3, at := Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = at
	root.add_child(mi)
	return root


func test_it_starts_closed() -> void:
	assert_false(card.visible)
	assert_null(card.model)


func test_it_covers_the_whole_map_and_lets_it_show_through() -> void:
	assert_eq(card.anchor_left, 0.0)
	assert_eq(card.anchor_top, 0.0)
	assert_eq(card.anchor_right, 1.0)
	assert_eq(card.anchor_bottom, 1.0)
	var veil := card.get_node("Veil") as ColorRect
	assert_between(veil.color.a, 0.3, 0.8, "dark, yet the map shows through")
	assert_eq(card.mouse_filter, Control.MOUSE_FILTER_STOP, "touches on it do not reach the map below")
	assert_true(card.stage.transparent_bg, "the model floats over the veil, with no box round it")


func test_opening_shows_the_model_and_closing_lets_it_go_once() -> void:
	watch_signals(card)
	var m := _box(Vector3(4, 3, 4))
	card.open(m)
	assert_true(card.visible)
	assert_same(card.model, m)
	assert_true(card.stage_box.visible)
	assert_true(m.is_inside_tree(), "on the card's stage")
	card.close()
	assert_false(card.visible)
	assert_null(card.model)
	assert_true(m.is_queued_for_deletion(), "the model is let go")
	card.close()
	assert_signal_emit_count(card, "closed", 1, "closing a closed card says nothing")


func test_opening_again_takes_the_place_of_the_model_before() -> void:
	var a := _box(Vector3.ONE)
	var b := _box(Vector3.ONE)
	card.open(a)
	card.open(b)
	assert_same(card.model, b)
	assert_true(a.is_queued_for_deletion())


func test_without_a_model_it_shows_only_its_words() -> void:
	card.open(null)
	assert_true(card.visible)
	assert_false(card.stage_box.visible)


func test_the_close_button_closes_it() -> void:
	card.open(_box(Vector3.ONE))
	card.close_button.pressed.emit()
	assert_false(card.visible)


func test_a_building_turns_round_and_floats() -> void:
	card.open(_box(Vector3(4, 3, 4)))
	var pivot := card.model.get_parent() as Node3D
	card._process(2.0)
	assert_almost_eq(pivot.rotation.y, 2.0 * ValleyCard.TURN_SPEED, 0.0001, "it keeps turning")
	card._process(20.0)
	assert_gt(absf(wrapf(pivot.rotation.y, -PI, PI)), 0.0, "round and round")
	var heights := []
	for i in 8:
		card._process(0.4)
		heights.append(pivot.position.y)
	assert_gt(heights.max() - heights.min(), 0.0, "it rises and sinks")
	assert_lt(heights.max() - heights.min(), 0.2 * Vector3(4, 3, 4).length(), "a little")


func test_a_person_sways_and_faces_the_viewer() -> void:
	card.open(_box(Vector3(0.5, 1.7, 0.3)), true)
	var pivot := card.model.get_parent() as Node3D
	for i in 60:
		card._process(0.5)
		assert_lt(absf(pivot.rotation.y), ValleyCard.SWAY + 0.0001, "never turns their back")


func test_the_model_stands_centred_on_its_foot() -> void:
	# Off its middle and under its floor where it was made.
	var m := _box(Vector3(2, 2, 2), Vector3(5, -3, 1))
	card.open(m)
	var box := ValleyCard.bounds(card.model.get_parent() as Node3D)
	assert_almost_eq(box.position.y, 0.0, 0.001, "its foot on the stage's floor")
	assert_almost_eq(box.get_center().x, 0.0, 0.001, "its middle on the turning axis")
	assert_almost_eq(box.get_center().z, 0.0, 0.001)


func test_the_bounds_take_every_mesh_where_it_stands() -> void:
	var root := _box(Vector3(2, 2, 2))
	var other := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(1, 1, 1)
	other.mesh = m
	other.position = Vector3(10, 0, 0)
	root.add_child(other)
	var box := ValleyCard.bounds(root)
	assert_almost_eq(box.position.x, -1.0, 0.001)
	assert_almost_eq(box.end.x, 10.5, 0.001)
	root.free()


## Where a point shows on the stage's view from a camera at `at` looking at
## `aim`, in shares of the half-view each way (1 is the edge).
func _on_view(q: Vector3, at: Vector3, aim: Vector3, aspect: float) -> Vector2:
	var forward := (aim - at).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var v := q - at
	var z := v.dot(forward)
	var t := tan(deg_to_rad(ValleyCard.FOV) * 0.5)
	return Vector2(v.dot(right) / (z * t * aspect), v.dot(up) / (z * t))


func test_the_camera_shows_the_whole_model_from_a_little_above() -> void:
	var boxes := [AABB(Vector3(-5, 0, -5), Vector3(10, 6, 10)), AABB(Vector3(-12, 0, -3), Vector3(24, 3, 6)),
		AABB(Vector3(-0.3, 0, -0.2), Vector3(0.6, 1.7, 0.4))]
	for box: AABB in boxes:
		for sway: bool in [false, true]:
			for aspect: float in [0.6, 1.0, 1.6]:
				var pts := ValleyCard.outline(box, sway)
				var at := ValleyCard.camera_place(box, aspect, pts)
				var down := rad_to_deg(asin(-(box.get_center() - at).normalized().y))
				assert_almost_eq(down, ValleyCard.PITCH, 0.01, "looks down a little")
				var most := 0.0
				for q in pts:
					var on := _on_view(q, at, box.get_center(), aspect)
					most = maxf(most, maxf(absf(on.x), absf(on.y)))
				var what := "%s sway %s aspect %.1f" % [box.size, sway, aspect]
				assert_lt(most, ValleyCard.FILL + 0.001, what + ": all of it shows")
				assert_gt(most, ValleyCard.FILL - 0.01, what + ": and it fills the view")


func test_a_turning_building_shows_whole_whichever_way_it_faces() -> void:
	var box := AABB(Vector3(-12, 0, -3), Vector3(24, 3, 6))
	var at := ValleyCard.camera_place(box, 1.6, ValleyCard.outline(box, false))
	for turn in 12:
		for i in 8:
			var q := box.get_endpoint(i)
			var flat := Vector2(q.x, q.z).rotated(TAU * turn / 12.0)
			var on := _on_view(Vector3(flat.x, q.y, flat.y), at, box.get_center(), 1.6)
			assert_lt(maxf(absf(on.x), absf(on.y)), 1.0, "turned %d/12, corner %d inside the view" % [turn, i])


func test_the_camera_draws_every_part_of_the_model_as_it_turns_and_floats() -> void:
	for size: Vector3 in [Vector3(10, 6, 10), Vector3(24, 3, 6), Vector3(0.6, 1.7, 0.4), Vector3(80, 30, 60)]:
		card.open(_box(size))
		card._frame()
		var camera := card._camera
		var middle := Vector3(0, size.y * 0.5, 0)
		var reach := size.length() * 0.5 * (1.0 + ValleyCard.BOB)
		var away := camera.global_position.distance_to(middle)
		assert_lt(camera.near, away - reach, "%s: nothing nearer than the near plane" % size)
		assert_gt(camera.far, away + reach, "%s: nothing past the far plane" % size)
		assert_lt(camera.far / camera.near, 2000.0, "%s: planes close round it, for a phone's coarse depth" % size)
