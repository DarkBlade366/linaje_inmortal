extends GutTest
## Step 3: injuries. Half speed for 6 hours; the third in a row drops a stage.
## Stage costs of the first realm: 100, 150, 230, 340, 510, 760, 1100, 1700, 2600.

const HOUR := 3600.0

var table: RealmTable
var rules: GameRules
var cultivation: Cultivation
var injuries: Injuries
var character: Character


func before_each() -> void:
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	cultivation = Cultivation.new(table, rules)
	injuries = Injuries.new(table, rules)
	character = Character.new()


# --- getting injured --------------------------------------------------------

func test_a_new_character_is_not_injured() -> void:
	assert_false(character.is_injured())
	assert_eq(character.injury_streak, 0)


func test_an_injury_lasts_six_hours_and_starts_the_streak() -> void:
	var result := injuries.injure(character)
	assert_true(character.is_injured())
	assert_eq(character.injury_seconds_left, 6.0 * HOUR)
	assert_eq(character.injury_streak, 1)
	assert_eq(result.streak, 1)
	assert_false(result.dropped_stage)


func test_a_second_injury_restarts_the_healing_time_instead_of_piling_up() -> void:
	injuries.injure(character)
	_at(9, 0.0)
	cultivation.advance(character, 4.0 * HOUR)
	injuries.injure(character)
	assert_eq(character.injury_seconds_left, 6.0 * HOUR)
	assert_eq(character.injury_streak, 2)


# --- cultivating while injured ----------------------------------------------

func test_an_injured_character_cultivates_at_half_speed() -> void:
	injuries.injure(character)
	assert_almost_eq(cultivation.qi_per_hour(character), 50.0, 0.001)
	cultivation.advance(character, HOUR)
	assert_almost_eq(character.qi, 50.0, 0.001)


func test_time_shorter_than_the_injury_only_shortens_it() -> void:
	injuries.injure(character)
	var result := cultivation.advance(character, 2.0 * HOUR)
	assert_almost_eq(character.injury_seconds_left, 4.0 * HOUR, 0.001)
	assert_true(character.is_injured())
	assert_false(result.injury_ended)


func test_the_injury_ends_exactly_when_its_time_is_up() -> void:
	_at(9, 0.0)
	injuries.injure(character)
	var result := cultivation.advance(character, 6.0 * HOUR)
	assert_false(character.is_injured())
	assert_eq(character.injury_seconds_left, 0.0)
	assert_true(result.injury_ended)
	assert_almost_eq(character.qi, 300.0, 0.001)


func test_an_injury_that_ends_midway_only_slows_its_own_part() -> void:
	_at(9, 0.0)
	injuries.injure(character)
	var result := cultivation.advance(character, 8.0 * HOUR)
	assert_almost_eq(character.qi, 500.0, 0.001, "6 h at 50 + 2 h at 100")
	assert_almost_eq(result.qi_gained, 500.0, 0.001)
	assert_true(result.injury_ended)
	assert_almost_eq(cultivation.qi_per_hour(character), 100.0, 0.001)


func test_many_small_steps_equal_one_big_step_through_an_injury() -> void:
	_at(9, 0.0)
	injuries.injure(character)
	var stepped := Character.new()
	stepped.stage = 9
	injuries.injure(stepped)
	for _i in range(3600 * 8):
		cultivation.advance(stepped, 1.0)
	cultivation.advance(character, 8.0 * HOUR)
	assert_almost_eq(stepped.qi, character.qi, 0.01)
	assert_false(stepped.is_injured())


func test_an_injury_keeps_healing_at_the_peak_of_the_realm() -> void:
	_at(9, 2600.0)
	injuries.injure(character)
	var result := cultivation.advance(character, 7.0 * HOUR)
	assert_false(character.is_injured())
	assert_true(result.injury_ended)
	assert_eq(result.qi_gained, 0.0)


func test_an_injury_keeps_healing_in_a_realm_without_content() -> void:
	cultivation = Cultivation.new(TestTables.with_empty_second_realm(), rules)
	character.realm_order = 2
	character.injury_seconds_left = 6.0 * HOUR
	cultivation.advance(character, 6.0 * HOUR)
	assert_false(character.is_injured())


func test_zero_or_negative_time_does_not_heal() -> void:
	injuries.injure(character)
	cultivation.advance(character, 0.0)
	cultivation.advance(character, -HOUR)
	assert_eq(character.injury_seconds_left, 6.0 * HOUR)


# --- three in a row ---------------------------------------------------------

func test_the_third_injury_in_a_row_drops_one_stage() -> void:
	_at(5, 200.0)
	injuries.injure(character)
	injuries.injure(character)
	var result := injuries.injure(character)
	assert_eq(character.stage, 4)
	assert_almost_eq(character.qi, 170.0, 0.001, "keeps half of the 340 qi of stage 4")
	assert_true(result.dropped_stage)
	assert_false(result.lost_stage_qi)
	assert_true(character.is_injured())


