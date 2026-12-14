extends GutTest
## Step 8 (no screen): starting the game, passing time, acting and saving.

const HOUR := 3600.0
const FOLDER := "user://test_game/"

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var names: NameLists
var task_rules: TaskRules
var building_rules: BuildingRules
var clock: FixedClock
var dice: FixedDice
var store: SaveStore
var game: Game


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	# These tests are about how the rules work: the relatives go at the plain
	# pace here, whatever the tuning of data/family.json says.
	family_rules.kin_speed = 1.0
	names = NameLists.load_from_file("res://data/names.json")
	task_rules = TaskRules.load_from_file("res://data/tasks.json")
	building_rules = BuildingRules.load_from_file("res://data/buildings.json")
	clock = FixedClock.new()
	dice = FixedDice.new()
	store = SaveStore.new(FOLDER)
	game = _new_game()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


# --- starting ---------------------------------------------------------------

func test_the_first_launch_begins_a_new_game_and_saves_it() -> void:
	var report := game.start()
	assert_eq(report.status, StartReport.Status.NEW_GAME)
	assert_null(report.summary)
	assert_eq(game.state.player_full_name(), "Li Wei")
	assert_true(game.state.begun)
	assert_eq(game.state.character.stage, 1)
	assert_eq(game.state.character.talent, Character.Talent.COMMON)
	assert_eq(game.state.character.flame, 1.0)
	assert_eq(store.load().status, LoadResult.Status.OK)


func test_closing_and_coming_back_continues_with_the_time_away() -> void:
	game.start()
	game.tick(HOUR / 2.0)
	game.save_now()
	clock.pass_seconds(HOUR)
	var later := _new_game()
	var report := later.start()
	assert_eq(report.status, StartReport.Status.CONTINUED)
	assert_almost_eq(report.summary.qi_gained, 100.0, 0.001)
	assert_eq(later.state.character.stage, 2)
	assert_almost_eq(later.state.character.qi, 50.0, 0.001, "50 played + 100 away pays the first stage (100)")


func test_starting_saves_the_caught_up_game() -> void:
	game.start()
	clock.pass_seconds(2.0 * HOUR)
	_new_game().start()
	var on_disk := store.load().state
	assert_eq(on_disk.saved_at, clock.now())
	assert_eq(on_disk.character.stage, 2)


func test_a_damaged_save_with_a_good_backup_is_recovered() -> void:
	game.start()
	game.tick(HOUR)
	game.save_now()
	_write(store.save_path(), "broken")
	var report := _new_game().start()
	assert_eq(report.status, StartReport.Status.RECOVERED)
	assert_not_null(report.summary)
	assert_eq(report.set_aside.size(), 1)
	assert_eq(report.problems.size(), 1)


func test_when_everything_is_damaged_a_new_game_begins_and_the_files_are_kept() -> void:
	game.start()
	game.save_now()
	_write(store.save_path(), "broken save")
	_write(store.backup_path(), "broken backup")
	var again := _new_game()
	var report := again.start()
	assert_eq(report.status, StartReport.Status.STARTED_OVER)
	assert_eq(report.set_aside.size(), 2)
	assert_eq(again.state.character.stage, 1)
	assert_eq(store.load().status, LoadResult.Status.OK, "the new game was saved")
	assert_eq(FileAccess.get_file_as_string(report.set_aside[0]), "broken save")


# --- beginning a new game ---------------------------------------------------

func test_the_player_chooses_the_names_to_begin() -> void:
	game.start()
	game.wait_for_beginning()
	assert_false(game.state.begun)
	assert_true(game.begin("  Mei ", "Zhao"))
	assert_true(game.state.begun)
	assert_eq(game.state.player_full_name(), "Zhao Mei")
	var on_disk := store.load().state
	assert_eq(on_disk.player_full_name(), "Zhao Mei")
	assert_true(on_disk.begun)


func test_a_name_that_cannot_be_used_does_not_begin_the_game() -> void:
	game.start()
	game.wait_for_beginning()
	for bad: Array in [["", "Zhao"], ["Mei", "   "], ["Mei2", "Zhao"], ["Mei", "UnApellidoDemasiadoLargo"], ["Me<i", "Zhao"]]:
		assert_false(game.begin(bad[0], bad[1]), str(bad))
	assert_false(game.state.begun)
	assert_eq(game.state.player_full_name(), "Li Wei", "the names were not touched")


