class_name SaveCodec
extends RefCounted
## Turns a game into plain data for a save file and back.
##
## Every save carries a version. When the format changes, bump
## [member current_version] and register a step in [member migrations] that
## turns the previous version into the new one; old saves then upgrade
## themselves step by step when they are read.

## Version 2 (step 7): the foundation is saved as the two amounts of qi it
## comes from, and guided cultivation has its own section.
## Version 3 (phase 2): the family surname is saved apart from the given name,
## and the save knows whether the game has begun.
const VERSION := 3

var current_version: int = VERSION
## Version number -> Callable(Dictionary) -> Dictionary that upgrades a save of
## that version to the next one.
var migrations: Dictionary[int, Callable] = {
	1: _upgrade_1_to_2,
	2: _upgrade_2_to_3,
}


func encode(state: GameState) -> Dictionary:
	var character := state.character
	return {
		"version": current_version,
		"saved_at": state.saved_at,
		"family_name": state.family_name,
		"begun": state.begun,
		"character": {
			"name": character.name,
			"realm_order": character.realm_order,
			"stage": character.stage,
			"qi": character.qi,
			"talent": Character.TALENT_KEYS[character.talent],
			"flame": character.flame,
			"realm_qi_total": character.realm_qi_total,
			"realm_qi_solid": character.realm_qi_solid,
			"injury_seconds_left": character.injury_seconds_left,
			"injury_streak": character.injury_streak,
		},
		"circulation": {
			"impulse": state.circulation.impulse,
			"day": state.circulation.day,
			"active_seconds_today": state.circulation.active_seconds_today,
			"good_laps_today": state.circulation.good_laps_today,
			"flame_gained_today": state.circulation.flame_gained_today,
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
	if typeof(upgraded.get("family_name")) != TYPE_STRING:
		result.errors.append("'family_name' must be a text")
	else:
		state.family_name = upgraded.get("family_name")
	if typeof(upgraded.get("begun")) != TYPE_BOOL:
		result.errors.append("'begun' must be true or false")
	else:
		state.begun = upgraded.get("begun")
	var raw_character: Variant = upgraded.get("character")
	if typeof(raw_character) != TYPE_DICTIONARY:
		result.errors.append("'character' must be an object")
		return result
	_decode_character(raw_character, state.character, result.errors)
	var raw_circulation: Variant = upgraded.get("circulation")
	if typeof(raw_circulation) != TYPE_DICTIONARY:
		result.errors.append("'circulation' must be an object")
		return result
	_decode_circulation(raw_circulation, state.circulation, result.errors)
	if result.errors.is_empty():
		result.state = state
	return result


func _decode_character(data: Dictionary, character: Character, errors: PackedStringArray) -> void:
	var raw_name: Variant = data.get("name")
	if typeof(raw_name) != TYPE_STRING:
		errors.append("character: 'name' must be a text")
	else:
		character.name = raw_name
	character.realm_order = _whole_in(data.get("realm_order"), "character: realm_order", 1, 1_000_000, errors)
	character.stage = _whole_in(data.get("stage"), "character: stage", 1, RealmDef.STAGES_PER_REALM, errors)
	character.qi = _number(data.get("qi"), "character: qi", 0.0, INF, errors)
	var talent_index := Character.TALENT_KEYS.find(str(data.get("talent")))
	if typeof(data.get("talent")) != TYPE_STRING or talent_index == -1:
		errors.append("character: 'talent' must be one of %s" % ", ".join(Character.TALENT_KEYS))
	else:
		character.talent = talent_index as Character.Talent
	character.flame = _number(data.get("flame"), "character: flame", Character.MIN_FLAME, INF, errors)
	var errors_before_total := errors.size()
	character.realm_qi_total = _number(data.get("realm_qi_total"), "character: realm_qi_total", 0.0, INF, errors)
	# A broken total is reported once; it must not also blame the solid part.
	var solid_limit := character.realm_qi_total if errors.size() == errors_before_total else INF
	character.realm_qi_solid = _number(data.get("realm_qi_solid"), "character: realm_qi_solid", 0.0, solid_limit, errors)
	character.injury_seconds_left = _number(data.get("injury_seconds_left"), "character: injury_seconds_left", 0.0, INF, errors)
	character.injury_streak = _whole_in(data.get("injury_streak"), "character: injury_streak", 0, 1_000_000, errors)


func _decode_circulation(data: Dictionary, circulation: CirculationState, errors: PackedStringArray) -> void:
	circulation.impulse = _number(data.get("impulse"), "circulation: impulse", 0.0, INF, errors)
	var raw_day: Variant = data.get("day")
	if typeof(raw_day) != TYPE_STRING:
		errors.append("circulation: 'day' must be a text")
	else:
		circulation.day = raw_day
	circulation.active_seconds_today = _number(data.get("active_seconds_today"), "circulation: active_seconds_today", 0.0, INF, errors)
	circulation.good_laps_today = _whole_in(data.get("good_laps_today"), "circulation: good_laps_today", 0, 1_000_000, errors)
	circulation.flame_gained_today = _number(data.get("flame_gained_today"), "circulation: flame_gained_today", 0.0, INF, errors)


# Version 1 saved the foundation as a single 0-100 number and knew nothing
# about guided cultivation.
func _upgrade_1_to_2(data: Dictionary) -> Dictionary:
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		var foundation: Variant = character.get("foundation")
		var is_number := typeof(foundation) == TYPE_FLOAT or typeof(foundation) == TYPE_INT
		character["realm_qi_total"] = Character.MAX_FOUNDATION
		character["realm_qi_solid"] = clampf(float(foundation), 0.0, Character.MAX_FOUNDATION) if is_number else -1.0
		character.erase("foundation")
	data["circulation"] = {
		"impulse": 0.0,
		"day": "",
		"active_seconds_today": 0.0,
		"good_laps_today": 0,
		"flame_gained_today": 0.0,
	}
	return data


# Version 2 saved the whole name in one text, surname first, and every game
# had already begun.
func _upgrade_2_to_3(data: Dictionary) -> Dictionary:
	data["begun"] = true
	data["family_name"] = ""
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY and typeof(character.get("name")) == TYPE_STRING:
		var whole_name: String = character.get("name")
		var space := whole_name.find(" ")
		if space > 0:
			data["family_name"] = whole_name.substr(0, space)
			character["name"] = whole_name.substr(space + 1)
	return data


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
		errors.append("%s must be a whole number from %d to %d" % [_quoted(key), lowest, highest])
		return lowest
	return whole


func _number(value: Variant, label: String, lowest: float, highest: float, errors: PackedStringArray) -> float:
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or is_nan(float(value)) or float(value) < lowest or float(value) > highest:
		if highest == INF:
			errors.append("%s must be a number of at least %s" % [_quoted(label), str(lowest)])
		else:
			errors.append("%s must be a number from %s to %s" % [_quoted(label), str(lowest), str(highest)])
		return lowest
	return float(value)


# "character: stage" -> "character: 'stage'"; "saved_at" -> "'saved_at'".
func _quoted(label: String) -> String:
	var parts := label.split(": ")
	if parts.size() == 2:
		return "%s: '%s'" % [parts[0], parts[1]]
	return "'%s'" % label
