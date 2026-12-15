extends GutTest
## Step 5: turning a game into save data and back.

var codec: SaveCodec


func before_each() -> void:
	codec = SaveCodec.new()


# --- round trip -------------------------------------------------------------

func test_every_field_survives_the_round_trip() -> void:
	var state := _state()
	var decoded := codec.decode(codec.encode(state))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	_assert_same(decoded.state, state)


func test_the_round_trip_survives_being_written_as_text() -> void:
	var state := _state()
	var text := JSON.stringify(codec.encode(state), "\t", false, true)
	var decoded := codec.decode(JSON.parse_string(text))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	_assert_same(decoded.state, state)


func test_a_new_game_survives_the_round_trip() -> void:
	var decoded := codec.decode(codec.encode(GameState.new()))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	_assert_same(decoded.state, GameState.new())


func test_the_save_carries_its_version() -> void:
	assert_eq(codec.encode(GameState.new())["version"], SaveCodec.VERSION)


func test_talent_is_saved_by_name_not_by_position() -> void:
	var state := GameState.new()
	state.character.talent = Character.Talent.PURE
	assert_eq(codec.encode(state)["character"]["talent"], "pure")


# --- data that cannot be used -----------------------------------------------

func test_a_save_without_version_is_rejected() -> void:
	var data := codec.encode(_state())
	data.erase("version")
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_false(decoded.from_newer_version)
	assert_string_contains(decoded.errors[0], "'version'")


func test_a_version_that_is_not_a_whole_number_above_zero_is_rejected() -> void:
	for bad_value: Variant in [0, -1, 1.5, "1", null]:
		var data := codec.encode(_state())
		data["version"] = bad_value
		assert_false(codec.decode(data).is_ok(), "value %s" % str(bad_value))


func test_a_save_from_a_newer_version_is_flagged_not_treated_as_damaged() -> void:
	var data := codec.encode(_state())
	data["version"] = SaveCodec.VERSION + 1
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_true(decoded.from_newer_version)


func test_a_save_without_character_is_rejected() -> void:
	var data := codec.encode(_state())
	data.erase("character")
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "'character' must be an object")


func test_impossible_character_values_are_rejected() -> void:
	var bad_fields := {
		"name": [5, null],
		"realm_order": [0, -1, 1.5, "1", null],
		"stage": [0, 10, 2.5, "3", null],
		"qi": [-1.0, "100", null],
		"talent": ["legendary", 2, null],
		"flame": [0.0, 0.4, -1.0, "1", null],
		"realm_qi_total": [-1.0, "50", null],
		"realm_qi_solid": [-1.0, 5000.0, "50", null],
		"injury_seconds_left": [-1.0, "0", null],
		"injury_streak": [-1, 1.5, "0", null],
	}
	for field: String in bad_fields:
		for bad_value: Variant in bad_fields[field]:
			var data := codec.encode(_state())
			data["character"][field] = bad_value
			var decoded := codec.decode(data)
			assert_false(decoded.is_ok(), "%s = %s" % [field, str(bad_value)])
			assert_eq(decoded.errors.size(), 1, "%s = %s" % [field, str(bad_value)])


func test_a_solid_part_a_rounding_hair_above_the_whole_is_taken_back() -> void:
	# Saves written while rounding could leave it so must not be lost.
	var data := codec.encode(_state())
	var whole: float = data["character"]["realm_qi_total"]
	data["character"]["realm_qi_solid"] = whole * (1.0 + 1e-15)
	var decoded := codec.decode(data)
	assert_true(decoded.is_ok(), str(decoded.errors))
	assert_eq(decoded.state.character.realm_qi_solid, whole)
	data["character"]["realm_qi_solid"] = whole + 0.01
	assert_false(codec.decode(data).is_ok(), "more than a hair is still a broken save")


func test_a_missing_character_field_is_rejected() -> void:
	for field: String in ["name", "realm_order", "stage", "qi", "talent", "flame", "realm_qi_total", "realm_qi_solid", "injury_seconds_left", "injury_streak"]:
		var data := codec.encode(_state())
		data["character"].erase(field)
		assert_false(codec.decode(data).is_ok(), "without %s" % field)


func test_a_negative_save_moment_is_rejected() -> void:
	var data := codec.encode(_state())
	data["saved_at"] = -5.0
	assert_false(codec.decode(data).is_ok())


