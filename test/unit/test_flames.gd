extends GutTest
## Phase 6: what makes a relative's flame rise and fall, the limits of the
## day, the history, and the recognition.

const HOUR := 3600.0
const DAY := 86400.0
const FOLDER := "user://test_flames/"
const RULES_FILE := "res://data/flame.json"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const Cause := Flames.Cause
const Refusal := Flames.Refusal
# A pace so slow that nobody completes a stage within a test.
const STILL := 0.000000001

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var tasks: TaskRules
var flame_rules: FlameRules
var flames: Flames
var cultivation: Cultivation
var life: FamilyCultivation
var home: GameState
var clock: FixedClock
var store: SaveStore
var game: Game
var player_dice: FixedDice


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	# These tests are about how the rules work: the relatives go at the plain
	# pace here, whatever the tuning of data/family.json says.
	family_rules.kin_speed = 1.0
	tasks = TaskRules.load_from_file("res://data/tasks.json")
	flame_rules = FlameRules.load_from_file(RULES_FILE)
	flames = Flames.new(flame_rules)
	cultivation = Cultivation.new(table, rules)
	life = _life(SeededDice.new(7))
	home = GameState.new()
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	player_dice = FixedDice.new()
	game = _game(3)


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _life(dice: Dice) -> FamilyCultivation:
	return FamilyCultivation.new(cultivation, family_rules, tasks, Injuries.new(table, rules), dice, null, flames)


func _game(seed_number: int) -> Game:
	var buildings := BuildingRules.load_from_file("res://data/buildings.json")
	return Game.new(table, rules, family_rules, NameLists.load_from_file("res://data/names.json"), tasks, buildings, flame_rules, PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, player_dice, SeededDice.new(seed_number))


# A relative stuck in a stage so slow that no stage rises while the test
# lasts, so only the days count. (At the peak of the realm days of
# constancy do not count: there it is the wait that weighs.)
func _member(id: int = 1, task: FamilyMember.Task = Task.CULTIVATE, traits: Array[FamilyMember.Trait] = []) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = id
	member.role = Role.ADULT
	member.task = task
	member.loyalty = 60.0
	member.traits = traits
	member.character.stage = 9
	member.character.pace = STILL
	home.family.append(member)
	return member


func _causes(member: FamilyMember) -> Array[int]:
	var causes: Array[int] = []
	for note in member.history:
		causes.append(note.cause)
	return causes


# --- the table ---------------------------------------------------------------

func test_the_table_of_the_game_loads_with_the_numbers_of_the_design() -> void:
	assert_eq(flame_rules.errors, PackedStringArray())
	assert_eq(flame_rules.lowest, 0.5)
	assert_eq(flame_rules.daily_cap_up, 0.05)
	assert_eq(flame_rules.daily_cap_down, 0.05)
	assert_eq(flame_rules.history_size, 20)
	assert_eq(flame_rules.constancy_gain, 0.01)
	assert_eq(flame_rules.constancy_seconds, DAY)
	assert_eq(flame_rules.stage_up, 0.02)
	assert_eq(flame_rules.leader_stage_up_youths, 0.01)
	assert_eq(flame_rules.breakthrough_seen, 0.03)
	assert_eq(flame_rules.recognition_gain, 0.02)
	assert_eq(flame_rules.recognition_loyalty, 2.0)
	assert_eq(flame_rules.abandonment_loss, 0.01)
	assert_eq(flame_rules.abandonment_from_day, 4)
	assert_eq(flame_rules.injury, 0.01)


func test_a_broken_table_is_reported() -> void:
	assert_string_contains(FlameRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES_FILE))
	for key: String in ["lowest", "daily_cap_up", "stage_up", "injury", "history_size"]:
		for wrong: Variant in [0, -1, "x", null]:
			var data := good.duplicate(true)
			data[key] = wrong
			assert_string_contains(FlameRules.from_dict(data).errors[0], "'%s'" % key)
	for section: String in ["constancy", "recognition", "abandonment", "traits"]:
		var data := good.duplicate(true)
		data.erase(section)
		var broken := FlameRules.from_dict(data)
		assert_eq(broken.errors.size(), 1, section)
		assert_string_contains(broken.errors[0], "'%s' must be an object" % section)
	var halves := good.duplicate(true)
	halves["history_size"] = 2.5
	assert_string_contains(FlameRules.from_dict(halves).errors[0], "whole number")


