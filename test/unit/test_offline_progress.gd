extends GutTest
## Step 6: catching up with the time the game spent closed.
## Stage costs of the first realm: 100, 150, 230, 340, 510, 760, 1100, 1700, 2600.

const HOUR := 3600.0
const SAVED_AT := 1796515200.0
const SAVE_FOLDER := "user://test_offline/"

var table: RealmTable
var rules: GameRules
var cultivation: Cultivation
var offline: OfflineProgress
var state: GameState


func before_each() -> void:
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	cultivation = Cultivation.new(table, rules)
	# The relatives go at the plain pace here, whatever the tuning says.
	var family_rules := FamilyRules.load_from_file("res://data/family.json")
	family_rules.kin_speed = 1.0
	var family := FamilyCultivation.new(cultivation, family_rules, TaskRules.load_from_file("res://data/tasks.json"), Injuries.new(table, rules), FixedDice.new())
	offline = OfflineProgress.new(cultivation, family, rules)
	state = GameState.new()
	state.saved_at = SAVED_AT


func after_all() -> void:
	for file_name in DirAccess.get_files_at(SAVE_FOLDER):
		DirAccess.remove_absolute(SAVE_FOLDER + file_name)
	DirAccess.remove_absolute(SAVE_FOLDER)


# --- a normal absence -------------------------------------------------------

func test_two_hours_away_gather_two_hours_of_qi() -> void:
	var summary := offline.apply(state, SAVED_AT + 2.0 * HOUR)
	assert_eq(state.character.stage, 2)
	assert_almost_eq(state.character.qi, 100.0, 0.001)
	assert_eq(summary.seconds_away, 2.0 * HOUR)
	assert_eq(summary.seconds_counted, 2.0 * HOUR)
	assert_eq(summary.seconds_lost, 0.0)
	assert_almost_eq(summary.qi_gained, 200.0, 0.001)
	assert_eq(summary.stages_gained, 1)
	assert_true(summary.worth_showing)
	assert_false(summary.clock_went_back)


func test_several_stages_can_rise_while_away() -> void:
	var summary := offline.apply(state, SAVED_AT + 8.0 * HOUR)
	assert_eq(state.character.stage, 4, "800 qi pays stages 1 to 3 (480)")
	assert_almost_eq(state.character.qi, 320.0, 0.001)
	assert_eq(summary.stages_gained, 3)


func test_the_time_away_gives_the_same_as_playing_it() -> void:
	var played := Character.new()
	for _i in range(5 * 3600):
		cultivation.advance(played, 1.0)
	offline.apply(state, SAVED_AT + 5.0 * HOUR)
	assert_eq(state.character.stage, played.stage)
	assert_almost_eq(state.character.qi, played.qi, 0.01)


func test_the_save_moment_moves_to_now() -> void:
	offline.apply(state, SAVED_AT + 2.0 * HOUR)
	assert_eq(state.saved_at, SAVED_AT + 2.0 * HOUR)


func test_the_same_time_is_never_counted_twice() -> void:
	offline.apply(state, SAVED_AT + 2.0 * HOUR)
	var again := offline.apply(state, SAVED_AT + 2.0 * HOUR)
	assert_almost_eq(state.character.qi, 100.0, 0.001)
	assert_eq(again.seconds_away, 0.0)
	assert_eq(again.qi_gained, 0.0)
	assert_false(again.worth_showing)


# --- the cap ----------------------------------------------------------------

func test_exactly_the_cap_loses_nothing() -> void:
	var summary := offline.apply(state, SAVED_AT + 8.0 * HOUR)
	assert_eq(summary.seconds_counted, 8.0 * HOUR)
	assert_eq(summary.seconds_lost, 0.0)
	assert_almost_eq(summary.qi_gained, 800.0, 0.001)


func test_time_over_the_cap_is_lost_and_reported() -> void:
	var summary := offline.apply(state, SAVED_AT + 20.0 * HOUR)
	assert_eq(summary.seconds_away, 20.0 * HOUR)
	assert_eq(summary.seconds_counted, 8.0 * HOUR)
	assert_eq(summary.seconds_lost, 12.0 * HOUR)
	assert_almost_eq(summary.qi_gained, 800.0, 0.001)


func test_a_week_away_still_counts_only_the_cap() -> void:
	var summary := offline.apply(state, SAVED_AT + 7.0 * 24.0 * HOUR)
	assert_almost_eq(summary.qi_gained, 800.0, 0.001)
	assert_eq(state.saved_at, SAVED_AT + 7.0 * 24.0 * HOUR)


