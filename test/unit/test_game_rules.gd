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


func _rules() -> Dictionary:
	return {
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
	}