# --- the limits ---------------------------------------------------------------

func test_a_flame_rises_at_most_the_cap_of_the_day() -> void:
	var member := _member()
	assert_almost_eq(flames.change(member, 0.03, Cause.STAGE_UP, "d1"), 0.03, 0.000001)
	assert_almost_eq(flames.change(member, 0.03, Cause.STAGE_UP, "d1"), 0.02, 0.000001, "only what is left of the cap")
	assert_eq(flames.change(member, 0.03, Cause.STAGE_UP, "d1"), 0.0)
	assert_almost_eq(member.character.flame, 1.05, 0.000001)
	assert_eq(member.history.size(), 2, "a change that did nothing is not written")
	assert_almost_eq(flames.change(member, 0.03, Cause.STAGE_UP, "d2"), 0.03, 0.000001, "a new day, a new cap")


func test_rising_and_falling_have_separate_caps() -> void:
	var member := _member()
	flames.change(member, 0.05, Cause.STAGE_UP, "d1")
	assert_almost_eq(flames.change(member, -0.04, Cause.INJURY, "d1"), -0.04, 0.000001)
	assert_almost_eq(flames.change(member, -0.04, Cause.INJURY, "d1"), -0.01, 0.000001)
	assert_eq(flames.change(member, -0.04, Cause.INJURY, "d1"), 0.0)
	assert_almost_eq(member.character.flame, 1.0, 0.000001)


func test_a_flame_never_goes_below_its_floor() -> void:
	var member := _member()
	member.character.flame = 0.52
	assert_almost_eq(flames.change(member, -0.04, Cause.ABANDONMENT, "d1"), -0.02, 0.000001)
	assert_almost_eq(member.character.flame, 0.5, 0.000001)
	assert_eq(flames.change(member, -0.01, Cause.ABANDONMENT, "d2"), 0.0)
	assert_eq(member.history.size(), 1)


func test_a_change_of_nothing_writes_nothing() -> void:
	var member := _member()
	assert_eq(flames.change(member, 0.0, Cause.STAGE_UP, "d1"), 0.0)
	assert_eq(member.history.size(), 0)


func test_the_history_keeps_the_latest_twenty_with_cause_and_direction() -> void:
	var member := _member()
	for day in range(25):
		flames.change(member, 0.01 if day % 2 == 0 else -0.01, Cause.STAGE_UP if day % 2 == 0 else Cause.INJURY, "d%d" % day)
	assert_eq(member.history.size(), 20)
	assert_eq(member.history[19].cause, Cause.STAGE_UP, "day 24, the latest")
	assert_true(member.history[19].rose)
	assert_eq(member.history[0].cause, Cause.INJURY, "day 5, the oldest kept")
	assert_false(member.history[0].rose)


# --- constancy and abandonment --------------------------------------------------

func test_a_whole_day_of_cultivating_feeds_the_flame() -> void:
	var member := _member()
	life.advance(member, DAY - 1.0, home)
	assert_eq(member.character.flame, 1.0)
	life.advance(member, 1.0, home)
	assert_almost_eq(member.character.flame, 1.01, 0.000001)
	assert_eq(_causes(member), [Cause.CONSTANCY] as Array[int])
	assert_eq(member.cultivating_seconds, 0.0)


func test_the_disciplined_gain_double_and_the_lazy_nothing() -> void:
	var disciplined := _member(1, Task.CULTIVATE, [Trait.DISCIPLINED, Trait.PATIENT])
	var lazy := _member(2, Task.CULTIVATE, [Trait.LAZY, Trait.PATIENT])
	life.advance_all(home, DAY, "d1")
	assert_almost_eq(disciplined.character.flame, 1.02, 0.000001)
	assert_eq(lazy.character.flame, 1.0)
	assert_eq(lazy.history.size(), 0)


func test_three_days_of_work_cost_nothing_and_every_day_after_weakens_the_flame() -> void:
	var member := _member(1, Task.FIELDS)
	for day in range(3):
		life.advance_all(home, DAY, "d%d" % day)
	assert_eq(member.character.flame, 1.0)
	assert_eq(member.working_days, 3)
	life.advance_all(home, DAY, "d3")
	assert_almost_eq(member.character.flame, 0.99, 0.000001, "the fourth day")
	life.advance_all(home, DAY, "d4")
	assert_almost_eq(member.character.flame, 0.98, 0.000001)
	assert_eq(_causes(member), [Cause.ABANDONMENT, Cause.ABANDONMENT] as Array[int])


