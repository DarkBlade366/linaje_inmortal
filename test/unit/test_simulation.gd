extends GutTest
## Phase 11: the simulator. A player that plays by itself with the real
## rules, the clock and the save it uses, and the summary of many games.

const HOUR := 3600.0
const Task := FamilyMember.Task
const Building := BuildingRules.Building

var book: RuleBook
var clock: SimClock
var game: Game
var state: GameState
var result: PlaythroughResult
var profile: PlayerProfile
var player: AutoPlayer


func before_all() -> void:
	book = RuleBook.load_all()


func before_each() -> void:
	clock = SimClock.new()
	game = book.new_game(clock, SeededDice.new(1), SeededDice.new(2), SeededDice.new(3), SeededDice.new(4), SeededDice.new(5))
	game.start()
	state = game.state
	result = PlaythroughResult.new()
	profile = PlayerProfile.steady()
	player = AutoPlayer.new(game, profile, result, SeededDice.new(4))


# --- the pieces ---------------------------------------------------------------

func test_the_tables_load_without_errors() -> void:
	assert_eq(Array(book.errors), [])


func test_the_clock_only_moves_when_told() -> void:
	var before := clock.now()
	assert_eq(clock.now(), before)
	clock.pass_seconds(90.0)
	assert_almost_eq(clock.now() - before, 90.0, 0.000001)
	clock.pass_seconds(-5.0)
	assert_almost_eq(clock.now() - before, 90.0, 0.000001, "time never runs back")


func test_the_day_changes_at_midnight() -> void:
	var first := clock.today()
	clock.pass_seconds(23.0 * HOUR + 3599.0)
	assert_eq(clock.today(), first)
	clock.pass_seconds(1.0)
	assert_ne(clock.today(), first)
	assert_almost_eq(clock.hour_of_day(), 0.0, 0.000001)


func test_the_hour_of_the_day_wraps() -> void:
	clock.pass_seconds(30.5 * HOUR)
	assert_almost_eq(clock.hour_of_day(), 6.5, 0.000001)


func test_a_simulated_game_writes_no_files() -> void:
	var store := NullStore.new()
	assert_true(store.save(state))
	assert_eq(store.saves, 1)
	assert_false(store.load().has_state())
	assert_false(FileAccess.file_exists(store.save_path()) and store.saves == 0)
	var before := DirAccess.get_files_at("user://")
	game.save_now()
	game.tick(60.0)
	assert_eq(DirAccess.get_files_at("user://"), before)


func test_every_profile_can_be_asked_for_by_name() -> void:
	for wanted: String in ["occasional", "steady", "dedicated"]:
		var found := PlayerProfile.by_name(wanted)
		assert_not_null(found)
		assert_eq(found.name, wanted)
		assert_false(found.session_hours.is_empty())
		assert_lte(found.perfect_share + found.good_share, 1.0)
		assert_lte(found.guided_minutes, found.session_minutes)
	assert_null(PlayerProfile.by_name("nobody"))


# --- what the player decides ---------------------------------------------------

func test_nothing_is_kept_back_before_the_eighth_stage() -> void:
	state.character.stage = 7
	assert_eq(player.reserve(), 0.0)


func test_the_breakthrough_stones_are_kept_back_from_the_eighth_stage() -> void:
	state.character.stage = 8
	assert_eq(player.reserve(), game.breakthrough_cost_stones())
	state.character.realm_order = 2
	state.character.stage = 1
	assert_eq(player.reserve(), 0.0, "after the breakthrough nothing is kept")


func test_buildings_are_not_bought_before_they_open() -> void:
	state.character.stage = 3
	state.stones = 500.0
	player.decide()
	assert_eq(result.buildings_bought, 0)
	assert_eq(state.stones, 500.0)


func test_buildings_are_bought_in_the_order_of_the_profile() -> void:
	state.character.stage = 4
	state.stones = 10.0
	player.decide()
	assert_eq(state.fields_level, 2, "the fields come first")
	assert_eq(state.meditation_level, 0)
	assert_eq(result.buildings_bought, 1)
	assert_eq(result.stones_on_buildings, 10.0)
	assert_eq(state.stones, 0.0)


func test_every_building_of_the_list_is_bought_when_the_stones_allow() -> void:
	state.character.stage = 4
	state.stones = 80.0
	player.decide()
	assert_eq(result.buildings_bought, 5)
	assert_eq(result.stones_on_buildings, 80.0)
	assert_eq(state.vein_level, 2)
	assert_eq(state.meditation_level, 2)
	assert_true(state.hall_repaired)
	player.decide()
	assert_eq(result.buildings_bought, 5, "the list is bought once")


