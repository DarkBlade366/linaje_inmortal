extends GutTest

const REAL_TABLE := "res://data/mortal_plane.json"
const TEMP_FILE := "user://test_realm_table.json"


func after_each() -> void:
	if FileAccess.file_exists(TEMP_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_FILE))


# --- the real content table -------------------------------------------------

func test_real_table_loads_without_errors() -> void:
	var table := RealmTable.load_from_file(REAL_TABLE)
	assert_true(table.is_valid(), "errors: %s" % ", ".join(table.errors))
	assert_eq(table.plane_name, "Plano Mortal")
	assert_eq(table.power_unit, "marcas")


func test_first_realm_matches_the_design_document() -> void:
	var realm := RealmTable.load_from_file(REAL_TABLE).realm(1)
	assert_eq(realm.name, "Temple del Cuerpo")
	assert_eq(realm.stages.size(), 9)
	assert_eq(realm.stage(1).name, "Piel")
	assert_eq(realm.stage(1).qi_cost, 100)
	assert_eq(realm.stage(9).name, "Cuerpo completo")
	var costs: Array[int] = []
	for stage_def in realm.stages:
		costs.append(stage_def.qi_cost)
	assert_eq(costs, [100, 150, 230, 340, 510, 760, 1100, 1700, 2600] as Array[int], "costs listed in the design document")
	assert_eq(realm.total_qi_cost(), 7490, "the design document says 7,490 qi for the whole realm")


func test_the_second_realm_has_its_content() -> void:
	var table := RealmTable.load_from_file(REAL_TABLE)
	assert_true(table.realm(1).has_content())
	assert_eq(table.realm(2).name, "Condensación de Qi")
	assert_true(table.realm(2).has_content(), "written in December 2026: realms 2 to 5 have their stages")


func test_a_realm_can_still_wait_without_content() -> void:
	var table := TestTables.with_empty_second_realm()
	assert_true(table.is_valid(), "errors: %s" % ", ".join(table.errors))
	assert_false(table.realm(2).has_content())
	assert_eq(table.realm(2).stage_name(1), "Primer hilo", "its stage names are known in advance")


func test_asking_for_a_realm_or_stage_out_of_range_gives_null() -> void:
	var table := RealmTable.load_from_file(REAL_TABLE)
	assert_null(table.realm(0))
	assert_null(table.realm(99))
	assert_null(table.realm(1).stage(0))
	assert_null(table.realm(1).stage(10))
	assert_null(table.realm(2).stage(0))
	assert_null(table.realm(5).stage(10))


# --- broken files -----------------------------------------------------------

func test_missing_file_is_reported() -> void:
	var table := RealmTable.load_from_file("res://data/does_not_exist.json")
	assert_false(table.is_valid())
	assert_string_contains(table.errors[0], "file not found")


func test_invalid_json_is_reported() -> void:
	_write_temp("{ this is not json")
	var table := RealmTable.load_from_file(TEMP_FILE)
	assert_false(table.is_valid())
	assert_string_contains(table.errors[0], "invalid JSON")


func test_root_that_is_not_an_object_is_reported() -> void:
	_write_temp("[1, 2, 3]")
	var table := RealmTable.load_from_file(TEMP_FILE)
	assert_false(table.is_valid())
	assert_string_contains(table.errors[0], "must be an object")


# --- broken content ---------------------------------------------------------

func test_valid_minimal_plane_has_no_errors() -> void:
	var table := RealmTable.from_dict(_plane())
	assert_true(table.is_valid(), "errors: %s" % ", ".join(table.errors))


func test_missing_plane_fields_are_reported() -> void:
	var data := _plane()
	data.erase("name")
	data["power_unit"] = "   "
	var table := RealmTable.from_dict(data)
	assert_eq(table.errors.size(), 2)
	assert_string_contains(table.errors[0], "'name'")
	assert_string_contains(table.errors[1], "'power_unit'")


func test_plane_without_realms_is_reported() -> void:
	var data := _plane()
	data["realms"] = []
	assert_string_contains(RealmTable.from_dict(data).errors[0], "'realms'")
	data.erase("realms")
	assert_string_contains(RealmTable.from_dict(data).errors[0], "'realms'")


func test_realms_must_be_numbered_in_order() -> void:
	var data := _plane()
	data["realms"][0]["order"] = 2
	var table := RealmTable.from_dict(data)
	assert_eq(table.errors.size(), 1)
	assert_string_contains(table.errors[0], "'order' must be 1")