func test_names_may_carry_accents_spaces_and_hyphens() -> void:
	game.start()
	assert_true(game.begin("Xiao-Mei", "Ouyáng"))
	assert_eq(game.state.player_full_name(), "Ouyáng Xiao-Mei")


func test_no_time_counts_before_the_game_has_begun() -> void:
	game.start()
	game.wait_for_beginning()
	clock.pass_seconds(5.0 * HOUR)
	var again := _new_game()
	var report := again.start()
	assert_eq(report.status, StartReport.Status.NEW_GAME, "it is still a game to begin")
	assert_null(report.summary)
	assert_eq(again.state.character.qi, 0.0)
	assert_false(again.state.begun)
	again.begin("Mei", "Zhao")
	clock.pass_seconds(HOUR)
	var later := _new_game()
	assert_almost_eq(later.start().summary.qi_gained, 100.0, 0.001, "time counts from the beginning on")


# --- a save from a newer game -----------------------------------------------

func test_a_save_from_a_newer_game_blocks_playing_and_is_never_overwritten() -> void:
	game.start()
	var newer_text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99')
	_write(store.save_path(), newer_text)
	var blocked := _new_game()
	var report := blocked.start()
	assert_eq(report.status, StartReport.Status.BLOCKED)
	assert_true(blocked.is_blocked())
	blocked.tick(HOUR)
	assert_eq(blocked.state.character.qi, 0.0, "nothing is played")
	assert_false(blocked.save_now())
	assert_false(blocked.attempt_breakthrough().was_attempted())
	assert_eq(blocked.simulate_absence(HOUR).qi_gained, 0.0)
	clock.pass_seconds(HOUR)
	assert_eq(blocked.resume().qi_gained, 0.0)
	assert_eq(FileAccess.get_file_as_string(store.save_path()), newer_text, "the newer save is intact")


# --- passing time -----------------------------------------------------------

func test_a_tick_passes_time() -> void:
	game.start()
	var report := game.tick(HOUR / 2.0)
	assert_almost_eq(game.state.character.qi, 50.0, 0.001)
	assert_almost_eq(report.advance.qi_gained, 50.0, 0.001)


func test_the_game_saves_itself_every_thirty_seconds() -> void:
	game.start()
	assert_true(game.tick(0.001).saved, "the first moment of a day turns the tide and saves it")
	var started_at := clock.now()
	for _i in range(29):
		clock.pass_seconds(1.0)
		assert_false(game.tick(1.0).saved)
	assert_eq(store.load().state.saved_at, started_at)
	clock.pass_seconds(1.0)
	assert_true(game.tick(1.0).saved)
	assert_eq(store.load().state.saved_at, started_at + 30.0)
	clock.pass_seconds(1.0)
	assert_false(game.tick(1.0).saved, "the count starts again after saving")


func test_rising_a_stage_saves_right_away() -> void:
	game.start()
	game.state.character.qi = 99.99
	var report := game.tick(1.0)
	assert_eq(report.advance.stages_gained, 1)
	assert_true(report.saved)
	assert_eq(store.load().state.character.stage, 2)


func test_an_injury_healing_saves_right_away() -> void:
	game.start()
	game.state.character.injury_seconds_left = 0.5
	var report := game.tick(1.0)
	assert_true(report.advance.injury_ended)
	assert_true(report.saved)


func test_zero_or_negative_time_does_nothing() -> void:
	game.start()
	assert_false(game.tick(0.0).saved)
	assert_false(game.tick(-5.0).saved)
	assert_eq(game.state.character.qi, 0.0)


func test_accelerated_time_speeds_up_the_game_but_not_the_autosave() -> void:
	game.start()
	game.time_scale = 3600.0
	var report := game.tick(1.0)
	assert_eq(game.state.character.stage, 2, "one real second was one game hour")
	assert_true(report.saved, "because a stage rose")
	game.state.character.stage = 9
	# Relatives rising a stage also save right away; without them only the
	# autosave is left to watch.
	game.state.family.clear()
	# An event of the valley appearing saves too: none is due in this test.
	game.state.event_seconds_left = 1000.0 * 3600.0
	# The moments of the story that come with the ninth stage save as well:
	# they are let in first.
	assert_true(game.tick(0.001).saved, "the story came")
	for _i in range(28):
		assert_false(game.tick(1.0).saved, "autosave still counts real seconds")


