extends GutTest
## Phase 4: tasks, what the family produces, the risks of working, healing.

const HOUR := 3600.0
const FOLDER := "user://test_tasks/"
const RULES_FILE := "res://data/tasks.json"
const Task := FamilyMember.Task
const Refusal := TaskRules.Refusal

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var tasks: TaskRules
var building_rules: BuildingRules
var names: NameLists
var cultivation: Cultivation
var dice: FixedDice
var life: FamilyCultivation
var home: GameState
var clock: FixedClock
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
	tasks = TaskRules.load_from_file(RULES_FILE)
	building_rules = BuildingRules.load_from_file("res://data/buildings.json")
	names = NameLists.load_from_file("res://data/names.json")
	cultivation = Cultivation.new(table, rules)
	dice = FixedDice.new()
	life = FamilyCultivation.new(cultivation, family_rules, tasks, Injuries.new(table, rules), dice)
	home = GameState.new()
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	game = Game.new(table, rules, family_rules, names, tasks, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(3))


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file_name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + file_name)


func _worker(task: FamilyMember.Task, stage: int = 5, id: int = 1) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = id
	member.task = task
	member.loyalty = 60.0
	member.character.stage = stage
	home.family.append(member)
	return member


func _raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RULES_FILE))


# Rolls that find nothing and hurt nobody, for that many hours of a task.
func _quiet_hours(hours: int, rolls_per_hour: int) -> void:
	var planned: Array[float] = []
	for _index in range(hours * rolls_per_hour):
		planned.append(0.999)
	dice.rolls = planned
	dice.rolls_made = 0


func _start_with_tasks_open() -> void:
	game.start()
	game.state.character.stage = 3
	# These tests are about tasks: the elders are taken as already obeying.
	# How they are won over is in test_elders.
	for member in game.state.family:
		member.elder = FamilyMember.Elder.NONE


# --- the data file -----------------------------------------------------------

func test_the_real_tasks_file_matches_the_design_document() -> void:
	assert_eq(tasks.errors.size(), 0, "errors: %s" % ", ".join(tasks.errors))
	assert_eq(tasks.working_cultivation_multiplier, 0.5)
	assert_eq(tasks.vein_stones_per_hour, 2.0)
	assert_eq(tasks.fields_herbs_per_hour, 2.0)
	assert_eq(tasks.mountains_herbs_per_hour, 1.0)
	assert_eq(tasks.root_chance_per_hour, 0.06)
	assert_eq(tasks.nest_chance, 0.3)
	assert_eq(tasks.nest_roots_lowest, 2)
	assert_eq(tasks.nest_roots_highest, 3)
	assert_eq(tasks.mountains_injury_chance_per_hour, 0.01)
	assert_eq(tasks.guard_injury_chance_per_hour, 0.005)
	assert_eq(tasks.teach_bonus_by_teachers, [0.2, 0.3] as Array[float])
	assert_eq(tasks.hall_seconds_per_gain, 8.0 * HOUR)
	assert_eq(tasks.heal_cost_herbs, 5.0)
	assert_eq(tasks.start_stones, 5.0)


