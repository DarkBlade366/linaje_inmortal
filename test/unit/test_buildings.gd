extends GutTest
## Phase 5: the family's buildings, bought with stones.

const HOUR := 3600.0
const FOLDER := "user://test_buildings/"
const RULES_FILE := "res://data/buildings.json"
const Building := BuildingRules.Building
const Refusal := BuildingRules.Refusal
const Task := FamilyMember.Task

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var tasks: TaskRules
var buildings: BuildingRules
var names: NameLists
var clock: FixedClock
var store: SaveStore
var game: Game


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	tasks = TaskRules.load_from_file("res://data/tasks.json")
	buildings = BuildingRules.load_from_file(RULES_FILE)
	names = NameLists.load_from_file("res://data/names.json")
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	game = _game(3)


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file_name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + file_name)


func _game(seed_number: int) -> Game:
	return Game.new(table, rules, family_rules, names, tasks, buildings, FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(seed_number))


func _start_with_buildings_open(stones: float = 0.0) -> void:
	game.start()
	game.state.character.stage = 4
	game.state.stones = stones


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RULES_FILE))


# --- the table ---------------------------------------------------------------

func test_the_table_of_the_game_loads_without_errors() -> void:
	assert_eq(buildings.errors, PackedStringArray())
	assert_true(buildings.is_valid())


func test_the_costs_are_the_ones_of_the_design() -> void:
	assert_eq(buildings.vein_costs, [15.0, 40.0] as Array[float])
	assert_eq(buildings.fields_costs, [10.0, 30.0] as Array[float])
	assert_eq(buildings.meditation_costs, [10.0, 25.0, 50.0] as Array[float])
	assert_eq(buildings.hall_repair_cost, 20.0)


func test_buying_everything_costs_two_hundred_stones() -> void:
	var state := GameState.new()
	state.stones = 1000.0
	for building: int in Building.values():
		while buildings.improve(building, state):
			pass
	assert_almost_eq(1000.0 - state.stones, 200.0, 0.0001)
	for building: int in Building.values():
		assert_true(buildings.is_finished(building, state))


func test_a_missing_file_is_reported() -> void:
	var missing := BuildingRules.load_from_file("res://data/nothing.json")
	assert_false(missing.is_valid())
	assert_string_contains(missing.errors[0], "file not found")


func test_a_missing_section_is_reported_once() -> void:
	for section: String in ["vein", "fields", "meditation", "hall"]:
		var data := _data()
		data.erase(section)
		var broken := BuildingRules.from_dict(data)
		assert_false(broken.is_valid(), section)
		assert_string_contains(broken.errors[0], "'%s' must be an object" % section)


func test_costs_must_be_numbers_above_zero_that_never_go_down() -> void:
	for wrong: Variant in [[], "ten", [10, 5], [0, 5], [10, "x"], null]:
		var data := _data()
		data["vein"]["upgrade_costs"] = wrong
		var broken := BuildingRules.from_dict(data)
		assert_false(broken.is_valid(), str(wrong))
		assert_string_contains(broken.errors[0], "buildings.vein: 'upgrade_costs'")


func test_the_meditation_hall_needs_one_bonus_for_each_level() -> void:
	var data := _data()
	data["meditation"]["qi_bonus_by_level"] = [0.1, 0.2]
	var broken := BuildingRules.from_dict(data)
	assert_string_contains(broken.errors[0], "equally long")


func test_the_repair_cost_must_be_above_zero() -> void:
	for wrong: Variant in [0, -3, "x", null]:
		var data := _data()
		data["hall"]["repair_cost"] = wrong
		assert_string_contains(BuildingRules.from_dict(data).errors[0], "'repair_cost'")


# --- levels and costs ---------------------------------------------------------

func test_a_new_game_has_the_vein_and_the_fields_and_nothing_else() -> void:
	game.start()
	assert_eq(game.building_level(Building.VEIN), 1)
	assert_eq(game.building_level(Building.FIELDS), 1)
	assert_eq(game.building_level(Building.MEDITATION), 0)
	assert_eq(game.building_level(Building.HALL), 0)
	assert_eq(game.building_max_level(Building.VEIN), 3)
	assert_eq(game.building_max_level(Building.FIELDS), 3)
	assert_eq(game.building_max_level(Building.MEDITATION), 3)
	assert_eq(game.building_max_level(Building.HALL), 1)
	assert_eq(game.building_cost(Building.VEIN), 15.0)
	assert_eq(game.building_cost(Building.FIELDS), 10.0)
	assert_eq(game.building_cost(Building.MEDITATION), 10.0)
	assert_eq(game.building_cost(Building.HALL), 20.0)