func test_every_problem_is_reported_at_once() -> void:
	var data := codec.encode(_state())
	data["character"]["stage"] = 12
	data["character"]["qi"] = -3.0
	data["character"]["talent"] = "legendary"
	assert_eq(codec.decode(data).errors.size(), 3)


# --- guided cultivation -----------------------------------------------------

func test_a_save_without_circulation_is_rejected() -> void:
	var data := codec.encode(_state())
	data.erase("circulation")
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "'circulation' must be an object")


func test_impossible_circulation_values_are_rejected() -> void:
	var bad_fields := {
		"impulse": [-1.0, "50", null],
		"day": [20261205, null],
		"active_seconds_today": [-1.0, "0", null],
		"good_laps_today": [-1, 1.5, "0", null],
		"flame_gained_today": [-0.01, "0", null],
	}
	for field: String in bad_fields:
		for bad_value: Variant in bad_fields[field]:
			var data := codec.encode(_state())
			data["circulation"][field] = bad_value
			var decoded := codec.decode(data)
			assert_false(decoded.is_ok(), "%s = %s" % [field, str(bad_value)])
			assert_eq(decoded.errors.size(), 1, "%s = %s" % [field, str(bad_value)])


# --- the real older version -------------------------------------------------

func test_a_version_1_save_is_upgraded() -> void:
	var decoded := codec.decode(_version_1_save())
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	var character := decoded.state.character
	assert_eq(decoded.state.player_full_name(), "Li Wei")
	assert_eq(character.stage, 5)
	assert_eq(character.qi, 321.5)
	assert_eq(character.talent, Character.Talent.CLEAR)
	assert_eq(character.injury_streak, 2)
	assert_almost_eq(character.foundation(), 62.5, 0.0001, "the foundation it had is kept")
	assert_eq(decoded.state.circulation.impulse, 0.0)
	assert_eq(decoded.state.circulation.good_laps_today, 0)


func test_a_version_1_foundation_is_kept_with_the_real_scale_of_the_foundation() -> void:
	codec.full_foundation_share = 0.1
	var character := codec.decode(_version_1_save()).state.character
	character.solid_worth = 10.0
	assert_almost_eq(character.foundation(), 62.5, 0.0001, "not 100: a tenth of the qi is a whole foundation")


func test_the_game_tells_the_save_the_scale_of_the_foundation() -> void:
	var store := SaveStore.new("user://test_scale/")
	Game.new(RealmTable.load_from_file("res://data/mortal_plane.json"), GameRules.load_from_file("res://data/rules.json"), FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, FixedClock.new(), FixedDice.new())
	assert_eq(store.codec().full_foundation_share, 0.1)


func test_a_version_1_save_with_a_broken_foundation_is_rejected() -> void:
	var save := _version_1_save()
	save["character"]["foundation"] = "solid"
	assert_false(codec.decode(save).is_ok())


func test_a_version_1_save_without_character_is_rejected_not_crashed() -> void:
	var save := _version_1_save()
	save.erase("character")
	var decoded := codec.decode(save)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "'character' must be an object")


# --- version 2 --------------------------------------------------------------

func test_a_version_2_save_splits_the_name_and_has_already_begun() -> void:
	var decoded := codec.decode(_version_2_save("Li Wei"))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.family_name, "Li")
	assert_eq(decoded.state.character.name, "Wei")
	assert_true(decoded.state.begun)
	assert_eq(decoded.state.character.stage, 4)
	assert_eq(decoded.state.circulation.good_laps_today, 12)


func test_a_version_2_name_of_one_word_stays_as_the_given_name() -> void:
	var decoded := codec.decode(_version_2_save("Wei"))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.family_name, "")
	assert_eq(decoded.state.player_full_name(), "Wei")


func test_the_surname_and_the_beginning_must_be_in_the_save() -> void:
	for key: String in ["family_name", "begun"]:
		var data := codec.encode(_state())
		data.erase(key)
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), "without %s" % key)
		assert_string_contains(decoded.errors[0], "'%s'" % key)
	var wrong := codec.encode(_state())
	wrong["begun"] = "yes"
	assert_false(codec.decode(wrong).is_ok())


# --- the upgrade mechanism --------------------------------------------------
# These tests use a made-up future: a game two versions ahead of this one.