func test_buildings_do_not_eat_the_stones_of_the_breakthrough() -> void:
	state.character.stage = 8
	state.stones = 25.0
	player.decide()
	assert_eq(result.buildings_bought, 0, "10 for the fields would leave less than 20")
	state.stones = 30.0
	player.decide()
	assert_eq(result.buildings_bought, 1)
	assert_eq(state.stones, 20.0)


func test_the_debt_waits_for_the_buildings() -> void:
	state.character.stage = 4
	state.stones = 9.0
	player.decide()
	assert_eq(result.stones_on_debt, 0.0)
	assert_eq(state.debt, book.events.debt)


func test_the_debt_is_paid_in_parts_with_what_is_left_over() -> void:
	state.character.stage = 8
	profile.buildings.clear()
	state.stones = 45.0
	player.decide()
	assert_eq(result.stones_on_debt, 20.0, "two parts of 10; 20 are kept for the breakthrough")
	assert_eq(state.debt, book.events.debt - 20.0)
	assert_eq(state.stones, 25.0)


func test_who_means_to_duel_does_not_pay_the_debt() -> void:
	state.character.stage = 8
	profile.buildings.clear()
	profile.debt = PlayerProfile.Debt.DUEL
	state.stones = 200.0
	player.decide()
	assert_eq(state.debt, book.events.debt)


func test_tasks_are_not_given_before_they_open() -> void:
	state.character.stage = 2
	player.decide()
	assert_eq(state.count_on(Task.VEIN), 0)
	assert_eq(state.count_on(Task.FIELDS), 0)


func test_the_vein_the_fields_and_the_mountains_get_their_hands() -> void:
	state.character.stage = 3
	player.decide()
	assert_eq(state.count_on(Task.VEIN), game.task_slots(Task.VEIN))
	assert_eq(state.count_on(Task.FIELDS), game.task_slots(Task.FIELDS))
	assert_eq(state.count_on(Task.MOUNTAINS), profile.mountain_hands)


func test_nobody_is_moved_twice() -> void:
	state.character.stage = 3
	player.decide()
	var tasks: Array[int] = []
	for member in state.family:
		tasks.append(member.task)
	player.decide()
	var again: Array[int] = []
	for member in state.family:
		again.append(member.task)
	assert_eq(again, tasks)


func test_the_gatherers_come_back_when_there_are_roots_enough() -> void:
	state.character.stage = 3
	player.decide()
	assert_eq(state.count_on(Task.MOUNTAINS), 1)
	state.roots = profile.roots_wanted
	player.decide()
	assert_eq(state.count_on(Task.MOUNTAINS), 0)


func test_the_young_work_last() -> void:
	state.character.stage = 3
	player.decide()
	for member in state.family:
		if member.role == FamilyMember.Role.YOUTH:
			assert_eq(member.task, Task.CULTIVATE, "three hands are needed and there are adults for them")


func test_the_stream_is_paid_when_there_are_stones() -> void:
	state.character.stage = 5
	state.stones = 15.0
	profile.buildings.clear()
	game.tick(1.0)
	assert_eq(game.stream(), ChapterRules.Stream.DIVERTED)
	player.decide()
	assert_eq(game.stream(), ChapterRules.Stream.RESOLVED)
	assert_eq(state.stones, 0.0)


func test_the_stream_is_dug_when_the_stones_are_missing() -> void:
	state.character.stage = 5
	state.stones = 3.0
	game.tick(1.0)
	player.decide()
	assert_eq(game.stream(), ChapterRules.Stream.DIGGING)
	assert_eq(state.stones, 3.0)


func test_the_shen_never_get_the_child() -> void:
	state.character.stage = 4
	assert_true(game.force_event("child_seven"))
	player.decide()
	assert_gt(state.measured_child, 0, "the child was taken to the stele")
	var kin := state.family.size()
	if game.force_event("shen_offer"):
		player.decide()
		assert_eq(state.family.size(), kin)
		assert_eq(state.debt, book.events.debt)
	assert_true(game.events().is_empty())
	assert_gt(result.events_answered, 0)


func test_the_merchant_gets_the_herbs_that_are_not_needed() -> void:
	state.character.stage = 3
	state.herbs = 50.0
	assert_true(game.force_event("merchant"))
	var stones := state.stones
	player.decide()
	assert_eq(state.stones - stones, 10.0, "40 herbs at 4 a stone")
	assert_eq(result.stones_from_herbs, 10.0)
	assert_true(game.events().is_empty(), "and the merchant is let go")