func test_a_drop_takes_the_lost_qi_out_of_the_realm_and_keeps_the_foundation() -> void:
	_at(5, 200.0)
	character.realm_qi_total = 1000.0
	character.realm_qi_solid = 400.0
	var foundation := character.foundation()
	for _i in range(3):
		injuries.injure(character)
	# Lost: the 200 of stage 5 and the 170 of stage 4 not kept.
	assert_almost_eq(character.realm_qi_total, 630.0, 0.001)
	assert_almost_eq(character.realm_qi_solid, 252.0, 0.001, "the same share as before")
	assert_almost_eq(character.foundation(), foundation, 0.001)


func test_a_drop_alone_leaves_a_whole_foundation_whole() -> void:
	_at(5, 0.0)
	character.realm_qi_total = 1000.0
	character.realm_qi_solid = 1000.0
	for _i in range(3):
		injuries.injure(character)
	assert_almost_eq(character.foundation(), 100.0, 0.001, "a drop alone does not touch it")


func test_a_whole_foundation_never_rounds_above_its_realm_after_a_drop() -> void:
	# Someone who only cultivates holds solid == total; the drop's share must
	# not leave the solid part a hair above (a save would be called broken).
	var seed := RandomNumberGenerator.new()
	seed.seed = 7
	for i in 3000:
		_at(5, seed.randf_range(0.0, 300.0))
		var whole := seed.randf_range(700.0, 5000.0)
		character.realm_qi_total = whole
		character.realm_qi_solid = whole
		for _i in range(3):
			injuries.injure(character)
		assert_true(character.realm_qi_solid <= character.realm_qi_total,
				"%s over %s" % [character.realm_qi_solid, character.realm_qi_total])


func test_losing_the_qi_of_the_first_stage_takes_it_out_of_the_realm_too() -> void:
	_at(1, 60.0)
	character.realm_qi_total = 60.0
	character.realm_qi_solid = 30.0
	for _i in range(3):
		injuries.injure(character)
	assert_eq(character.qi, 0.0)
	assert_eq(character.realm_qi_total, 0.0)
	assert_eq(character.realm_qi_solid, 0.0)


func test_the_streak_starts_over_after_dropping() -> void:
	_at(5, 200.0)
	for _i in range(3):
		injuries.injure(character)
	assert_eq(character.injury_streak, 0)
	var result := injuries.injure(character)
	assert_eq(character.stage, 4, "one more injury is not enough to drop again")
	assert_eq(result.streak, 1)
	assert_false(result.dropped_stage)


func test_six_injuries_in_a_row_drop_two_stages() -> void:
	_at(5, 200.0)
	for _i in range(6):
		injuries.injure(character)
	assert_eq(character.stage, 3)
	assert_almost_eq(character.qi, 115.0, 0.001, "half of the 230 qi of stage 3")


func test_the_first_stage_of_a_realm_is_never_lost() -> void:
	_at(1, 40.0)
	injuries.injure(character)
	injuries.injure(character)
	var result := injuries.injure(character)
	assert_eq(character.stage, 1)
	assert_eq(character.realm_order, 1)
	assert_eq(character.qi, 0.0, "the qi of the stage starts over instead")
	assert_false(result.dropped_stage)
	assert_true(result.lost_stage_qi)
	assert_eq(character.injury_streak, 0)


func test_dropping_from_the_peak_leaves_the_peak() -> void:
	_at(9, 2600.0)
	for _i in range(3):
		injuries.injure(character)
	assert_eq(character.stage, 8)
	assert_almost_eq(character.qi, 850.0, 0.001, "half of the 1,700 qi of stage 8")
	assert_false(cultivation.is_at_realm_peak(character))


func test_rising_a_stage_brings_the_streak_back_to_zero() -> void:
	_at(5, 500.0)
	injuries.injure(character)
	injuries.injure(character)
	cultivation.advance(character, HOUR)
	assert_eq(character.stage, 6)
	assert_eq(character.injury_streak, 0)
	var result := injuries.injure(character)
	assert_eq(character.stage, 6, "the injury after rising is the first of a new streak")
	assert_false(result.dropped_stage)


func test_healing_does_not_bring_the_streak_back_to_zero() -> void:
	_at(9, 0.0)
	injuries.injure(character)
	injuries.injure(character)
	cultivation.advance(character, 10.0 * HOUR)
	assert_false(character.is_injured())
	assert_eq(character.stage, 9, "no stage was gained meanwhile")
	var result := injuries.injure(character)
	assert_true(result.dropped_stage)
	assert_eq(character.stage, 8)


func test_qi_kept_after_dropping_follows_the_rules() -> void:
	rules.qi_kept_after_drop = 0.0
	_at(5, 200.0)
	for _i in range(3):
		injuries.injure(character)
	assert_eq(character.stage, 4)
	assert_eq(character.qi, 0.0)
	rules.qi_kept_after_drop = 1.0
	for _i in range(3):
		injuries.injure(character)
	assert_eq(character.stage, 3)
	assert_almost_eq(character.qi, 230.0, 0.001, "the whole 230 qi of stage 3")


func test_the_streak_length_follows_the_rules() -> void:
	rules.injury_streak_to_drop_stage = 2
	_at(5, 0.0)
	injuries.injure(character)
	assert_eq(character.stage, 5)
	injuries.injure(character)
	assert_eq(character.stage, 4)


func _at(stage: int, qi: float) -> void:
	character.stage = stage
	character.qi = qi
