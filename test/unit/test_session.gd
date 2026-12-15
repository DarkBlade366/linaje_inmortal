extends GutTest
## Step 7: guided cultivation — touches, impulse, daily flame and foundation.

const HOUR := 3600.0
const PERFECT := 0.0
const GOOD := 0.2
const LATE := 0.5

var table: RealmTable
var rules: GameRules
var clock: FixedClock
var state: GameState
var session: Session


func before_each() -> void:
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	clock = FixedClock.new()
	state = GameState.new()
	session = Session.new(state, table, rules, clock)


# --- judging a touch --------------------------------------------------------

func test_a_touch_is_judged_by_its_distance_to_the_exact_moment() -> void:
	var expected := {
		0.0: TouchResult.Judgment.PERFECT,
		0.12: TouchResult.Judgment.PERFECT,
		0.121: TouchResult.Judgment.GOOD,
		0.3: TouchResult.Judgment.GOOD,
		0.301: TouchResult.Judgment.MISS,
		2.0: TouchResult.Judgment.MISS,
	}
	for offset: float in expected:
		assert_eq(session.touch(offset).judgment, expected[offset], "offset %s" % offset)


func test_touching_early_counts_the_same_as_touching_late() -> void:
	assert_eq(session.touch(-0.1).judgment, TouchResult.Judgment.PERFECT)
	assert_eq(session.touch(-0.25).judgment, TouchResult.Judgment.GOOD)
	assert_eq(session.touch(-0.4).judgment, TouchResult.Judgment.MISS)


func test_each_judgment_moves_the_impulse() -> void:
	state.circulation.impulse = 50.0
	session.touch(PERFECT)
	assert_eq(state.circulation.impulse, 54.0)
	session.touch(GOOD)
	assert_eq(state.circulation.impulse, 56.0)
	session.touch(LATE)
	assert_eq(state.circulation.impulse, 52.0)
	session.miss()
	assert_eq(state.circulation.impulse, 48.0)


func test_the_impulse_stays_between_zero_and_the_overpower_ceiling() -> void:
	session.miss()
	assert_eq(state.circulation.impulse, 0.0)
	state.circulation.impulse = 99.0
	session.touch(PERFECT)
	assert_eq(state.circulation.impulse, 103.0, "past the full bar it goes on as overpower")
	state.circulation.impulse = 149.0
	session.touch(PERFECT)
	assert_eq(state.circulation.impulse, 150.0)


# --- the circuit ------------------------------------------------------------

func test_the_circuit_grows_with_the_stages() -> void:
	assert_eq(session.circuit().points, 6)
	state.character.stage = 5
	assert_eq(session.circuit().points, 8)
	assert_almost_eq(session.circuit().seconds_between_points, 1.1, 0.0001)
	state.character.stage = 9
	assert_eq(session.circuit().points, 10)


func test_a_realm_without_content_has_no_guided_cultivation() -> void:
	session = Session.new(state, TestTables.with_empty_second_realm(), rules, clock)
	state.character.realm_order = 2
	assert_null(session.circuit())
	var result := session.touch(PERFECT)
	assert_eq(result.judgment, TouchResult.Judgment.IGNORED)
	assert_eq(state.circulation.impulse, 0.0)
	session.hold(10.0)
	assert_eq(state.circulation.impulse, 0.0)


# --- laps -------------------------------------------------------------------

func test_a_lap_closes_after_as_many_touches_as_the_circuit_has_points() -> void:
	for _i in range(5):
		assert_false(session.touch(PERFECT).lap_finished)
	var last := session.touch(PERFECT)
	assert_true(last.lap_finished)
	assert_true(last.lap_was_good)
	assert_eq(state.circulation.good_laps_today, 1)


func test_five_of_six_is_a_good_lap_and_four_of_six_is_not() -> void:
	assert_true(_lap(5, 1).lap_was_good)
	assert_false(_lap(4, 2).lap_was_good)
	assert_eq(state.circulation.good_laps_today, 1)