func test_an_older_save_is_upgraded_step_by_step() -> void:
	var future := _future_codec()
	var decoded := future.decode(SaveCodec.new().encode(_state()))
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.character.name, "Li Wei +first +second")
	assert_eq(decoded.state.character.stage, 5)


func test_a_save_one_version_behind_only_takes_the_last_step() -> void:
	var future := _future_codec()
	var save := SaveCodec.new().encode(_state())
	save["version"] = SaveCodec.VERSION + 1
	assert_eq(future.decode(save).state.character.name, "Li Wei +second")


func test_a_save_that_is_up_to_date_is_not_upgraded() -> void:
	var future := _future_codec()
	var decoded := future.decode(future.encode(_state()))
	assert_eq(decoded.state.character.name, "Li Wei")


func test_a_version_1_save_goes_through_every_step() -> void:
	var decoded := _future_codec().decode(_version_1_save())
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.player_full_name(), "Li Wei +first +second")
	assert_almost_eq(decoded.state.character.foundation(), 62.5, 0.0001)


func test_an_older_save_without_an_upgrade_step_is_rejected() -> void:
	var future := SaveCodec.new()
	future.current_version = SaveCodec.VERSION + 2
	future.migrations[SaveCodec.VERSION + 1] = func(data: Dictionary) -> Dictionary: return data
	var decoded := future.decode(SaveCodec.new().encode(_state()))
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "no way to upgrade a save from version %d" % SaveCodec.VERSION)


# --- version 4: relatives and pace --------------------------------------------

func test_a_version_3_save_gets_no_relatives_and_pace_one() -> void:
	var old := _version_2_save("Li Wei")
	old["version"] = 3
	old["family_name"] = "Li"
	old["begun"] = true
	old["character"]["name"] = "Wei"
	var decoded := codec.decode(old)
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.family.size(), 0, "the game makes them when it opens the save")
	assert_eq(decoded.state.character.pace, 1.0)
	assert_eq(decoded.state.character.stage, 4)


func test_the_relatives_must_be_a_list() -> void:
	var data := codec.encode(_state())
	data["family"] = "eleven"
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "'family' must be a list")
	data.erase("family")
	assert_false(codec.decode(data).is_ok())


func test_a_broken_relative_is_reported_with_its_place() -> void:
	# As read from a file: plain lists, where anything can be found.
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(_state())))
	data["family"][1]["role"] = "cousin"
	data["family"][1]["sex"] = 3
	data["family"][1]["element"] = "air"
	data["family"][1]["age"] = -1
	data["family"][1]["comprehension"] = 11
	data["family"][1]["fortune"] = 0
	data["family"][1]["loyalty"] = 101
	data["family"][1]["cultivates"] = "no"
	data["family"][1]["talent_known"] = 1
	data["family"][1]["character"]["stage"] = 10
	data["family"][1]["character"]["pace"] = 0.0
	data["family"].append("not a relative")
	var decoded := codec.decode(data)
	var all := "\n".join(decoded.errors)
	assert_false(decoded.is_ok())
	assert_eq(decoded.errors.size(), 12, all)
	for field: String in ["'role'", "'sex'", "'element'", "'age'", "'comprehension'", "'fortune'", "'loyalty'", "'cultivates'", "'talent_known'"]:
		assert_string_contains(all, "family[1]: %s" % field)
	assert_string_contains(all, "family[1].character: 'stage'")
	assert_string_contains(all, "family[1].character: 'pace'")
	assert_string_contains(all, "family[2] must be an object")


func test_a_relative_without_character_is_rejected() -> void:
	var data := codec.encode(_state())
	data["family"][0].erase("character")
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "family[0]: 'character' must be an object")


func test_two_relatives_cannot_share_an_id() -> void:
	var data := codec.encode(_state())
	data["family"][1]["id"] = 1
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "family[1]: 'id' repeats")


func test_traits_must_be_two_known_ones_that_are_not_opposites() -> void:
	for broken: Variant in [["proud"], ["proud", "proud"], ["proud", "serene"], ["proud", "brave"], ["proud", 4], "proud", ["proud", "loyal", "patient"]]:
		var data := codec.encode(_state())
		data["family"][0]["traits"] = broken
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), str(broken))
		assert_string_contains(decoded.errors[0], "family[0]: 'traits'")