func test_realm_must_have_nine_stages_or_none() -> void:
	var data := _plane()
	(data["realms"][0]["stages"] as Array).pop_back()
	var table := RealmTable.from_dict(data)
	assert_eq(table.errors.size(), 1)
	assert_string_contains(table.errors[0], "must have 9 stages or none, has 8")


func test_realm_without_stage_list_is_reported() -> void:
	var data := _plane()
	data["realms"][0].erase("stages")
	assert_string_contains(RealmTable.from_dict(data).errors[0], "'stages' must be a list")


func test_stage_numbers_must_follow_their_position() -> void:
	var data := _plane()
	data["realms"][0]["stages"][3]["number"] = 7
	var table := RealmTable.from_dict(data)
	assert_eq(table.errors.size(), 1)
	assert_string_contains(table.errors[0], "stage 4: 'number' must be 4")


func test_stage_costs_come_from_the_formula_as_closed_numbers() -> void:
	var data := _plane()
	data["realms"][0]["base_qi_cost"] = 200
	data["realms"][0]["qi_cost_growth"] = 2
	var realm := RealmTable.from_dict(data).realm(1)
	assert_eq(realm.stage(1).qi_cost, 200)
	assert_eq(realm.stage(2).qi_cost, 400)
	assert_eq(realm.stage(9).qi_cost, 51000, "200 x 2^8 = 51,200, closed to 51,000")
	for stage_def in realm.stages:
		assert_true(ClosedNumbers.is_closed(stage_def.qi_cost), "stage %d" % stage_def.number)


func test_base_cost_must_be_a_whole_closed_number_above_zero() -> void:
	for bad_value: Variant in [2.5, 0, -100, "100", null, 101]:
		var data := _plane()
		data["realms"][0]["base_qi_cost"] = bad_value
		var table := RealmTable.from_dict(data)
		assert_eq(table.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(table.errors[0], "'base_qi_cost'")


func test_cost_growth_must_be_above_one() -> void:
	for bad_value: Variant in [1, 0.5, 0, -2, "1.5", null]:
		var data := _plane()
		data["realms"][0]["qi_cost_growth"] = bad_value
		var table := RealmTable.from_dict(data)
		assert_eq(table.errors.size(), 1, "value %s" % str(bad_value))
		assert_string_contains(table.errors[0], "'qi_cost_growth' must be a number above 1")


func test_growth_too_small_to_survive_rounding_is_reported() -> void:
	var data := _plane()
	data["realms"][0]["base_qi_cost"] = 1
	data["realms"][0]["qi_cost_growth"] = 1.1
	var table := RealmTable.from_dict(data)
	assert_false(table.is_valid())
	assert_string_contains(table.errors[0], "does not grow over the previous stage")


func test_realm_without_content_does_not_need_a_formula() -> void:
	var data := _plane()
	data["realms"][0]["stages"] = []
	data["realms"][0].erase("base_qi_cost")
	data["realms"][0].erase("qi_cost_growth")
	assert_true(RealmTable.from_dict(data).is_valid())


func test_stage_texts_are_required() -> void:
	var data := _plane()
	data["realms"][0]["stages"][0]["name"] = ""
	data["realms"][0]["stages"][0].erase("unlocks")
	var table := RealmTable.from_dict(data)
	assert_eq(table.errors.size(), 2)


func test_all_problems_are_reported_at_once() -> void:
	var data := _plane()
	data.erase("id")
	data["realms"][0]["meaning"] = ""
	data["realms"][0]["base_qi_cost"] = 251
	assert_eq(RealmTable.from_dict(data).errors.size(), 3)


# --- helpers ----------------------------------------------------------------

func _write_temp(text: String) -> void:
	var file := FileAccess.open(TEMP_FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _plane() -> Dictionary:
	var stages := []
	for number in range(1, 10):
		stages.append({
			"number": number,
			"name": "Stage %d" % number,
			"tempers": "something",
			"unlocks": "something",
		})
	return {
		"id": "test",
		"name": "Test plane",
		"power_unit": "marks",
		"realms": [{
			"order": 1,
			"id": "first",
			"name": "First realm",
			"meaning": "something",
			"base_qi_cost": 100,
			"qi_cost_growth": 1.5,
			"stages": stages,
		}],
	}