func test_an_untouched_point_costs_no_impulse_but_is_not_a_hit_for_the_lap() -> void:
	state.circulation.impulse = 50.0
	assert_eq(session.pass_by().judgment, TouchResult.Judgment.UNTOUCHED)
	assert_eq(state.circulation.impulse, 50.0)
	for _i in range(3):
		session.touch(PERFECT)
	var last := session.pass_by()
	assert_eq(state.circulation.impulse, 62.0)
	last = session.touch(PERFECT)
	assert_true(last.lap_finished, "the two untouched points count in the lap of 6")
	assert_false(last.lap_was_good, "4 hits of 6")


func test_passing_by_does_nothing_without_guided_cultivation() -> void:
	session = Session.new(state, TestTables.with_empty_second_realm(), rules, clock)
	state.character.realm_order = 2
	assert_eq(session.pass_by().judgment, TouchResult.Judgment.IGNORED)


func test_exactly_eighty_percent_is_a_good_lap() -> void:
	state.character.stage = 9
	assert_true(_lap(8, 2).lap_was_good, "8 of 10")
	assert_false(_lap(7, 3).lap_was_good, "7 of 10")


func test_good_touches_count_like_perfect_ones_for_the_lap() -> void:
	for _i in range(5):
		session.touch(GOOD)
	assert_true(session.touch(GOOD).lap_was_good)


func test_stopping_drops_the_lap_in_progress() -> void:
	for _i in range(5):
		session.touch(PERFECT)
	session.stop_circulating()
	for _i in range(5):
		assert_false(session.touch(PERFECT).lap_finished)
	assert_true(session.touch(PERFECT).lap_finished)
	assert_eq(state.circulation.good_laps_today, 1)


# --- the flame of the player ------------------------------------------------

func test_the_first_good_lap_of_the_day_feeds_the_flame() -> void:
	var result := _lap(6, 0)
	assert_almost_eq(result.flame_gained, 0.02, 0.000001)
	assert_almost_eq(state.character.flame, 1.02, 0.000001)


func test_a_bad_lap_does_not_feed_the_flame() -> void:
	var result := _lap(0, 6)
	assert_eq(result.flame_gained, 0.0)
	assert_eq(state.character.flame, 1.0)


func test_after_the_first_every_thirty_good_laps_feed_it_a_little() -> void:
	_laps(30)
	assert_almost_eq(state.character.flame, 1.02, 0.000001, "laps 2 to 30 give nothing")
	assert_almost_eq(_lap(6, 0).flame_gained, 0.01, 0.000001, "lap 31")
	_laps(29)
	assert_almost_eq(state.character.flame, 1.03, 0.000001)
	assert_almost_eq(_lap(6, 0).flame_gained, 0.01, 0.000001, "lap 61")


func test_the_flame_gained_in_a_day_has_a_cap() -> void:
	_laps(91)
	assert_almost_eq(state.character.flame, 1.05, 0.000001, "0.02 + 0.01 at laps 31, 61 and 91")
	_laps(60)
	assert_almost_eq(state.character.flame, 1.05, 0.000001, "laps 121 and 151 give nothing more")
	assert_almost_eq(state.circulation.flame_gained_today, 0.05, 0.000001)


func test_a_new_day_starts_the_count_again() -> void:
	_laps(91)
	clock.date = "2026-12-06"
	assert_almost_eq(_lap(6, 0).flame_gained, 0.02, 0.000001)
	assert_almost_eq(state.character.flame, 1.07, 0.000001)
	assert_eq(state.circulation.good_laps_today, 1)
	assert_eq(state.circulation.day, "2026-12-06")


# --- the impulse over time --------------------------------------------------

func test_the_impulse_fades_one_point_every_three_seconds() -> void:
	state.circulation.impulse = 100.0
	session.advance(150.0)
	assert_almost_eq(state.circulation.impulse, 50.0, 0.000001)
	session.advance(150.0)
	assert_eq(state.circulation.impulse, 0.0)
	session.advance(1000.0)
	assert_eq(state.circulation.impulse, 0.0)