func test_the_players_pace_must_be_in_the_save() -> void:
	var data := codec.encode(_state())
	data["character"].erase("pace")
	var decoded := codec.decode(data)
	assert_false(decoded.is_ok())
	assert_string_contains(decoded.errors[0], "character: 'pace'")


func test_traits_and_roles_are_saved_by_name_not_by_position() -> void:
	var saved: Dictionary = codec.encode(_state())["family"][0]
	assert_eq(saved["role"], "great_uncle")
	assert_eq(saved["sex"], "male")
	assert_eq(saved["element"], "water")
	assert_eq(saved["traits"], ["proud", "resentful"])


# --- version 5: how far the player has come -------------------------------------

func test_a_version_4_save_remembers_where_the_character_stands() -> void:
	var old := codec.encode(_state())
	old["version"] = 4
	old.erase("progress_peak")
	old["character"]["stage"] = 5
	var decoded := codec.decode(old)
	assert_true(decoded.is_ok(), "errors: %s" % ", ".join(decoded.errors))
	assert_eq(decoded.state.progress_peak, 5)
	old["character"]["realm_order"] = 2
	old["character"]["stage"] = 1
	assert_eq(codec.decode(old).state.progress_peak, 10)


func test_the_progress_must_be_a_whole_number_above_zero() -> void:
	for broken: Variant in [0, -3, 2.5, "far", null]:
		var data := codec.encode(_state())
		data["progress_peak"] = broken
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), str(broken))
		assert_string_contains(decoded.errors[0], "'progress_peak'")


# --- helpers ----------------------------------------------------------------

func _future_codec() -> SaveCodec:
	var future := SaveCodec.new()
	future.current_version = SaveCodec.VERSION + 2
	future.migrations[SaveCodec.VERSION] = func(data: Dictionary) -> Dictionary:
		data["character"]["name"] += " +first"
		return data
	future.migrations[SaveCodec.VERSION + 1] = func(data: Dictionary) -> Dictionary:
		data["character"]["name"] += " +second"
		return data
	return future


# A save exactly as version 1 of the game wrote it.
func _version_1_save() -> Dictionary:
	return {
		"version": 1,
		"saved_at": 1796515200.0,
		"character": {
			"name": "Li Wei",
			"realm_order": 1,
			"stage": 5,
			"qi": 321.5,
			"talent": "clear",
			"flame": 1.37,
			"foundation": 62.5,
			"injury_seconds_left": 0.0,
			"injury_streak": 2,
		},
	}


# A save exactly as version 2 of the game wrote it.
func _version_2_save(whole_name: String) -> Dictionary:
	return {
		"version": 2,
		"saved_at": 1796515200.0,
		"character": {
			"name": whole_name,
			"realm_order": 1,
			"stage": 4,
			"qi": 212.0,
			"talent": "common",
			"flame": 1.06,
			"realm_qi_total": 700.0,
			"realm_qi_solid": 420.0,
			"injury_seconds_left": 0.0,
			"injury_streak": 0,
		},
		"circulation": {
			"impulse": 78.0,
			"day": "2026-12-05",
			"active_seconds_today": 900.0,
			"good_laps_today": 12,
			"flame_gained_today": 0.02,
		},
	}


func _state() -> GameState:
	var state := GameState.new()
	state.saved_at = 1796515200.123456
	state.family_name = "Ouyáng"
	state.begun = false
	state.progress_peak = 7
	state.character.name = "Li Wei"
	state.character.realm_order = 1
	state.character.stage = 5
	state.character.qi = 1234.56789012345
	state.character.talent = Character.Talent.CLEAR
	state.character.flame = 1.37
	state.character.realm_qi_total = 4000.0
	state.character.realm_qi_solid = 2500.0
	state.character.injury_seconds_left = 5400.25
	state.character.injury_streak = 2
	state.circulation.impulse = 73.25
	state.circulation.day = "2026-12-05"
	state.circulation.active_seconds_today = 1834.5
	state.circulation.good_laps_today = 37
	state.circulation.flame_gained_today = 0.03
	state.character.pace = 1.0
	state.family = [_member(1, FamilyMember.Role.GREAT_UNCLE), _member(2, FamilyMember.Role.CHILD)]
	state.family[1].cultivates = false
	state.family[1].talent_known = false
	return state