func test_buildings_stay_closed_until_the_fourth_stage() -> void:
	game.start()
	game.state.character.stage = 3
	game.state.stones = 500.0
	assert_eq(game.improve_refusal(Building.VEIN), Refusal.CLOSED)
	assert_eq(game.improve(Building.VEIN), Refusal.CLOSED)
	assert_eq(game.state.stones, 500.0)
	assert_eq(game.state.vein_level, 1)
	game.state.character.stage = 4
	assert_eq(game.improve_refusal(Building.VEIN), Refusal.NONE)


func test_without_enough_stones_nothing_is_built_or_spent() -> void:
	_start_with_buildings_open(14.9)
	assert_eq(game.improve(Building.VEIN), Refusal.NOT_ENOUGH_STONES)
	assert_eq(game.state.vein_level, 1)
	assert_eq(game.state.stones, 14.9)


func test_the_exact_stones_are_enough_and_leave_none() -> void:
	_start_with_buildings_open(15.0)
	assert_eq(game.improve(Building.VEIN), Refusal.NONE)
	assert_eq(game.state.vein_level, 2)
	assert_eq(game.state.stones, 0.0)
	assert_eq(game.building_cost(Building.VEIN), 40.0)


func test_each_building_goes_up_one_level_at_a_time_until_it_is_finished() -> void:
	_start_with_buildings_open(1000.0)
	var spent: Dictionary[int, Array] = {
		Building.VEIN: [15.0, 40.0],
		Building.FIELDS: [10.0, 30.0],
		Building.MEDITATION: [10.0, 25.0, 50.0],
		Building.HALL: [20.0],
	}
	for building: int in spent:
		for cost: float in spent[building]:
			var before := game.state.stones
			var level := game.building_level(building)
			assert_eq(game.improve(building), Refusal.NONE)
			assert_almost_eq(before - game.state.stones, cost, 0.0001)
			assert_eq(game.building_level(building), level + 1)
		var left := game.state.stones
		assert_eq(game.improve(building), Refusal.FINISHED)
		assert_eq(game.improve_refusal(building), Refusal.FINISHED)
		assert_eq(game.building_cost(building), 0.0)
		assert_eq(game.state.stones, left)
	assert_true(game.state.hall_repaired)


func test_a_building_is_saved_the_moment_it_is_built() -> void:
	_start_with_buildings_open(100.0)
	game.improve(Building.MEDITATION)
	game.improve(Building.HALL)
	var later := _game(9)
	later.start()
	assert_eq(later.state.meditation_level, 1)
	assert_true(later.state.hall_repaired)
	assert_almost_eq(later.state.stones, 70.0, 0.0001)


func test_a_game_that_cannot_be_played_builds_nothing() -> void:
	game.start()
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1))
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var blocked := _game(9)
	blocked.start()
	assert_true(blocked.is_blocked())
	blocked.state.character.stage = 4
	blocked.state.stones = 100.0
	assert_eq(blocked.improve(Building.VEIN), Refusal.CLOSED)
	assert_eq(blocked.state.stones, 100.0)


# --- what they give -----------------------------------------------------------

func test_each_level_of_the_vein_and_the_fields_adds_a_place_to_work() -> void:
	_start_with_buildings_open(1000.0)
	assert_eq(game.task_slots(Task.VEIN), 1)
	assert_eq(game.assign_task(4, Task.VEIN), TaskRules.Refusal.NONE)
	assert_eq(game.assign_task(5, Task.VEIN), TaskRules.Refusal.NO_SLOT)
	game.improve(Building.VEIN)
	assert_eq(game.task_slots(Task.VEIN), 2)
	assert_eq(game.assign_task(5, Task.VEIN), TaskRules.Refusal.NONE)
	game.improve(Building.FIELDS)
	game.improve(Building.FIELDS)
	assert_eq(game.task_slots(Task.FIELDS), 3)


func test_two_in_the_vein_bring_twice_the_stones() -> void:
	_start_with_buildings_open(15.0)
	game.improve(Building.VEIN)
	game.assign_task(4, Task.VEIN)
	game.assign_task(5, Task.VEIN)
	game.tick(HOUR)
	assert_almost_eq(game.state.stones, 4.0, 0.0001)