func test_a_whole_day_of_cultivating_ends_the_run_of_days_at_work() -> void:
	var member := _member(1, Task.FIELDS)
	life.advance_all(home, 3.5 * DAY, "d1")
	assert_eq(member.working_days, 3)
	member.task = Task.CULTIVATE
	life.advance_all(home, DAY / 2.0, "d2")
	member.task = Task.FIELDS
	life.advance_all(home, DAY / 2.0, "d3")
	assert_almost_eq(member.character.flame, 0.99, 0.000001, "half a day of rest does not end the run")
	member.task = Task.CULTIVATE
	life.advance_all(home, DAY / 2.0, "d4")
	assert_eq(member.working_days, 0, "the two halves make the whole day")
	assert_almost_eq(member.character.flame, 1.0, 0.000001, "and the day of constancy pays")
	member.task = Task.FIELDS
	life.advance_all(home, 3.0 * DAY, "d5")
	assert_almost_eq(member.character.flame, 1.0, 0.000001, "the run starts from zero")


func test_who_cannot_advance_counts_no_days() -> void:
	cultivation = Cultivation.new(TestTables.with_empty_second_realm(), rules)
	life = _life(SeededDice.new(7))
	var elder := _member(1, Task.HALL)
	elder.character.realm_order = 2
	elder.character.stage = 1
	elder.character.pace = 1.0
	elder.character.qi = 0.0
	assert_eq(cultivation.stage_cost(elder.character), 0, "a realm without content")
	life.advance_all(home, 10.0 * DAY, "d1")
	assert_eq(elder.character.flame, 1.0)
	assert_eq(elder.working_days, 0)


func test_the_child_counts_no_days() -> void:
	var child := _member()
	child.cultivates = false
	life.advance_all(home, 3.0 * DAY, "d1")
	assert_eq(child.character.flame, 1.0)


func test_one_long_step_and_many_short_ones_count_the_same_days() -> void:
	var flamed: Array[float] = []
	for steps: int in [1, 7, 500]:
		home = GameState.new()
		var cultivating := _member(1, Task.CULTIVATE)
		var working := _member(2, Task.VEIN)
		for step in range(steps):
			# The same day, so the cap is the same however time is cut.
			_life(SeededDice.new(7)).advance_all(home, 6.0 * DAY / steps, "d1")
		flamed.append(cultivating.character.flame * 1000.0 + working.character.flame)
		assert_almost_eq(cultivating.character.flame, 1.05, 0.000001, "six days, capped at 0.05")
		assert_almost_eq(working.character.flame, 0.97, 0.000001, "days 4, 5 and 6")
		assert_almost_eq(home.stones, 6.0 * 24.0 * 2.0, 0.0001)
	assert_almost_eq(flamed[0], flamed[1], 0.000001)
	assert_almost_eq(flamed[0], flamed[2], 0.000001)


# --- stages --------------------------------------------------------------------

func test_rising_a_stage_feeds_the_flame_and_the_ambitious_gain_double() -> void:
	var plain := _member(1)
	var ambitious := _member(2, Task.CULTIVATE, [Trait.AMBITIOUS, Trait.PATIENT])
	for member: FamilyMember in [plain, ambitious]:
		member.character.stage = 1
		member.character.pace = 1.0
		member.character.qi = 99.0
	var total := life.advance_all(home, 60.0, "d1")
	assert_eq(plain.character.stage, 2)
	assert_almost_eq(plain.character.flame, 1.02, 0.000001)
	assert_almost_eq(ambitious.character.flame, 1.04, 0.000001)
	assert_eq(_causes(plain), [Cause.STAGE_UP] as Array[int])
	assert_eq(total.flames_rose, 2)
	assert_true(total.anything_happened())


func test_the_new_flame_speeds_up_the_rest_of_the_step() -> void:
	var member := _member()
	member.character.stage = 1
	member.character.pace = 1.0
	member.character.qi = 0.0
	var before := cultivation.qi_per_hour(member.character)
	life.advance(member, HOUR, home, null, "d1")
	assert_eq(member.character.stage, 2)
	# The pace of the new stage was rolled too: it is taken out to compare.
	assert_almost_eq(cultivation.qi_per_hour(member.character) / member.character.pace, before * 1.02, 0.0001)