func test_full_impulse_doubles_the_qi_speed_in_the_first_hour() -> void:
	state.circulation.impulse = 100.0
	assert_almost_eq(session.qi_per_hour(), 200.0, 0.0001)
	state.circulation.impulse = 50.0
	assert_almost_eq(session.qi_per_hour(), 150.0, 0.0001)
	state.circulation.impulse = 0.0
	assert_almost_eq(session.qi_per_hour(), 100.0, 0.0001)


func test_after_the_first_active_hour_the_bonus_is_halved() -> void:
	state.circulation.day = clock.today()
	state.circulation.active_seconds_today = HOUR
	state.circulation.impulse = 100.0
	assert_almost_eq(session.qi_per_hour(), 150.0, 0.0001)


func test_qi_follows_the_impulse_as_it_fades() -> void:
	state.circulation.impulse = 100.0
	var result := session.advance(300.0)
	assert_almost_eq(result.qi_gained, 12.5, 0.0001, "8.33 of base + half of that again: the impulse averaged 50")
	assert_almost_eq(state.character.qi, 12.5, 0.0001)


func test_many_small_steps_equal_one_big_step_with_impulse() -> void:
	state.circulation.impulse = 100.0
	var other := GameState.new()
	other.circulation.impulse = 100.0
	var stepped := Session.new(other, table, rules, clock)
	for _i in range(600):
		stepped.advance(1.0)
	session.advance(600.0)
	assert_almost_eq(other.character.qi, state.character.qi, 0.0001)
	assert_almost_eq(other.character.foundation(), state.character.foundation(), 0.0001)
	assert_almost_eq(other.circulation.active_seconds_today, state.circulation.active_seconds_today, 0.0001)


func test_many_small_steps_equal_one_big_step_when_an_injury_heals_midway() -> void:
	state.circulation.impulse = 100.0
	state.character.injury_seconds_left = 100.0
	var other := GameState.new()
	other.circulation.impulse = 100.0
	other.character.injury_seconds_left = 100.0
	var stepped := Session.new(other, table, rules, clock)
	for _i in range(600):
		stepped.advance(1.0)
	session.advance(600.0)
	assert_almost_eq(other.character.qi, state.character.qi, 0.0001)
	assert_false(state.character.is_injured())


func test_active_time_only_counts_while_there_is_impulse() -> void:
	state.circulation.impulse = 10.0
	session.advance(100.0)
	assert_almost_eq(state.circulation.active_seconds_today, 30.0, 0.0001, "10 points last 30 seconds")
	session.advance(500.0)
	assert_almost_eq(state.circulation.active_seconds_today, 30.0, 0.0001)


func test_the_bonus_halves_exactly_when_the_first_hour_runs_out() -> void:
	state.circulation.day = clock.today()
	state.circulation.active_seconds_today = HOUR - 10.0
	state.circulation.impulse = 100.0
	var result := session.advance(20.0)
	# First 10 s: impulse averages 98.33 with a full bonus. Next 10 s: 95 with half.
	var expected := 100.0 / HOUR * 10.0 * (1.0 + 0.98333333) + 100.0 / HOUR * 10.0 * (1.0 + 0.5 * 0.95)
	assert_almost_eq(result.qi_gained, expected, 0.00001)
	assert_almost_eq(state.circulation.active_seconds_today, HOUR + 10.0, 0.0001)


func test_a_new_day_gives_the_full_bonus_again() -> void:
	state.circulation.day = clock.today()
	state.circulation.active_seconds_today = 2.0 * HOUR
	clock.date = "2026-12-06"
	state.circulation.impulse = 100.0
	session.advance(1.0)
	assert_almost_eq(state.circulation.active_seconds_today, 1.0, 0.0001)
	state.circulation.impulse = 100.0
	assert_almost_eq(session.qi_per_hour(), 200.0, 0.0001)


