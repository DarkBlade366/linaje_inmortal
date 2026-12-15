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


func test_turned_it_looks_at_the_focus_from_the_side() -> void:
	cam.focus = Vector2(4, -10)
	cam.zoom = 0.5
	cam.yaw = PI / 2.0
	cam.place()
	assert_almost_eq(cam.position.z, -10.0, 0.001, "turned a quarter, it stands at the focus's side")
	assert_gt(cam.position.x, 4.0, "on the +x side")
	assert_almost_eq(cam.position.distance_to(Vector3(4, 0, -10)), cam.distance(), 0.01, "as far as ever")
	assert_almost_eq(-rad_to_deg(cam.rotation.x), cam.pitch(), 0.1, "as steep as ever")
	var hit: Variant = cam.ground_point(cam.get_viewport().get_visible_rect().size / 2.0)
	assert_not_null(hit)
	assert_almost_eq((hit as Vector2).distance_to(Vector2(4, -10)), 0.0, 0.5, "the screen's middle is still the focus")


func test_turned_a_drag_still_moves_the_ground_with_the_finger() -> void:
	for turned: float in [0.0, PI / 2.0, PI, -2.3]:
		cam.yaw = turned
		cam.focus = Vector2(0, -6)
		cam.zoom = 0.5
		cam.place()
		var middle := cam.get_viewport().get_visible_rect().size / 2.0
		var under: Vector2 = cam.ground_point(middle + Vector2(40, 0))
		cam.drag(Vector2(-40, 0))
		var now: Vector2 = cam.ground_point(middle)
		assert_almost_eq(now.distance_to(under), 0.0, 0.6,
			"turned %.1f: dragging the point right of the middle to it brings it there" % turned)


func test_turning_keeps_its_angle_between_minus_and_plus_half_a_turn() -> void:
	cam.yaw = 0.0
	for i in 9:
		cam.turn_by(1.0)
		assert_between(cam.yaw, -PI, PI)
	assert_almost_eq(cam.yaw, wrapf(9.0, -PI, PI), 0.0001)


func test_the_right_mouse_button_turns_and_is_never_a_click() -> void:
	watch_signals(cam)
	var focus := cam.focus
	cam.handle(_button(MOUSE_BUTTON_RIGHT, Vector2(100, 100), true))
	var m := InputEventMouseMotion.new()
	m.position = Vector2(200, 100)
	m.relative = Vector2(100, 0)
	assert_true(cam.handle(m))
	cam.handle(_button(MOUSE_BUTTON_RIGHT, Vector2(200, 100), false))
	assert_almost_eq(cam.yaw, 100 * ValleyCamera.MOUSE_TURN, 0.0001, "dragged right, it turns")
	assert_eq(cam.focus, focus, "turning does not move what it looks at")
	assert_signal_not_emitted(cam, "tapped")
	m.relative = Vector2(80, 0)
	assert_false(cam.handle(m), "let go, moving the mouse no longer turns")


func test_two_fingers_twisting_turn_the_valley() -> void:
	watch_signals(cam)
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_touch(1, Vector2(400, 600), true))
	# The second finger goes round the first a quarter turn, as far apart.
	cam.handle(_drag(1, Vector2(300, 700), Vector2(-100, 100)))
	assert_almost_eq(absf(cam.yaw), PI / 2.0, 0.001, "a quarter twist turns a quarter")
	assert_almost_eq(cam.zoom, 0.0, 0.001, "as far apart: no zoom")
	cam.handle(_touch(1, Vector2(300, 700), false))
	cam.handle(_touch(0, Vector2(300, 600), false))
	assert_signal_not_emitted(cam, "tapped", "a twist is not a tap")


func test_two_fingers_apart_in_a_line_do_not_turn() -> void:
	cam.handle(_touch(0, Vector2(300, 600), true))
	cam.handle(_touch(1, Vector2(400, 600), true))
	cam.handle(_drag(1, Vector2(600, 600), Vector2(200, 0)))
	assert_almost_eq(cam.yaw, 0.0, 0.0001)


# --- the player moved it (the guide spark waits for it) ---------------------------

func _count_moves() -> Array[int]:
	var moves: Array[int] = [0]
	cam.moved.connect(func() -> void: moves[0] += 1)
	return moves


func test_a_drag_says_it_moved_once_when_the_finger_lifts() -> void:
	var moves := _count_moves()
	cam.handle(_touch(0, Vector2(300, 300), true))
	cam.handle(_drag(0, Vector2(340, 300), Vector2(40, 0)))
	cam.handle(_drag(0, Vector2(380, 300), Vector2(40, 0)))
	assert_eq(moves[0], 0, "not while the finger is down")
	cam.handle(_touch(0, Vector2(380, 300), false))
	assert_eq(moves[0], 1)


func test_a_tap_or_a_wiggle_did_not_move_it() -> void:
	var moves := _count_moves()
	cam.handle(_touch(0, Vector2(300, 300), true))
	cam.handle(_touch(0, Vector2(300, 300), false))
	cam.handle(_touch(0, Vector2(300, 300), true))
	cam.handle(_drag(0, Vector2(305, 300), Vector2(5, 0)))
	cam.handle(_touch(0, Vector2(305, 300), false))
	assert_eq(moves[0], 0)


func test_a_pinch_or_a_twist_says_it_moved_when_both_fingers_lift() -> void:
	var moves := _count_moves()
	cam.handle(_touch(0, Vector2(300, 400), true))
	cam.handle(_touch(1, Vector2(400, 400), true))
	cam.handle(_drag(1, Vector2(500, 450), Vector2(100, 50)))
	cam.handle(_touch(1, Vector2(500, 450), false))
	assert_eq(moves[0], 0, "one finger still down")
	cam.handle(_touch(0, Vector2(300, 400), false))
	assert_eq(moves[0], 1)


func test_the_mouse_says_it_moved_by_wheel_drag_and_turn() -> void:
	var moves := _count_moves()
	cam.handle(_button(MOUSE_BUTTON_WHEEL_UP, Vector2(300, 300), true))
	assert_eq(moves[0], 1, "a wheel step at once")
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(300, 300), true))
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = Vector2(360, 300)
	motion.relative = Vector2(60, 0)
	cam.handle(motion)
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(360, 300), false))
	assert_eq(moves[0], 2, "a drag, once lifted")
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(360, 300), true))
	cam.handle(_button(MOUSE_BUTTON_LEFT, Vector2(360, 300), false))
	assert_eq(moves[0], 2, "a click is no move")
	cam.handle(_button(MOUSE_BUTTON_RIGHT, Vector2(300, 300), true))
	var turn := InputEventMouseMotion.new()
	turn.button_mask = MOUSE_BUTTON_MASK_RIGHT
	turn.relative = Vector2(50, 0)
	cam.handle(turn)
	cam.handle(_button(MOUSE_BUTTON_RIGHT, Vector2(300, 300), false))
	assert_eq(moves[0], 3, "a turn, once let go")


func test_a_glide_is_not_the_players_move() -> void:
	var moves := _count_moves()
	cam.glide_to(Vector2(10, 10))
	for frame in 60:
		cam._process(0.05)
	assert_false(cam.is_gliding())
	assert_eq(moves[0], 0)
