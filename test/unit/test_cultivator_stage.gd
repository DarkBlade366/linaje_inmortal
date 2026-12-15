extends GutTest
## The middle of the cultivation screen: the player seated in 3D, turned by a
## drag; the stage bar and the impulse ring.

var stage: CultivatorStage


func before_each() -> void:
	stage = CultivatorStage.new()
	stage.size = Vector2(600, 700)
	add_child_autofree(stage)


func _drag(pixels: float) -> void:
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(pixels, 0)
	stage._gui_input(drag)


func test_a_drag_turns_the_figure_and_it_stays_there() -> void:
	_drag(100)
	assert_almost_eq(stage.turn, 100 * CultivatorStage.TURN_PER_PIXEL, 0.0001)
	_drag(-30)
	assert_almost_eq(stage.turn, 70 * CultivatorStage.TURN_PER_PIXEL, 0.0001)


func test_a_drag_without_the_button_down_turns_nothing() -> void:
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(200, 0)
	stage._gui_input(move)
	assert_eq(stage.turn, 0.0)


func test_a_finger_drag_turns_it_too() -> void:
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(50, 0)
	stage._gui_input(drag)
	assert_almost_eq(stage.turn, 50 * CultivatorStage.TURN_PER_PIXEL, 0.0001)


func test_facing_front_goes_to_the_nearest_whole_turn() -> void:
	stage.turn = TAU * 2.0 + 0.4
	stage.face_front()
	await wait_seconds(CultivatorStage.FACE_SECONDS + 0.2)
	assert_almost_eq(stage.turn, TAU * 2.0, 0.001, "never spins back the long way")


func test_a_double_click_faces_it_front() -> void:
	stage.turn = 1.0
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	stage._gui_input(click)
	await wait_seconds(CultivatorStage.FACE_SECONDS + 0.2)
	assert_almost_eq(stage.turn, 0.0, 0.001)


# A body as the dresser gives it: its motions under a player named Motion.
func _body() -> Node3D:
	var body := Node3D.new()
	var ap := AnimationPlayer.new()
	ap.name = CharacterDresser.PLAYER
	var lib := AnimationLibrary.new()
	lib.add_animation(&"meditate", Animation.new())
	ap.add_animation_library(&"", lib)
	body.add_child(ap)
	return body


func test_the_figure_sits_in_meditation() -> void:
	var body := _body()
	stage.show_figure(body)
	var ap := body.get_node(CharacterDresser.PLAYER) as AnimationPlayer
	assert_eq(ap.current_animation, "meditate")


func test_a_new_figure_takes_the_place_of_the_old_one() -> void:
	var first := _body()
	stage.show_figure(first)
	assert_eq(stage.figure, first)
	var second := _body()
	stage.show_figure(second)
	assert_eq(stage.figure, second)
	assert_true(first.is_queued_for_deletion())
	stage.show_figure(null)
	assert_null(stage.figure)
	assert_true(second.is_queued_for_deletion())


func test_the_qi_flows_faster_when_warm() -> void:
	stage.warmth = 0.0
	var cold := stage.motes().speed_scale
	stage.warmth = 1.0
	assert_gt(stage.motes().speed_scale, cold)
	stage.warmth = 5.0
	assert_eq(stage.warmth, 1.0, "never past full")
	stage.warmth = -1.0
	assert_eq(stage.warmth, 0.0)


func test_the_stage_bar_stays_between_empty_and_full() -> void:
	var bar := StageBar.new()
	autofree(bar)
	bar.value = 1.7
	assert_eq(bar.value, 1.0)
	bar.value = -0.2
	assert_eq(bar.value, 0.0)
	bar.value = 0.42
	assert_eq(bar.value, 0.42)


func test_the_impulse_ring_stays_between_empty_and_full() -> void:
	var ring := ImpulseRing.new()
	autofree(ring)
	ring.value = 3.0
	assert_eq(ring.value, 1.0)
	ring.value = -1.0
	assert_eq(ring.value, 0.0)
	ring.words = "22"
	assert_eq(ring.words, "22")


func test_every_screen_shares_one_dresser_for_a_pack() -> void:
	var a := CharacterDresser.shared("/no/such/pack_a")
	assert_same(CharacterDresser.shared("/no/such/pack_a"), a)
	assert_not_same(CharacterDresser.shared("/no/such/pack_b"), a)