func test_a_missing_or_empty_tasks_file_is_reported() -> void:
	assert_string_contains(TaskRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	var all := ", ".join(TaskRules.from_dict({}).errors)
	for section: String in ["vein", "fields", "mountains", "guard", "injury_by_trait", "teach", "hall", "yield", "start"]:
		assert_string_contains(all, "'%s' must be an object" % section)


func test_broken_task_numbers_are_reported_with_their_place() -> void:
	var raw := _raw()
	raw["vein"]["stones_per_hour"] = 0
	raw["mountains"]["root_chance_per_hour"] = 1.5
	raw["mountains"]["nest_chance"] = -0.1
	raw["mountains"]["nest_roots"] = [3, 2]
	raw["guard"]["slots"] = 2.5
	raw["teach"]["bonus_by_teachers"] = [0.3, 0.2]
	raw["start"]["stones"] = -1
	raw["working_cultivation_multiplier"] = "half"
	var broken := TaskRules.from_dict(raw)
	var all := ", ".join(broken.errors)
	assert_eq(broken.errors.size(), 8, all)
	assert_string_contains(all, "tasks.vein: 'stones_per_hour'")
	assert_string_contains(all, "tasks.mountains: 'root_chance_per_hour'")
	assert_string_contains(all, "tasks.mountains: 'nest_chance'")
	assert_string_contains(all, "tasks.mountains: 'nest_roots'")
	assert_string_contains(all, "tasks.guard: 'slots'")
	assert_string_contains(all, "tasks.teach: 'bonus_by_teachers'")
	assert_string_contains(all, "tasks.start: 'stones'")
	assert_string_contains(all, "tasks: 'working_cultivation_multiplier'")


func test_slots_follow_the_levels_and_the_rules() -> void:
	assert_eq(tasks.slots(Task.CULTIVATE, home), TaskRules.UNLIMITED)
	assert_eq(tasks.slots(Task.VEIN, home), 1)
	home.vein_level = 3
	assert_eq(tasks.slots(Task.VEIN, home), 3)
	assert_eq(tasks.slots(Task.FIELDS, home), 1)
	assert_eq(tasks.slots(Task.MOUNTAINS, home), 3)
	assert_eq(tasks.slots(Task.GUARD, home), 2)
	assert_eq(tasks.slots(Task.TEACH, home), 2)
	assert_eq(tasks.slots(Task.HALL, home), 1)


# --- working -----------------------------------------------------------------

func test_the_vein_gives_stones_and_the_fields_herbs() -> void:
	_worker(Task.VEIN, 5, 1)
	_worker(Task.FIELDS, 5, 2)
	var advance := life.advance_all(home, 3.0 * HOUR)
	assert_almost_eq(home.stones, 6.0, 0.0001)
	assert_almost_eq(home.herbs, 6.0, 0.0001)
	assert_almost_eq(advance.stones, 6.0, 0.0001)
	assert_almost_eq(advance.herbs, 6.0, 0.0001)
	assert_eq(dice.rolls_made, 0, "safe tasks roll nothing")


func test_someone_with_a_task_cultivates_at_half_speed_and_builds_no_foundation() -> void:
	var worker := _worker(Task.VEIN)
	worker.character.realm_qi_total = 100.0
	worker.character.realm_qi_solid = 100.0
	life.advance_all(home, 2.0 * HOUR)
	assert_almost_eq(worker.character.qi, 100.0, 0.0001)
	assert_almost_eq(worker.character.realm_qi_total, 200.0, 0.0001)
	assert_almost_eq(worker.character.realm_qi_solid, 100.0, 0.0001)
	assert_almost_eq(worker.character.foundation(), 50.0, 0.0001)


func test_someone_who_only_cultivates_produces_nothing() -> void:
	_worker(Task.CULTIVATE)
	var advance := life.advance_all(home, 5.0 * HOUR)
	assert_eq(home.stones, 0.0)
	assert_eq(home.herbs, 0.0)
	assert_false(advance.anything_happened())


func test_the_mountains_give_herbs_and_sometimes_a_root() -> void:
	_worker(Task.MOUNTAINS)
	# Each hour: one roll for the root, one more for a nest when a root is
	# found, one for the injury.
	dice.rolls = [0.5, 0.5, 0.059, 0.99, 0.5, 0.06, 0.5]
	var advance := life.advance_all(home, 3.0 * HOUR)
	assert_almost_eq(home.herbs, 3.0, 0.0001)
	assert_eq(home.roots, 1, "only the roll under 6 % finds one, and it was not a nest")
	assert_eq(advance.roots, 1)
	assert_eq(advance.nests, 0)
	assert_eq(dice.rolls_made, 7)
	assert_true(advance.anything_happened())


func test_a_root_is_sometimes_a_whole_nest() -> void:
	_worker(Task.MOUNTAINS)
	# Each hour: root found, nest or not (under 30 %), its size when it is one
	# (the low half gives 2, the high half 3), and the injury.
	dice.rolls = [0.0, 0.29, 0.49, 0.5, 0.0, 0.0, 0.5, 0.5, 0.0, 0.3, 0.5]
	var advance := life.advance_all(home, HOUR)
	assert_eq(home.roots, 2)
	assert_eq(advance.roots, 2)
	assert_eq(advance.nests, 1)
	advance = life.advance_all(home, HOUR)
	assert_eq(home.roots, 5, "the high half gives 3")
	assert_eq(advance.nests, 1)
	advance = life.advance_all(home, HOUR)
	assert_eq(home.roots, 6, "30 % or more is a single root")
	assert_eq(advance.nests, 0)
	assert_eq(dice.rolls_made, dice.rolls.size())


func test_an_unfinished_hour_rolls_nothing_and_is_remembered() -> void:
	var gatherer := _worker(Task.MOUNTAINS)
	life.advance_all(home, 0.75 * HOUR)
	assert_eq(dice.rolls_made, 0)
	assert_almost_eq(gatherer.task_seconds, 0.75 * HOUR, 0.0001)
	dice.rolls = [0.0, 0.5, 0.5]
	life.advance_all(home, 0.25 * HOUR)
	assert_eq(home.roots, 1)
	assert_eq(gatherer.task_seconds, 0.0)


func test_the_mountains_can_injure() -> void:
	var gatherer := _worker(Task.MOUNTAINS)
	dice.rolls = [0.5, 0.009, 0.5, 0.5]
	var advance := life.advance_all(home, 2.0 * HOUR)
	assert_eq(advance.injured, [1] as Array[int])
	assert_true(gatherer.character.is_injured())
	assert_almost_eq(gatherer.character.injury_seconds_left, 5.0 * HOUR, 0.0001, "injured after the first hour, one more has passed")
	assert_eq(gatherer.character.injury_streak, 1)
	assert_almost_eq(home.herbs, 1.5, 0.0001, "the second hour gave half")
	assert_almost_eq(gatherer.character.qi, 50.0 + 25.0, 0.0001, "half for working, half again for the injury")


func test_guarding_the_valley_only_risks_an_injury() -> void:
	var guard := _worker(Task.GUARD)
	dice.rolls = [0.005, 0.0049]
	var advance := life.advance_all(home, 2.0 * HOUR)
	assert_eq(advance.injured, [1] as Array[int], "0.5 %: the first roll is not under it")
	assert_almost_eq(guard.character.injury_seconds_left, 6.0 * HOUR, 0.0001)
	assert_eq(home.stones + home.herbs, 0.0)
	assert_eq(home.roots, 0)


func test_the_reckless_get_hurt_twice_as_often() -> void:
	var guard := _worker(Task.GUARD)
	guard.traits = [FamilyMember.Trait.RECKLESS]
	dice.rolls = [0.0099]
	life.advance_all(home, HOUR)
	assert_true(guard.character.is_injured(), "1 % instead of 0.5 %")
	assert_almost_eq(tasks.injury_chance_of(guard), 0.01, 0.000001)


func test_the_prudent_get_hurt_half_as_often() -> void:
	var gatherer := _worker(Task.MOUNTAINS)
	gatherer.traits = [FamilyMember.Trait.PRUDENT]
	dice.rolls = [0.5, 0.0051]
	life.advance_all(home, HOUR)
	assert_false(gatherer.character.is_injured(), "0.5 % instead of 1 %")
	assert_almost_eq(tasks.injury_chance_of(gatherer), 0.005, 0.000001)


func test_character_does_not_make_a_safe_task_risky() -> void:
	var cultivator := _worker(Task.VEIN)
	cultivator.traits = [FamilyMember.Trait.RECKLESS]
	assert_eq(tasks.injury_chance_of(cultivator), 0.0)


func test_the_real_trait_risks() -> void:
	assert_eq([tasks.reckless_injury, tasks.prudent_injury], [2.0, 0.5])


func test_the_third_work_injury_in_a_row_drops_a_stage() -> void:
	var gatherer := _worker(Task.MOUNTAINS, 5)
	dice.rolls = [0.5, 0.0, 0.5, 0.0, 0.5, 0.0]
	life.advance_all(home, 3.0 * HOUR)
	assert_eq(gatherer.character.stage, 4)
	assert_eq(gatherer.character.injury_streak, 0)


func test_an_injured_or_disloyal_worker_gives_less() -> void:
	var hurt := _worker(Task.VEIN, 5, 1)
	hurt.character.injury_seconds_left = 100.0 * HOUR
	var sullen := _worker(Task.FIELDS, 5, 2)
	sullen.loyalty = 29.0
	life.advance_all(home, HOUR)
	assert_almost_eq(home.stones, 1.0, 0.0001)
	assert_almost_eq(home.herbs, 1.5, 0.0001)
	sullen.character.injury_seconds_left = 100.0 * HOUR
	assert_almost_eq(tasks.yield_of(sullen), 0.375, 0.0001, "both at once multiply")
	sullen.loyalty = 30.0
	assert_almost_eq(tasks.yield_of(sullen), 0.5, 0.0001, "30 is not below 30")


func test_an_injury_that_heals_midway_slows_only_its_part() -> void:
	var hurt := _worker(Task.VEIN)
	hurt.character.injury_seconds_left = HOUR / 2.0
	life.advance_all(home, HOUR)
	assert_almost_eq(home.stones, 0.5 + 1.0, 0.0001)


func test_one_long_step_equals_many_short_ones_also_at_work() -> void:
	var rolls: Array[float] = []
	var seeded := SeededDice.new(8)
	for _index in range(400):
		rolls.append(seeded.roll())
	var results: Array[GameState] = []
	for steps: int in [1, 40, 4000]:
		var state := GameState.new()
		for task: FamilyMember.Task in [Task.MOUNTAINS, Task.VEIN, Task.HALL]:
			var member := FamilyMember.new()
			member.id = state.family.size() + 1
			member.task = task
			member.loyalty = 50.0
			member.character.stage = 2
			state.family.append(member)
		# One relative at a time, so the dice go to the same one however the time is cut.
		var stepped := FamilyCultivation.new(cultivation, family_rules, tasks, Injuries.new(table, rules), FixedDice.new(rolls.duplicate()))
		for member in state.family:
			for _index in range(steps):
				stepped.advance(member, 40.0 * HOUR / steps, state)
		results.append(state)
	for other: GameState in [results[1], results[2]]:
		assert_almost_eq(other.herbs, results[0].herbs, 0.001)
		assert_almost_eq(other.stones, results[0].stones, 0.001)
		assert_eq(other.roots, results[0].roots)
		assert_almost_eq(other.hall_care_seconds, results[0].hall_care_seconds, 0.01)
		for index in range(3):
			assert_eq(other.family[index].character.stage, results[0].family[index].character.stage)
			assert_almost_eq(other.family[index].character.qi, results[0].family[index].character.qi, 0.001)
			assert_eq(other.family[index].loyalty, results[0].family[index].loyalty)
			assert_almost_eq(other.family[index].character.injury_seconds_left, results[0].family[index].character.injury_seconds_left, 0.01)
	assert_gt(results[0].herbs, 20.0)
	assert_eq(results[0].family[0].loyalty, 55.0, "40 hours of care are five rises")


# --- teaching and the Hall ---------------------------------------------------

func test_teachers_speed_up_only_the_young() -> void:
	var youth := _worker(Task.CULTIVATE, 1, 1)
	youth.role = FamilyMember.Role.YOUTH
	var adult := _worker(Task.CULTIVATE, 5, 2)
	var teacher := _worker(Task.TEACH, 6, 3)
	assert_almost_eq(life.cultivation_multiplier(youth, home), 1.2, 0.0001)
	assert_almost_eq(life.cultivation_multiplier(adult, home), 1.0, 0.0001)
	assert_almost_eq(life.cultivation_multiplier(teacher, home), 0.5, 0.0001)
	_worker(Task.TEACH, 7, 4)
	assert_almost_eq(life.cultivation_multiplier(youth, home), 1.3, 0.0001)
	youth.task = Task.FIELDS
	assert_almost_eq(life.cultivation_multiplier(youth, home), 0.65, 0.0001, "a young worker: half, and taught")
	dice.rolls = [0.5, 0.5, 0.5, 0.5]
	youth.task = Task.CULTIVATE
	life.advance_all(home, HOUR / 2.0)
	assert_almost_eq(youth.character.qi, 65.0, 0.0001)


func test_caring_for_the_hall_raises_everyones_loyalty_every_eight_hours() -> void:
	var keeper := _worker(Task.HALL, 5, 1)
	var other := _worker(Task.CULTIVATE, 5, 2)
	other.loyalty = 99.5
	# In a realm without content nobody rises a stage, so no pace is rolled.
	keeper.character.realm_order = 2
	other.character.realm_order = 2
	life.advance_all(home, 7.9 * HOUR)
	assert_eq(keeper.loyalty, 60.0)
	var advance := life.advance_all(home, 0.1 * HOUR)
	assert_eq(keeper.loyalty, 61.0)
	assert_eq(other.loyalty, 100.0, "never above 100")
	assert_eq(advance.loyalty_gained, 1.0)
	assert_almost_eq(home.hall_care_seconds, 0.0, 0.01)
	life.advance_all(home, 20.0 * HOUR)
	assert_eq(keeper.loyalty, 63.0)
	assert_almost_eq(home.hall_care_seconds, 4.0 * HOUR, 0.01)


func test_the_great_uncle_looks_after_the_hall_from_the_start() -> void:
	game.start()
	assert_eq(game.state.family[0].task, Task.HALL)
	for index in range(1, 11):
		assert_eq(game.state.family[index].task, Task.CULTIVATE)
	assert_eq(game.state.stones, 5.0)
	assert_eq(game.state.herbs, 0.0)
	assert_eq(game.state.roots, 0)


# --- assigning ---------------------------------------------------------------

func test_tasks_are_closed_until_the_third_stage() -> void:
	game.start()
	assert_eq(game.assign_task(4, Task.VEIN), Refusal.CLOSED)
	assert_eq(game.state.family[3].task, Task.CULTIVATE)
	game.state.character.stage = 3
	assert_eq(game.assign_task(4, Task.VEIN), Refusal.NONE)
	assert_eq(game.state.family[3].task, Task.VEIN)


func test_assigning_is_saved_and_starts_the_hour_over() -> void:
	_start_with_tasks_open()
	game.assign_task(4, Task.MOUNTAINS)
	game.state.family[3].task_seconds = 1000.0
	assert_eq(game.assign_task(4, Task.MOUNTAINS), Refusal.NONE, "the same task again changes nothing")
	assert_eq(game.state.family[3].task_seconds, 1000.0)
	game.assign_task(4, Task.GUARD)
	assert_eq(game.state.family[3].task_seconds, 0.0)
	var later := Game.new(table, rules, family_rules, names, tasks, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(9))
	later.start()
	assert_eq(later.state.family[3].task, Task.GUARD)


func test_a_task_has_only_so_many_places() -> void:
	_start_with_tasks_open()
	assert_eq(game.assign_task(4, Task.VEIN), Refusal.NONE)
	assert_eq(game.assign_task(5, Task.VEIN), Refusal.NO_SLOT)
	assert_eq(game.state.family[4].task, Task.CULTIVATE)
	game.state.vein_level = 2
	assert_eq(game.assign_task(5, Task.VEIN), Refusal.NONE)
	assert_eq(game.assign_task(6, Task.HALL), Refusal.NO_SLOT, "the great-uncle is there")
	assert_eq(game.assign_task(1, Task.CULTIVATE), Refusal.NONE)
	assert_eq(game.assign_task(6, Task.HALL), Refusal.NONE)
	for id: int in [2, 3, 7]:
		assert_eq(game.assign_task(id, Task.MOUNTAINS), Refusal.NONE)
	assert_eq(game.assign_task(8, Task.MOUNTAINS), Refusal.NO_SLOT)
	assert_eq(game.assign_task(8, Task.CULTIVATE), Refusal.NONE, "cultivating has no limit")


func test_the_child_and_nobody_cannot_be_given_a_task() -> void:
	_start_with_tasks_open()
	assert_eq(game.assign_task(11, Task.FIELDS), Refusal.CANNOT_WORK)
	assert_eq(game.assign_task(99, Task.FIELDS), Refusal.NOBODY)
	assert_eq(game.assign_task(Game.PLAYER, Task.FIELDS), Refusal.NOBODY, "the player always cultivates")


func test_only_those_well_above_the_young_can_teach() -> void:
	_start_with_tasks_open()
	# Youths start at stages 1, 2 and 2; adults at 3, 4, 5 and 6.
	assert_eq(game.assign_task(8, Task.TEACH), Refusal.CANNOT_TEACH, "a youth does not teach")
	assert_eq(game.assign_task(4, Task.TEACH), Refusal.CANNOT_TEACH, "stage 3 is one above the best youth")
	assert_eq(game.assign_task(5, Task.TEACH), Refusal.NONE, "stage 4 is two above")
	assert_eq(game.assign_task(1, Task.TEACH), Refusal.NONE, "the great-uncle is far above")
	assert_eq(game.assign_task(2, Task.TEACH), Refusal.NO_SLOT)
	game.state.family[8].character.stage = 6
	assert_eq(game.state.family[4].task, Task.TEACH, "a teacher stays when a youth catches up")
	game.assign_task(5, Task.CULTIVATE)
	assert_eq(game.assign_task(5, Task.TEACH), Refusal.CANNOT_TEACH, "but cannot come back to it")


# --- healing -----------------------------------------------------------------

# --- baths for the relatives --------------------------------------------------

func test_a_bath_speeds_a_relative_up_by_half_for_two_hours_and_no_longer() -> void:
	var bathed := _worker(Task.CULTIVATE, 9, 1)
	var plain := _worker(Task.CULTIVATE, 9, 2)
	for member in [bathed, plain]:
		member.character.stage = 5
		member.character.qi = 0.0
		member.character.pace = 1.0
	bathed.bath_seconds_left = 2.0 * HOUR
	life.advance_all(home, 3.0 * HOUR)
	assert_almost_eq(plain.character.qi, 300.0, 0.0001)
	assert_almost_eq(bathed.character.qi, 2.0 * 150.0 + 100.0, 0.0001, "two hours at 150, one at 100")
	assert_eq(bathed.bath_seconds_left, 0.0)


func test_a_bath_helps_a_relative_at_work_too() -> void:
	var worker := _worker(Task.VEIN)
	worker.character.stage = 5
	worker.character.qi = 0.0
	worker.character.pace = 1.0
	worker.bath_seconds_left = HOUR
	life.advance_all(home, HOUR)
	assert_almost_eq(worker.character.qi, 50.0 * 1.5, 0.0001)
	assert_almost_eq(home.stones, 2.0, 0.0001, "the bath does not change what work gives")


func test_one_long_step_and_many_short_ones_bathe_a_relative_the_same() -> void:
	var results: Array[float] = []
	for steps in [1, 70]:
		home = GameState.new()
		var member := _worker(Task.CULTIVATE)
		member.character.qi = 0.0
		member.character.pace = 1.0
		member.bath_seconds_left = 2.0 * HOUR
		for _i in range(steps):
			life.advance_all(home, 3.0 * HOUR / steps)
		results.append(member.character.qi)
	assert_almost_eq(results[0], results[1], 0.001)


func test_a_bath_runs_out_during_hours_that_do_not_count() -> void:
	var member := _worker(Task.CULTIVATE)
	member.bath_seconds_left = 2.0 * HOUR
	life.rest_all(home.family, 1.5 * HOUR)
	assert_almost_eq(member.bath_seconds_left, 0.5 * HOUR, 0.0001)


func test_a_bath_does_not_change_the_progress_report() -> void:
	var member := _worker(Task.CULTIVATE)
	member.character.stage = 9
	member.character.qi = 0.0
	member.character.pace = 1.0
	member.bath_seconds_left = 2.0 * HOUR
	life.advance_all(home, 24.0 * HOUR)
	assert_eq(member.character.stage, 9, "no rise, so no new pace is rolled")
	assert_almost_eq(member.report_share, 1.0, 0.0001, "it compares against someone in the same bath")


func test_the_player_bathes_a_relative_with_the_family_herbs() -> void:
	_start_with_tasks_open()
	var adult := game.state.family[4]
	assert_eq(game.bath_refusal(adult.id), Refusal.CLOSED, "baths open at the sixth stage")
	game.state.character.stage = 6
	assert_eq(game.bathe(adult.id), Refusal.NOT_ENOUGH_HERBS)
	game.state.herbs = 25.0
	assert_eq(game.bathe(adult.id), Refusal.NONE)
	assert_eq(game.state.herbs, 15.0)
	assert_eq(adult.bath_seconds_left, 2.0 * HOUR)
	assert_eq(game.bathe(adult.id), Refusal.BATH_ACTIVE)
	assert_eq(game.bathe(game.state.family[5].id), Refusal.NONE, "another relative can bathe at the same time")
	assert_eq(game.state.herbs, 5.0)
	assert_eq(game.bath_refusal(), Refusal.NOT_ENOUGH_HERBS, "the player's bath uses the same herbs")


func test_nobody_and_who_does_not_cultivate_cannot_be_bathed() -> void:
	_start_with_tasks_open()
	game.state.character.stage = 6
	game.state.herbs = 50.0
	assert_eq(game.bathe(999), Refusal.NOBODY)
	assert_eq(game.bathe(Game.PLAYER), Refusal.NOBODY, "the player takes their own bath")
	var still := game.state.family[4]
	still.cultivates = false
	assert_eq(game.bathe(still.id), Refusal.CANNOT_WORK)
	assert_eq(game.state.herbs, 50.0)


func test_a_relatives_bath_is_saved_at_once_and_survives_the_save() -> void:
	_start_with_tasks_open()
	game.state.character.stage = 6
	game.state.herbs = 10.0
	var adult := game.state.family[4]
	for member in game.state.family:
		member.character.pace = 1.0
	game.bathe(adult.id)
	var loaded := store.load().state
	assert_eq(loaded.member(adult.id).bath_seconds_left, 2.0 * HOUR)
	assert_eq(loaded.herbs, 0.0)


func test_herbs_heal_an_injury_at_once() -> void:
	game.start()
	var adult := game.state.family[4]
	adult.character.injury_seconds_left = 5.0 * HOUR
	adult.character.injury_streak = 2
	assert_eq(game.heal(adult.id), Refusal.NOT_ENOUGH_HERBS)
	assert_true(adult.character.is_injured())
	game.state.herbs = 12.0
	assert_eq(game.heal(adult.id), Refusal.NONE)
	assert_false(adult.character.is_injured())
	assert_eq(game.state.herbs, 7.0)
	assert_eq(adult.character.injury_streak, 2, "the streak is not forgiven")
	assert_eq(game.heal(adult.id), Refusal.NOT_INJURED)
	assert_eq(game.state.herbs, 7.0)
	assert_eq(game.heal(99), Refusal.NOBODY)


func test_the_player_can_be_healed_too() -> void:
	game.start()
	game.state.herbs = 5.0
	assert_eq(game.heal(Game.PLAYER), Refusal.NOT_INJURED)
	game.state.character.injury_seconds_left = HOUR
	assert_eq(game.heal(Game.PLAYER), Refusal.NONE)
	assert_false(game.state.character.is_injured())
	assert_eq(game.state.herbs, 0.0)
	var later := Game.new(table, rules, family_rules, names, tasks, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(9))
	later.start()
	assert_eq(later.state.herbs, 0.0, "healing is saved at once")


# --- through the game --------------------------------------------------------

func test_the_family_works_while_the_game_is_open_and_closed() -> void:
	_start_with_tasks_open()
	game.assign_task(4, Task.VEIN)
	game.assign_task(5, Task.FIELDS)
	game.tick(1800.0)
	assert_almost_eq(game.state.stones, 6.0, 0.0001)
	assert_almost_eq(game.state.herbs, 1.0, 0.0001)
	game.save_now()
	clock.pass_seconds(20.0 * HOUR)
	var later := Game.new(table, rules, family_rules, names, tasks, building_rules, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(9))
	var report := later.start()
	assert_almost_eq(later.state.stones, 6.0 + 16.0, 0.0001, "only eight hours count")
	assert_almost_eq(report.summary.family.stones, 16.0, 0.0001)
	assert_almost_eq(report.summary.family.herbs, 16.0, 0.0001)


func test_a_root_found_or_a_work_injury_saves_right_away() -> void:
	_start_with_tasks_open()
	game.assign_task(4, Task.VEIN)
	# The moment of the story that comes with the third stage saves: it is
	# let in first.
	game.tick(0.001)
	assert_false(game.tick(10.0).saved, "plain work waits for the autosave")
	var found := FamilyAdvance.new()
	found.roots = 1
	assert_true(found.anything_happened())
	var hurt := FamilyAdvance.new()
	hurt.injured.append(4)
	assert_true(hurt.anything_happened())


# --- the save ----------------------------------------------------------------

func test_resources_and_tasks_survive_the_save() -> void:
	var codec := SaveCodec.new()
	home.stones = 12.75
	home.herbs = 3.5
	home.roots = 2
	home.vein_level = 2
	home.fields_level = 3
	home.hall_care_seconds = 1234.5
	var worker := _worker(Task.MOUNTAINS)
	worker.task_seconds = 777.25
	worker.traits = [FamilyMember.Trait.LOYAL, FamilyMember.Trait.PROUD]
	worker.character.name = "Bo"
	var decoded := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(home))))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	var back := decoded.state
	assert_eq([back.stones, back.herbs, back.roots, back.vein_level, back.fields_level, back.hall_care_seconds], [12.75, 3.5, 2, 2, 3, 1234.5])
	assert_eq(back.family[0].task, Task.MOUNTAINS)
	assert_eq(back.family[0].task_seconds, 777.25)
	assert_eq(codec.encode(home)["family"][0]["task"], "mountains")


