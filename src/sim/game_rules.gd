class_name GameRules
extends RefCounted
## Numbers that drive the simulation, read from data/rules.json.
##
## Like [RealmTable], loading never crashes: problems go to [member errors].

var base_qi_per_hour: float
## Qi speed multiplier of each talent grade, indexed by [enum Character.Talent].
var talent_multipliers: Array[float] = []
## Cultivation speed while injured, as a fraction of the normal speed.
var injury_speed_multiplier: float
var injury_duration_seconds: float
## Injuries in a row that make a character drop one stage.
var injury_streak_to_drop_stage: int
## Fraction of the lower stage's cost the character keeps as qi after dropping:
## 0 lands at the start of that stage, 1 lands with it complete.
var qi_kept_after_drop: float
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
	var injury := rules._read_section(data, "injury")
	rules.injury_speed_multiplier = rules._read_fraction(injury, "speed_multiplier", "injury", false)
	rules.injury_duration_seconds = rules._read_positive(injury, "duration_hours", "injury") * 3600.0
	rules.injury_streak_to_drop_stage = rules._read_whole(injury, "streak_to_drop_stage", "injury")
	rules.qi_kept_after_drop = rules._read_fraction(injury, "qi_kept_after_drop", "injury", true)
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


# Reads a number between 0 and 1. Zero is only accepted when [param allow_zero].
func _read_fraction(data: Dictionary, key: String, where: String, allow_zero: bool) -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	var lowest_ok := is_number and (float(value) > 0.0 or (allow_zero and float(value) == 0.0))
	if not lowest_ok or float(value) > 1.0:
		var range_text := "between 0 and 1" if allow_zero else "above 0 and up to 1"
		errors.append("%s'%s' must be a number %s" % [_prefix(where), key, range_text])
		return 0.0
	return float(value)


func _read_whole(data: Dictionary, key: String, where: String) -> int:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)) or float(value) <= 0.0:
		errors.append("%s'%s' must be a whole number above zero" % [_prefix(where), key])
		return 0
	return int(value)


func _prefix(where: String) -> String:
	return "" if where.is_empty() else where + ": "
