class_name PowerRules
extends RefCounted
## The power of a character, in marks: one number that lets them be
## compared. Read from data/power.json. Loading never crashes: problems go
## to [member errors].
##
## Power comes from the realm and the stage, and an injury lowers it. The
## flame is not part of it: otherwise power would give the flame away.

## Marks of the first stage of the first realm.
var first_stage_marks: float
## Each stage is worth this many times the one before.
var stage_growth: float
## The first stage of each realm is worth this many times that of the realm
## before: the first number leads from the first realm into the second, the
## next one into the third, and so on. Realms beyond the list grow like the
## last one. data/power.json may give a single number for every jump.
var realm_growth: Array[float] = []
var injured_multiplier: float
var errors: PackedStringArray = []


static func load_from_file(path: String) -> PowerRules:
	var rules := PowerRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> PowerRules:
	var rules := PowerRules.new()
	rules.first_stage_marks = rules._positive(data, "first_stage_marks")
	rules.stage_growth = rules._positive(data, "stage_growth")
	rules.realm_growth = rules._growths(data, "realm_growth")
	rules.injured_multiplier = rules._positive(data, "injured_multiplier")
	if rules.injured_multiplier > 1.0:
		rules.errors.append("power: 'injured_multiplier' must be a number above 0 and up to 1")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


## Marks of a healthy character at that stage, as a closed number.
func base_power(realm_order: int, stage: int) -> int:
	var marks := first_stage_marks * pow(stage_growth, stage - 1)
	for jump in range(realm_order - 1):
		marks *= growth_into(jump + 2)
	return ClosedNumbers.round_closed(marks)


## How many times the first stage of that realm is worth the first stage of
## the realm before it (2 = from the first realm into the second).
func growth_into(realm_order: int) -> float:
	if realm_growth.is_empty() or realm_order < 2:
		return 1.0
	return realm_growth[mini(realm_order - 2, realm_growth.size() - 1)]


func power_of(character: Character) -> int:
	var marks := float(base_power(character.realm_order, character.stage))
	if character.is_injured():
		marks *= injured_multiplier
	return roundi(marks)


## The power of everyone who is on the path: the relatives and the player.
func family_power(state: GameState) -> int:
	var total := power_of(state.character)
	for member in state.family:
		if member.cultivates:
			total += power_of(member.character)
	return total


# One number above 0 for every jump, or a non-empty list of them in order.
func _growths(data: Dictionary, key: String) -> Array[float]:
	var value: Variant = data.get(key)
	var list: Array[float] = []
	if typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			var is_number := typeof(item) == TYPE_FLOAT or typeof(item) == TYPE_INT
			if not is_number or float(item) <= 0.0:
				list.clear()
				break
			list.append(float(item))
		if list.is_empty():
			errors.append("power: '%s' must be a number above 0 or a non-empty list of them" % key)
		return list
	var single := _positive(data, key)
	if single > 0.0:
		list.append(single)
	return list


func _positive(data: Dictionary, key: String) -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) <= 0.0:
		errors.append("power: '%s' must be a number above 0" % key)
		return 0.0
	return float(value)