func test_a_generous_relative_lifts_the_young_when_rising() -> void:
	var generous := _member(1, Task.CULTIVATE, [Trait.GENEROUS, Trait.PATIENT])
	var youth := _member(2)
	youth.role = Role.YOUTH
	var adult := _member(3)
	generous.character.stage = 1
	generous.character.pace = 1.0
	generous.character.qi = 99.0
	var total := life.advance_all(home, 60.0, "d1")
	assert_almost_eq(youth.character.flame, 1.01, 0.000001)
	assert_eq(_causes(youth), [Cause.GENEROUS_KIN] as Array[int])
	assert_eq(adult.character.flame, 1.0)
	assert_almost_eq(generous.character.flame, 1.02, 0.000001, "nothing extra for themselves")
	assert_eq(total.flames_rose, 2)


func test_the_envious_resent_the_rise_of_someone_of_their_generation() -> void:
	var riser := _member(1)
	var envious := _member(2, Task.CULTIVATE, [Trait.ENVIOUS, Trait.PATIENT])
	var envious_elder := _member(3, Task.CULTIVATE, [Trait.ENVIOUS, Trait.PATIENT])
	envious_elder.role = Role.UNCLE
	riser.character.stage = 1
	riser.character.pace = 1.0
	riser.character.qi = 99.0
	var total := life.advance_all(home, 60.0, "d1")
	assert_almost_eq(envious.character.flame, 0.99, 0.000001)
	assert_eq(_causes(envious), [Cause.ENVY] as Array[int])
	assert_eq(envious_elder.character.flame, 1.0, "another generation")
	assert_eq(total.flames_fell, 1)


func test_the_envious_who_rose_in_the_same_stretch_resent_nothing() -> void:
	var riser := _member(1)
	var envious := _member(2, Task.CULTIVATE, [Trait.ENVIOUS, Trait.PATIENT])
	for member in [riser, envious]:
		member.character.stage = 1
		member.character.pace = 1.0
		member.character.qi = 99.0
	life.advance_all(home, 60.0, "d1")
	assert_almost_eq(envious.character.flame, 1.02, 0.000001, "only their own rise")
	assert_false(_causes(envious).has(Cause.ENVY))


func test_the_envious_do_not_resent_their_own_rise() -> void:
	var envious := _member(1, Task.CULTIVATE, [Trait.ENVIOUS, Trait.PATIENT])
	envious.character.stage = 1
	envious.character.pace = 1.0
	envious.character.qi = 99.0
	life.advance_all(home, 60.0, "d1")
	assert_almost_eq(envious.character.flame, 1.02, 0.000001)


# --- injuries and danger ---------------------------------------------------------

func test_an_injury_at_work_weakens_the_flame_but_not_of_the_reckless() -> void:
	var plain := _member(1, Task.GUARD)
	var reckless := _member(2, Task.GUARD, [Trait.RECKLESS, Trait.LOYAL])
	var hurting := _life(FixedDice.new([0.0, 0.0]))
	var total := hurting.advance_all(home, HOUR, "d1")
	assert_true(plain.character.is_injured())
	assert_true(reckless.character.is_injured())
	assert_almost_eq(plain.character.flame, 0.99, 0.000001)
	assert_eq(_causes(plain), [Cause.INJURY] as Array[int])
	assert_eq(reckless.character.flame, 1.0)
	assert_eq(total.flames_fell, 1)


func test_the_prudent_mind_being_sent_to_danger() -> void:
	game.start()
	game.state.character.stage = 3
	var prudent := game.state.member(4)
	prudent.traits = [Trait.PRUDENT, Trait.LOYAL]
	var other := game.state.member(5)
	other.traits = [Trait.PATIENT, Trait.LOYAL]
	var flame := prudent.character.flame
	var other_flame := other.character.flame
	game.assign_task(4, Task.FIELDS)
	assert_eq(prudent.character.flame, flame, "no risk in the fields")
	game.assign_task(4, Task.MOUNTAINS)
	assert_almost_eq(prudent.character.flame, flame - 0.02, 0.000001)
	assert_eq(prudent.history[-1].cause, Cause.SENT_TO_DANGER)
	game.assign_task(4, Task.MOUNTAINS)
	assert_almost_eq(prudent.character.flame, flame - 0.02, 0.000001, "the same task again changes nothing")
	game.assign_task(5, Task.GUARD)
	assert_eq(other.character.flame, other_flame)