func test_the_merchant_gets_nothing_when_herbs_are_short() -> void:
	state.character.stage = 3
	state.herbs = 25.0
	assert_true(game.force_event("merchant"))
	player.decide()
	assert_eq(state.herbs, 25.0)
	assert_true(game.events().is_empty())


func test_every_event_gets_an_answer() -> void:
	state.character.stage = 9
	state.stones = 0.0
	state.herbs = 0.0
	for kind: String in EventRules.KINDS:
		if game.force_event(kind):
			player.decide()
			assert_true(game.events().is_empty(), "%s was left waiting" % kind)


func test_the_breakthrough_is_tried_as_soon_as_it_can_be() -> void:
	_at_the_peak()
	state.stones = 20.0
	state.roots = 3
	player.decide()
	assert_eq(result.attempts, 1)
	assert_gt(result.first_attempt_chance, 0.0)


func test_the_breakthrough_waits_for_the_materials() -> void:
	_at_the_peak()
	state.stones = 20.0
	state.roots = 2
	player.decide()
	assert_eq(result.attempts, 0)


func test_a_relative_gets_materials_only_when_the_player_keeps_theirs() -> void:
	var uncle := _uncle_at_the_peak()
	state.character.stage = 8
	profile.buildings.clear()
	profile.debt = PlayerProfile.Debt.DUEL
	state.stones = 39.0
	state.roots = 6
	player.decide()
	assert_eq(result.kin_requests, 1)
	assert_true(game.asks_breakthrough(uncle), "one stone short: they wait")
	assert_eq(state.stones, 39.0)
	state.stones = 40.0
	state.roots = 5
	player.decide()
	assert_true(game.asks_breakthrough(uncle), "one root short: they wait")
	state.roots = 6
	player.decide()
	assert_eq(state.stones, 20.0, "now they tried")
	assert_gte(state.roots, 3)


func test_who_means_to_duel_fights_the_heir_at_the_ninth_stage() -> void:
	state.character.stage = 9
	profile.debt = PlayerProfile.Debt.DUEL
	game.tick(1.0)
	player.decide()
	assert_gte(result.duels, 1)
	assert_gt(result.duel_chance, 0.0)


func test_who_pays_does_not_duel() -> void:
	state.character.stage = 9
	game.tick(1.0)
	player.decide()
	assert_eq(result.duels, 0)


# --- a whole game ---------------------------------------------------------------

func test_time_away_counts_up_to_the_cap() -> void:
	var run := Playthrough.new(book, PlayerProfile.occasional(), 5)
	run.game.save_now()
	run.stay_away(12.0 * HOUR)
	assert_almost_eq(run.result.hours_counted, 8.0, 0.000001)
	assert_almost_eq(run.result.hours_lost, 4.0, 0.000001)


func test_a_session_lasts_what_the_profile_says() -> void:
	var run := Playthrough.new(book, PlayerProfile.steady(), 5)
	var before := run.clock.now()
	run.play_session()
	assert_almost_eq(run.clock.now() - before, 600.0, 0.001)
	assert_almost_eq(run.result.hours_played, 600.0 / HOUR, 0.000001)
	assert_gt(run.game.state.circulation.active_seconds_today, 0.0, "guided cultivation was done")


func test_a_whole_game_reaches_the_end_of_the_chapter() -> void:
	var run := Playthrough.new(book, PlayerProfile.occasional(), 1)
	var played := run.run(30.0)
	assert_true(played.finished)
	assert_true(run.game.is_chapter_closed())
	assert_gt(played.peak_hours, 0.0)
	assert_gte(played.attempts, 1)
	assert_gte(played.closed_hours, played.peak_hours)
	assert_gte(played.closed_hours, played.breakthrough_hours)
	assert_gte(played.closed_hours, played.settled_hours)
	assert_gte(played.hours_elapsed, played.closed_hours)
	assert_gte(played.obeyed_hours.size(), played.elders_obeying)
	for count: int in played.obeyed_hours:
		assert_lte(played.obeyed_hours[count], played.hours_elapsed)
	assert_gte(played.stones_left, 0.0)
	assert_gte(played.herbs_left, 0.0)
	var last := -1.0
	for stage in range(1, 10):
		assert_true(played.stage_hours.has(stage), "stage %d was reached" % stage)
		assert_gte(played.stage_hours[stage], last)
		last = played.stage_hours[stage]
	assert_almost_eq(played.hours_counted + played.hours_lost, played.hours_elapsed, 0.000001, "every hour either counted or was lost")