# --- breakthrough -----------------------------------------------------------

func test_a_successful_breakthrough_is_saved_in_the_same_instant() -> void:
	game.start()
	_put_at_peak()
	dice.rolls = [0.0]
	var result := game.attempt_breakthrough()
	assert_true(result.success)
	assert_eq(store.load().state.character.realm_order, 2)
	assert_true(game.is_content_finished())


func test_a_failed_breakthrough_is_saved_in_the_same_instant() -> void:
	game.start()
	_put_at_peak()
	dice.rolls = [0.99]
	var result := game.attempt_breakthrough()
	assert_false(result.success)
	var on_disk := store.load().state.character
	assert_true(on_disk.is_injured(), "closing the game cannot undo the failure")
	assert_eq(on_disk.injury_streak, 1)


func test_a_breakthrough_that_cannot_be_attempted_changes_nothing() -> void:
	game.start()
	var result := game.attempt_breakthrough()
	assert_false(result.was_attempted())
	assert_eq(game.breakthrough_refusal(), BreakthroughResult.Refusal.NOT_AT_REALM_PEAK)
	assert_eq(dice.rolls_made, 0)


func test_the_chance_shown_is_the_chance_rolled() -> void:
	game.start()
	_put_at_peak()
	dice.rolls = [0.0]
	var shown := game.breakthrough_chance().total
	assert_almost_eq(game.attempt_breakthrough().chance.total, shown, 0.000001)


func test_after_the_last_realm_with_content_nothing_more_is_gathered() -> void:
	game.start()
	_put_at_peak()
	dice.rolls = [0.0]
	game.attempt_breakthrough()
	game.tick(HOUR)
	assert_eq(game.state.character.qi, 0.0)
	assert_false(game.is_at_realm_peak())
	assert_eq(game.stage_cost(), 0)


func test_the_peak_is_reported() -> void:
	game.start()
	assert_false(game.is_at_realm_peak())
	assert_false(game.is_content_finished())
	_put_at_peak()
	assert_true(game.is_at_realm_peak())
	assert_eq(game.stage_cost(), 2600)


# --- notices ---------------------------------------------------------------

func _notice_kinds(state: GameState) -> Array[String]:
	var kinds: Array[String] = []
	for notice in state.notices:
		kinds.append(notice.kind)
	return kinds


func test_a_new_game_has_no_notices() -> void:
	game.start()
	assert_eq(game.state.notices.size(), 0)


func test_rising_a_stage_while_playing_is_noted_and_saved() -> void:
	game.start()
	game.state.character.qi = 99.99
	game.tick(1.0)
	assert_eq(_notice_kinds(game.state).slice(0, 1), [Notice.STAGE_UP] as Array[String])
	assert_eq(game.state.notices[0].number, 2)
	assert_eq(game.state.notices[0].at, clock.now())
	assert_eq(_notice_kinds(store.load().state), _notice_kinds(game.state), "saved with it")


func test_what_happened_while_away_is_noted_on_coming_back() -> void:
	game.start()
	game.save_now()
	clock.pass_seconds(2.0 * HOUR)
	var later := _new_game()
	later.start()
	var kinds := _notice_kinds(later.state)
	assert_true(kinds.has(Notice.STAGE_UP), "rose while away: %s" % [kinds])
	assert_true(kinds.has(Notice.OPENED), "stage 2 opens the hall: %s" % [kinds])
	assert_eq(_notice_kinds(store.load().state), kinds, "saved with the caught-up game")


func test_coming_back_from_the_background_notes_it_too() -> void:
	game.start()
	clock.pass_seconds(2.0 * HOUR)
	game.resume()
	assert_true(_notice_kinds(game.state).has(Notice.STAGE_UP))


# --- development tools ------------------------------------------------------