func test_a_refused_task_costs_the_prudent_nothing() -> void:
	game.start()
	game.state.character.stage = 2
	var prudent := game.state.member(4)
	prudent.traits = [Trait.PRUDENT, Trait.LOYAL]
	var flame := prudent.character.flame
	assert_eq(game.assign_task(4, Task.GUARD), TaskRules.Refusal.CLOSED)
	assert_eq(prudent.character.flame, flame)


# --- the player seen by the family -------------------------------------------------

func _youths_and_others() -> Array:
	var youths: Array[FamilyMember] = []
	var others: Array[FamilyMember] = []
	for member in game.state.family:
		if member.role == Role.YOUTH:
			youths.append(member)
		else:
			others.append(member)
	return [youths, others]


# Nobody advances or counts days by themselves: only what they see matters.
func _still_family() -> void:
	for member in game.state.family:
		member.character.realm_order = 2
		member.character.stage = 1
		member.character.pace = 1.0
		member.character.qi = 0.0
		member.character.flame = 1.0


func test_the_young_take_heart_when_the_player_rises_a_stage() -> void:
	game.start()
	_still_family()
	game.state.character.qi = 99.99
	game.tick(60.0)
	assert_eq(game.state.character.stage, 2)
	var groups := _youths_and_others()
	assert_gt(groups[0].size(), 0)
	for youth: FamilyMember in groups[0]:
		assert_almost_eq(youth.character.flame, 1.01, 0.000001)
		assert_eq(youth.history[-1].cause, Cause.LEADER_STAGE_UP)
	for other: FamilyMember in groups[1]:
		assert_eq(other.character.flame, 1.0)


func test_the_young_take_heart_also_for_the_stages_risen_while_away() -> void:
	game.start()
	_still_family()
	game.state.character.qi = 0.0
	game.save_now()
	clock.pass_seconds(4.0 * HOUR)
	var later := _game(9)
	var report := later.start()
	assert_gt(report.summary.stages_gained, 1)
	for member in later.state.family:
		if member.role == Role.YOUTH:
			assert_almost_eq(member.character.flame, 1.0 + 0.01 * report.summary.stages_gained, 0.000001)


func test_everyone_sees_the_player_break_through() -> void:
	game.start()
	_still_family()
	var player := game.state.character
	player.stage = 9
	player.qi = game.stage_cost()
	game.state.stones = 100.0
	game.state.roots = 9
	player_dice.rolls = [0.99]
	assert_false(game.attempt_breakthrough().success)
	for member in game.state.family:
		assert_eq(member.character.flame, 1.0, "a failure lifts nobody")
	player.injury_seconds_left = 0.0
	player_dice.rolls = [0.99, 0.0]
	assert_true(game.attempt_breakthrough().success)
	for member in game.state.family:
		assert_almost_eq(member.character.flame, 1.03, 0.000001)
		assert_eq(member.history[-1].cause, Cause.BREAKTHROUGH_SEEN)


# --- recognition -----------------------------------------------------------------

func test_recognising_a_relative_feeds_their_flame_and_their_loyalty() -> void:
	game.start()
	var member := game.state.member(4)
	member.traits = [Trait.PATIENT, Trait.LOYAL]
	member.loyalty = 60.0
	var flame := member.character.flame
	assert_eq(game.recognition_refusal(4), Refusal.NONE)
	assert_eq(game.recognize(4), Refusal.NONE)
	assert_almost_eq(member.character.flame, flame + 0.02, 0.000001)
	assert_eq(member.loyalty, 62.0)
	assert_eq(member.history[-1].cause, Cause.RECOGNITION)
	assert_true(member.history[-1].rose)


func test_the_proud_gain_double_from_recognition() -> void:
	game.start()
	var member := game.state.member(4)
	member.traits = [Trait.PROUD, Trait.LOYAL]
	var flame := member.character.flame
	game.recognize(4)
	assert_almost_eq(member.character.flame, flame + 0.04, 0.000001)


func test_the_loyal_never_fall_below_forty() -> void:
	var member := FamilyMember.new()
	member.traits = [FamilyMember.Trait.LOYAL]
	member.loyalty = 45.0
	member.change_loyalty(-10.0)
	assert_eq(member.loyalty, 40.0)
	member.change_loyalty(-10.0)
	assert_eq(member.loyalty, 40.0)
	member.change_loyalty(5.0)
	assert_eq(member.loyalty, 45.0)