# --- the clock --------------------------------------------------------------

func test_a_clock_that_went_back_counts_nothing() -> void:
	state.character.qi = 40.0
	var summary := offline.apply(state, SAVED_AT - 3.0 * HOUR)
	assert_true(summary.clock_went_back)
	assert_eq(state.character.qi, 40.0, "nothing is gained and nothing is lost")
	assert_eq(summary.seconds_away, 0.0)
	assert_eq(summary.qi_gained, 0.0)
	assert_false(summary.worth_showing)
	assert_eq(state.saved_at, SAVED_AT, "put back less than the cap, the save moment stays where it was")


func test_a_clock_put_back_and_set_right_again_gives_no_time_twice() -> void:
	offline.apply(state, SAVED_AT - 3.0 * HOUR)
	var summary := offline.apply(state, SAVED_AT + 1.0 * HOUR)
	assert_eq(summary.seconds_away, 1.0 * HOUR, "only the real hour since the save counts")


func test_a_clock_put_back_by_more_than_the_cap_starts_counting_from_it() -> void:
	var back := rules.offline_cap_seconds + HOUR
	var summary := offline.apply(state, SAVED_AT - back)
	assert_true(summary.clock_went_back)
	assert_eq(state.saved_at, SAVED_AT - back, "a clock that far off is taken as it is")
	summary = offline.apply(state, SAVED_AT)
	assert_eq(summary.seconds_counted, rules.offline_cap_seconds, "set right again, it gives no more than any return")


func test_a_new_game_has_no_absence() -> void:
	state.saved_at = 0.0
	var summary := offline.apply(state, SAVED_AT)
	assert_eq(summary.seconds_away, 0.0)
	assert_eq(state.character.qi, 0.0)
	assert_false(summary.worth_showing)
	assert_false(summary.clock_went_back)
	assert_eq(state.saved_at, SAVED_AT)


# --- short absences ---------------------------------------------------------

func test_less_than_a_minute_counts_but_is_not_announced() -> void:
	var summary := offline.apply(state, SAVED_AT + 36.0)
	assert_almost_eq(state.character.qi, 1.0, 0.001)
	assert_false(summary.worth_showing)


func test_a_full_minute_is_announced() -> void:
	assert_true(offline.apply(state, SAVED_AT + 60.0).worth_showing)


# --- injuries ---------------------------------------------------------------

func test_an_injury_that_ends_while_away_only_slows_its_own_part() -> void:
	state.character.stage = 9
	state.character.injury_seconds_left = 6.0 * HOUR
	var summary := offline.apply(state, SAVED_AT + 8.0 * HOUR)
	assert_almost_eq(state.character.qi, 500.0, 0.001, "6 h at 50 + 2 h at 100")
	assert_true(summary.injury_ended)
	assert_false(state.character.is_injured())


func test_a_short_absence_leaves_the_injury_running() -> void:
	state.character.stage = 9
	state.character.injury_seconds_left = 6.0 * HOUR
	var summary := offline.apply(state, SAVED_AT + 2.0 * HOUR)
	assert_almost_eq(state.character.qi, 100.0, 0.001)
	assert_false(summary.injury_ended)
	assert_almost_eq(state.character.injury_seconds_left, 4.0 * HOUR, 0.001)


func test_an_injury_heals_on_real_time_even_past_the_cap() -> void:
	rules.offline_cap_seconds = 2.0 * HOUR
	state.character.stage = 9
	state.character.injury_seconds_left = 6.0 * HOUR
	var summary := offline.apply(state, SAVED_AT + 10.0 * HOUR)
	assert_almost_eq(state.character.qi, 100.0, 0.001, "only 2 h count, all of them injured")
	assert_true(summary.injury_ended)
	assert_false(state.character.is_injured())


func test_an_injury_longer_than_the_absence_keeps_its_real_remainder() -> void:
	rules.offline_cap_seconds = 2.0 * HOUR
	state.character.stage = 9
	state.character.injury_seconds_left = 6.0 * HOUR
	var summary := offline.apply(state, SAVED_AT + 3.0 * HOUR)
	assert_false(summary.injury_ended)
	assert_almost_eq(state.character.injury_seconds_left, 3.0 * HOUR, 0.001)


# --- guided cultivation -----------------------------------------------------

