extends GutTest
## Step 4: the breakthrough from one realm to the next.

const HOUR := 3600.0
const SUCCESS := 0.0
const FAILURE := 0.99

var table: RealmTable
var rules: GameRules
var cultivation: Cultivation
var character: Character


func before_each() -> void:
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	cultivation = Cultivation.new(table, rules)
	character = Character.new()
	character.stage = 9
	character.qi = 2600.0


# --- chance of success ------------------------------------------------------

func test_a_common_root_with_nothing_else_has_just_over_half() -> void:
	var chance := _breakthrough().chance_for(character)
	assert_almost_eq(chance.base, 0.5, 0.0001)
	assert_almost_eq(chance.talent_bonus, 0.0125, 0.0001, "second grade of five: a quarter of the 5 %")
	assert_eq(chance.flame_bonus, 0.0)
	assert_eq(chance.foundation_bonus, 0.0)
	assert_eq(chance.preparation_bonus, 0.0)
	assert_almost_eq(chance.total, 0.5125, 0.0001)


func test_flame_adds_five_points_per_tenth_up_to_twenty_five() -> void:
	var breakthrough := _breakthrough()
	character.flame = 1.1
	assert_almost_eq(breakthrough.chance_for(character).flame_bonus, 0.05, 0.0001)
	character.flame = 1.3
	assert_almost_eq(breakthrough.chance_for(character).flame_bonus, 0.15, 0.0001)
	character.flame = 1.5
	assert_almost_eq(breakthrough.chance_for(character).flame_bonus, 0.25, 0.0001)
	character.flame = 4.0
	assert_almost_eq(breakthrough.chance_for(character).flame_bonus, 0.25, 0.0001)


func test_a_weak_flame_gives_no_bonus_and_no_penalty() -> void:
	character.flame = 0.5
	var chance := _breakthrough().chance_for(character)
	assert_eq(chance.flame_bonus, 0.0)
	assert_almost_eq(chance.total, 0.5125, 0.0001)


func test_foundation_adds_up_to_ten_points() -> void:
	var breakthrough := _breakthrough()
	_set_foundation(50.0)
	assert_almost_eq(breakthrough.chance_for(character).foundation_bonus, 0.05, 0.0001)
	_set_foundation(100.0)
	assert_almost_eq(breakthrough.chance_for(character).foundation_bonus, 0.1, 0.0001)
	_set_foundation(0.0)
	assert_eq(breakthrough.chance_for(character).foundation_bonus, 0.0)


func test_talent_adds_from_nothing_to_five_points() -> void:
	var breakthrough := _breakthrough()
	character.talent = Character.Talent.TURBID
	assert_eq(breakthrough.chance_for(character).talent_bonus, 0.0)
	character.talent = Character.Talent.CLEAR
	assert_almost_eq(breakthrough.chance_for(character).talent_bonus, 0.025, 0.0001)
	character.talent = Character.Talent.CELESTIAL
	assert_almost_eq(breakthrough.chance_for(character).talent_bonus, 0.05, 0.0001)


func test_flame_weighs_more_than_talent() -> void:
	var breakthrough := _breakthrough()
	var gifted := Character.new()
	gifted.talent = Character.Talent.CELESTIAL
	var driven := Character.new()
	driven.talent = Character.Talent.TURBID
	driven.flame = 1.5
	assert_gt(breakthrough.chance_for(driven).total, breakthrough.chance_for(gifted).total)


func test_preparation_adds_the_bath_and_each_pill() -> void:
	var breakthrough := _breakthrough()
	var prep := BreakthroughPrep.new()
	prep.medicinal_bath = true
	assert_almost_eq(breakthrough.chance_for(character, prep).preparation_bonus, 0.05, 0.0001)
	prep.support_pills = 2
	assert_almost_eq(breakthrough.chance_for(character, prep).preparation_bonus, 0.25, 0.0001)
	prep.support_pills = -3
	assert_almost_eq(breakthrough.chance_for(character, prep).preparation_bonus, 0.05, 0.0001)


func test_the_chance_never_goes_above_ninety_five() -> void:
	character.talent = Character.Talent.CELESTIAL
	character.flame = 3.0
	_set_foundation(100.0)
	var prep := BreakthroughPrep.new()
	prep.medicinal_bath = true
	prep.support_pills = 5
	assert_almost_eq(_breakthrough().chance_for(character, prep).total, 0.95, 0.0001)


