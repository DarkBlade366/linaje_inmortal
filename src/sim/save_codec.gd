class_name SaveCodec
extends RefCounted
## Turns a game into plain data for a save file and back.
##
## Every save carries a version. When the format changes, bump
## [member current_version] and register a step in [member migrations] that
## turns the previous version into the new one; old saves then upgrade
## themselves step by step when they are read.

const VERSION := 1

var current_version: int = VERSION
## Version number -> Callable(Dictionary) -> Dictionary that upgrades a save of
## that version to the next one.
var migrations: Dictionary[int, Callable] = {}


func encode(state: GameState) -> Dictionary:
	var character := state.character
	return {
		"version": current_version,
		"saved_at": state.saved_at,
		"character": {
			"name": character.name,
			"realm_order": character.realm_order,
			"stage": character.stage,
			"qi": character.qi,
			"talent": Character.TALENT_KEYS[character.talent],
			"flame": character.flame,
			"foundation": character.foundation,
			"injury_seconds_left": character.injury_seconds_left,
			"injury_streak": character.injury_streak,
		},
	}


func decode(data: Dictionary) -> DecodeResult:
	var result := DecodeResult.new()
	var version := _whole(data.get("version"))
	if version < 1:
		result.errors.append("'version' must be a whole number above zero")
		return result
	if version > current_version:
		result.from_newer_version = true
		result.errors.append("the save is from version %d and this game reads up to version %d" % [version, current_version])
		return result
	var upgraded := data
	while version < current_version:
		if not migrations.has(version):
			result.errors.append("there is no way to upgrade a save from version %d" % version)
			return result
		upgraded = migrations[version].call(upgraded)
		version += 1
	var state := GameState.new()
	state.saved_at = _number(upgraded.get("saved_at"), "saved_at", 0.0, INF, result.errors)
	var raw_character: Variant = upgraded.get("character")
	if typeof(raw_character) != TYPE_DICTIONARY:
		result.errors.append("'character' must be an object")
		return result
	_decode_character(raw_character, state.character, result.errors)
	if result.errors.is_empty():
		result.state = state
	return result


func _decode_character(data: Dictionary, character: Character, errors: PackedStringArray) -> void:
	var raw_name: Variant = data.get("name")
	if typeof(raw_name) != TYPE_STRING:
		errors.append("character: 'name' must be a text")
	else:
		character.name = raw_name
	character.realm_order = _whole_in(data.get("realm_order"), "realm_order", 1, 1_000_000, errors)
	character.stage = _whole_in(data.get("stage"), "stage", 1, RealmDef.STAGES_PER_REALM, errors)
	character.qi = _number(data.get("qi"), "character: qi", 0.0, INF, errors)
	var talent_index := Character.TALENT_KEYS.find(str(data.get("talent")))
	if typeof(data.get("talent")) != TYPE_STRING or talent_index == -1:
		errors.append("character: 'talent' must be one of %s" % ", ".join(Character.TALENT_KEYS))
	else:
		character.talent = talent_index as Character.Talent
	character.flame = _number(data.get("flame"), "character: flame", Character.MIN_FLAME, INF, errors)
	character.foundation = _number(data.get("foundation"), "character: foundation", 0.0, Character.MAX_FOUNDATION, errors)
	character.injury_seconds_left = _number(data.get("injury_seconds_left"), "character: injury_seconds_left", 0.0, INF, errors)
	character.injury_streak = _whole_in(data.get("injury_streak"), "injury_streak", 0, 1_000_000, errors)


# Whole number, or -1 when the value is not one.
func _whole(value: Variant) -> int:
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)):
		return -1
	return int(value)


func _whole_in(value: Variant, key: String, lowest: int, highest: int, errors: PackedStringArray) -> int:
	var whole := _whole(value)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)) or whole < lowest or whole > highest:
		errors.append("character: '%s' must be a whole number from %d to %d" % [key, lowest, highest])
		return lowest
	return whole


func _number(value: Variant, label: String, lowest: float, highest: float, errors: PackedStringArray) -> float:
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or is_nan(float(value)) or float(value) < lowest or float(value) > highest:
		errors.append("'%s' must be a number of at least %s" % [label, str(lowest)] if highest == INF else "'%s' must be a number from %s to %s" % [label, str(lowest), str(highest)])
		return lowest
	return float(value)