func test_an_injury_and_the_impulse_both_apply() -> void:
	state.character.injury_seconds_left = HOUR
	state.circulation.impulse = 100.0
	assert_almost_eq(session.qi_per_hour(), 100.0, 0.0001, "half speed, doubled")


func test_time_passes_normally_without_any_impulse() -> void:
	var result := session.advance(HOUR)
	assert_eq(state.character.stage, 2)
	assert_almost_eq(result.qi_gained, 100.0, 0.0001)
	assert_eq(result.stages_gained, 1)
	assert_eq(state.circulation.active_seconds_today, 0.0)


func test_zero_or_negative_time_does_nothing() -> void:
	state.circulation.impulse = 40.0
	session.advance(0.0)
	session.advance(-50.0)
	assert_eq(state.circulation.impulse, 40.0)
	assert_eq(state.character.qi, 0.0)


func test_an_injury_ending_is_reported_through_the_session() -> void:
	state.character.stage = 9
	state.character.injury_seconds_left = 100.0
	state.circulation.impulse = 100.0
	var result := session.advance(400.0)
	assert_true(result.injury_ended)
	assert_false(state.character.is_injured())


# --- the foundation ---------------------------------------------------------

func test_qi_gathered_without_impulse_gives_no_foundation() -> void:
	session.advance(HOUR / 2.0)
	assert_eq(state.character.foundation(), 0.0)
	assert_almost_eq(state.character.realm_qi_total, 50.0, 0.0001)


func test_qi_gathered_with_strong_impulse_is_all_foundation() -> void:
	state.circulation.impulse = 100.0
	session.advance(60.0)
	assert_almost_eq(state.character.foundation(), 100.0, 0.0001)


func test_only_the_qi_gathered_above_half_impulse_counts() -> void:
	state.circulation.impulse = 100.0
	session.advance(300.0)
	# 150 s above 50 (average 75): 7.2917 qi. 150 s below (average 25): 5.2083 qi.
	assert_almost_eq(state.character.realm_qi_solid, 7.291667, 0.0001)
	assert_almost_eq(state.character.realm_qi_total, 12.5, 0.0001)
	assert_almost_eq(state.character.foundation(), 100.0, 0.001, "far more than the tenth that makes it whole")


func test_a_tenth_of_the_qi_gathered_solidly_makes_the_foundation_whole() -> void:
	assert_eq(rules.circulation.full_foundation_share, 0.1)
	assert_almost_eq(state.character.solid_worth, 10.0, 0.000001)
	state.character.realm_qi_total = 1000.0
	var cases: Dictionary[float, float] = {0.0: 0.0, 10.0: 10.0, 40.0: 40.0, 60.0: 60.0, 100.0: 100.0, 180.0: 100.0, 1000.0: 100.0}
	for solid: float in cases:
		state.character.realm_qi_solid = solid
		assert_almost_eq(state.character.foundation(), cases[solid], 0.000001, "%s solid of 1000" % str(solid))


func test_the_foundation_of_a_relative_is_the_plain_share() -> void:
	var relative := Character.new()
	relative.realm_qi_total = 1000.0
	relative.realm_qi_solid = 100.0
	assert_almost_eq(relative.foundation(), 10.0, 0.000001, "only the player's solid qi counts tenfold")


func test_a_share_for_the_foundation_that_makes_no_sense_is_reported() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	for wrong: Variant in [0, -0.1, 1.5, "all", null]:
		var data := good.duplicate(true)
		data["circulation"]["full_foundation_share"] = wrong
		var broken := GameRules.from_dict(data)
		assert_false(broken.errors.is_empty(), str(wrong))
		assert_string_contains("\n".join(broken.errors), "'full_foundation_share'")


func test_impulse_of_exactly_fifty_is_not_strong_enough() -> void:
	state.circulation.impulse = 50.0
	session.advance(30.0)
	assert_eq(state.character.foundation(), 0.0)


