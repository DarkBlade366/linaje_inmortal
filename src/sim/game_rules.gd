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
## Breakthrough: chance with no bonus at all.
var breakthrough_base_chance: float
## Chance gained per whole point of flame above 1.
var flame_bonus_per_point: float
var max_flame_bonus: float
## Chance gained with a foundation of 100.
var max_foundation_bonus: float
## Chance gained by the best talent grade; lower grades get a share.
var max_talent_bonus: float
var bath_bonus: float
var support_pill_bonus: float
## Support pills in one attempt that make the breakthrough "forced".
var forced_from_pills: int
var max_breakthrough_chance: float
## Root forge: chance to raise the talent one grade on a clean success.
var root_forge_chance: float
var root_forge_min_flame: float
var root_forge_min_foundation: float
## Longest stretch with the game closed that still gathers qi.
var offline_cap_seconds: float
## Shortest absence that deserves a "while you were away" summary.
var offline_min_seconds_for_summary: float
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
	var breakthrough := rules._read_section(data, "breakthrough")
	rules.breakthrough_base_chance = rules._read_fraction(breakthrough, "base_chance", "breakthrough", false)
	rules.flame_bonus_per_point = rules._read_positive(breakthrough, "flame_bonus_per_point", "breakthrough")
	rules.max_flame_bonus = rules._read_fraction(breakthrough, "max_flame_bonus", "breakthrough", true)
	rules.max_foundation_bonus = rules._read_fraction(breakthrough, "max_foundation_bonus", "breakthrough", true)
	rules.max_talent_bonus = rules._read_fraction(breakthrough, "max_talent_bonus", "breakthrough", true)
	rules.bath_bonus = rules._read_fraction(breakthrough, "bath_bonus", "breakthrough", true)
	rules.support_pill_bonus = rules._read_fraction(breakthrough, "support_pill_bonus", "breakthrough", true)
	rules.forced_from_pills = rules._read_whole(breakthrough, "forced_from_pills", "breakthrough")
	rules.max_breakthrough_chance = rules._read_fraction(breakthrough, "max_chance", "breakthrough", false)
	if rules.max_breakthrough_chance > 0.0 and rules.breakthrough_base_chance > rules.max_breakthrough_chance:
		rules.errors.append("breakthrough: 'base_chance' cannot be above 'max_chance'")
	var forge := rules._read_section(breakthrough, "root_forge", "breakthrough")
	rules.root_forge_chance = rules._read_fraction(forge, "chance", "breakthrough.root_forge", true)
	rules.root_forge_min_flame = rules._read_positive(forge, "min_flame", "breakthrough.root_forge")
	rules.root_forge_min_foundation = rules._read_fraction_of_hundred(forge, "min_foundation", "breakthrough.root_forge")
	var offline := rules._read_section(data, "offline")
	rules.offline_cap_seconds = rules._read_positive(offline, "cap_hours", "offline") * 3600.0
	rules.offline_min_seconds_for_summary = rules._read_positive(offline, "min_seconds_for_summary", "offline")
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


# Reads a number between 0 and 100, the scale of the foundation.
func _read_fraction_of_hundred(data: Dictionary, key: String, where: String) -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) < 0.0 or float(value) > Character.MAX_FOUNDATION:
		errors.append("%s'%s' must be a number between 0 and 100" % [_prefix(where), key])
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
