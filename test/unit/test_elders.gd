extends GutTest
## Phase 7: power in marks, the player's authority, and the elders who have
## to be won over.

const HOUR := 3600.0
const FOLDER := "user://test_elders/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Elder := FamilyMember.Elder
const Pact := FamilyMember.Pact
const Standing := Elders.Standing
const Refusal := Elders.Refusal

var table: RealmTable
var rules: GameRules
var power: PowerRules
var authority_rules: AuthorityRules
var clock: FixedClock
var store: SaveStore
var game: Game
var lower: FamilyMember
var higher: FamilyMember
var great: FamilyMember


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	power = PowerRules.load_from_file("res://data/power.json")
	authority_rules = AuthorityRules.load_from_file("res://data/authority.json")
	# These tests are about how the rules work: their stories are written for
	# these demands, whatever the tuning of data/authority.json says.
	authority_rules.demands[Elder.LOWER_UNCLE] = 30.0
	authority_rules.demands[Elder.HIGHER_UNCLE] = 40.0
	authority_rules.demands[Elder.GREAT_UNCLE] = 55.0
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	game = _game(3)
	game.start()
	for member in game.state.family:
		# Plain characters: the traits that change the demand are tested apart.
		member.traits = [Trait.PATIENT, Trait.GENEROUS]
		match member.elder:
			Elder.LOWER_UNCLE:
				lower = member
			Elder.HIGHER_UNCLE:
				higher = member
			Elder.GREAT_UNCLE:
				great = member


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	for file_name in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + file_name)


func _game(seed_number: int) -> Game:
	return Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), power, authority_rules, EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(seed_number))


func _stage(stage: int) -> void:
	game.state.character.stage = stage


# --- power ----------------------------------------------------------------------

func test_the_tables_load_without_errors() -> void:
	assert_eq(power.errors, PackedStringArray())
	assert_eq(authority_rules.errors, PackedStringArray())


func test_the_marks_of_each_stage_are_the_ones_of_the_design() -> void:
	var first: Array[int] = [10, 13, 16, 20, 24, 31, 38, 48, 60]
	for stage in range(1, 10):
		assert_eq(power.base_power(1, stage), first[stage - 1], "stage %d" % stage)
		assert_eq(power.base_power(2, stage), first[stage - 1] * 10, "second realm, stage %d" % stage)


func test_an_injury_takes_thirty_percent_of_the_power() -> void:
	var character := Character.new()
	character.stage = 9
	assert_eq(power.power_of(character), 60)
	character.injury_seconds_left = HOUR
	assert_eq(power.power_of(character), 42)


func test_the_family_starts_with_the_power_of_the_design() -> void:
	assert_eq(game.family_power(), 353)
	assert_eq(game.power_of(Game.PLAYER), 10)
	assert_eq(game.power_of(great.id), 130)
	assert_eq(game.power_of(lower.id), 38)
	assert_eq(game.power_of(higher.id), 48)
	assert_eq(game.power_of(99), 0)


func test_the_child_adds_no_power() -> void:
	var before := game.family_power()
	for member in game.state.family:
		if not member.cultivates:
			member.character.stage = 9
	assert_eq(game.family_power(), before)


