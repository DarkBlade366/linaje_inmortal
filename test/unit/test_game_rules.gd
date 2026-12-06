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
	var rules := GameRules.from_dict({})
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


func _rules() -> Dictionary:
	return {"cultivation": {
		"base_qi_per_hour": 100,
		"talent_multipliers": {"turbid": 0.8, "common": 1.0, "clear": 1.15, "pure": 1.3, "celestial": 1.5},
	}}