func test_the_same_seed_gives_the_same_game() -> void:
	var first := Playthrough.new(book, PlayerProfile.occasional(), 7).run(30.0)
	var second := Playthrough.new(book, PlayerProfile.occasional(), 7).run(30.0)
	assert_eq(second.closed_hours, first.closed_hours)
	assert_eq(second.stones_earned, first.stones_earned)
	assert_eq(second.attempts, first.attempts)
	assert_eq(second.flame_end, first.flame_end)
	assert_eq(second.stage_hours, first.stage_hours)


func test_another_seed_gives_another_family() -> void:
	var first := Playthrough.new(book, PlayerProfile.occasional(), 7)
	var second := Playthrough.new(book, PlayerProfile.occasional(), 8)
	assert_ne(first.result.flame_start, second.result.flame_start)


func test_a_game_that_runs_out_of_days_is_not_finished() -> void:
	var played := Playthrough.new(book, PlayerProfile.occasional(), 1).run(1.0)
	assert_false(played.finished)
	assert_eq(played.closed_hours, -1.0)


# --- the summary ----------------------------------------------------------------

func test_the_summary_of_no_games_is_empty() -> void:
	var report := SimulationReport.of([])
	assert_eq(report.games, 0)
	assert_true(report.lines.is_empty())


func test_the_summary_counts_and_takes_the_middle() -> void:
	var results: Array[PlaythroughResult] = []
	for hours: float in [48.0, 72.0, 96.0]:
		var one := PlaythroughResult.new()
		one.profile = "steady"
		one.peak_hours = hours
		one.roots_at_peak = 3 if hours < 90.0 else 1
		one.finished = hours < 90.0
		one.closed_hours = hours + 24.0 if one.finished else -1.0
		results.append(one)
	var never := PlaythroughResult.new()
	results.append(never)
	var report := SimulationReport.of(results)
	assert_eq(report.games, 4)
	assert_eq(report.reached_peak, 3)
	assert_eq(report.finished, 2)
	assert_eq(report.value("Reached the peak of stage 9"), "75 %")
	assert_eq(report.value("Days to the peak (median | p10 | p90)"), "3.0 | 2.0 | 4.0")
	assert_eq(report.value("Had the roots at the peak"), "67 %")
	assert_eq(report.value("Days to the first attempt (median)"), "-", "nobody tried")
	assert_true(report.text().begins_with("== steady =="))


func test_the_summary_shows_how_far_apart_the_games_end() -> void:
	var results: Array[PlaythroughResult] = []
	for index in range(11):
		var one := PlaythroughResult.new()
		one.profile = "steady"
		one.stones_earned = 100.0 + 10.0 * index
		one.herbs_earned = 200.0 + index
		one.roots_found = index
		one.kin_stage_mean = 5.0 + 0.1 * index
		one.kin_best_stage = 7 + (index % 3)
		one.kin_breakthroughs = 1 if index < 2 else 0
		one.stage_hours[9] = 24.0 * (2.0 + 0.1 * index)
		results.append(one)
	var report := SimulationReport.of(results)
	assert_eq(report.value("Spread: days to stage 9 (p10 | median | p90)"), "2.1 | 2.5 | 2.9")
	assert_eq(report.value("Spread: stones earned (p10 | median | p90)"), "110 | 150 | 190")
	assert_eq(report.value("Spread: herbs earned (p10 | median | p90)"), "201 | 205 | 209")
	assert_eq(report.value("Spread: roots found (p10 | median | p90)"), "1 | 5 | 9")
	assert_eq(report.value("Spread: relatives' mean stage at the end (p10 | median | p90)"), "5.1 | 5.5 | 5.9")
	assert_eq(report.value("Spread: best relative's stage at the end (p10 | median | p90)"), "7 | 8 | 9")
	assert_eq(report.value("Games where a relative broke through"), "18 %")


func test_a_rare_find_answered_is_counted() -> void:
	game.state.progress_peak = 9
	game.state.stones = 100.0
	assert_true(game.force_event("master"))
	player.decide()
	assert_eq(result.rare_finds, 1)
	assert_eq(result.events_answered, 1)


func test_the_level_of_the_relatives_is_counted_at_the_end() -> void:
	var playthrough := Playthrough.new(book, PlayerProfile.steady(), 7)
	var family := playthrough.game.state.family
	var expected_best := 0
	var sum := 0.0
	var count := 0
	for member in family:
		if not member.cultivates or member.role == FamilyMember.Role.GREAT_UNCLE:
			continue
		var level := (member.character.realm_order - 1) * RealmDef.STAGES_PER_REALM + member.character.stage
		expected_best = maxi(expected_best, level)
		sum += level
		count += 1
	playthrough.run(0.0)
	assert_gt(count, 0)
	assert_eq(playthrough.result.kin_best_stage, expected_best)
	assert_almost_eq(playthrough.result.kin_stage_mean, sum / count, 0.000001)


