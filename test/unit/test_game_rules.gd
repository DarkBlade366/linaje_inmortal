extends GutTest

const REAL_RULES := "res://data/rules.json"


func test_real_rules_load_without_errors() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	assert_true(rules.is_valid(), "errors: %s" % ", ".join(rules.errors))
	assert_eq(rules.base_qi_per_hour, 100.0)


func test_real_talent_multipliers_match_the_design_document() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	assert_eq(rules.talent_multiplier(Character.Talent.TURBID), 0.8)
	assert_eq(rules.talent_multiplier(Character.Talent.COMMON), 1.0)
	assert_eq(rules.talent_multiplier(Character.Talent.CLEAR), 1.15)
	assert_eq(rules.talent_multiplier(Character.Talent.PURE), 1.3)
	assert_eq(rules.talent_multiplier(Character.Talent.CELESTIAL), 1.5)


func test_better_talent_is_never_slower() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	for grade in range(1, rules.talent_multipliers.size()):
		assert_gt(rules.talent_multipliers[grade], rules.talent_multipliers[grade - 1])


func test_missing_file_is_reported() -> void:
	var rules := GameRules.load_from_file("res://data/does_not_exist.json")
	assert_string_contains(rules.errors[0], "file not found")


func test_missing_section_is_reported() -> void:
	var data := _rules()
	data.erase("cultivation")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'cultivation' must be an object")


