class_name GameRules
extends RefCounted
## Numbers that drive the simulation, read from data/rules.json.
##
## Like [RealmTable], loading never crashes: problems go to [member errors].

var base_qi_per_hour: float
## Qi speed multiplier of each talent grade, indexed by [enum Character.Talent].
var talent_multipliers: Array[float] = []
var errors: PackedStringArray = []


static func load_from_file(path: String) -> GameRules:
	var rules := GameRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		rules.errors.append("invalid JSON in %s (line %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return rules
	if typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("the root of %s must be an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> GameRules:
	var rules := GameRules.new()
	var cultivation := rules._read_section(data, "cultivation")
	rules.base_qi_per_hour = rules._read_positive(cultivation, "base_qi_per_hour", "cultivation")
	var multipliers := rules._read_section(cultivation, "talent_multipliers", "cultivation")
	for key: String in Character.TALENT_KEYS:
		rules.talent_multipliers.append(rules._read_positive(multipliers, key, "cultivation.talent_multipliers"))
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func talent_multiplier(talent: Character.Talent) -> float:
	return talent_multipliers[talent]


func _read_section(data: Dictionary, key: String, where: String = "") -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY:
		errors.append("%s'%s' must be an object" % [_prefix(where), key])
		return {}
	return value


func _read_positive(data: Dictionary, key: String, where: String) -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) <= 0.0:
		errors.append("%s'%s' must be a number above zero" % [_prefix(where), key])
		return 0.0
	return float(value)


func _prefix(where: String) -> String:
	return "" if where.is_empty() else where + ": "