# --- helpers --------------------------------------------------------------------

func _at_the_peak() -> void:
	state.character.stage = 9
	state.character.qi = float(game.stage_cost())
	profile.buildings.clear()
	profile.debt = PlayerProfile.Debt.DUEL
	state.herbs = 0.0
	assert_true(game.is_at_realm_peak())


func _uncle_at_the_peak() -> FamilyMember:
	for member in state.family:
		if member.role == FamilyMember.Role.UNCLE:
			member.character.stage = 9
			member.character.qi = 2600.0
			member.character.injury_seconds_left = 0.0
			assert_true(game.asks_breakthrough(member))
			return member
	return null


func test_a_result_survives_being_written_down() -> void:
	var played := Playthrough.new(book, PlayerProfile.occasional(), 3).run(30.0)
	var text := JSON.stringify(played.to_dict())
	var back := PlaythroughResult.from_dict(JSON.parse_string(text))
	assert_eq(back.profile, played.profile)
	assert_eq(back.seed_number, played.seed_number)
	assert_eq(back.finished, played.finished)
	assert_eq(back.attempts, played.attempts)
	assert_almost_eq(back.closed_hours, played.closed_hours, 0.000001)
	assert_almost_eq(back.stones_earned, played.stones_earned, 0.000001)
	assert_eq(back.stage_hours.size(), played.stage_hours.size())
	assert_almost_eq(back.stage_hours[9], played.stage_hours[9], 0.000001)
	assert_eq(back.obeyed_hours.size(), played.obeyed_hours.size())


# --- past the first chapter ---------------------------------------------------

func test_a_game_can_go_on_until_the_peak_of_a_later_realm() -> void:
	var going := PlayerProfile.steady()
	going.until_realm = 2
	var run := Playthrough.new(book, going, 3)
	var played := run.run(60.0)
	assert_true(run.is_over())
	assert_true(played.realm_peak_hours.has(2), "the ninth stage of the second realm was filled")
	assert_eq(run.game.state.character.realm_order, 2, "it does not break out of the last realm asked for")
	assert_true(run.game.is_at_realm_peak())
	assert_gt(played.realm_hours[2], 0.0)
	assert_gt(played.realm_peak_hours[2], played.realm_hours[2])
	assert_gte(played.realm_peak_hours[1], 0.0, "the peak of the first realm is written down too")
	assert_lte(played.realm_peak_hours[1], played.realm_hours[2])


func test_without_a_realm_to_reach_the_game_ends_with_the_chapter() -> void:
	var run := Playthrough.new(book, PlayerProfile.steady(), 2)
	assert_eq(run._profile.until_realm, 0)
	run.run(30.0)
	assert_true(run.game.is_chapter_closed())
	assert_eq(run.game.state.character.realm_order, 2, "only the first breakthrough is attempted")


func test_in_a_later_realm_the_player_gathers_the_roots_of_the_next_breakthrough() -> void:
	profile.until_realm = 3
	state.character.realm_order = 2
	assert_eq(player.roots_wanted(), game.breakthrough_cost_roots() + 1)
	profile.until_realm = 2
	assert_eq(player.roots_wanted(), 0, "no breakthrough wanted out of the last realm asked for")
	state.character.realm_order = 1
	assert_eq(player.roots_wanted(), profile.roots_wanted, "the first realm keeps the profile's number")


func test_the_report_has_a_part_for_each_realm_when_games_went_further() -> void:
	var one := PlaythroughResult.new()
	one.profile = "steady"
	one.realm_hours = {1: 0.0, 2: 72.0, 3: 240.0}
	one.realm_peak_hours = {1: 70.0, 2: 230.0}
	one.kin_fill_hours = {201: 400.0}
	var report := SimulationReport.of([one] as Array[PlaythroughResult])
	assert_eq(report.value("Realm 2: days from entering to the full ninth stage (median | p10 | p90)"), "6.6 | 6.6 | 6.6")
	assert_eq(report.value("Realm 2: days from entering to the next realm (median)"), "7.0")
	assert_eq(report.value("Realm 2: days a relative took to fill it, entered here (median, cases)"), "16.7 (1)")
	assert_eq(report.value("Realm 3: days from entering to the full ninth stage (median | p10 | p90)"), "- | - | -")
	var chapter_only := SimulationReport.of([PlaythroughResult.new()] as Array[PlaythroughResult])
	assert_eq(chapter_only.value("Realm 2: reached it (games)"), "", "no part per realm for games of the first chapter")
