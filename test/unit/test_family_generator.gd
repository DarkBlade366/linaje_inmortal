extends GutTest
## Phase 3, step 1: the starting family and the numbers it is made from.

const RULES_FILE := "res://data/family.json"

var rules: FamilyRules
var names: NameLists
var table: RealmTable


func before_each() -> void:
	rules = FamilyRules.load_from_file(RULES_FILE)
	names = NameLists.load_from_file("res://data/names.json")
	table = RealmTable.load_from_file("res://data/mortal_plane.json")


func _family(seed_number: int, taken: PackedStringArray = []) -> Array[FamilyMember]:
	return FamilyGenerator.new(rules, names, table, SeededDice.new(seed_number)).generate(taken)


func _of_role(family: Array[FamilyMember], role: FamilyMember.Role) -> Array[FamilyMember]:
	return family.filter(func(member: FamilyMember) -> bool: return member.role == role)


func _raw_rules() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RULES_FILE))


# --- the data files ----------------------------------------------------------

func test_the_real_family_file_is_valid() -> void:
	assert_eq(rules.errors.size(), 0, "errors: %s" % ", ".join(rules.errors))
	assert_eq(rules.family_size(), 11)
	assert_eq(rules.talent_chances[Character.Talent.PURE], 0.0)


func test_the_name_lists_are_long_enough_and_never_repeat() -> void:
	assert_eq(names.errors.size(), 0, "errors: %s" % ", ".join(names.errors))
	assert_gte(names.family.size(), 40)
	assert_gte(names.given_female.size(), 60)
	assert_gte(names.given_male.size(), 60)
	var seen := {}
	for given_name in names.given:
		assert_false(seen.has(given_name), "repeated name: %s" % given_name)
		seen[given_name] = true
	for surname in names.family:
		assert_false(seen.has(surname), "a surname is also a given name: %s" % surname)


func test_a_missing_family_file_is_reported() -> void:
	assert_string_contains(FamilyRules.load_from_file("res://data/nothing.json").errors[0], "file not found")


func test_an_empty_family_file_reports_every_section() -> void:
	var broken := FamilyRules.from_dict({})
	var all := ", ".join(broken.errors)
	for section: String in ["talent_chances", "flame", "pace", "start", "roles"]:
		assert_string_contains(all, "'%s'" % section)


func test_talent_chances_must_add_up_to_one() -> void:
	var raw := _raw_rules()
	raw["talent_chances"]["common"] = 0.5
	assert_string_contains(", ".join(FamilyRules.from_dict(raw).errors), "must add up to 1")


func test_a_flame_below_the_minimum_is_reported() -> void:
	var raw := _raw_rules()
	raw["flame"]["lowest"] = 0.3
	assert_string_contains(", ".join(FamilyRules.from_dict(raw).errors), "'lowest' cannot be below")


func test_a_broken_role_is_reported_with_its_place() -> void:
	var raw := _raw_rules()
	raw["roles"]["uncle"]["age"] = [60, 45]
	raw["roles"]["uncle"]["stages"] = [10]
	raw["roles"]["adult"]["loyalty"] = [50]
	raw["roles"]["youth"]["cultivates"] = "yes"
	raw["roles"].erase("child")
	var all := ", ".join(FamilyRules.from_dict(raw).errors)
	assert_string_contains(all, "family.roles.uncle: 'age'")
	assert_string_contains(all, "family.roles.uncle: 'stages'")
	assert_string_contains(all, "family.roles.adult: 'loyalty'")
	assert_string_contains(all, "family.roles.youth: 'cultivates'")
	assert_string_contains(all, "family.roles: 'child'")


func test_a_pace_that_leaves_one_out_is_reported() -> void:
	var raw := _raw_rules()
	raw["pace"]["lowest_last_stage"] = 1.1
	assert_string_contains(", ".join(FamilyRules.from_dict(raw).errors), "family.pace")
	raw = _raw_rules()
	raw["pace"]["highest_first_stage"] = 0.9
	assert_string_contains(", ".join(FamilyRules.from_dict(raw).errors), "family.pace")
	raw = _raw_rules()
	raw["pace"].erase("lowest_first_stage")
	assert_string_contains(", ".join(FamilyRules.from_dict(raw).errors), "lowest_first_stage")


# --- the family --------------------------------------------------------------

func test_the_family_has_its_eleven_fixed_roles() -> void:
	var family := _family(1)
	assert_eq(family.size(), 11)
	assert_eq(_of_role(family, FamilyMember.Role.GREAT_UNCLE).size(), 1)
	assert_eq(_of_role(family, FamilyMember.Role.UNCLE).size(), 2)
	assert_eq(_of_role(family, FamilyMember.Role.ADULT).size(), 4)
	assert_eq(_of_role(family, FamilyMember.Role.YOUTH).size(), 3)
	assert_eq(_of_role(family, FamilyMember.Role.CHILD).size(), 1)
	for index in range(family.size()):
		assert_eq(family[index].id, index + 1)