func test_broken_power_tables_are_reported() -> void:
	assert_string_contains(PowerRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	for key: String in ["first_stage_marks", "stage_growth", "realm_growth", "injured_multiplier"]:
		for wrong: Variant in [0, -1, "x", null]:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/power.json"))
			data[key] = wrong
			assert_string_contains(PowerRules.from_dict(data).errors[0], "'%s'" % key)
	assert_string_contains(PowerRules.from_dict({"first_stage_marks": 10, "stage_growth": 1.25, "realm_growth": 10, "injured_multiplier": 1.5}).errors[0], "up to 1")


func test_broken_authority_tables_are_reported() -> void:
	assert_string_contains(AuthorityRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/authority.json"))
	for section: String in ["legitimacy", "power", "achievements", "favors", "dealing", "elders", "traits", "standing", "ways"]:
		var data := good.duplicate(true)
		data.erase(section)
		var broken := AuthorityRules.from_dict(data)
		assert_eq(broken.errors.size(), 1, section)
		assert_string_contains(broken.errors[0], "'%s' must be an object" % section)
	var no_demand := good.duplicate(true)
	no_demand["elders"].erase("great_uncle")
	assert_string_contains(AuthorityRules.from_dict(no_demand).errors[0], "'great_uncle'")
	var no_floor := good.duplicate(true)
	no_floor.erase("lowest_demand")
	assert_string_contains(AuthorityRules.from_dict(no_floor).errors[0], "'lowest_demand'")
	var negative_trait := good.duplicate(true)
	negative_trait["traits"]["loyal"] = "x"
	assert_string_contains(AuthorityRules.from_dict(negative_trait).errors[0], "'loyal'")


# --- authority --------------------------------------------------------------------

func test_the_player_starts_with_seventeen_of_authority() -> void:
	var report := game.authority()
	assert_eq(report.legitimacy, 15.0)
	assert_eq(report.power, 2.0)
	assert_eq(report.achievements, 0.0)
	assert_eq(report.favors, 0.0)
	assert_eq(report.dealing, 0.0)
	assert_eq(report.total(), 17.0)


func test_each_stage_gives_two_of_power_and_dropping_one_takes_them_back() -> void:
	_stage(9)
	assert_eq(game.authority().power, 18.0)
	_stage(5)
	assert_eq(game.authority().power, 10.0)
	game.state.character.realm_order = 3
	assert_eq(game.authority().power, 25.0, "never above its part")


func test_repairing_the_hall_gives_legitimacy() -> void:
	game.state.hall_repaired = true
	assert_eq(game.authority().legitimacy, 20.0)


func test_each_building_level_is_an_achievement_up_to_eight() -> void:
	game.state.vein_level = 2
	game.state.meditation_level = 1
	assert_eq(game.authority().achievements, 2.0)
	game.state.vein_level = 3
	game.state.fields_level = 3
	game.state.meditation_level = 3
	assert_eq(game.authority().achievements, 7.0)
	game.state.hall_repaired = true
	assert_eq(game.authority().achievements, 8.0, "everything built, the Hall repaired too: the eight can be reached")
	game.state.meditation_level = 9
	assert_eq(game.authority().achievements, 8.0, "and never passed")


func test_repairing_the_hall_counts_as_building() -> void:
	game.state.hall_repaired = true
	assert_eq(game.authority().achievements, 1.0)


func test_dealing_counts_up_to_its_part_and_never_below_zero() -> void:
	game.state.dealing = 40.0
	assert_eq(game.authority().dealing, 15.0)
	game.state.dealing = 0.0
	assert_eq(game.authority().dealing, 0.0)


# --- what each elder demands ---------------------------------------------------------

func test_the_uncle_who_is_further_along_is_the_one_of_the_vein() -> void:
	assert_eq(lower.character.stage, 7)
	assert_eq(higher.character.stage, 8)
	assert_eq(great.role, FamilyMember.Role.GREAT_UNCLE)
	var others := 0
	for member in game.state.family:
		if member.elder == Elder.NONE:
			others += 1
	assert_eq(others, game.state.family.size() - 3)


func test_who_is_who_does_not_change_when_the_uncles_advance() -> void:
	lower.character.stage = 9
	game.save_now()
	var later := _game(9)
	later.start()
	assert_eq(later.state.member(lower.id).elder, Elder.LOWER_UNCLE)
	assert_eq(later.state.member(higher.id).elder, Elder.HIGHER_UNCLE)


func test_each_elder_demands_what_the_design_says() -> void:
	var tuned := AuthorityRules.load_from_file("res://data/authority.json")
	assert_eq(tuned.errors, PackedStringArray())
	assert_eq(tuned.demands[Elder.LOWER_UNCLE], 40.0)
	assert_eq(tuned.demands[Elder.HIGHER_UNCLE], 50.0)
	assert_eq(tuned.demands[Elder.GREAT_UNCLE], 65.0)


func test_each_elder_demands_what_the_table_gives_him() -> void:
	assert_eq(game.elder_demand(lower.id), 30.0)
	assert_eq(game.elder_demand(higher.id), 40.0)
	assert_eq(game.elder_demand(great.id), 55.0)
	assert_eq(game.elder_demand(4), 0.0, "an adult demands nothing")
	assert_eq(game.elder_demand(99), 0.0)


func test_character_changes_the_demand() -> void:
	great.traits = [Trait.LOYAL, Trait.PATIENT]
	assert_eq(game.elder_demand(great.id), 45.0)
	great.traits = [Trait.PROUD, Trait.PATIENT]
	assert_eq(game.elder_demand(great.id), 65.0)
	great.traits = [Trait.AMBITIOUS, Trait.PROUD]
	assert_eq(game.elder_demand(great.id), 70.0)
	great.traits = [Trait.ENVIOUS, Trait.LAZY]
	assert_eq(game.elder_demand(great.id), 55.0)


func test_the_three_standings() -> void:
	# Authority 17 at the start.
	assert_eq(game.elder_standing(lower.id), Standing.REFUSES, "13 short")
	_stage(3)
	assert_eq(game.elder_standing(lower.id), Standing.HALFWAY, "9 short")
	game.state.dealing = 3.0
	assert_eq(game.elder_standing(lower.id), Standing.HALFWAY, "6 short")
	game.state.dealing = 9.0
	assert_eq(game.elder_standing(lower.id), Standing.OBEYS, "exactly what he demands")
	assert_eq(game.elder_standing(higher.id), Standing.HALFWAY, "exactly 10 short")
	assert_eq(game.elder_standing(great.id), Standing.REFUSES)
	assert_eq(game.elder_standing(4), Standing.OBEYS, "an adult always obeys")


func test_an_elder_can_go_back_to_a_worse_standing() -> void:
	_stage(8)
	assert_eq(game.elder_standing(lower.id), Standing.OBEYS, "authority 31 against 30")
	_stage(1)
	assert_eq(game.elder_standing(lower.id), Standing.REFUSES)


func test_an_elder_who_refuses_does_not_change_task() -> void:
	_stage(3)
	assert_eq(game.elder_standing(higher.id), Standing.REFUSES)
	assert_eq(game.assign_task(higher.id, Task.FIELDS), TaskRules.Refusal.ELDER_REFUSES)
	assert_eq(higher.task, Task.CULTIVATE)
	assert_eq(game.assign_task(higher.id, Task.CULTIVATE), TaskRules.Refusal.NONE, "the task he already has")
	assert_eq(game.elder_standing(lower.id), Standing.HALFWAY)
	assert_eq(game.assign_task(lower.id, Task.FIELDS), TaskRules.Refusal.NONE, "halfway, he accepts")


func test_an_elder_who_does_not_fully_obey_yields_half() -> void:
	_stage(3)
	game.assign_task(lower.id, Task.FIELDS)
	game.assign_task(4, Task.VEIN)
	game.state.stones = 0.0
	game.tick(HOUR)
	assert_almost_eq(game.state.herbs, 1.0, 0.0001, "halfway: half of 2")
	assert_almost_eq(game.state.stones, 2.0, 0.0001, "the adult yields whole")
	game.state.dealing = 9.0
	assert_eq(game.elder_standing(lower.id), Standing.OBEYS)
	game.tick(HOUR)
	assert_almost_eq(game.state.herbs, 3.0, 0.0001)


func test_the_great_uncle_cares_for_the_hall_at_half_until_he_obeys() -> void:
	assert_eq(great.task, Task.HALL)
	game.tick(8.0 * HOUR)
	assert_almost_eq(game.state.hall_care_seconds, 4.0 * HOUR, 0.001)


# --- the five ways ---------------------------------------------------------------------

func test_reaching_an_uncles_stage_lowers_his_demand_for_good() -> void:
	_stage(6)
	game.tick(0.001)
	assert_false(lower.demonstrated)
	_stage(7)
	game.tick(0.001)
	assert_true(lower.demonstrated)
	assert_false(higher.demonstrated)
	assert_eq(game.elder_demand(lower.id), 20.0)
	_stage(4)
	lower.character.stage = 9
	game.tick(0.001)
	assert_eq(game.elder_demand(lower.id), 20.0, "it stays even if he gets ahead again")


func test_reaching_the_great_uncle_proves_nothing_to_him() -> void:
	game.state.character.realm_order = 2
	_stage(5)
	game.tick(0.001)
	assert_false(great.demonstrated)
	assert_true(higher.demonstrated)


func test_the_great_uncle_shares_the_goal_with_the_hall_repaired_at_stage_seven() -> void:
	_stage(7)
	assert_false(game.shares_goal(great.id))
	game.state.hall_repaired = true
	assert_true(game.shares_goal(great.id))
	assert_eq(game.elder_demand(great.id), 45.0)
	assert_false(game.shares_goal(higher.id), "only the great-uncle")
	_stage(6)
	game.state.progress_peak = 6
	assert_false(game.shares_goal(great.id))
	game.state.progress_peak = 7
	assert_true(game.shares_goal(great.id), "having been there is enough")


func test_dealing_with_the_elders_is_closed_until_the_fifth_stage() -> void:
	_stage(4)
	assert_eq(game.talk(great.id), Refusal.CLOSED)
	assert_eq(game.make_pact(higher.id), Refusal.CLOSED)
	assert_eq(great.talks, 0)
	_stage(5)
	assert_eq(game.talk_refusal(great.id), Refusal.NONE)


func test_one_conversation_a_day_with_each_elder() -> void:
	_stage(5)
	assert_eq(game.talk(great.id), Refusal.NONE)
	assert_eq(game.talk(great.id), Refusal.ALREADY_TODAY)
	assert_eq(game.talk(lower.id), Refusal.NONE, "each elder has his own day")
	assert_eq(game.talk(4), Refusal.NOT_AN_ELDER)
	assert_eq(game.talk(99), Refusal.NOT_AN_ELDER)
	assert_eq(great.talks, 1)


func test_every_three_conversations_lower_the_demand_by_two_up_to_six() -> void:
	_stage(5)
	var expected: Array[float] = [55.0, 55.0, 53.0, 53.0, 53.0, 51.0, 51.0, 51.0, 49.0]
	for day in range(9):
		clock.date = "2026-12-%02d" % (day + 1)
		assert_eq(game.talk(great.id), Refusal.NONE)
		assert_eq(game.elder_demand(great.id), expected[day], "after %d talks" % (day + 1))
	assert_eq(game.elder_bond(great.id), 6.0)
	clock.date = "2026-12-20"
	assert_eq(game.talk(great.id), Refusal.NOTHING_MORE)
	assert_eq(great.talks, 9)


func test_a_conversation_is_saved_at_once() -> void:
	_stage(5)
	game.talk(great.id)
	var later := _game(9)
	later.start()
	assert_eq(later.state.member(great.id).talks, 1)
	assert_eq(later.talk(great.id), Refusal.ALREADY_TODAY)


func test_healing_an_elder_leaves_him_owing_a_favor() -> void:
	game.state.herbs = 20.0
	great.character.injury_seconds_left = HOUR
	game.heal(great.id)
	assert_true(great.favor_owed)
	assert_eq(game.authority().favors, 5.0)
	great.character.injury_seconds_left = HOUR
	game.heal(great.id)
	assert_eq(game.authority().favors, 5.0, "one favor for each elder")
	lower.character.injury_seconds_left = HOUR
	game.heal(lower.id)
	assert_eq(game.authority().favors, 10.0)


func test_healing_someone_else_is_no_favor() -> void:
	game.state.herbs = 20.0
	var adult := game.state.member(4)
	adult.character.injury_seconds_left = HOUR
	game.heal(adult.id)
	game.state.character.injury_seconds_left = HOUR
	game.heal(Game.PLAYER)
	assert_false(adult.favor_owed)
	assert_eq(game.authority().favors, 0.0)


func test_a_heal_that_was_refused_is_no_favor() -> void:
	great.character.injury_seconds_left = HOUR
	assert_eq(game.heal(great.id), TaskRules.Refusal.NOT_ENOUGH_HERBS)
	assert_false(great.favor_owed)


# --- the pact of the vein -------------------------------------------------------------

func test_only_the_higher_uncle_offers_the_pact() -> void:
	_stage(5)
	assert_eq(game.pact_refusal(higher.id), Refusal.NONE)
	assert_eq(game.pact_refusal(lower.id), Refusal.NOT_OFFERED)
	assert_eq(game.pact_refusal(great.id), Refusal.NOT_OFFERED)
	assert_eq(game.pact_refusal(4), Refusal.NOT_AN_ELDER)


func test_the_pact_puts_him_in_the_vein_and_lowers_his_demand() -> void:
	_stage(5)
	assert_eq(game.make_pact(higher.id), Refusal.NONE)
	assert_eq(higher.pact, Pact.KEPT)
	assert_eq(higher.task, Task.VEIN)
	assert_eq(game.elder_demand(higher.id), 30.0)
	assert_eq(game.make_pact(higher.id), Refusal.NOT_OFFERED, "it is made once")


func test_the_pact_is_made_even_when_he_refuses_orders() -> void:
	_stage(5)
	game.state.hall_repaired = false
	lower.character.stage = 9
	higher.traits = [Trait.PROUD, Trait.PATIENT]
	assert_eq(game.elder_standing(higher.id), Standing.REFUSES)
	assert_eq(game.make_pact(higher.id), Refusal.NONE, "it is what he wants")


func test_the_pact_needs_a_free_place_in_the_vein() -> void:
	_stage(5)
	game.assign_task(4, Task.VEIN)
	assert_eq(game.make_pact(higher.id), Refusal.NO_SLOT)
	assert_eq(higher.pact, Pact.NONE)
	game.state.vein_level = 2
	assert_eq(game.make_pact(higher.id), Refusal.NONE)


func test_moving_him_from_the_vein_breaks_the_pact_for_good() -> void:
	_stage(9)
	game.state.dealing = 5.0
	game.make_pact(higher.id)
	assert_true(game.would_break_pact(higher.id, Task.FIELDS))
	assert_false(game.would_break_pact(higher.id, Task.VEIN))
	assert_false(game.would_break_pact(lower.id, Task.FIELDS))
	assert_eq(game.assign_task(higher.id, Task.VEIN), TaskRules.Refusal.NONE)
	assert_eq(higher.pact, Pact.KEPT, "the same task breaks nothing")
	assert_eq(game.assign_task(higher.id, Task.FIELDS), TaskRules.Refusal.NONE)
	assert_eq(higher.pact, Pact.BROKEN)
	assert_eq(game.state.dealing, 2.0)
	# 40, minus 10 for having reached his stage, plus 15.
	game.tick(0.001)
	assert_eq(game.elder_demand(higher.id), 45.0)
	game.assign_task(higher.id, Task.VEIN)
	assert_eq(higher.pact, Pact.BROKEN, "going back does not mend it")
	assert_eq(game.make_pact(higher.id), Refusal.NOT_OFFERED)


func test_breaking_the_pact_never_takes_dealing_below_zero() -> void:
	_stage(9)
	game.state.dealing = 1.0
	game.make_pact(higher.id)
	game.assign_task(higher.id, Task.CULTIVATE)
	assert_eq(game.state.dealing, 0.0)


func test_dealing_is_stored_no_higher_than_its_top_so_breaking_the_pact_always_shows() -> void:
	_stage(9)
	game.state.dealing = 15.0
	game.make_pact(higher.id)
	game.assign_task(higher.id, Task.CULTIVATE)
	assert_eq(game.state.dealing, 12.0)
	assert_eq(game.authority().dealing, 12.0)


func test_changing_the_dealing_stays_between_zero_and_fifteen() -> void:
	var elders := Elders.new(AuthorityRules.load_from_file("res://data/authority.json"))
	game.state.dealing = 14.0
	elders.change_dealing(game.state, 3.0)
	assert_eq(game.state.dealing, 15.0)
	elders.change_dealing(game.state, -20.0)
	assert_eq(game.state.dealing, 0.0)


func test_a_move_that_is_refused_breaks_nothing() -> void:
	_stage(9)
	game.make_pact(higher.id)
	for id: int in [4, 5, 6]:
		game.assign_task(id, Task.MOUNTAINS)
	assert_eq(game.assign_task(higher.id, Task.MOUNTAINS), TaskRules.Refusal.NO_SLOT)
	assert_eq(higher.pact, Pact.KEPT)
	assert_eq(higher.task, Task.VEIN)


func test_the_ways_add_up_and_the_demand_never_goes_below_ten() -> void:
	_stage(8)
	game.tick(0.001)
	lower.traits = [Trait.LOYAL, Trait.PATIENT]
	lower.talks = 9
	assert_eq(game.elder_demand(lower.id), 10.0, "30 - 10 - 10 - 6 would be 4")
	higher.talks = 3
	game.make_pact(higher.id)
	assert_eq(game.elder_demand(higher.id), 18.0, "40 - 10 - 10 - 2")


# --- the save --------------------------------------------------------------------------

func test_everything_about_the_elders_survives_the_save() -> void:
	_stage(8)
	game.tick(0.001)
	game.make_pact(higher.id)
	game.talk(great.id)
	great.favor_owed = true
	game.state.dealing = 4.0
	game.save_now()
	var later := _game(9)
	later.start()
	var again := later.state.member(higher.id)
	assert_eq(again.pact, Pact.KEPT)
	assert_true(again.demonstrated)
	assert_eq(again.elder, Elder.HIGHER_UNCLE)
	assert_true(later.state.member(great.id).favor_owed)
	assert_eq(later.state.member(great.id).talked_day, clock.date)
	assert_eq(later.state.dealing, 4.0)


func test_a_version_8_save_gets_its_elders_named_when_opened() -> void:
	game.save_now()
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	old["version"] = 8
	old.erase("dealing")
	for member: Dictionary in old["family"]:
		for key: String in ["elder", "demonstrated", "pact", "favor_owed", "talks", "talked_day"]:
			member.erase(key)
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var later := _game(9)
	var report := later.start()
	assert_eq(report.problems, PackedStringArray())
	assert_eq(later.state.member(lower.id).elder, Elder.LOWER_UNCLE)
	assert_eq(later.state.member(higher.id).elder, Elder.HIGHER_UNCLE)
	assert_eq(later.state.member(great.id).elder, Elder.GREAT_UNCLE)
	assert_eq(later.state.dealing, 0.0)
	assert_eq(later.state.member(great.id).talks, 0)


func test_broken_elder_values_are_rejected() -> void:
	var codec := SaveCodec.new()
	var good: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	var broken: Dictionary[String, Variant] = {
		"elder": "king", "pact": 3, "demonstrated": "yes", "favor_owed": 1, "talks": -1, "talked_day": 7,
	}
	for key: String in broken:
		var data := good.duplicate(true)
		data["family"][0][key] = broken[key]
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), key)
		assert_string_contains(decoded.errors[0], key)
	var no_dealing := good.duplicate(true)
	no_dealing["dealing"] = -1
	assert_string_contains(codec.decode(no_dealing).errors[0], "'dealing'")
