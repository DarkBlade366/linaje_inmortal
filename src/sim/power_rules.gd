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
## The first stage of each realm is worth this many times that of the realm before.
var realm_growth: float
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
	rules.realm_growth = rules._positive(data, "realm_growth")
	rules.injured_multiplier = rules._positive(data, "injured_multiplier")
	if rules.injured_multiplier > 1.0:
		rules.errors.append("power: 'injured_multiplier' must be a number above 0 and up to 1")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


## Marks of a healthy character at that stage, as a closed number.
func base_power(realm_order: int, stage: int) -> int:
	var marks := first_stage_marks * pow(realm_growth, realm_order - 1) * pow(stage_growth, stage - 1)
	return ClosedNumbers.round_closed(marks)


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


func _positive(data: Dictionary, key: String) -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) <= 0.0:
		errors.append("power: '%s' must be a number above 0" % key)
		return 0.0
	return float(value)
