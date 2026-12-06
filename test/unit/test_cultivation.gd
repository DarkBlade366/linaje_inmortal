extends GutTest
## Step 2: gathering qi and rising through the nine stages of a realm.
## Stage costs of the first realm: 100, 150, 230, 340, 510, 760, 1100, 1700, 2600.

const HOUR := 3600.0

var cultivation: Cultivation
var character: Character


func before_each() -> void:
	var table := RealmTable.load_from_file("res://data/mortal_plane.json")
	var rules := GameRules.load_from_file("res://data/rules.json")
	cultivation = Cultivation.new(table, rules)
	character = Character.new()


# --- speed ------------------------------------------------------------------

func test_common_talent_and_starting_flame_give_the_base_speed() -> void:
	assert_eq(cultivation.qi_per_hour(character), 100.0)


func test_talent_changes_the_speed() -> void:
	character.talent = Character.Talent.TURBID
	assert_almost_eq(cultivation.qi_per_hour(character), 80.0, 0.001)
	character.talent = Character.Talent.CELESTIAL
	assert_almost_eq(cultivation.qi_per_hour(character), 150.0, 0.001)


func test_flame_changes_the_speed_and_has_no_upper_limit() -> void:
	character.flame = 2.0
	assert_almost_eq(cultivation.qi_per_hour(character), 200.0, 0.001)
	character.flame = 7.5
	assert_almost_eq(cultivation.qi_per_hour(character), 750.0, 0.001)


func test_flame_never_slows_below_half_speed() -> void:
	character.flame = 0.1
	assert_almost_eq(cultivation.qi_per_hour(character), 50.0, 0.001)
	character.flame = -3.0
	assert_almost_eq(cultivation.qi_per_hour(character), 50.0, 0.001)


func test_talent_and_flame_multiply_each_other() -> void:
	character.talent = Character.Talent.CELESTIAL
	character.flame = 2.0
	assert_almost_eq(cultivation.qi_per_hour(character), 300.0, 0.001)


# --- gathering qi -----------------------------------------------------------

func test_half_an_hour_gathers_half_the_first_stage() -> void:
	var result := cultivation.advance(character, HOUR / 2.0)
	assert_almost_eq(character.qi, 50.0, 0.001)
	assert_eq(character.stage, 1)
	assert_eq(result.stages_gained, 0)
	assert_almost_eq(result.qi_gained, 50.0, 0.001)


func test_exactly_enough_qi_completes_the_stage() -> void:
	var result := cultivation.advance(character, HOUR)
	assert_eq(character.stage, 2)
	assert_almost_eq(character.qi, 0.0, 0.001)
	assert_eq(result.stages_gained, 1)


func test_leftover_qi_carries_into_the_next_stage() -> void:
	cultivation.advance(character, HOUR * 1.2)
	assert_eq(character.stage, 2)
	assert_almost_eq(character.qi, 20.0, 0.001)


func test_enough_time_rises_several_stages_at_once() -> void:
	var result := cultivation.advance(character, HOUR * 5.0)
	assert_eq(character.stage, 4, "500 qi pays stages 1 to 3 (100 + 150 + 230)")
	assert_almost_eq(character.qi, 20.0, 0.001)
	assert_eq(result.stages_gained, 3)
	assert_almost_eq(result.qi_gained, 500.0, 0.001)


func test_zero_or_negative_time_does_nothing() -> void:
	character.qi = 30.0
	for seconds: float in [0.0, -1.0, -HOUR]:
		var result := cultivation.advance(character, seconds)
		assert_eq(character.qi, 30.0)
		assert_eq(character.stage, 1)
		assert_eq(result.qi_gained, 0.0)
		assert_eq(result.stages_gained, 0)


func test_many_small_steps_equal_one_big_step() -> void:
	var stepped := Character.new()
	for _i in range(3600 * 6):
		cultivation.advance(stepped, 1.0)
	cultivation.advance(character, HOUR * 6.0)
	assert_eq(stepped.stage, character.stage)
	assert_almost_eq(stepped.qi, character.qi, 0.01)


# --- the peak of the realm --------------------------------------------------

func test_qi_stops_at_the_end_of_stage_nine() -> void:
	var result := cultivation.advance(character, HOUR * 1000.0)
	assert_eq(character.stage, 9)
	assert_eq(character.qi, 2600.0)
	assert_eq(result.stages_gained, 8)
	assert_almost_eq(result.qi_gained, 7490.0, 0.001, "only the qi of the nine stages counts")
	assert_true(cultivation.is_at_realm_peak(character))


func test_nothing_more_is_gathered_at_the_peak() -> void:
	cultivation.advance(character, HOUR * 1000.0)
	var result := cultivation.advance(character, HOUR * 10.0)
	assert_eq(character.stage, 9)
	assert_eq(character.qi, 2600.0)
	assert_eq(result.qi_gained, 0.0)
	assert_eq(result.stages_gained, 0)


func test_stage_nine_in_progress_is_not_the_peak() -> void:
	character.stage = 9
	character.qi = 2599.0
	assert_false(cultivation.is_at_realm_peak(character))
	character.stage = 8
	character.qi = 1699.0
	assert_false(cultivation.is_at_realm_peak(character))


func test_whole_realm_takes_about_75_hours_at_base_speed() -> void:
	cultivation.advance(character, HOUR * 74.8)
	assert_false(cultivation.is_at_realm_peak(character))
	cultivation.advance(character, HOUR * 0.2)
	assert_true(cultivation.is_at_realm_peak(character), "7,490 qi at 100 per hour is 74.9 hours")


# --- realms without content -------------------------------------------------

func test_realm_without_content_gathers_nothing() -> void:
	character.realm_order = 2
	var result := cultivation.advance(character, HOUR * 10.0)
	assert_eq(character.qi, 0.0)
	assert_eq(character.stage, 1)
	assert_eq(result.qi_gained, 0.0)
	assert_eq(cultivation.stage_cost(character), 0)
	assert_false(cultivation.is_at_realm_peak(character))


func test_unknown_realm_gathers_nothing() -> void:
	character.realm_order = 99
	var result := cultivation.advance(character, HOUR)
	assert_eq(character.qi, 0.0)
	assert_eq(result.qi_gained, 0.0)