# --- when it cannot be attempted --------------------------------------------

func test_it_cannot_be_attempted_before_the_peak() -> void:
	character.qi = 2599.0
	var dice := FixedDice.new()
	var result := Breakthrough.new(table, rules, dice).attempt(character)
	assert_false(result.was_attempted())
	assert_eq(result.refusal, BreakthroughResult.Refusal.NOT_AT_REALM_PEAK)
	assert_eq(character.realm_order, 1)
	assert_eq(dice.rolls_made, 0)
	assert_false(character.is_injured())


func test_it_cannot_be_attempted_while_injured() -> void:
	character.injury_seconds_left = HOUR
	var result := _breakthrough().attempt(character)
	assert_eq(result.refusal, BreakthroughResult.Refusal.INJURED)
	assert_eq(character.realm_order, 1)


func test_it_cannot_be_attempted_without_a_next_realm() -> void:
	var plane := _one_realm_plane()
	var lonely := RealmTable.from_dict(plane)
	assert_true(lonely.is_valid(), "errors: %s" % ", ".join(lonely.errors))
	var result := Breakthrough.new(lonely, rules, FixedDice.new()).attempt(character)
	assert_eq(result.refusal, BreakthroughResult.Refusal.NO_NEXT_REALM)
	assert_eq(character.realm_order, 1)


func test_it_cannot_be_attempted_in_a_realm_without_content() -> void:
	character.realm_order = 2
	character.stage = 1
	character.qi = 0.0
	var empty := Breakthrough.new(TestTables.with_empty_second_realm(), rules, FixedDice.new())
	assert_eq(empty.refusal_for(character), BreakthroughResult.Refusal.NOT_AT_REALM_PEAK)
	character.stage = 9
	character.qi = 1000000.0
	assert_eq(empty.refusal_for(character), BreakthroughResult.Refusal.NOT_AT_REALM_PEAK, "a realm with no stages has no peak")


# --- success ----------------------------------------------------------------

func test_success_enters_the_next_realm_at_stage_one() -> void:
	_set_foundation(40.0)
	character.injury_streak = 2
	var result := _breakthrough([SUCCESS]).attempt(character)
	assert_true(result.was_attempted())
	assert_true(result.success)
	assert_null(result.injury)
	assert_eq(character.realm_order, 2)
	assert_eq(character.stage, 1)
	assert_eq(character.qi, 0.0)
	assert_eq(character.foundation(), 0.0, "the foundation starts over in each realm")
	assert_eq(character.realm_qi_total, 0.0)
	assert_eq(character.injury_streak, 0)
	assert_false(character.is_injured())


func test_the_result_carries_the_chance_that_was_rolled_against() -> void:
	var result := _breakthrough([SUCCESS]).attempt(character)
	assert_almost_eq(result.chance.total, 0.5125, 0.0001)


func test_a_roll_just_under_the_chance_succeeds_and_one_equal_to_it_fails() -> void:
	assert_true(_breakthrough([0.5124]).attempt(character).success)
	character = Character.new()
	character.stage = 9
	character.qi = 2600.0
	assert_false(_breakthrough([0.5125]).attempt(character).success)


# --- failure ----------------------------------------------------------------

func test_failure_injures_and_keeps_the_progress() -> void:
	var result := _breakthrough([FAILURE]).attempt(character)
	assert_true(result.was_attempted())
	assert_false(result.success)
	assert_eq(character.realm_order, 1)
	assert_eq(character.stage, 9)
	assert_eq(character.qi, 2600.0)
	assert_true(character.is_injured())
	assert_eq(result.injury.streak, 1)
	assert_false(result.injury.dropped_stage)
	assert_false(result.root_forged)


func test_after_a_failure_it_can_be_tried_again_once_healed() -> void:
	var breakthrough := _breakthrough([FAILURE, SUCCESS])
	breakthrough.attempt(character)
	assert_eq(breakthrough.refusal_for(character), BreakthroughResult.Refusal.INJURED)
	cultivation.advance(character, 6.0 * HOUR)
	assert_eq(breakthrough.refusal_for(character), BreakthroughResult.Refusal.NONE)
	assert_true(breakthrough.attempt(character).success)
	assert_eq(character.realm_order, 2)


