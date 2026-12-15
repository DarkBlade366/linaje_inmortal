extends GutTest
## Step 8 (no screen): the qi pulse going around the circuit.
## First circuit: 6 points, one every 1.2 seconds.

const STEP := 1.2

var rules: GameRules
var state: GameState
var session: Session
var runner: CircuitRunner


func before_each() -> void:
	var table := RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	state = GameState.new()
	session = Session.new(state, table, rules, FixedClock.new())
	runner = CircuitRunner.new(session, rules)


# --- starting and stopping --------------------------------------------------

func test_the_pulse_does_not_run_until_started() -> void:
	assert_false(runner.is_running())
	assert_null(runner.tap(0))
	assert_eq(runner.update(5.0).size(), 0)
	assert_eq(state.circulation.impulse, 0.0)


func test_starting_heads_for_the_first_point() -> void:
	assert_true(runner.start())
	assert_true(runner.is_running())
	assert_eq(runner.next_point(), 0)
	assert_eq(runner.progress_to_next_point(), 0.0)


func test_it_cannot_start_in_a_realm_without_content() -> void:
	session = Session.new(state, TestTables.with_empty_second_realm(), rules, FixedClock.new())
	runner = CircuitRunner.new(session, rules)
	state.character.realm_order = 2
	assert_false(runner.start())
	assert_false(runner.is_running())


func test_the_pulse_travels_steadily_towards_the_point() -> void:
	runner.start()
	runner.update(0.6)
	assert_almost_eq(runner.progress_to_next_point(), 0.5, 0.0001)
	runner.update(0.6)
	assert_almost_eq(runner.progress_to_next_point(), 1.0, 0.0001)


# --- touching ---------------------------------------------------------------

func test_a_touch_when_the_pulse_arrives_is_perfect() -> void:
	runner.start()
	runner.update(STEP)
	var beat := runner.tap(0)
	assert_eq(beat.point_index, 0)
	assert_eq(beat.touch.judgment, TouchResult.Judgment.PERFECT)
	assert_eq(runner.next_point(), 1)


func test_a_touch_a_little_late_or_early_is_good() -> void:
	runner.start()
	runner.update(STEP + 0.2)
	assert_eq(runner.tap(0).touch.judgment, TouchResult.Judgment.GOOD)
	runner.update(STEP - 0.2 - 0.25)
	assert_eq(runner.tap(1).touch.judgment, TouchResult.Judgment.GOOD, "0.25 s before the pulse arrives")


func test_a_touch_far_too_early_is_a_miss() -> void:
	runner.start()
	runner.update(0.3)
	assert_eq(runner.tap(0).touch.judgment, TouchResult.Judgment.MISS)


func test_touching_the_wrong_point_is_a_miss_for_the_right_one() -> void:
	runner.start()
	runner.update(STEP)
	var beat := runner.tap(3)
	assert_eq(beat.point_index, 0)
	assert_eq(beat.touch.judgment, TouchResult.Judgment.MISS)
	assert_eq(runner.next_point(), 1)


func test_each_point_is_judged_only_once() -> void:
	runner.start()
	runner.update(STEP)
	runner.tap(0)
	var second := runner.tap(0)
	assert_eq(second.point_index, 1, "the second touch already belongs to the next point")
	assert_eq(second.touch.judgment, TouchResult.Judgment.MISS)


func test_a_whole_lap_in_time_is_a_good_lap() -> void:
	runner.start()
	var last: BeatResult
	for point in range(6):
		runner.update(STEP)
		last = runner.tap(point)
	assert_true(last.touch.lap_finished)
	assert_true(last.touch.lap_was_good)
	assert_almost_eq(state.character.flame, 1.02, 0.000001)
	assert_eq(runner.next_point(), 0, "the pulse goes around again")
	assert_eq(state.circulation.impulse, 24.0)


func test_the_second_lap_keeps_the_same_pace() -> void:
	runner.start()
	for point in range(6):
		runner.update(STEP)
		runner.tap(point)
	runner.update(STEP)
	assert_eq(runner.tap(0).touch.judgment, TouchResult.Judgment.PERFECT)


# --- letting points go ------------------------------------------------------

func test_a_point_left_untouched_is_judged_once_it_is_too_late_and_costs_nothing() -> void:
	runner.start()
	state.circulation.impulse = 50.0
	assert_eq(runner.update(STEP + 0.3).size(), 0, "it can still be touched")
	var missed := runner.update(0.01)
	assert_eq(missed.size(), 1)
	assert_eq(missed[0].point_index, 0)
	assert_eq(missed[0].touch.judgment, TouchResult.Judgment.UNTOUCHED)
	assert_eq(state.circulation.impulse, 50.0, "leaving a point untouched is not a mistake")
	assert_eq(runner.next_point(), 1)


func test_the_pulse_stops_after_two_untouched_points_without_losing_impulse() -> void:
	runner.start()
	state.circulation.impulse = 80.0
	var missed := runner.update(STEP * 20.0)
	assert_eq(missed.size(), 2, "two points, not twenty")
	assert_false(runner.is_running())
	assert_null(runner.tap(0))
	assert_eq(state.circulation.impulse, 80.0, "stopping costs nothing; only time empties the bar")


func test_one_untouched_point_does_not_stop_the_pulse() -> void:
	runner.start()
	runner.update(STEP + 0.31)
	assert_true(runner.is_running())


func test_a_touch_keeps_the_pulse_alive() -> void:
	runner.start()
	runner.update(STEP + 0.31)
	runner.update(STEP - 0.31)
	assert_not_null(runner.tap(1))
	runner.update(STEP + 0.31)
	assert_true(runner.is_running(), "the count of untouched points started again")
	runner.update(STEP)
	assert_false(runner.is_running(), "two in a row after the touch")


func test_a_wrong_touch_still_costs_impulse() -> void:
	runner.start()
	state.circulation.impulse = 50.0
	runner.update(STEP)
	var beat := runner.tap(3)
	assert_eq(beat.touch.judgment, TouchResult.Judgment.MISS)
	assert_eq(state.circulation.impulse, 46.0)


func test_stopping_drops_the_lap_in_progress() -> void:
	runner.start()
	for point in range(5):
		runner.update(STEP)
		runner.tap(point)
	runner.stop()
	assert_false(runner.is_running())
	runner.start()
	for point in range(5):
		runner.update(STEP)
		assert_false(runner.tap(point).touch.lap_finished)
	assert_eq(state.circulation.good_laps_today, 0)


# --- the circuit changes ----------------------------------------------------

func test_a_longer_circuit_is_followed_once_the_stage_calls_for_it() -> void:
	state.character.stage = 4
	runner.start()
	var last: BeatResult
	for point in range(8):
		runner.update(1.1)
		last = runner.tap(point)
	assert_eq(last.point_index, 7)
	assert_true(last.touch.lap_finished)
	assert_eq(last.touch.judgment, TouchResult.Judgment.PERFECT)


func test_the_pulse_stops_if_guided_cultivation_stops_being_available() -> void:
	session = Session.new(state, TestTables.with_empty_second_realm(), rules, FixedClock.new())
	runner = CircuitRunner.new(session, rules)
	runner.start()
	runner.update(STEP)
	state.character.realm_order = 2
	runner.tap(0)
	assert_false(runner.is_running())