func test_the_impulse_fades_while_away_and_gives_no_bonus() -> void:
	state.circulation.impulse = 100.0
	var summary := offline.apply(state, SAVED_AT + 150.0)
	assert_almost_eq(summary.qi_gained, 100.0 * 150.0 / HOUR, 0.0001, "base speed only")
	assert_almost_eq(state.circulation.impulse, 50.0, 0.0001)
	assert_eq(state.character.foundation(), 0.0, "qi gathered while away is never solid")


func test_the_impulse_is_gone_after_a_long_absence() -> void:
	state.circulation.impulse = 100.0
	offline.apply(state, SAVED_AT + 20.0 * HOUR)
	assert_eq(state.circulation.impulse, 0.0)


func test_a_clock_that_went_back_does_not_touch_the_impulse() -> void:
	state.circulation.impulse = 80.0
	offline.apply(state, SAVED_AT - HOUR)
	assert_eq(state.circulation.impulse, 80.0)


# --- nothing to gather ------------------------------------------------------

func test_at_the_peak_no_qi_is_gathered_but_the_absence_is_reported() -> void:
	state.character.stage = 9
	state.character.qi = 2600.0
	var summary := offline.apply(state, SAVED_AT + 5.0 * HOUR)
	assert_eq(state.character.qi, 2600.0)
	assert_eq(summary.qi_gained, 0.0)
	assert_eq(summary.seconds_away, 5.0 * HOUR)
	assert_true(summary.worth_showing)


func test_reaching_the_peak_while_away_stops_there() -> void:
	state.character.stage = 9
	state.character.qi = 2500.0
	var summary := offline.apply(state, SAVED_AT + 8.0 * HOUR)
	assert_eq(state.character.qi, 2600.0)
	assert_almost_eq(summary.qi_gained, 100.0, 0.001)
	assert_true(cultivation.is_at_realm_peak(state.character))


# --- the clocks -------------------------------------------------------------

func test_the_real_clock_follows_the_system_time() -> void:
	assert_almost_eq(Clock.new().now(), Time.get_unix_time_from_system(), 2.0)


func test_the_test_clock_only_moves_when_told() -> void:
	var clock := FixedClock.new(SAVED_AT)
	assert_eq(clock.now(), SAVED_AT)
	clock.pass_seconds(90.0)
	assert_eq(clock.now(), SAVED_AT + 90.0)


# --- with real save files ---------------------------------------------------

func test_close_the_game_wait_and_open_it_again() -> void:
	var clock := FixedClock.new(SAVED_AT)
	var store := SaveStore.new(SAVE_FOLDER)
	var playing := GameState.new()
	playing.character.name = "Li Wei"
	cultivation.advance(playing.character, HOUR / 2.0)
	playing.saved_at = clock.now()
	assert_true(store.save(playing))

	clock.pass_seconds(3.0 * HOUR)
	var loaded := store.load()
	assert_eq(loaded.status, LoadResult.Status.OK)
	var summary := offline.apply(loaded.state, clock.now())

	assert_eq(loaded.state.character.stage, 3, "50 + 300 qi pays stages 1 and 2 (250)")
	assert_almost_eq(loaded.state.character.qi, 100.0, 0.001)
	assert_eq(summary.stages_gained, 2)
	assert_eq(summary.seconds_away, 3.0 * HOUR)


# --- relatives ----------------------------------------------------------------

func test_the_relatives_are_caught_up_too() -> void:
	var relative := FamilyMember.new()
	relative.id = 3
	relative.character.stage = 4
	state.family = [relative]
	var summary := offline.apply(state, SAVED_AT + 3600.0)
	assert_almost_eq(relative.character.qi, 100.0, 0.0001)
	assert_false(summary.family.anything_happened())


func test_a_clock_that_went_back_moves_no_relative() -> void:
	var relative := FamilyMember.new()
	relative.character.qi = 5.0
	state.family = [relative]
	offline.apply(state, SAVED_AT - 3600.0)
	assert_eq(relative.character.qi, 5.0)


func test_a_held_full_bar_waits_full_while_away() -> void:
	state.circulation.impulse = 110.0
	state.circulation.held = true
	offline.apply(state, SAVED_AT + 2.0 * HOUR)
	assert_eq(state.circulation.impulse, 100.0, "the overpower faded, the full bar waits: its hour runs only playing")
	assert_true(state.circulation.held)
