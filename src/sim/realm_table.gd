class_name RealmTable
extends RefCounted
## Content table of one plane: its realms and their stages.
##
## Loading never crashes: every problem found is added to [member errors] and
## [method is_valid] tells whether the table can be used.

var plane_id: String
var plane_name: String
var power_unit: String
var realms: Array[RealmDef] = []
var errors: PackedStringArray = []


static func load_from_file(path: String) -> RealmTable:
	var table := RealmTable.new()
	if not FileAccess.file_exists(path):
		table.errors.append("file not found: %s" % path)
		return table
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		table.errors.append("invalid JSON in %s (line %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return table
	if typeof(json.data) != TYPE_DICTIONARY:
		table.errors.append("the root of %s must be an object" % path)
		return table
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> RealmTable:
	var table := RealmTable.new()
	table.plane_id = table._read_text(data, "id", "plane")
	table.plane_name = table._read_text(data, "name", "plane")
	table.power_unit = table._read_text(data, "power_unit", "plane")
	var raw_realms: Variant = data.get("realms")
	if typeof(raw_realms) != TYPE_ARRAY or (raw_realms as Array).is_empty():
		table.errors.append("plane: 'realms' must be a non-empty list")
		return table
	for index in range((raw_realms as Array).size()):
		table._read_realm(raw_realms[index], index + 1)
	return table


func is_valid() -> bool:
	return errors.is_empty()


## Returns the realm with that order (1 = first), or null.
func realm(order: int) -> RealmDef:
	if order < 1 or order > realms.size():
		return null
	return realms[order - 1]


func _read_realm(raw: Variant, expected_order: int) -> void:
	var where := "realm %d" % expected_order
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: must be an object" % where)
		return
	var data: Dictionary = raw
	var realm_def := RealmDef.new()
	realm_def.order = _read_whole(data, "order", where)
	if realm_def.order != expected_order:
		errors.append("%s: 'order' must be %d (realms go in order, starting at 1)" % [where, expected_order])
	realm_def.id = _read_text(data, "id", where)
	realm_def.name = _read_text(data, "name", where)
	realm_def.meaning = _read_text(data, "meaning", where)
	var raw_stages: Variant = data.get("stages")
	if typeof(raw_stages) != TYPE_ARRAY:
		errors.append("%s: 'stages' must be a list (empty if the realm has no content yet)" % where)
	else:
		if not (raw_stages as Array).is_empty():
			_read_cost_formula(data, realm_def, where)
		_read_stages(raw_stages, realm_def, where)
	if data.has("breakthrough"):
		_read_breakthrough(data.get("breakthrough"), realm_def, where)
	if data.has("unlocks_planned"):
		if typeof(data.get("unlocks_planned")) != TYPE_BOOL:
			errors.append("%s: 'unlocks_planned' must be true or false" % where)
		else:
			realm_def.unlocks_planned = data.get("unlocks_planned")
	if data.has("stage_names"):
		var names: Variant = data.get("stage_names")
		if typeof(names) != TYPE_ARRAY or (names as Array).size() != RealmDef.STAGES_PER_REALM \
				or (names as Array).any(func(n: Variant) -> bool: return typeof(n) != TYPE_STRING or String(n).is_empty()):
			errors.append("%s: 'stage_names' must be a list of %d names" % [where, RealmDef.STAGES_PER_REALM])
		else:
			realm_def.stage_names = PackedStringArray(names)
	realms.append(realm_def)


func _read_stages(raw_stages: Array, realm_def: RealmDef, where: String) -> void:
	if raw_stages.is_empty():
		return
	if raw_stages.size() != RealmDef.STAGES_PER_REALM:
		errors.append("%s: must have %d stages or none, has %d" % [where, RealmDef.STAGES_PER_REALM, raw_stages.size()])
		return
	var previous_cost := 0
	for index in range(raw_stages.size()):
		var stage_where := "%s, stage %d" % [where, index + 1]
		if typeof(raw_stages[index]) != TYPE_DICTIONARY:
			errors.append("%s: must be an object" % stage_where)
			continue
		var data: Dictionary = raw_stages[index]
		var stage_def := StageDef.new()
		stage_def.number = _read_whole(data, "number", stage_where)
		if stage_def.number != index + 1:
			errors.append("%s: 'number' must be %d" % [stage_where, index + 1])
		stage_def.name = _read_text(data, "name", stage_where)
		stage_def.tempers = _read_text(data, "tempers", stage_where)
		stage_def.unlocks = _read_text(data, "unlocks", stage_where)
		stage_def.qi_cost = _stage_cost(realm_def, index + 1)
		if stage_def.qi_cost > 0 and stage_def.qi_cost <= previous_cost:
			errors.append("%s: its qi cost (%d) does not grow over the previous stage; raise 'base_qi_cost' or 'qi_cost_growth'" % [stage_where, stage_def.qi_cost])
		previous_cost = stage_def.qi_cost
		realm_def.stages.append(stage_def)


# What breaking through out of this realm costs.
func _read_breakthrough(raw: Variant, realm_def: RealmDef, where: String) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: 'breakthrough' must be an object" % where)
		return
	var place := "%s, breakthrough" % where
	realm_def.breakthrough_stones = _read_whole(raw, "stones", place)
	realm_def.breakthrough_roots = _read_whole(raw, "roots", place)
	realm_def.roots_lost_on_failure = _read_whole(raw, "roots_lost_on_failure", place)
	if realm_def.roots_lost_on_failure > realm_def.breakthrough_roots:
		errors.append("%s: 'roots_lost_on_failure' cannot be above 'roots'" % place)


# Reads the cost formula of a realm that has stages.
func _read_cost_formula(data: Dictionary, realm_def: RealmDef, where: String) -> void:
	realm_def.base_qi_cost = _read_whole(data, "base_qi_cost", where)
	if realm_def.base_qi_cost > 0 and not ClosedNumbers.is_closed(realm_def.base_qi_cost):
		errors.append("%s: 'base_qi_cost' %d is not a closed number (two significant figures)" % [where, realm_def.base_qi_cost])
	var growth: Variant = data.get("qi_cost_growth")
	var is_number := typeof(growth) == TYPE_FLOAT or typeof(growth) == TYPE_INT
	if not is_number or float(growth) <= 1.0:
		errors.append("%s: 'qi_cost_growth' must be a number above 1" % where)
	else:
		realm_def.qi_cost_growth = float(growth)


# Cost of a stage: base x growth^(stage - 1), rounded to a closed number.
# Returns 0 when the formula of the realm is not valid.
func _stage_cost(realm_def: RealmDef, stage_number: int) -> int:
	if realm_def.base_qi_cost <= 0 or realm_def.qi_cost_growth <= 1.0:
		return 0
	var raw_cost := realm_def.base_qi_cost * pow(realm_def.qi_cost_growth, stage_number - 1)
	return ClosedNumbers.round_closed(raw_cost)


# Reads a required non-empty text. Reports and returns "" when it is missing.
func _read_text(data: Dictionary, key: String, where: String) -> String:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_STRING or (value as String).strip_edges().is_empty():
		errors.append("%s: '%s' must be a non-empty text" % [where, key])
		return ""
	return value


# Reads a required whole number above zero. Reports and returns 0 otherwise.
# JSON numbers arrive as floats, so 2.5 has to be rejected explicitly.
func _read_whole(data: Dictionary, key: String, where: String) -> int:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)) or float(value) <= 0.0:
		errors.append("%s: '%s' must be a whole number above zero" % [where, key])
		return 0
	return int(value)