func _member(id: int, role: FamilyMember.Role) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = id
	member.role = role
	member.sex = FamilyMember.Sex.MALE
	member.age = 71 + id
	member.comprehension = 3 + id
	member.fortune = 9
	member.loyalty = 62.0
	member.traits = [FamilyMember.Trait.PROUD, FamilyMember.Trait.RESENTFUL]
	member.element = FamilyMember.Element.WATER
	member.character.name = "Qingshan"
	member.character.realm_order = 2
	member.character.stage = 2
	member.character.qi = 17.25
	member.character.talent = Character.Talent.TURBID
	member.character.flame = 0.71
	member.character.pace = 1.1875
	member.character.realm_qi_total = 100.0
	member.character.realm_qi_solid = 50.0
	member.character.injury_seconds_left = 12.5
	member.character.injury_streak = 1
	return member


func _assert_same_character(actual: Character, expected: Character, who: String) -> void:
	for field: String in ["name", "realm_order", "stage", "qi", "talent", "flame", "pace", "realm_qi_total", "realm_qi_solid", "injury_seconds_left", "injury_streak"]:
		assert_eq(actual.get(field), expected.get(field), "%s: %s" % [who, field])


func _assert_same(actual: GameState, expected: GameState) -> void:
	assert_eq(actual.saved_at, expected.saved_at, "saved_at")
	assert_eq(actual.family_name, expected.family_name, "family_name")
	assert_eq(actual.begun, expected.begun, "begun")
	assert_eq(actual.progress_peak, expected.progress_peak, "progress_peak")
	assert_eq(actual.character.name, expected.character.name, "name")
	assert_eq(actual.character.realm_order, expected.character.realm_order, "realm_order")
	assert_eq(actual.character.stage, expected.character.stage, "stage")
	assert_eq(actual.character.qi, expected.character.qi, "qi")
	assert_eq(actual.character.talent, expected.character.talent, "talent")
	assert_eq(actual.character.flame, expected.character.flame, "flame")
	assert_eq(actual.character.realm_qi_total, expected.character.realm_qi_total, "realm_qi_total")
	assert_eq(actual.character.realm_qi_solid, expected.character.realm_qi_solid, "realm_qi_solid")
	assert_eq(actual.circulation.impulse, expected.circulation.impulse, "impulse")
	assert_eq(actual.circulation.day, expected.circulation.day, "day")
	assert_eq(actual.circulation.active_seconds_today, expected.circulation.active_seconds_today, "active_seconds_today")
	assert_eq(actual.circulation.good_laps_today, expected.circulation.good_laps_today, "good_laps_today")
	assert_eq(actual.circulation.flame_gained_today, expected.circulation.flame_gained_today, "flame_gained_today")
	assert_eq(actual.character.injury_seconds_left, expected.character.injury_seconds_left, "injury_seconds_left")
	assert_eq(actual.character.injury_streak, expected.character.injury_streak, "injury_streak")
	assert_eq(actual.character.pace, expected.character.pace, "pace")
	assert_eq(actual.family.size(), expected.family.size(), "family size")
	for index in range(mini(actual.family.size(), expected.family.size())):
		var who := "family[%d]" % index
		for field: String in ["id", "role", "sex", "age", "comprehension", "fortune", "loyalty", "traits", "element", "cultivates", "talent_known"]:
			assert_eq(actual.family[index].get(field), expected.family[index].get(field), "%s: %s" % [who, field])
		_assert_same_character(actual.family[index].character, expected.family[index].character, who)


# --- version 15: how each person looks ---------------------------------------

func test_each_persons_look_is_saved_and_read_back() -> void:
	var state := GameState.new()
	state.character.look = {"body": "mujer", "age": 0, "pieces": ["a", "b"], "colours": {"a": [[1, 2, 3]]}}
	var member := FamilyMember.new()
	member.id = 4
	member.traits = [FamilyMember.Trait.DISCIPLINED, FamilyMember.Trait.PATIENT]
	member.character.name = "Lan"
	member.character.look = {"body": "nino", "age": 0}
	state.family.append(member)
	var decoded := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(state))))
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.character.look["body"], "mujer")
	assert_eq(decoded.state.character.look["pieces"], ["a", "b"])
	assert_eq(decoded.state.family[0].character.look["body"], "nino")


