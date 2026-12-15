extends GutTest
## Phase 3, step 2: relatives cultivate on their own, each stage at its pace.

const HOUR := 3600.0

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var cultivation: Cultivation
var task_rules: TaskRules
var dice: FixedDice
var family: FamilyCultivation


func before_each() -> void:
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	# These tests are about how the rules work: the relatives go at the plain
	# pace here, whatever the tuning of data/family.json says.
	family_rules.kin_speed = 1.0
	task_rules = TaskRules.load_from_file("res://data/tasks.json")
	cultivation = Cultivation.new(table, rules)
	dice = FixedDice.new()
	family = FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), dice)


func _member(stage: int = 1, qi: float = 0.0) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = 1
	member.character.stage = stage
	member.character.qi = qi
	return member


func _cost(stage: int) -> float:
	return table.realm(1).stage(stage).qi_cost


# Rolls for [param stages] stage rises, all giving the same pace.
func _plan_paces(stages: int, roll: float = 0.5) -> void:
	var planned: Array[float] = []
	for _index in range(stages * 2):
		planned.append(roll)
	dice.rolls = planned


# --- speed -------------------------------------------------------------------

func test_the_pace_multiplies_the_speed() -> void:
	var member := _member()
	member.character.talent = Character.Talent.CLEAR
	member.character.flame = 1.2
	member.character.pace = 0.8
	assert_almost_eq(cultivation.qi_per_hour(member.character), 100.0 * 1.15 * 1.2 * 0.8, 0.0001)


func test_the_player_goes_at_pace_one() -> void:
	assert_eq(Character.new().pace, 1.0)
	assert_almost_eq(cultivation.qi_per_hour(Character.new()), 100.0, 0.0001)


func test_the_relatives_go_slower_than_the_player_in_the_real_tables() -> void:
	var tuned := FamilyRules.load_from_file("res://data/family.json")
	assert_eq(tuned.errors, PackedStringArray())
	assert_eq(tuned.kin_speed, 0.6)
	var slow := FamilyCultivation.new(cultivation, tuned, task_rules, Injuries.new(table, rules), dice)
	var member := _member()
	slow.advance(member, HOUR / 2.0)
	assert_almost_eq(member.character.qi, 30.0, 0.0001, "100 an hour for the player, 60 for them")
	assert_almost_eq(slow.cultivation_multiplier(member, GameState.new()), 0.6, 0.0001)


func test_tables_that_do_not_say_it_leave_the_relatives_at_the_plain_pace() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/family.json"))
	data.erase("kin_speed")
	var plain := FamilyRules.from_dict(data)
	assert_eq(plain.errors, PackedStringArray())
	assert_eq(plain.kin_speed, 1.0)


func test_a_speed_of_the_relatives_that_makes_no_sense_is_reported() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/family.json"))
	for wrong: Variant in [0, -0.5, 1.5, "fast", null]:
		var data := good.duplicate(true)
		data["kin_speed"] = wrong
		var broken := FamilyRules.from_dict(data)
		assert_eq(broken.errors.size(), 1, str(wrong))
		assert_string_contains(broken.errors[0], "'kin_speed'")


func test_a_relative_gathers_qi_alone() -> void:
	var member := _member()
	var result := family.advance(member, HOUR / 2.0)
	assert_almost_eq(member.character.qi, 50.0, 0.0001)
	assert_almost_eq(result.qi_gained, 50.0, 0.0001)
	assert_eq(result.stages_gained, 0)
	assert_eq(dice.rolls_made, 0, "no stage rose, no pace was rolled")


func test_zero_or_negative_time_does_nothing() -> void:
	var member := _member(3, 10.0)
	family.advance(member, 0.0)
	family.advance(member, -50.0)
	assert_eq(member.character.qi, 10.0)


# --- rising and the pace -----------------------------------------------------

func test_rising_a_stage_rolls_the_pace_of_the_next_one() -> void:
	var member := _member()
	dice.rolls = [0.0, 0.5]
	var result := family.advance(member, HOUR)
	assert_eq(member.character.stage, 2)
	assert_eq(result.stages_gained, 1)
	assert_almost_eq(member.character.qi, 0.0, 0.0001, "exactly one hour pays for stage 1")
	assert_eq(dice.rolls_made, 2)
	# Stage 2 goes from 0.875 to 1.1375: a quarter of the way up the low side.
	assert_almost_eq(member.character.pace, 0.875 + 0.125 * 0.5, 0.0001)