func test_simulating_an_absence_behaves_like_closing_the_game() -> void:
	game.start()
	game.state.circulation.impulse = 100.0
	var summary := game.simulate_absence(20.0 * HOUR)
	assert_almost_eq(summary.qi_gained, 800.0, 0.001, "the cap applies")
	assert_eq(summary.seconds_lost, 12.0 * HOUR)
	assert_eq(game.state.circulation.impulse, 0.0)
	assert_eq(store.load().state.character.stage, game.state.character.stage)


func test_coming_back_from_the_background_counts_the_time_away() -> void:
	game.start()
	clock.pass_seconds(2.0 * HOUR)
	var summary := game.resume()
	assert_almost_eq(summary.qi_gained, 200.0, 0.001)
	assert_eq(summary.stages_gained, 1)
	assert_eq(game.state.character.stage, 2)
	assert_eq(store.load().state.saved_at, clock.now(), "the caught up game was saved")


func test_coming_back_twice_does_not_count_the_time_twice() -> void:
	game.start()
	clock.pass_seconds(HOUR / 2.0)
	game.resume()
	var again := game.resume()
	assert_eq(again.qi_gained, 0.0)
	assert_almost_eq(game.state.character.qi, 50.0, 0.001)


func test_erasing_begins_a_new_game() -> void:
	game.start()
	game.tick(5.0 * HOUR)
	game.save_now()
	game.erase_and_restart()
	assert_eq(game.state.character.stage, 1)
	assert_eq(game.state.character.qi, 0.0)
	assert_eq(store.load().state.character.stage, 1)
	assert_false(FileAccess.file_exists(store.backup_path()))


func test_rigged_dice_decide_only_the_next_roll() -> void:
	var rigged := RiggedDice.new()
	assert_false(rigged.has_forced_roll())
	rigged.force_next(true)
	assert_true(rigged.has_forced_roll())
	assert_eq(rigged.roll(), 0.0)
	assert_false(rigged.has_forced_roll())
	rigged.force_next(false)
	assert_eq(rigged.roll(), 0.999999)
	assert_between(rigged.roll(), 0.0, 0.999999)


func test_a_forced_success_and_a_forced_failure_through_the_game() -> void:
	var rigged := RiggedDice.new()
	game = Game.new(table, rules, family_rules, names, task_rules, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, rigged, SeededDice.new(1))
	game.start()
	_put_at_peak()
	rigged.force_next(false)
	assert_false(game.attempt_breakthrough().success)
	game.tick(6.0 * HOUR)
	rigged.force_next(true)
	assert_true(game.attempt_breakthrough().success)


# --- the family --------------------------------------------------------------

func test_a_game_that_begins_has_its_eleven_relatives() -> void:
	game.start()
	game.wait_for_beginning()
	assert_eq(game.state.family.size(), 0, "nobody exists before the game begins")
	assert_true(game.begin("Qingshan", "Zhao"))
	assert_eq(game.state.family.size(), 11)
	for member in game.state.family:
		assert_ne(member.character.name, "Qingshan", "nobody takes the player's name")


func test_the_family_is_saved_and_never_made_again() -> void:
	game.start()
	var names_before: PackedStringArray = []
	for member in game.state.family:
		names_before.append(member.character.name)
	assert_eq(names_before.size(), 11)
	var later := Game.new(table, rules, family_rules, names, task_rules, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, dice, SeededDice.new(999))
	later.start()
	var names_after: PackedStringArray = []
	for member in later.state.family:
		names_after.append(member.character.name)
	assert_eq(names_after, names_before, "other dice would have made another family")


func test_leaving_before_the_beginning_keeps_no_family() -> void:
	game.start()
	game.wait_for_beginning()
	var later := _new_game()
	assert_eq(later.start().status, StartReport.Status.NEW_GAME)
	assert_eq(later.state.family.size(), 0)
	assert_false(later.state.begun)


func test_a_tick_also_passes_time_for_the_relatives() -> void:
	game.start()
	var adult := game.state.family[3]
	var qi_before := adult.character.qi
	var speed := Cultivation.new(table, rules).qi_per_hour(adult.character)
	game.tick(36.0)
	assert_almost_eq(adult.character.qi, qi_before + speed / 100.0, 0.0001)