func test_the_foundation_feeds_the_breakthrough_chance() -> void:
	state.circulation.impulse = 100.0
	session.advance(60.0)
	var breakthrough := Breakthrough.new(table, rules, FixedDice.new())
	assert_almost_eq(breakthrough.chance_for(state.character).foundation_bonus, 0.1, 0.0001)


func test_the_foundation_survives_rising_a_stage() -> void:
	state.character.qi = 99.0
	state.circulation.impulse = 100.0
	session.advance(60.0)
	assert_eq(state.character.stage, 2)
	assert_almost_eq(state.character.foundation(), 100.0, 0.0001)


# --- calm mode --------------------------------------------------------------

func test_holding_fills_the_impulse_without_timing() -> void:
	session.hold(10.0)
	assert_almost_eq(state.circulation.impulse, 20.0, 0.0001)


func test_calm_mode_stops_at_sixty() -> void:
	session.hold(500.0)
	assert_eq(state.circulation.impulse, 60.0)


func test_calm_mode_never_lowers_an_impulse_that_is_already_higher() -> void:
	state.circulation.impulse = 85.0
	session.hold(10.0)
	assert_eq(state.circulation.impulse, 85.0)


func test_calm_mode_gives_no_laps_and_no_flame() -> void:
	session.hold(500.0)
	assert_eq(state.circulation.good_laps_today, 0)
	assert_eq(state.character.flame, 1.0)


func test_holding_for_no_time_does_nothing() -> void:
	session.hold(0.0)
	session.hold(-5.0)
	assert_eq(state.circulation.impulse, 0.0)


# --- helpers ----------------------------------------------------------------

# Plays one lap with that many hits and misses and returns its last touch.
func _lap(hits: int, misses: int) -> TouchResult:
	var last: TouchResult
	for _i in range(hits):
		last = session.touch(PERFECT)
	for _i in range(misses):
		last = session.miss()
	return last


func _laps(count: int) -> void:
	for _i in range(count):
		_lap(6, 0)


# --- opening --------------------------------------------------------------------

func test_guided_cultivation_is_closed_until_its_stage() -> void:
	# The real rules open it from the start; here it is moved to stage 2.
	rules.unlock_progress[Unlocks.Feature.GUIDED_CULTIVATION] = 2
	assert_null(session.circuit())
	assert_eq(session.touch(0.0).judgment, TouchResult.Judgment.IGNORED)
	session.hold(10.0)
	assert_eq(state.circulation.impulse, 0.0)
	assert_eq(session.bonus_now(), 0.0)
	state.character.stage = 2
	assert_not_null(session.circuit(), "it opens the moment the stage is reached")
	state.character.stage = 1
	state.progress_peak = 2
	assert_not_null(session.circuit(), "and stays open after dropping back")


# --- a full impulse held, and overpower --------------------------------------

func _fill() -> void:
	state.circulation.day = clock.today()
	state.circulation.impulse = 96.0
	session.touch(PERFECT)


func test_filling_the_bar_holds_it_full() -> void:
	_fill()
	assert_eq(state.circulation.impulse, 100.0)
	assert_true(state.circulation.held)
	session.advance(10.0 * 60.0)
	assert_eq(state.circulation.impulse, 100.0, "ten minutes later it has not faded")
	assert_almost_eq(session.held_seconds_left(), HOUR - 600.0, 0.0001)


func test_the_held_bar_lasts_the_hour_of_the_day_then_fades() -> void:
	_fill()
	var result := session.advance(HOUR + 300.0)
	assert_false(state.circulation.held, "the hour is used up")
	assert_eq(state.circulation.impulse, 0.0, "then it faded from full in 5 minutes")
	assert_eq(session.held_seconds_left(), 0.0)
	# An hour at the full bar (200 qi per hour), then 5 minutes fading from
	# 100 to 0 at the bonus after the hour (+50 % at full, +25 % on average).
	assert_almost_eq(result.qi_gained, 200.0 + 125.0 * 300.0 / HOUR, 0.0001)


