class_name FamilyGenerator
extends RefCounted
## Makes the relatives the player starts with. Their roles are fixed; the
## rest comes from the dice, so the same dice give the same family.

# Stand-in total for a realm without content, so its foundation can be set.
const NOMINAL_REALM_QI := 100.0

var _rules: FamilyRules
var _names: NameLists
var _table: RealmTable
var _dice: Dice


func _init(rules: FamilyRules, names: NameLists, table: RealmTable, dice: Dice) -> void:
	_rules = rules
	_names = names
	_table = table
	_dice = dice


## The whole starting family, elders first. Nobody takes a name in
## [param taken_names] (the player's) nor repeats another relative's.
func generate(taken_names: PackedStringArray = []) -> Array[FamilyMember]:
	var family: Array[FamilyMember] = []
	var used := taken_names.duplicate()
	for role_rules in _rules.roles:
		for stage in role_rules.stages:
			var member := _generate_member(role_rules, stage, used)
			member.id = family.size() + 1
			used.append(member.character.name)
			family.append(member)
	_ensure_hidden_gem(family)
	return family


func _generate_member(role_rules: RoleRules, stage: int, used: PackedStringArray) -> FamilyMember:
	var member := FamilyMember.new()
	var character := member.character
	member.role = role_rules.role
	member.cultivates = role_rules.cultivates
	member.task = role_rules.task
	member.sex = _pick(FamilyMember.Sex.size()) as FamilyMember.Sex
	character.name = _free_name(member.sex, used)
	member.age = role_rules.age_lowest + _pick(role_rules.age_highest - role_rules.age_lowest + 1)
	character.realm_order = role_rules.realm_order
	character.stage = stage
	if member.role == FamilyMember.Role.CHILD:
		var is_clear := _dice.roll() < _rules.child_clear_chance
		character.talent = Character.Talent.CLEAR if is_clear else Character.Talent.PURE
		member.talent_known = false
	else:
		character.talent = _roll_talent()
	if role_rules.has_own_flame():
		character.flame = _between(role_rules.flame_lowest, role_rules.flame_highest)
	else:
		character.flame = _rules.roll_flame(_dice)
	member.comprehension = FamilyMember.MIN_SCORE + _pick(FamilyMember.MAX_SCORE)
	member.fortune = FamilyMember.MIN_SCORE + _pick(FamilyMember.MAX_SCORE)
	member.loyalty = roundf(_between(role_rules.loyalty_lowest, role_rules.loyalty_highest))
	var first := _pick(FamilyMember.Trait.size()) as FamilyMember.Trait
	var others: Array[FamilyMember.Trait] = []
	for candidate in range(FamilyMember.Trait.size()):
		if candidate != first and candidate != FamilyMember.opposite(first):
			others.append(candidate as FamilyMember.Trait)
	member.traits = [first, others[_pick(others.size())]]
	member.element = _pick(FamilyMember.Element.size()) as FamilyMember.Element
	_start_cultivation(member)
	return member


# Where on the path the relative is when the game begins.
func _start_cultivation(member: FamilyMember) -> void:
	var character := member.character
	if not member.cultivates:
		return
	var realm := _table.realm(character.realm_order)
	var foundation_share := _rules.start_foundation / Character.MAX_FOUNDATION
	if realm == null or not realm.has_content():
		character.realm_qi_total = NOMINAL_REALM_QI
		character.realm_qi_solid = NOMINAL_REALM_QI * foundation_share
		return
	var gathered := 0.0
	for number in range(1, character.stage):
		gathered += realm.stage(number).qi_cost
	character.qi = floorf(realm.stage(character.stage).qi_cost * _rules.start_max_qi_share * _dice.roll())
	character.pace = _rules.roll_pace(_dice, character.stage)
	character.realm_qi_total = gathered + character.qi
	character.realm_qi_solid = character.realm_qi_total * foundation_share


# Every family has someone worth more than they look: a modest talent with a
# bright flame. When the dice gave none, one of them is lit up.
func _ensure_hidden_gem(family: Array[FamilyMember]) -> void:
	var modest: Array[FamilyMember] = []
	for member in family:
		var is_grown := member.role == FamilyMember.Role.ADULT or member.role == FamilyMember.Role.YOUTH
		if is_grown and member.character.talent <= Character.Talent.COMMON:
			if member.character.flame >= _rules.hidden_gem_from:
				return
			modest.append(member)
	if modest.is_empty():
		return
	modest[_pick(modest.size())].character.flame = _rules.hidden_gem_flame


func _roll_talent() -> Character.Talent:
	var roll := _dice.roll()
	var reached := 0.0
	var last_possible := Character.Talent.TURBID
	for index in range(_rules.talent_chances.size()):
		if _rules.talent_chances[index] <= 0.0:
			continue
		last_possible = index as Character.Talent
		reached += _rules.talent_chances[index]
		if roll < reached:
			return last_possible
	return last_possible


func _free_name(sex: FamilyMember.Sex, used: PackedStringArray) -> String:
	var all := _names.given_female if sex == FamilyMember.Sex.FEMALE else _names.given_male
	var free: PackedStringArray = []
	for candidate in all:
		if not used.has(candidate):
			free.append(candidate)
	# Lists shorter than the family would repeat rather than leave a blank.
	if free.is_empty():
		free = all
	return free[_pick(free.size())] if not free.is_empty() else ""


# A whole number from 0 to count - 1, all equally likely.
func _pick(count: int) -> int:
	return mini(int(_dice.roll() * count), count - 1)


func _between(lowest: float, highest: float) -> float:
	return lowest + (highest - lowest) * _dice.roll()