func test_the_new_pace_applies_from_the_moment_the_stage_rises() -> void:
	var member := _member()
	dice.rolls = [0.0, 0.0]
	family.advance(member, 2.0 * HOUR)
	assert_eq(member.character.stage, 2)
	assert_almost_eq(member.character.qi, 87.5, 0.0001, "the second hour went at pace 0.875, the lowest of stage 2")


func test_a_long_time_rises_several_stages_each_with_its_own_roll() -> void:
	var member := _member()
	_plan_paces(3)
	var needed := (_cost(1) + _cost(2) + _cost(3)) / 100.0 * HOUR
	var result := family.advance(member, needed + HOUR / 4.0)
	assert_eq(member.character.stage, 4)
	assert_eq(result.stages_gained, 3)
	assert_eq(dice.rolls_made, 6)
	assert_almost_eq(member.character.qi, 25.0, 0.0001)


func test_one_long_step_equals_many_short_ones() -> void:
	var rolls: Array[float] = [0.1, 0.2, 0.9, 0.8, 0.3, 0.3, 0.7, 0.99, 0.5, 0.1, 0.0, 0.4, 0.6, 0.6, 0.2, 0.2]
	var results: Array[Character] = []
	for steps: int in [1, 60, 7200]:
		var member := _member()
		member.character.flame = 1.1
		var step_dice := FixedDice.new(rolls.duplicate())
		var stepped := FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), step_dice)
		for _index in range(steps):
			stepped.advance(member, 40.0 * HOUR / steps)
		results.append(member.character)
	for other in [results[1], results[2]]:
		assert_eq(other.stage, results[0].stage)
		assert_almost_eq(other.qi, results[0].qi, 0.001)
		assert_eq(other.pace, results[0].pace)
		assert_almost_eq(other.realm_qi_total, results[0].realm_qi_total, 0.001)
	assert_gt(results[0].stage, 4, "the stretch was long enough to rise several stages")


func test_a_relative_stops_at_the_peak_of_the_realm() -> void:
	var member := _member(9, _cost(9) - 50.0)
	var result := family.advance(member, 100.0 * HOUR)
	assert_eq(member.character.stage, 9)
	assert_eq(member.character.qi, _cost(9))
	assert_almost_eq(result.qi_gained, 50.0, 0.0001)
	assert_true(cultivation.is_at_realm_peak(member.character))
	assert_eq(dice.rolls_made, 0)
	assert_eq(family.advance(member, HOUR).qi_gained, 0.0, "nothing more is gathered at the peak")


func test_completing_a_stage_to_the_second_rises_it() -> void:
	# The exact time a stage needs must never leave it a hair short.
	for stage in range(1, 9):
		for flame: float in [0.7, 0.93, 1.0, 1.17, 1.3]:
			var member := _member(stage, 13.7)
			member.character.flame = flame
			member.character.pace = 1.07
			dice.rolls = [0.5, 0.5]
			dice.rolls_made = 0
			family.advance(member, cultivation.seconds_to_finish_stage(member.character))
			assert_eq(member.character.stage, stage + 1, "stage %d, flame %s" % [stage, str(flame)])
			assert_almost_eq(member.character.qi, 0.0, 0.000001)


# --- who does not advance ----------------------------------------------------

func test_someone_who_has_not_started_does_not_cultivate() -> void:
	var child := _member()
	child.cultivates = false
	var result := family.advance(child, 50.0 * HOUR)
	assert_eq(child.character.qi, 0.0)
	assert_eq(result.qi_gained, 0.0)


func test_a_realm_without_content_gathers_nothing() -> void:
	cultivation = Cultivation.new(TestTables.with_empty_second_realm(), rules)
	family = FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), dice)
	var great_uncle := _member(2)
	great_uncle.character.realm_order = 2
	var result := family.advance(great_uncle, 50.0 * HOUR)
	assert_eq(great_uncle.character.qi, 0.0)
	assert_eq(great_uncle.character.stage, 2)
	assert_eq(result.stages_gained, 0)
	assert_eq(cultivation.seconds_to_finish_stage(great_uncle.character), INF)


# --- injuries ----------------------------------------------------------------

func test_an_injured_relative_goes_at_half_speed_until_healed() -> void:
	var member := _member(5)
	member.character.injury_seconds_left = HOUR
	var result := family.advance(member, 2.0 * HOUR)
	assert_almost_eq(member.character.qi, 150.0, 0.0001)
	assert_true(result.injury_ended)
	assert_false(member.character.is_injured())


func test_an_injury_and_a_stage_rise_in_the_same_stretch() -> void:
	var member := _member(1, 80.0)
	member.character.injury_seconds_left = HOUR
	dice.rolls = [0.5, 0.5]
	# 24 minutes injured complete the stage; 36 more gather 30; then healthy.
	family.advance(member, 1.5 * HOUR)
	assert_eq(member.character.stage, 2)
	assert_almost_eq(member.character.qi, 30.0 + 50.0, 0.0001)
	assert_false(member.character.is_injured())