func test_one_long_step_gives_the_same_as_many_short_ones() -> void:
	_fill()
	session.touch(PERFECT)
	session.touch(PERFECT)
	var long_result := session.advance(HOUR + 400.0)
	var other_state := GameState.new()
	var other := Session.new(other_state, table, rules, clock)
	other_state.circulation.day = clock.today()
	other_state.circulation.impulse = 96.0
	other.touch(PERFECT)
	other.touch(PERFECT)
	other.touch(PERFECT)
	var gathered := 0.0
	for i in 4000:
		gathered += other.advance(1.0).qi_gained
	assert_almost_eq(gathered, long_result.qi_gained, 0.0001)
	assert_almost_eq(other_state.character.realm_qi_solid, state.character.realm_qi_solid, 0.0001)
	assert_eq(other_state.circulation.impulse, state.circulation.impulse)


func test_touches_past_full_build_overpower_that_fades_back_to_full() -> void:
	_fill()
	session.touch(PERFECT)
	session.touch(GOOD)
	assert_eq(state.circulation.impulse, 106.0)
	assert_almost_eq(session.bonus_now(), 1.06, 0.0001, "the overpower gives its share more")
	session.advance(6.0 * 3.0)
	assert_eq(state.circulation.impulse, 100.0, "the overpower faded, the bar held")
	session.advance(60.0)
	assert_eq(state.circulation.impulse, 100.0)


func test_overpower_stops_at_its_ceiling() -> void:
	_fill()
	for i in 30:
		session.touch(PERFECT)
	assert_eq(state.circulation.impulse, rules.circulation.over_impulse)
	assert_almost_eq(session.bonus_now(), 1.5, 0.0001, "at 150, half as much again as full")


func test_a_miss_on_a_held_bar_costs_only_overpower() -> void:
	_fill()
	session.touch(PERFECT)
	session.miss()
	assert_eq(state.circulation.impulse, 100.0)
	session.miss()
	assert_eq(state.circulation.impulse, 100.0, "never below full while held")


func test_after_the_hour_a_full_bar_is_not_held() -> void:
	state.circulation.day = clock.today()
	state.circulation.active_seconds_today = HOUR
	state.circulation.impulse = 96.0
	session.touch(PERFECT)
	assert_eq(state.circulation.impulse, 100.0)
	assert_false(state.circulation.held)
	session.advance(3.0)
	assert_eq(state.circulation.impulse, 99.0, "it fades as before")


func test_the_calm_mode_never_fills_the_bar_to_hold_it() -> void:
	state.circulation.day = clock.today()
	session.hold(1000.0)
	assert_eq(state.circulation.impulse, rules.circulation.calm_max_impulse)
	assert_false(state.circulation.held)


func test_a_new_day_lets_go_of_the_held_bar() -> void:
	_fill()
	clock.date = "2026-12-06"
	session.advance(3.0)
	assert_false(state.circulation.held)
	assert_eq(state.circulation.impulse, 99.0)


func test_a_held_bar_counts_a_share_for_the_foundation() -> void:
	_fill()
	var result := session.advance(10.0 * 60.0)
	assert_almost_eq(state.character.realm_qi_solid, result.qi_gained * rules.circulation.held_solid_share, 0.0000001)


func test_overpower_counts_whole_for_the_foundation() -> void:
	_fill()
	for i in 5:
		session.touch(PERFECT)
	var result := session.advance(20.0 * 3.0)
	assert_eq(state.circulation.impulse, 100.0, "it faded back to full in exactly that time")
	assert_almost_eq(state.character.realm_qi_solid, result.qi_gained, 0.0000001)


func test_without_holding_a_strong_impulse_counts_whole_and_a_weak_one_nothing() -> void:
	state.circulation.day = clock.today()
	state.circulation.impulse = 80.0
	var strong := session.advance(30.0)
	assert_almost_eq(state.character.realm_qi_solid, strong.qi_gained, 0.0000001)
	state.circulation.impulse = 40.0
	var solid_before := state.character.realm_qi_solid
	session.advance(30.0)
	assert_eq(state.character.realm_qi_solid, solid_before)