func test_a_version_14_save_gets_empty_looks() -> void:
	var state := GameState.new()
	var member := FamilyMember.new()
	member.id = 2
	member.traits = [FamilyMember.Trait.DISCIPLINED, FamilyMember.Trait.PATIENT]
	state.family.append(member)
	var data: Dictionary = codec.encode(state)
	data["version"] = 14
	data["character"].erase("look")
	data["family"][0]["character"].erase("look")
	var decoded := codec.decode(data)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.character.look, {})
	assert_eq(decoded.state.family[0].character.look, {})


func test_a_look_that_is_not_an_object_is_rejected() -> void:
	var data: Dictionary = codec.encode(GameState.new())
	data["character"]["look"] = "pretty"
	var decoded := codec.decode(data)
	assert_eq(decoded.errors.size(), 1)
	assert_string_contains(decoded.errors[0], "'look' must be an object")


# --- notices (version 16) -------------------------------------------------------

func _notice(id: int, kind: String) -> Notice:
	var notice := Notice.new()
	notice.id = id
	notice.kind = kind
	notice.at = 1796515200.5
	return notice


func test_the_notices_are_saved_and_read_back() -> void:
	var state := GameState.new()
	var event := _notice(3, Notice.EVENT)
	event.key = "event:lost_child:4"
	event.pending = true
	event.popped = true
	var risen := _notice(4, Notice.MEMBER_ROSE)
	risen.member = 4
	risen.count = 2
	risen.number = 5
	risen.read = true
	state.notices = [event, risen]
	state.next_notice_id = 5
	var decoded := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(state))))
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.next_notice_id, 5)
	assert_eq(decoded.state.notices.size(), 2)
	var back := decoded.state.notices[0]
	assert_eq([back.id, back.kind, back.key, back.pending, back.popped, back.read], [3, Notice.EVENT, "event:lost_child:4", true, true, false])
	assert_almost_eq(back.at, 1796515200.5, 0.001)
	back = decoded.state.notices[1]
	assert_eq([back.id, back.kind, back.member, back.count, back.number, back.read], [4, Notice.MEMBER_ROSE, 4, 2, 5, true])


func test_a_version_15_save_gets_no_notices() -> void:
	var data: Dictionary = codec.encode(GameState.new())
	data["version"] = 15
	data.erase("notices")
	data.erase("next_notice_id")
	var decoded := codec.decode(data)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.notices.size(), 0)
	assert_eq(decoded.state.next_notice_id, 1)


func test_a_broken_notice_drops_the_list_and_is_reported() -> void:
	for broken: Dictionary in [
		{"kind": "gossip"},
		{"count": 0},
		{"member": -1},
		{"read": "yes"},
		{"at": -5.0},
		{"key": 7},
	]:
		var state := GameState.new()
		state.notices = [_notice(1, Notice.HEALED)]
		state.next_notice_id = 2
		var data: Dictionary = codec.encode(state)
		data["notices"][0].merge(broken, true)
		var decoded := codec.decode(data)
		assert_eq(decoded.errors.size(), 1, str(broken))
		assert_string_contains(decoded.errors[0], "'notices'")


func test_two_notices_cannot_share_an_id_and_the_next_is_above_them() -> void:
	var state := GameState.new()
	state.notices = [_notice(2, Notice.HEALED), _notice(2, Notice.HEALED)]
	state.next_notice_id = 3
	var decoded := codec.decode(codec.encode(state))
	assert_eq(decoded.errors.size(), 1)
	state.notices = [_notice(2, Notice.HEALED)]
	state.next_notice_id = 2
	decoded = codec.decode(codec.encode(state))
	assert_eq(decoded.errors.size(), 1)
	assert_string_contains(decoded.errors[0], "next_notice_id")


func test_a_held_full_bar_is_kept() -> void:
	var state := GameState.new()
	state.circulation.impulse = 120.0
	state.circulation.held = true
	var decoded := codec.decode(codec.encode(state))
	assert_true(decoded.errors.is_empty(), str(decoded.errors))
	assert_true(decoded.state.circulation.held)
	assert_eq(decoded.state.circulation.impulse, 120.0)


func test_a_version_16_save_holds_nothing() -> void:
	var data := codec.encode(GameState.new())
	data["version"] = 16
	(data["circulation"] as Dictionary).erase("held")
	var decoded := codec.decode(data)
	assert_true(decoded.errors.is_empty(), str(decoded.errors))
	assert_false(decoded.state.circulation.held)