func test_a_relative_rising_a_stage_saves_right_away() -> void:
	game.start()
	var youth := game.state.family[7]
	youth.character.qi = 99.99
	var report := game.tick(5.0)
	assert_eq(report.family.stages_by_member.get(youth.id), 1)
	assert_true(report.saved)
	var later := _new_game()
	later.start()
	assert_eq(later.state.family[7].character.stage, 2)


func test_the_relatives_also_advance_while_the_game_is_closed() -> void:
	game.start()
	var adult := game.state.family[6]
	adult.character.qi = 0.0
	adult.character.pace = 1.0
	var speed := Cultivation.new(table, rules).qi_per_hour(adult.character)
	game.save_now()
	clock.pass_seconds(2.0 * HOUR)
	var later := _new_game()
	var report := later.start()
	assert_almost_eq(later.state.family[6].character.qi, speed * 2.0, 0.0001)
	assert_not_null(report.summary.family)


func test_the_relatives_live_under_the_same_cap_as_the_player() -> void:
	game.start()
	var adult := game.state.family[6]
	adult.character.qi = 0.0
	adult.character.pace = 1.0
	adult.character.injury_seconds_left = 20.0 * HOUR
	var speed := Cultivation.new(table, rules).qi_per_hour(adult.character)
	game.save_now()
	clock.pass_seconds(30.0 * HOUR)
	var later := _new_game()
	var report := later.start()
	var relative := later.state.family[6]
	assert_almost_eq(relative.character.qi, speed * 8.0, 0.0001, "eight injured hours count, the rest do not")
	assert_false(relative.character.is_injured(), "but the injury healed on real time")
	assert_eq(report.summary.family.injuries_ended, 1)


func test_a_game_begun_before_relatives_existed_gets_them_on_opening() -> void:
	game.start()
	game.state.character.stage = 5
	game.save_now()
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.save_path()))
	old["version"] = 3
	old.erase("family")
	old["character"].erase("pace")
	_write(store.save_path(), JSON.stringify(old))
	var later := _new_game()
	assert_eq(later.start().status, StartReport.Status.CONTINUED)
	assert_eq(later.state.character.stage, 5)
	assert_eq(later.state.family.size(), 11)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(store.save_path()))
	assert_eq(int(saved["version"]), SaveCodec.VERSION)
	assert_eq((saved["family"] as Array).size(), 11)


func test_erasing_makes_another_family() -> void:
	game.start()
	var first := game.state.family[1].character.name
	var others := 0
	for _index in range(5):
		game.erase_and_restart()
		assert_eq(game.state.family.size(), 11)
		if game.state.family[1].character.name != first:
			others += 1
	assert_gt(others, 0)


func test_a_blocked_game_has_nobody_and_nothing_moves() -> void:
	game.start()
	var newer_text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99')
	_write(store.save_path(), newer_text)
	var later := _new_game()
	later.start()
	assert_true(later.is_blocked())
	assert_eq(later.state.family.size(), 0)
	assert_false(later.tick(HOUR).family.anything_happened())


func test_a_roll_decided_for_the_player_is_never_spent_on_a_relative() -> void:
	var rigged := RiggedDice.new()
	game = Game.new(table, rules, family_rules, names, task_rules, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, rigged)
	game.start()
	rigged.force_next(false)
	var youth := game.state.family[7]
	youth.character.qi = 99.99
	assert_eq(game.tick(5.0).family.stages_by_member.get(youth.id), 1, "a relative rose and rolled a pace")
	assert_true(rigged.has_forced_roll(), "the forced roll is still waiting for the player")
	_put_at_peak()
	assert_false(game.attempt_breakthrough().success)


# --- what opens ----------------------------------------------------------------

func test_what_opened_stays_open_after_dropping_a_stage_and_reopening() -> void:
	game.start()
	assert_false(game.is_open(Unlocks.Feature.HALL))
	assert_true(game.is_open(Unlocks.Feature.FAMILY))
	game.state.character.stage = 3
	game.save_now()
	game.state.character.stage = 1
	game.save_now()
	var later := _new_game()
	later.start()
	assert_eq(later.state.character.stage, 1)
	assert_eq(later.state.progress_peak, 3)
	assert_true(later.is_open(Unlocks.Feature.TASKS))
	assert_false(later.is_open(Unlocks.Feature.BUILDINGS))