func test_speed_must_be_above_zero() -> void:
	for bad_value: Variant in [0, -100, "100", null]:
		var data := _rules()
		data["cultivation"]["base_qi_per_hour"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'base_qi_per_hour' must be a number above zero")


func test_every_talent_grade_needs_a_multiplier() -> void:
	var data := _rules()
	data["cultivation"]["talent_multipliers"].erase("pure")
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'pure' must be a number above zero")


func test_real_injury_rules_match_the_design_document() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	assert_eq(rules.injury_speed_multiplier, 0.5)
	assert_eq(rules.injury_duration_seconds, 6.0 * 3600.0)
	assert_eq(rules.injury_streak_to_drop_stage, 3)
	assert_eq(rules.qi_kept_after_drop, 0.5)


func test_missing_injury_section_is_reported() -> void:
	var data := _rules()
	data.erase("injury")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'injury' must be an object")


func test_injury_speed_must_be_above_zero_and_up_to_one() -> void:
	for bad_value: Variant in [0, -0.5, 1.5, "0.5", null]:
		var data := _rules()
		data["injury"]["speed_multiplier"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'speed_multiplier' must be a number above 0 and up to 1")


func test_injury_duration_must_be_above_zero() -> void:
	var data := _rules()
	data["injury"]["duration_hours"] = 0
	assert_string_contains(GameRules.from_dict(data).errors[0], "'duration_hours' must be a number above zero")


func test_injury_streak_must_be_a_whole_number_above_zero() -> void:
	for bad_value: Variant in [0, -1, 2.5, "3", null]:
		var data := _rules()
		data["injury"]["streak_to_drop_stage"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'streak_to_drop_stage' must be a whole number above zero")


func test_qi_kept_after_drop_must_be_between_zero_and_one() -> void:
	for good_value: Variant in [0, 0.5, 1]:
		var data := _rules()
		data["injury"]["qi_kept_after_drop"] = good_value
		assert_true(GameRules.from_dict(data).is_valid(), "value %s" % str(good_value))
	for bad_value: Variant in [-0.1, 1.1, "0", null]:
		var data := _rules()
		data["injury"]["qi_kept_after_drop"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'qi_kept_after_drop' must be a number between 0 and 1")


func test_real_breakthrough_rules_match_the_design_document() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	assert_eq(rules.breakthrough_base_chance, 0.5)
	assert_eq(rules.max_flame_bonus, 0.25)
	assert_eq(rules.max_foundation_bonus, 0.1)
	assert_eq(rules.max_talent_bonus, 0.05)
	assert_eq(rules.bath_bonus, 0.05)
	assert_eq(rules.support_pill_bonus, 0.1)
	assert_eq(rules.forced_from_pills, 2)
	assert_eq(rules.max_breakthrough_chance, 0.95)
	assert_eq(rules.root_forge_chance, 0.1)


func test_missing_breakthrough_section_is_reported() -> void:
	var data := _rules()
	data.erase("breakthrough")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'breakthrough' must be an object")


func test_breakthrough_chances_must_be_fractions() -> void:
	for key: String in ["base_chance", "max_chance"]:
		for bad_value: Variant in [0, 1.2, -0.1, "0.5", null]:
			var data := _rules()
			data["breakthrough"][key] = bad_value
			var rules := GameRules.from_dict(data)
			assert_false(rules.is_valid(), "%s = %s" % [key, str(bad_value)])
			assert_string_contains(rules.errors[0], "'%s'" % key)


func test_base_chance_cannot_be_above_the_maximum() -> void:
	var data := _rules()
	data["breakthrough"]["base_chance"] = 0.9
	data["breakthrough"]["max_chance"] = 0.8
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'base_chance' cannot be above 'max_chance'")


func test_root_forge_foundation_must_be_between_zero_and_a_hundred() -> void:
	for bad_value: Variant in [-1, 101, "60", null]:
		var data := _rules()
		data["breakthrough"]["root_forge"]["min_foundation"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'min_foundation' must be a number between 0 and 100")


func test_missing_root_forge_section_is_reported() -> void:
	var data := _rules()
	data["breakthrough"].erase("root_forge")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'root_forge' must be an object")


func test_real_offline_rules_match_the_design_document() -> void:
	var rules := GameRules.load_from_file(REAL_RULES)
	assert_eq(rules.offline_cap_seconds, 8.0 * 3600.0)
	assert_eq(rules.offline_min_seconds_for_summary, 60.0)


func test_missing_offline_section_is_reported() -> void:
	var data := _rules()
	data.erase("offline")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'offline' must be an object")


func test_offline_cap_must_be_above_zero() -> void:
	for bad_value: Variant in [0, -8, "8", null]:
		var data := _rules()
		data["offline"]["cap_hours"] = bad_value
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(rules.errors[0], "'cap_hours' must be a number above zero")


func test_real_circulation_rules_match_the_design_document() -> void:
	var c := GameRules.load_from_file(REAL_RULES).circulation
	assert_eq(c.circuits.size(), 3)
	assert_eq(c.perfect_window_seconds, 0.12)
	assert_eq(c.good_window_seconds, 0.3)
	assert_eq([c.impulse_perfect, c.impulse_good, c.impulse_miss], [4.0, 2.0, 4.0])
	assert_eq(c.decay_seconds_per_point, 3.0)
	assert_eq([c.bonus_first_hour, c.bonus_after], [1.0, 0.5])
	assert_eq(c.full_bonus_seconds_per_day, 3600.0)
	assert_eq(c.calm_max_impulse, 60.0)
	assert_eq(c.untouched_to_stop, 2)
	assert_eq(c.over_impulse, 150.0)
	assert_eq(c.held_solid_share, 0.25)
	assert_eq([c.flame_first_good_lap, c.flame_per_extra_laps, c.flame_daily_cap], [0.02, 0.01, 0.05])
	assert_eq(c.extra_laps_per_flame, 30)


func test_real_circuits_grow_with_the_stages() -> void:
	var c := GameRules.load_from_file(REAL_RULES).circulation
	var expected := {1: 6, 3: 6, 4: 8, 6: 8, 7: 10, 9: 10}
	for stage: int in expected:
		assert_eq(c.circuit_for_stage(stage).points, expected[stage], "stage %d" % stage)
	assert_almost_eq(c.circuit_for_stage(1).lap_seconds(), 7.2, 0.0001)
	assert_null(c.circuit_for_stage(10))


func test_missing_circulation_section_is_reported() -> void:
	var data := _rules()
	data.erase("circulation")
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_string_contains(rules.errors[0], "'circulation' must be an object")


func test_circuits_are_required() -> void:
	var data := _rules()
	data["circulation"]["circuits"] = []
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'circuits' must be a non-empty list")


func test_circuits_must_reach_the_last_stage() -> void:
	var data := _rules()
	data["circulation"]["circuits"][1]["up_to_stage"] = 8
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "the last circuit must reach stage 9")


func test_circuits_must_come_in_stage_order() -> void:
	var data := _rules()
	data["circulation"]["circuits"][0]["up_to_stage"] = 9
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'up_to_stage' must be higher than in the previous circuit")


func test_the_good_window_cannot_be_shorter_than_the_perfect_one() -> void:
	var data := _rules()
	data["circulation"]["good_window_seconds"] = 0.05
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'good_window_seconds' cannot be shorter")


func test_thresholds_cannot_be_above_the_maximum_impulse() -> void:
	var data := _rules()
	data["circulation"]["calm_max_impulse"] = 120
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "cannot be above 'max_impulse'")


func test_every_circulation_number_is_required() -> void:
	for key: String in ["perfect_window_seconds", "impulse_perfect", "impulse_miss", "max_impulse", "decay_seconds_per_point", "bonus_first_hour", "bonus_after", "full_bonus_seconds_per_day", "good_lap_ratio", "untouched_to_stop", "over_impulse", "held_solid_share", "calm_fill_per_second", "flame_first_good_lap", "flame_per_extra_laps", "extra_laps_per_flame", "flame_daily_cap"]:
		var data := _rules()
		data["circulation"].erase(key)
		var rules := GameRules.from_dict(data)
		assert_false(rules.is_valid(), "without %s" % key)
		assert_string_contains(rules.errors[0], "'%s'" % key)


# --- unlocks ------------------------------------------------------------------

func test_real_unlocks_match_the_design_document() -> void:
	var rules := GameRules.load_from_file("res://data/rules.json")
	assert_true(rules.is_valid(), "errors: %s" % ", ".join(rules.errors))
	assert_eq(rules.unlock_progress, [1, 1, 2, 1, 3, 4, 5, 6, 7, 8, 9, 2] as Array[int])


func test_missing_unlocks_section_is_reported_once() -> void:
	var data := _rules()
	data.erase("unlocks")
	var rules := GameRules.from_dict(data)
	assert_eq(rules.errors.size(), 1)
	assert_string_contains(rules.errors[0], "'unlocks' must be an object")
	assert_eq(rules.unlock_progress.size(), Unlocks.KEYS.size())


func test_every_feature_needs_the_stage_that_opens_it() -> void:
	for broken: Variant in [0, -1, 2.5, "two", null]:
		var data := _rules()
		data["unlocks"]["tasks"] = broken
		var rules := GameRules.from_dict(data)
		assert_eq(rules.errors.size(), 1, "value %s" % str(broken))
		assert_string_contains(rules.errors[0], "unlocks: 'tasks'")


func test_features_open_with_progress_and_never_close_again() -> void:
	var rules := GameRules.from_dict(_rules())
	var state := GameState.new()
	assert_true(rules.is_open(Unlocks.Feature.FAMILY, state))
	assert_true(rules.is_open(Unlocks.Feature.HALL, state))
	assert_false(rules.is_open(Unlocks.Feature.GUIDED_CULTIVATION, state))
	state.character.stage = 3
	assert_true(rules.is_open(Unlocks.Feature.GUIDED_CULTIVATION, state))
	assert_true(rules.is_open(Unlocks.Feature.TASKS, state))
	assert_false(rules.is_open(Unlocks.Feature.BUILDINGS, state))
	Unlocks.note(state)
	state.character.stage = 2
	assert_true(rules.is_open(Unlocks.Feature.TASKS, state), "dropping a stage closes nothing")
	assert_eq(state.progress_peak, 3)


func test_a_later_realm_has_everything_of_the_first_open() -> void:
	var rules := GameRules.from_dict(_rules())
	var state := GameState.new()
	state.character.realm_order = 2
	state.character.stage = 1
	assert_eq(Unlocks.progress_of(state.character), 10)
	for feature in range(Unlocks.Feature.size()):
		assert_true(rules.is_open(feature as Unlocks.Feature, state))


func _rules() -> Dictionary:
	return {
		"unlocks": {
			"cultivate": 1, "family": 1, "hall": 1, "guided_cultivation": 2, "tasks": 3, "buildings": 4,
			"elders": 5, "baths": 6, "progress_report": 7, "breakthrough_prep": 8, "breakthrough": 9, "events": 2,
		},
		"cultivation": {
			"base_qi_per_hour": 100,
			"talent_multipliers": {"turbid": 0.8, "common": 1.0, "clear": 1.15, "pure": 1.3, "celestial": 1.5},
		},
		"injury": {"speed_multiplier": 0.5, "duration_hours": 6, "streak_to_drop_stage": 3, "qi_kept_after_drop": 0.0},
		"breakthrough": {
			"base_chance": 0.5, "flame_bonus_per_point": 0.5, "max_flame_bonus": 0.25,
			"max_foundation_bonus": 0.1, "max_talent_bonus": 0.05, "bath_bonus": 0.05,
			"support_pill_bonus": 0.1, "forced_from_pills": 2, "max_chance": 0.95,
			"root_forge": {"chance": 0.1, "min_flame": 1.3, "min_foundation": 60},
		},
		"offline": {"cap_hours": 8, "min_seconds_for_summary": 60},
		"tide": {
			"favorable_chance": 0.2, "adverse_chance": 0.15, "favorable_first_stage": 0.1,
			"favorable_last_stage": 0.3, "adverse_first_stage": 0.05, "adverse_last_stage": 0.2,
		},
		"circulation": {
			"circuits": [
				{"up_to_stage": 3, "points": 6, "seconds_between_points": 1.2},
				{"up_to_stage": 9, "points": 10, "seconds_between_points": 1.0},
			],
			"perfect_window_seconds": 0.12, "good_window_seconds": 0.3,
			"impulse_perfect": 4, "impulse_good": 2, "impulse_miss": 4,
			"max_impulse": 100, "decay_seconds_per_point": 3,
			"bonus_first_hour": 1.0, "bonus_after": 0.5, "full_bonus_seconds_per_day": 3600,
			"solid_impulse": 50, "full_foundation_share": 0.1, "good_lap_ratio": 0.8, "untouched_to_stop": 2, "over_impulse": 150, "held_solid_share": 0.25,
			"calm_fill_per_second": 2, "calm_max_impulse": 60,
			"flame_first_good_lap": 0.02, "flame_per_extra_laps": 0.01,
			"extra_laps_per_flame": 30, "flame_daily_cap": 0.05,
		},
	}


func test_overpower_cannot_end_below_the_full_bar() -> void:
	var data := _rules()
	data["circulation"]["over_impulse"] = 90
	var rules := GameRules.from_dict(data)
	assert_false(rules.is_valid())
	assert_true(" ".join(rules.errors).contains("'over_impulse' cannot be below 'max_impulse'"))