func test_resting_only_heals() -> void:
	var hurt := _member(2, 40.0)
	hurt.character.injury_seconds_left = HOUR
	var fine := _member(2, 40.0)
	var relatives: Array[FamilyMember] = [hurt, fine]
	assert_eq(family.rest_all(relatives, HOUR / 2.0), 0)
	assert_eq(family.rest_all(relatives, HOUR), 1)
	assert_eq(hurt.character.qi, 40.0)
	assert_false(hurt.character.is_injured())


# --- foundation --------------------------------------------------------------

func test_qi_gathered_without_another_task_builds_foundation() -> void:
	var member := _member(2, 0.0)
	member.character.realm_qi_total = 100.0
	member.character.realm_qi_solid = 50.0
	family.advance(member, HOUR)
	assert_almost_eq(member.character.realm_qi_total, 200.0, 0.0001)
	assert_almost_eq(member.character.realm_qi_solid, 150.0, 0.0001)
	assert_almost_eq(member.character.foundation(), 75.0, 0.0001)


# --- the whole family --------------------------------------------------------

func test_the_whole_family_advances_and_says_who_rose() -> void:
	var quick := _member(1, 90.0)
	quick.id = 4
	var slow := _member(6, 0.0)
	slow.id = 5
	var hurt := _member(3, 0.0)
	hurt.id = 6
	hurt.character.injury_seconds_left = 60.0
	var child := _member()
	child.id = 7
	child.cultivates = false
	var relatives: Array[FamilyMember] = [quick, slow, hurt, child]
	dice.rolls = [0.5, 0.5]
	var home := GameState.new()
	home.family = relatives
	var advance := family.advance_all(home, HOUR / 2.0)
	assert_eq(advance.stages_by_member, {4: 1} as Dictionary[int, int])
	assert_eq(advance.total_stages(), 1)
	assert_eq(advance.injuries_ended, 1)
	assert_true(advance.anything_happened())
	assert_almost_eq(slow.character.qi, 50.0, 0.0001)
	assert_false(family.advance_all(home, 1.0).anything_happened())


func test_a_generated_family_lives_for_days_without_breaking_anything() -> void:
	var names := NameLists.load_from_file("res://data/names.json")
	var seeded := SeededDice.new(11)
	var relatives := FamilyGenerator.new(family_rules, names, table, seeded).generate()
	var living := FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), seeded)
	var stages_before := 0
	for member in relatives:
		stages_before += member.character.stage
	var home := GameState.new()
	home.family = relatives
	for _hour in range(200):
		living.advance_all(home, HOUR)
	var stages_after := 0
	for member in relatives:
		var character := member.character
		stages_after += character.stage
		assert_between(character.stage, 1, 9)
		assert_between(character.pace, 0.7, 1.4)
		assert_lte(character.qi, float(maxi(cultivation.stage_cost(character), 0)))
		assert_lte(character.realm_qi_solid, character.realm_qi_total + 0.0001)
	# Since Qi Condensation has its stages, the great-uncle climbs too, in his realm.
	assert_eq(relatives[0].character.realm_order, 2)
	assert_gt(relatives[0].character.stage, 2, "the great-uncle advances in Qi Condensation")
	assert_eq(relatives[10].character.stage, 1, "the child has not started")
	assert_gt(stages_after, stages_before + 15, "in 200 hours the family rose many stages")
	assert_true(cultivation.is_at_realm_peak(relatives[2].character), "the uncle of stage 8 reached the peak")


func test_a_stage_filled_at_once_rises_before_time_runs_on() -> void:
	# A cave can fill a stage in one go: the rest of the time must already run
	# at the pace of the next stage, however long the step is.
	var long_member := _member(1, _cost(1))
	var short_member := _member(1, _cost(1))
	var long_life := FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), SeededDice.new(5))
	var short_life := FamilyCultivation.new(cultivation, family_rules, task_rules, Injuries.new(table, rules), SeededDice.new(5))
	long_life.advance(long_member, 20.0 * HOUR)
	for _i in range(1200):
		short_life.advance(short_member, 60.0)
	assert_gt(long_member.character.stage, 2)
	assert_eq(long_member.character.stage, short_member.character.stage)
	assert_almost_eq(long_member.character.qi, short_member.character.qi, 0.001)
	assert_almost_eq(long_member.character.pace, short_member.character.pace, 0.000001)