func test_three_failures_in_a_row_drop_to_stage_eight() -> void:
	var breakthrough := _breakthrough([FAILURE, FAILURE, FAILURE])
	breakthrough.attempt(character)
	cultivation.advance(character, 6.0 * HOUR)
	breakthrough.attempt(character)
	cultivation.advance(character, 6.0 * HOUR)
	var result := breakthrough.attempt(character)
	assert_true(result.injury.dropped_stage)
	assert_eq(character.stage, 8)
	assert_almost_eq(character.qi, 850.0, 0.001)
	assert_eq(breakthrough.refusal_for(character), BreakthroughResult.Refusal.NOT_AT_REALM_PEAK)


# --- root forge -------------------------------------------------------------

func test_a_clean_success_with_lively_flame_and_good_foundation_can_forge_the_root() -> void:
	character.flame = 1.3
	_set_foundation(60.0)
	var result := _breakthrough([SUCCESS, 0.05]).attempt(character)
	assert_true(result.root_forged)
	assert_eq(character.talent, Character.Talent.CLEAR)


func test_the_root_forge_is_a_matter_of_chance() -> void:
	character.flame = 1.3
	_set_foundation(60.0)
	var result := _breakthrough([SUCCESS, 0.1]).attempt(character)
	assert_false(result.root_forged)
	assert_eq(character.talent, Character.Talent.COMMON)


func test_without_a_lively_flame_there_is_no_forge_and_no_roll() -> void:
	character.flame = 1.29
	_set_foundation(100.0)
	var dice := FixedDice.new([SUCCESS])
	var result := Breakthrough.new(table, rules, dice).attempt(character)
	assert_false(result.root_forged)
	assert_eq(dice.rolls_made, 1)


func test_without_a_good_foundation_there_is_no_forge() -> void:
	character.flame = 2.0
	_set_foundation(59.0)
	var dice := FixedDice.new([SUCCESS])
	assert_false(Breakthrough.new(table, rules, dice).attempt(character).root_forged)
	assert_eq(dice.rolls_made, 1)


func test_a_forced_breakthrough_never_forges_the_root() -> void:
	character.flame = 2.0
	_set_foundation(100.0)
	var prep := BreakthroughPrep.new()
	prep.support_pills = 2
	var dice := FixedDice.new([SUCCESS])
	var result := Breakthrough.new(table, rules, dice).attempt(character, prep)
	assert_true(result.success)
	assert_true(result.forced)
	assert_false(result.root_forged)
	assert_eq(character.talent, Character.Talent.COMMON)


func test_one_pill_is_not_a_forced_breakthrough() -> void:
	var prep := BreakthroughPrep.new()
	prep.support_pills = 1
	assert_false(_breakthrough([SUCCESS]).attempt(character, prep).forced)


func test_the_best_root_cannot_be_forged_further() -> void:
	character.talent = Character.Talent.CELESTIAL
	character.flame = 2.0
	_set_foundation(100.0)
	var dice := FixedDice.new([SUCCESS])
	var result := Breakthrough.new(table, rules, dice).attempt(character)
	assert_false(result.root_forged)
	assert_eq(character.talent, Character.Talent.CELESTIAL)
	assert_eq(dice.rolls_made, 1)


func test_a_failure_never_forges_the_root() -> void:
	character.flame = 2.0
	_set_foundation(100.0)
	var dice := FixedDice.new([FAILURE])
	var result := Breakthrough.new(table, rules, dice).attempt(character)
	assert_false(result.root_forged)
	assert_eq(dice.rolls_made, 1)


# --- the real dice ----------------------------------------------------------

func test_real_dice_stay_from_zero_to_just_under_one() -> void:
	var dice := Dice.new()
	for _i in range(2000):
		var roll := dice.roll()
		assert_between(roll, 0.0, 0.999999)


# --- helpers ----------------------------------------------------------------

func _set_foundation(percent: float) -> void:
	character.realm_qi_total = 1000.0
	character.realm_qi_solid = 10.0 * percent


func _breakthrough(rolls: Array[float] = []) -> Breakthrough:
	return Breakthrough.new(table, rules, FixedDice.new(rolls))


func _one_realm_plane() -> Dictionary:
	var stages := []
	for number in range(1, 10):
		stages.append({"number": number, "name": "Stage %d" % number, "tempers": "x", "unlocks": "x"})
	return {
		"id": "test", "name": "Test plane", "power_unit": "marks",
		"realms": [{
			"order": 1, "id": "only", "name": "Only realm", "meaning": "x",
			"base_qi_cost": 100, "qi_cost_growth": 1.5, "stages": stages,
		}],
	}