func test_a_loyal_relative_already_below_forty_does_not_jump_up_nor_fall() -> void:
	var member := FamilyMember.new()
	member.traits = [FamilyMember.Trait.LOYAL]
	member.loyalty = 30.0
	member.change_loyalty(-10.0)
	assert_eq(member.loyalty, 30.0)


func test_the_others_can_fall_to_zero_and_nobody_above_a_hundred() -> void:
	var member := FamilyMember.new()
	member.loyalty = 5.0
	member.change_loyalty(-10.0)
	assert_eq(member.loyalty, 0.0)
	member.change_loyalty(150.0)
	assert_eq(member.loyalty, 100.0)


func test_loyalty_stops_at_one_hundred() -> void:
	game.start()
	game.state.member(4).loyalty = 99.5
	game.recognize(4)
	assert_eq(game.state.member(4).loyalty, 100.0)


func test_a_flame_that_grew_all_it_could_today_cannot_be_recognised() -> void:
	game.start()
	var member := game.state.member(4)
	member.flame_day = clock.today()
	member.flame_up_today = 0.05
	var loyalty := member.loyalty
	assert_eq(game.recognition_refusal(4), Refusal.FLAME_FULL_TODAY)
	assert_eq(game.recognize(4), Refusal.FLAME_FULL_TODAY)
	assert_eq(member.loyalty, loyalty)
	assert_eq(game.state.recognized_day, "", "the day's recognition is not spent")
	assert_eq(game.recognize(5), Refusal.NONE, "someone else can still be recognised")


func test_a_flame_with_room_left_today_takes_what_fits() -> void:
	game.start()
	var member := game.state.member(4)
	member.traits = [Trait.PATIENT, Trait.LOYAL]
	member.flame_day = clock.today()
	member.flame_up_today = 0.04
	var flame := member.character.flame
	assert_eq(game.recognize(4), Refusal.NONE)
	assert_almost_eq(member.character.flame, flame + 0.01, 0.000001)
	assert_eq(member.history[-1].cause, Cause.RECOGNITION)


func test_yesterdays_full_flame_does_not_stop_a_recognition_today() -> void:
	game.start()
	var member := game.state.member(4)
	member.flame_day = "2000-01-01"
	member.flame_up_today = 0.05
	assert_eq(game.recognition_refusal(4), Refusal.NONE)


func test_only_one_recognition_a_day() -> void:
	game.start()
	var other := game.state.member(5)
	var flame := other.character.flame
	assert_eq(game.recognize(4), Refusal.NONE)
	assert_eq(game.recognize(5), Refusal.ALREADY_TODAY)
	assert_eq(game.recognize(4), Refusal.ALREADY_TODAY)
	assert_eq(other.character.flame, flame)
	assert_eq(other.history.size(), 0)


func test_never_the_same_relative_two_days_in_a_row() -> void:
	game.start()
	clock.date = "2026-12-31"
	assert_eq(game.recognize(4), Refusal.NONE)
	clock.date = "2027-01-01"
	assert_eq(game.recognition_refusal(4), Refusal.TWO_DAYS_IN_A_ROW)
	assert_eq(game.recognize(4), Refusal.TWO_DAYS_IN_A_ROW)
	assert_eq(game.recognize(5), Refusal.NONE)
	clock.date = "2027-01-02"
	assert_eq(game.recognize(4), Refusal.NONE, "another one came in between")
	clock.date = "2027-01-04"
	assert_eq(game.recognize(4), Refusal.NONE, "a day was skipped")


func test_someone_who_is_not_in_the_family_is_refused() -> void:
	game.start()
	assert_eq(game.recognize(99), Refusal.NOBODY)
	assert_eq(game.recognize(Game.PLAYER), Refusal.NOBODY, "the player does not recognise themselves")


func test_the_child_can_be_recognised_too() -> void:
	game.start()
	for member in game.state.family:
		if not member.cultivates:
			assert_eq(game.recognize(member.id), Refusal.NONE)
			return
	fail_test("the family has no child")


func test_a_recognition_is_saved_at_once() -> void:
	game.start()
	game.recognize(4)
	var flame := game.state.member(4).character.flame
	var later := _game(9)
	later.start()
	# Godot's JSON parser may give back a float one last bit off (about one in
	# six values): what matters is that the recognition was saved.
	assert_almost_eq(later.state.member(4).character.flame, flame, 0.000000001)
	assert_eq(later.recognize(5), Refusal.ALREADY_TODAY)
	assert_eq(later.state.member(4).history[-1].cause, Cause.RECOGNITION)


