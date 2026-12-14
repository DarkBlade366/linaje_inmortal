extends GutTest
## The camera over the valley: how far, how steep, where it may go, and the
## input that moves it.

var cam: ValleyCamera


func before_each() -> void:
	cam = ValleyCamera.new()
	add_child_autofree(cam)


func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.position = at
	t.pressed = pressed
	return t


func _drag(index: int, at: Vector2, by: Vector2) -> InputEventScreenDrag:
	var d := InputEventScreenDrag.new()
	d.index = index
	d.position = at
	d.relative = by
	return d


func _button(button: MouseButton, at: Vector2, pressed: bool) -> InputEventMouseButton:
	var b := InputEventMouseButton.new()
	b.button_index = button
	b.position = at
	b.pressed = pressed
	return b


func test_far_it_looks_down_steeply_and_close_it_leans() -> void:
	cam.zoom = 0.0
	cam.place()
	assert_almost_eq(cam.pitch(), 50.0, 0.001)
	assert_almost_eq(-rad_to_deg(cam.rotation.x), 50.0, 0.1, "the camera itself looks down 50 degrees")
	cam.zoom = 1.0
	cam.place()
	assert_almost_eq(-rad_to_deg(cam.rotation.x), 35.0, 0.1)
	assert_lt(cam.distance(), ValleyCamera.FAR)


func test_it_looks_at_the_focus_from_the_front() -> void:
	cam.focus = Vector2(10, -20)
	cam.zoom = 0.5
	cam.place()
	assert_almost_eq(cam.position.x, 10.0, 0.001, "straight in front, not from a side")
	assert_gt(cam.position.z, -20.0, "from the viewer's side")
	assert_almost_eq(cam.position.distance_to(Vector3(10, 0, -20)), cam.distance(), 0.01)
	var hit: Variant = cam.ground_point(cam.get_viewport().get_visible_rect().size / 2.0)
	assert_not_null(hit)
	assert_almost_eq((hit as Vector2).distance_to(Vector2(10, -20)), 0.0, 0.5, "the screen's middle is the focus")


func test_zoom_stays_between_its_ends() -> void:
	cam.zoom_by(5.0)
	assert_eq(cam.zoom, 1.0)
	cam.zoom_by(-7.0)
	assert_eq(cam.zoom, 0.0)


func test_it_never_leaves_the_valley() -> void:
	cam.pan(Vector2(500, 500))
	assert_eq(cam.focus, ValleyCamera.BOUNDS.end)
	cam.pan(Vector2(-900, -900))
	assert_eq(cam.focus, ValleyCamera.BOUNDS.position)
	# Every corner of the bounds lies on the valley's floor, so it never
	# looks at the inside of a mountain.
	var b := ValleyCamera.BOUNDS
	for c in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y)]:
		assert_lt(ValleyLayout.outside(c), 1.0, "corner %s" % c)


func test_a_drag_moves_the_ground_with_the_finger() -> void:
	cam.focus = Vector2.ZERO
	cam.place()
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_drag(0, Vector2(400, 600), Vector2(100, 0)))
	assert_lt(cam.focus.x, 0.0, "dragged right, the view moves left")
	assert_almost_eq(cam.focus.y, 0.0, 0.001)


func test_a_short_wiggle_is_still_a_tap() -> void:
	watch_signals(cam)
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_drag(0, Vector2(304, 603), Vector2(4, 3)))
	assert_eq(cam.focus, Vector2(0, -6), "a wiggle does not move the view")
	cam.handle(_touch(0, Vector2(304, 603), false))
	assert_signal_emitted_with_parameters(cam, "tapped", [Vector2(304, 603)])


func test_a_drag_is_not_a_tap() -> void:
	watch_signals(cam)
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_drag(0, Vector2(360, 600), Vector2(60, 0)))
	cam.handle(_touch(0, Vector2(360, 600), false))
	assert_signal_not_emitted(cam, "tapped")


func test_two_fingers_apart_zoom_in_and_together_zoom_out() -> void:
	watch_signals(cam)
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_touch(1, Vector2(400, 600), true))
	cam.handle(_drag(1, Vector2(600, 600), Vector2(200, 0)))
	assert_gt(cam.zoom, 0.0)
	var was := cam.zoom
	cam.handle(_drag(1, Vector2(350, 600), Vector2(-250, 0)))
	assert_lt(cam.zoom, was)
	cam.handle(_touch(1, Vector2(350, 600), false))
	cam.handle(_touch(0, Vector2(300, 600), false))
	assert_signal_not_emitted(cam, "tapped", "a pinch is not a tap")


func test_the_wheel_zooms_and_the_mouse_drags_and_clicks() -> void:
	watch_signals(cam)
	cam.handle(_button(MOUSE_BUTTON_WHEEL_UP, Vector2.ZERO, true))
	assert_almost_eq(cam.zoom, ValleyCamera.WHEEL_STEP, 0.0001)
	cam.handle(_button(MOUSE_BUTTON_WHEEL_DOWN, Vector2.ZERO, true))
	assert_almost_eq(cam.zoom, 0.0, 0.0001)
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(100, 100), true))
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(100, 100), false))
	assert_signal_emit_count(cam, "tapped", 1)
	var m := InputEventMouseMotion.new()
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(100, 100), true))
	m.position = Vector2(100, 200)
	m.relative = Vector2(0, 100)
	cam.handle(m)
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(100, 200), false))
	assert_lt(cam.focus.y, -6.0, "dragged down, the view moves back")
	assert_signal_emit_count(cam, "tapped", 1, "a mouse drag is not a click")


func test_mouse_motion_without_a_button_does_nothing() -> void:
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(50, 50)
	assert_false(cam.handle(m))
	assert_eq(cam.focus, Vector2(0, -6))


func test_close_in_a_drag_moves_less_ground() -> void:
	cam.zoom = 0.0
	var far := cam.metres_per_pixel()
	cam.zoom = 1.0
	assert_lt(cam.metres_per_pixel(), far)