func test_each_role_starts_at_its_stage() -> void:
	var family := _family(2)
	var stages: Array[int] = []
	for member in family:
		stages.append(member.character.stage)
	assert_eq(stages, [2, 7, 8, 3, 4, 5, 6, 1, 2, 2, 1] as Array[int])
	assert_eq(family[0].character.realm_order, 2, "the great-uncle is in the second realm")
	for index in range(1, family.size()):
		assert_eq(family[index].character.realm_order, 1)


func test_the_same_dice_give_the_same_family() -> void:
	var first := _family(77)
	var second := _family(77)
	var other := _family(78)
	var same_as_other := true
	for index in range(first.size()):
		assert_eq(first[index].character.name, second[index].character.name)
		assert_eq(first[index].character.flame, second[index].character.flame)
		assert_eq(first[index].traits, second[index].traits)
		same_as_other = same_as_other and first[index].character.name == other[index].character.name
	assert_false(same_as_other, "another seed gives another family")


func test_every_number_stays_inside_its_limits_in_many_families() -> void:
	for seed_number in range(200):
		for member in _family(seed_number):
			var role_rules := rules.role(member.role)
			var character := member.character
			var who := "seed %d, member %d" % [seed_number, member.id]
			assert_between(member.age, role_rules.age_lowest, role_rules.age_highest, who)
			assert_between(member.loyalty, role_rules.loyalty_lowest, role_rules.loyalty_highest, who)
			assert_between(member.comprehension, 1, 10, who)
			assert_between(member.fortune, 1, 10, who)
			if role_rules.has_own_flame():
				assert_between(character.flame, role_rules.flame_lowest, role_rules.flame_highest, who)
			else:
				assert_between(character.flame, 0.7, 1.3, who)
			assert_eq(member.traits.size(), 2, who)
			assert_ne(member.traits[0], member.traits[1], who)
			assert_ne(member.traits[1], FamilyMember.opposite(member.traits[0]), who)
			assert_false(character.name.is_empty(), who)
	# 200 families x 11 members x ~8 checks would flood the log if they failed;
	# reaching here means all of them held.


func test_nobody_shares_a_name_nor_takes_the_players() -> void:
	for seed_number in range(100):
		var seen := {"Wei": true}
		for member in _family(seed_number, ["Wei"]):
			assert_false(seen.has(member.character.name), "seed %d repeats %s" % [seed_number, member.character.name])
			seen[member.character.name] = true


func test_names_match_the_sex() -> void:
	for member in _family(5):
		var list := names.given_female if member.sex == FamilyMember.Sex.FEMALE else names.given_male
		assert_true(list.has(member.character.name), member.character.name)


func test_the_starting_family_is_poor_in_talent() -> void:
	for seed_number in range(100):
		for member in _family(seed_number):
			if member.role == FamilyMember.Role.CHILD:
				continue
			assert_lte(member.character.talent, Character.Talent.CLEAR, "seed %d" % seed_number)
			assert_true(member.talent_known)


func test_the_child_has_a_good_root_nobody_knows_and_has_not_started() -> void:
	var clear := 0
	for seed_number in range(300):
		var child := _family(seed_number)[10]
		assert_eq(child.role, FamilyMember.Role.CHILD)
		assert_eq(child.age, 6)
		assert_false(child.talent_known)
		assert_false(child.cultivates)
		assert_eq(child.character.qi, 0.0)
		assert_true(child.character.talent == Character.Talent.CLEAR or child.character.talent == Character.Talent.PURE)
		if child.character.talent == Character.Talent.CLEAR:
			clear += 1
	assert_between(clear, 180, 240, "about 70 % of 300 children have a clear root")


func test_every_family_has_a_hidden_gem() -> void:
	for seed_number in range(300):
		var gems := 0
		var modest := 0
		for member in _family(seed_number):
			var is_grown := member.role == FamilyMember.Role.ADULT or member.role == FamilyMember.Role.YOUTH
			if is_grown and member.character.talent <= Character.Talent.COMMON:
				modest += 1
				if member.character.flame >= 1.2:
					gems += 1
		if modest > 0:
			assert_gt(gems, 0, "seed %d has no hidden gem" % seed_number)


func test_talents_and_flames_follow_the_design_table() -> void:
	var talents := [0, 0, 0, 0, 0]
	var dim := 0
	var bright := 0
	var rolled := 0
	var dice := SeededDice.new(9)
	for _index in range(20000):
		var flame := rules.roll_flame(dice)
		rolled += 1
		if flame < 0.9:
			dim += 1
		elif flame >= 1.2:
			bright += 1
	assert_almost_eq(float(dim) / rolled, 0.22, 0.015)
	assert_almost_eq(float(bright) / rolled, 0.056, 0.01)
	var grown := 0
	for seed_number in range(400):
		for member in _family(seed_number):
			if member.role != FamilyMember.Role.CHILD:
				talents[member.character.talent] += 1
				grown += 1
	assert_almost_eq(float(talents[Character.Talent.TURBID]) / grown, 0.35, 0.03)
	assert_almost_eq(float(talents[Character.Talent.COMMON]) / grown, 0.47, 0.03)
	assert_almost_eq(float(talents[Character.Talent.CLEAR]) / grown, 0.18, 0.03)