# --- the save ----------------------------------------------------------------------

func _saved_member() -> GameState:
	var state := GameState.new()
	state.family_name = "Li"
	state.character.name = "Wei"
	state.recognized_day = "2026-12-05"
	state.recognized_member = 1
	var member := FamilyMember.new()
	member.id = 1
	member.traits = [Trait.PATIENT, Trait.LOYAL]
	member.character.name = "Mei"
	member.cultivating_seconds = 1234.5
	member.working_seconds = 777.25
	member.working_days = 5
	member.flame_day = "2026-12-05"
	member.flame_up_today = 0.03
	member.flame_down_today = 0.01
	state.family.append(member)
	flames.change(member, 0.01, Cause.RECOGNITION, "2026-12-05")
	flames.change(member, -0.01, Cause.ENVY, "2026-12-05")
	return state


func _through_text(codec: SaveCodec, state: GameState) -> Dictionary:
	return JSON.parse_string(JSON.stringify(codec.encode(state)))


func test_days_caps_history_and_recognition_survive_the_save() -> void:
	var codec := SaveCodec.new()
	var decoded := codec.decode(_through_text(codec, _saved_member()))
	assert_eq(decoded.errors, PackedStringArray())
	var member := decoded.state.family[0]
	assert_eq(member.cultivating_seconds, 1234.5)
	assert_eq(member.working_seconds, 777.25)
	assert_eq(member.working_days, 5)
	assert_eq(member.flame_day, "2026-12-05")
	assert_almost_eq(member.flame_up_today, 0.04, 0.000001)
	assert_almost_eq(member.flame_down_today, 0.02, 0.000001)
	assert_eq(_causes(member), [Cause.RECOGNITION, Cause.ENVY] as Array[int])
	assert_true(member.history[0].rose)
	assert_false(member.history[1].rose)
	assert_eq(decoded.state.recognized_day, "2026-12-05")
	assert_eq(decoded.state.recognized_member, 1)


func test_causes_are_saved_by_name() -> void:
	var codec := SaveCodec.new()
	var data := _through_text(codec, _saved_member())
	assert_eq(data["family"][0]["history"][0], {"cause": "recognition", "rose": true})


func test_a_version_7_save_starts_with_no_days_and_no_history() -> void:
	var codec := SaveCodec.new()
	var old := _through_text(codec, _saved_member())
	old["version"] = 7
	old.erase("recognized_day")
	old.erase("recognized_member")
	for key: String in ["cultivating_seconds", "working_seconds", "working_days", "flame_day", "flame_up_today", "flame_down_today", "history"]:
		old["family"][0].erase(key)
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	var member := decoded.state.family[0]
	assert_eq(member.history.size(), 0)
	assert_eq(member.working_days, 0)
	assert_eq(member.flame_day, "")
	assert_eq(decoded.state.recognized_member, 0)
	assert_eq(member.character.name, "Mei", "the relative is kept")


func test_broken_flame_values_are_rejected() -> void:
	var codec := SaveCodec.new()
	var good := _through_text(codec, _saved_member())
	var broken: Dictionary[String, Variant] = {
		"cultivating_seconds": -1.0, "working_seconds": 90000.0, "working_days": 1.5,
		"flame_day": 5, "flame_up_today": -0.1, "flame_down_today": "x",
		"history": "none",
	}
	for key: String in broken:
		var data := good.duplicate(true)
		data["family"][0][key] = broken[key]
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), key)
		assert_string_contains(decoded.errors[0], key)
	for entry: Variant in [5, {"cause": "magic", "rose": true}, {"cause": "envy", "rose": 1}, {"rose": true}]:
		var data := good.duplicate(true)
		data["family"][0]["history"] = [entry]
		assert_string_contains(codec.decode(data).errors[0], "'history'")
	for wrong: Variant in [5, null]:
		var data := good.duplicate(true)
		data["recognized_day"] = wrong
		assert_string_contains(codec.decode(data).errors[0], "'recognized_day'")
	var bad_member := good.duplicate(true)
	bad_member["recognized_member"] = -2
	assert_string_contains(codec.decode(bad_member).errors[0], "'recognized_member'")