func test_a_new_game_after_erasing_starts_closed_again() -> void:
	game.start()
	game.state.character.stage = 5
	game.save_now()
	game.erase_and_restart()
	assert_eq(game.state.progress_peak, 1)
	assert_false(game.is_open(Unlocks.Feature.HALL))


func test_the_players_foundation_keeps_its_scale_after_loading() -> void:
	game = _new_game()
	game.start()
	game.state.character.realm_qi_total = 1000.0
	game.state.character.realm_qi_solid = 40.0
	assert_almost_eq(game.state.character.foundation(), 40.0, 0.000001)
	for member in game.state.family:
		assert_eq(member.character.solid_worth, 1.0, "the relatives keep the plain share")
	game.save_now()
	var later := _new_game()
	later.start()
	assert_almost_eq(later.state.character.foundation(), 40.0, 0.000001)
	later.erase_and_restart()
	assert_almost_eq(later.state.character.solid_worth, 10.0, 0.000001, "a new game has it too")


# --- helpers ----------------------------------------------------------------

# --- the player's pace ----------------------------------------------------------

func test_without_dice_for_it_the_player_has_no_streaks() -> void:
	game.start()
	game.tick(2.0 * HOUR)
	assert_eq(game.state.character.stage, 2)
	assert_eq(game.state.character.pace, 1.0)


func test_every_stage_the_player_rises_rolls_a_streak() -> void:
	game.pace_dice = FixedDice.new([0.0, 0.0])
	game.start()
	# Stage 1 takes an hour; stage 2 starts at its lowest pace, 0.875.
	game.tick(2.0 * HOUR)
	assert_eq(game.state.character.stage, 2)
	assert_almost_eq(game.state.character.pace, 0.875, 0.000001)
	assert_almost_eq(game.state.character.qi, 87.5, 0.001, "the second hour already went at the new pace")


func test_the_streak_also_rolls_while_the_game_is_closed() -> void:
	game.start()
	game.save_now()
	clock.pass_seconds(2.0 * HOUR)
	var later := _new_game()
	later.pace_dice = FixedDice.new([0.999999, 0.999999])
	later.start()
	assert_eq(later.state.character.stage, 2)
	assert_almost_eq(later.state.character.pace, 1.1375, 0.0001)
	assert_almost_eq(later.state.character.qi, 113.75, 0.01)


func test_the_streak_of_the_player_is_saved() -> void:
	game.pace_dice = FixedDice.new([0.0, 0.0])
	game.start()
	game.tick(2.0 * HOUR)
	game.save_now()
	assert_almost_eq(store.load().state.character.pace, 0.875, 0.000001)


func test_dropping_a_stage_after_failed_breakthroughs_rolls_a_new_streak() -> void:
	game.pace_dice = FixedDice.new([0.0, 0.0])
	game.start()
	_put_at_peak()
	game.state.character.pace = 1.4
	game.state.character.injury_streak = 2
	dice.rolls = [0.99]
	game.attempt_breakthrough()
	assert_eq(game.state.character.stage, 8)
	assert_almost_eq(game.state.character.pace, 0.725, 0.000001, "the lowest of stage 8, not the pace of stage 9")


func test_an_overflow_that_rises_a_stage_rolls_the_streak() -> void:
	game.pace_dice = FixedDice.new([0.0, 0.0])
	game.start()
	game.state.character.qi = 99.999
	game.state.circulation.impulse = 100.0
	game.session.touch(0.0)
	game.tick(0.001)
	assert_eq(game.state.character.stage, 2)
	assert_almost_eq(game.state.character.pace, 0.875, 0.000001)


func _new_game() -> Game:
	return Game.new(table, rules, family_rules, names, task_rules, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, dice, SeededDice.new(1))


func _put_at_peak() -> void:
	game.state.character.stage = 9
	game.state.character.qi = 2600.0
	# Enough for several attempts: what an attempt costs has its own tests.
	game.state.stones = 100.0
	game.state.roots = 9


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)