func test_a_version_5_save_gets_the_starting_stones_and_the_hall_keeper() -> void:
	var codec := SaveCodec.new()
	var elder := _worker(Task.HALL, 2, 1)
	elder.role = FamilyMember.Role.GREAT_UNCLE
	elder.traits = [FamilyMember.Trait.LOYAL, FamilyMember.Trait.PROUD]
	var adult := _worker(Task.VEIN, 4, 2)
	adult.traits = [FamilyMember.Trait.LOYAL, FamilyMember.Trait.PROUD]
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(home)))
	old["version"] = 5
	for key: String in ["stones", "herbs", "roots", "vein_level", "fields_level", "hall_care_seconds"]:
		old.erase(key)
	for member: Dictionary in old["family"]:
		member.erase("task")
		member.erase("task_seconds")
	var decoded := codec.decode(old)
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.stones, 5.0)
	assert_eq(decoded.state.vein_level, 1)
	assert_eq(decoded.state.family[0].task, Task.HALL)
	assert_eq(decoded.state.family[1].task, Task.CULTIVATE)


func test_impossible_resources_and_tasks_are_rejected() -> void:
	var codec := SaveCodec.new()
	var worker := _worker(Task.VEIN)
	worker.traits = [FamilyMember.Trait.LOYAL, FamilyMember.Trait.PROUD]
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(home)))
	data["stones"] = -1
	data["herbs"] = "many"
	data["roots"] = 1.5
	data["vein_level"] = 0
	data.erase("fields_level")
	data["hall_care_seconds"] = -5
	data["family"][0]["task"] = "sleep"
	data["family"][0]["task_seconds"] = 3601
	var decoded := codec.decode(data)
	var all := "\n".join(decoded.errors)
	assert_eq(decoded.errors.size(), 8, all)
	for field: String in ["'stones'", "'herbs'", "'roots'", "'vein_level'", "'fields_level'", "'hall_care_seconds'", "family[0]: 'task'", "family[0]: 'task_seconds'"]:
		assert_string_contains(all, field)