func test_the_meditation_hall_speeds_up_the_player() -> void:
	_start_with_buildings_open(1000.0)
	var plain := game.session.qi_per_hour()
	for bonus: float in [0.1, 0.2, 0.3]:
		game.improve(Building.MEDITATION)
		assert_almost_eq(game.session.qi_per_hour(), plain * (1.0 + bonus), 0.0001)
		assert_almost_eq(game.meditation_bonus(game.state.meditation_level), bonus, 0.0001)
	assert_eq(game.meditation_bonus(0), 0.0)


func test_the_player_gathers_that_much_more_qi_while_playing() -> void:
	_start_with_buildings_open(10.0)
	var before := game.state.character.qi
	var plain := game.tick(60.0).advance.qi_gained
	game.improve(Building.MEDITATION)
	var faster := game.tick(60.0).advance.qi_gained
	assert_almost_eq(faster, plain * 1.1, 0.0001)
	assert_almost_eq(game.state.character.qi - before, plain * 2.1, 0.0001)


func test_the_meditation_hall_speeds_up_the_relatives_also_the_ones_who_work() -> void:
	_start_with_buildings_open(10.0)
	var cultivating := game.state.member(4)
	var working := game.state.member(5)
	game.assign_task(5, Task.FIELDS)
	var plain := game.cultivation_multiplier(cultivating)
	var plain_working := game.cultivation_multiplier(working)
	assert_almost_eq(plain_working, plain * 0.5, 0.0001)
	game.improve(Building.MEDITATION)
	assert_almost_eq(game.cultivation_multiplier(cultivating), plain * 1.1, 0.0001)
	assert_almost_eq(game.cultivation_multiplier(working), plain_working * 1.1, 0.0001)


func test_the_meditation_hall_counts_while_the_game_is_closed() -> void:
	_start_with_buildings_open(10.0)
	game.state.character.qi = 0.0
	game.save_now()
	clock.pass_seconds(600.0)
	var plain := _game(9).start().summary.qi_gained
	var again := _game(9)
	again.start()
	again.state.character.stage = 4
	again.state.character.qi = 0.0
	again.state.stones = 10.0
	again.improve(Building.MEDITATION)
	clock.pass_seconds(600.0)
	var faster := _game(9).start().summary.qi_gained
	assert_gt(plain, 0.0)
	assert_almost_eq(faster, plain * 1.1, 0.0001)


func test_one_long_step_and_many_short_ones_give_the_same_with_the_hall_built() -> void:
	var qi: Array[float] = []
	for steps: int in [1, 60]:
		_clear()
		var one := _game(5)
		one.start()
		one.state.character.stage = 4
		one.state.character.qi = 0.0
		one.state.stones = 35.0
		one.improve(Building.MEDITATION)
		one.improve(Building.MEDITATION)
		for _step in range(steps):
			one.tick(HOUR / steps)
		qi.append(one.state.character.qi + 1000.0 * one.state.character.stage)
	assert_almost_eq(qi[0], qi[1], 0.0001)


# --- the save ------------------------------------------------------------------

func test_buildings_survive_the_save() -> void:
	var codec := SaveCodec.new()
	var state := GameState.new()
	state.family_name = "Li"
	state.character.name = "Wei"
	state.meditation_level = 2
	state.hall_repaired = true
	var decoded := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(state))))
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.meditation_level, 2)
	assert_true(decoded.state.hall_repaired)


func test_a_version_6_save_has_no_meditation_hall_and_a_run_down_hall() -> void:
	var codec := SaveCodec.new()
	var state := GameState.new()
	state.family_name = "Li"
	state.character.name = "Wei"
	state.stones = 33.0
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	old["version"] = 6
	old.erase("meditation_level")
	old.erase("hall_repaired")
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.meditation_level, 0)
	assert_false(decoded.state.hall_repaired)
	assert_eq(decoded.state.stones, 33.0, "what the family owned is kept")


func test_broken_building_values_are_rejected() -> void:
	var codec := SaveCodec.new()
	var state := GameState.new()
	state.family_name = "Li"
	state.character.name = "Wei"
	var good: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	for wrong: Variant in [-1, 1.5, "two", null]:
		var data := good.duplicate(true)
		data["meditation_level"] = wrong
		assert_string_contains(codec.decode(data).errors[0], "'meditation_level'")
	for wrong: Variant in [1, "yes", null]:
		var data := good.duplicate(true)
		data["hall_repaired"] = wrong
		assert_string_contains(codec.decode(data).errors[0], "'hall_repaired'")