func test_the_pace_stays_in_range_and_gathers_around_one() -> void:
	var dice := SeededDice.new(3)
	var near_one := 0
	for _index in range(5000):
		var pace := rules.roll_pace(dice, 5)
		assert_between(pace, 0.8, 1.25)
		if pace >= 0.95 and pace <= 1.06:
			near_one += 1
	assert_gt(near_one, 1900, "a quarter of the range holds well over a third of the rolls")
	assert_eq(rules.roll_pace(FixedDice.new([0.5, 0.5]), 5), 1.0)


func test_the_range_of_the_pace_widens_with_the_stage() -> void:
	var lowest := {1: 0.9, 5: 0.8, 9: 0.7}
	var highest := {1: 1.1, 5: 1.25, 9: 1.4}
	for stage: int in lowest:
		assert_almost_eq(rules.roll_pace(FixedDice.new([0.0, 0.0]), stage), lowest[stage], 0.000001, "stage %d" % stage)
		assert_almost_eq(rules.roll_pace(FixedDice.new([0.999999, 0.999999]), stage), highest[stage], 0.0001, "stage %d" % stage)
		assert_eq(rules.roll_pace(FixedDice.new([0.5, 0.5]), stage), 1.0, "the middle is always 1")
	assert_almost_eq(rules.roll_pace(FixedDice.new([0.0, 0.0]), 0), 0.9, 0.000001, "below the first stage, the first")
	assert_almost_eq(rules.roll_pace(FixedDice.new([0.0, 0.0]), 12), 0.7, 0.000001, "above the last stage, the last")


func test_relatives_start_partway_through_their_stage_with_half_a_foundation() -> void:
	for seed_number in range(50):
		for member in _family(seed_number):
			var character := member.character
			if not member.cultivates:
				continue
			if character.realm_qi_total > 0.0:
				assert_almost_eq(character.foundation(), 50.0, 0.0001)
			# Every realm has its stages now: the great-uncle starts partway too.
			var realm := table.realm(character.realm_order)
			var cost := realm.stage(character.stage).qi_cost
			assert_between(character.qi, 0.0, cost * 0.8)
			var before := 0.0
			for number in range(1, character.stage):
				before += realm.stage(number).qi_cost
			assert_almost_eq(character.realm_qi_total, before + character.qi, 0.0001)


func test_the_great_uncle_can_advance_and_the_elders_are_who_they_are() -> void:
	var family := _family(4)
	# Since December 2026 Qi Condensation has its stages: he advances too.
	var cost := Cultivation.new(table, GameRules.load_from_file("res://data/rules.json")).stage_cost(family[0].character)
	assert_eq(cost, table.realm(2).stage(2).qi_cost)
	assert_between(family[0].character.qi, 0.0, cost * 0.8)
	assert_almost_eq(family[0].character.realm_qi_total, table.realm(2).stage(1).qi_cost + family[0].character.qi, 0.0001)
	assert_true(family[0].is_elder())
	assert_true(family[1].is_elder())
	assert_true(family[2].is_elder())
	assert_false(family[3].is_elder())


func test_fixed_dice_decide_every_part_of_a_relative() -> void:
	# Only the great-uncle: sex, name, age, talent, flame, comprehension,
	# fortune, loyalty, two traits, element; then his qi and the pace of his
	# stage (two rolls), now that Qi Condensation has its stages.
	var raw := _raw_rules()
	for key: String in ["uncle", "adult", "youth", "child"]:
		raw["roles"][key]["stages"] = [1]
	var small := FamilyRules.from_dict(raw)
	small.roles.resize(1)
	var dice := FixedDice.new([0.0, 0.0, 0.5, 0.4, 0.5, 0.95, 0.0, 0.5, 0.0, 0.0, 0.999999, 0.5, 0.5, 0.5])
	var family := FamilyGenerator.new(small, names, table, dice).generate()
	assert_eq(dice.rolls_made, 14)
	var member := family[0]
	assert_eq(member.sex, FamilyMember.Sex.FEMALE)
	assert_eq(member.character.name, names.given_female[0])
	assert_eq(member.age, 78)
	assert_eq(member.character.talent, Character.Talent.COMMON)
	assert_almost_eq(member.character.flame, 0.7, 0.0001)
	assert_eq(member.comprehension, 10)
	assert_eq(member.fortune, 1)
	assert_eq(member.loyalty, 70.0)
	assert_eq(member.traits, [FamilyMember.Trait.DISCIPLINED, FamilyMember.Trait.PATIENT] as Array[FamilyMember.Trait])
	assert_eq(member.element, FamilyMember.Element.EARTH)
	assert_eq(member.character.qi, floorf(table.realm(2).stage(2).qi_cost * 0.8 * 0.5))
	assert_eq(member.character.pace, 1.0, "two middle rolls give the middle pace")
