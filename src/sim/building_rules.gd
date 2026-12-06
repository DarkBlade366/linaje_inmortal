class_name BuildingRules
extends RefCounted
## Numbers of the family's buildings, read from data/buildings.json.
## Loading never crashes: problems go to [member errors].
##
## The vein and the fields exist from the start (level 1) and each level adds
## a place to work. The meditation hall has to be built (level 0) and speeds
## up everyone's qi. The Hall of Lamps is repaired once.

enum Building { VEIN, FIELDS, MEDITATION, HALL }
## Why a building was not improved.
enum Refusal { NONE, CLOSED, FINISHED, NOT_ENOUGH_STONES }

## Stones to go from level 1 to 2, from 2 to 3, and so on.
var vein_costs: Array[float] = []
var fields_costs: Array[float] = []
## Stones to build the meditation hall, and then to raise each level.
var meditation_costs: Array[float] = []
## Extra qi speed at each level of the meditation hall: 0.1 means +10 %.
var meditation_bonus_by_level: Array[float] = []
var hall_repair_cost: float
var errors: PackedStringArray = []


static func load_from_file(path: String) -> BuildingRules:
	var rules := BuildingRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> BuildingRules:
	var rules := BuildingRules.new()
	rules.vein_costs = rules._list(rules._section(data, "vein"), "upgrade_costs", "buildings.vein")
	rules.fields_costs = rules._list(rules._section(data, "fields"), "upgrade_costs", "buildings.fields")
	var meditation := rules._section(data, "meditation")
	rules.meditation_costs = rules._list(meditation, "upgrade_costs", "buildings.meditation")
	rules.meditation_bonus_by_level = rules._list(meditation, "qi_bonus_by_level", "buildings.meditation")
	if rules.meditation_costs.size() != rules.meditation_bonus_by_level.size():
		rules.errors.append("buildings.meditation: 'upgrade_costs' and 'qi_bonus_by_level' must be equally long")
	var hall := rules._section(data, "hall")
	if not hall.is_empty():
		var cost: Variant = hall.get("repair_cost")
		var is_number := typeof(cost) == TYPE_FLOAT or typeof(cost) == TYPE_INT
		if not is_number or float(cost) <= 0.0:
			rules.errors.append("buildings.hall: 'repair_cost' must be a number above 0")
		else:
			rules.hall_repair_cost = float(cost)
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func level_of(building: Building, state: GameState) -> int:
	match building:
		Building.VEIN:
			return state.vein_level
		Building.FIELDS:
			return state.fields_level
		Building.MEDITATION:
			return state.meditation_level
	return 1 if state.hall_repaired else 0


func max_level(building: Building) -> int:
	match building:
		Building.VEIN:
			return 1 + vein_costs.size()
		Building.FIELDS:
			return 1 + fields_costs.size()
		Building.MEDITATION:
			return meditation_costs.size()
	return 1


func is_finished(building: Building, state: GameState) -> bool:
	return level_of(building, state) >= max_level(building)


## Stones the next level costs, or 0 when there is none.
func next_cost(building: Building, state: GameState) -> float:
	if is_finished(building, state):
		return 0.0
	var level := level_of(building, state)
	match building:
		Building.VEIN:
			return vein_costs[level - 1]
		Building.FIELDS:
			return fields_costs[level - 1]
		Building.MEDITATION:
			return meditation_costs[level]
	return hall_repair_cost


## Why that building cannot be improved right now, if so. Does not look at
## whether buildings are open yet.
func refusal(building: Building, state: GameState) -> Refusal:
	if is_finished(building, state):
		return Refusal.FINISHED
	if state.stones < next_cost(building, state):
		return Refusal.NOT_ENOUGH_STONES
	return Refusal.NONE


## Pays for the next level and builds it. Returns false, changing nothing,
## when it cannot be done.
func improve(building: Building, state: GameState) -> bool:
	if refusal(building, state) != Refusal.NONE:
		return false
	state.stones -= next_cost(building, state)
	match building:
		Building.VEIN:
			state.vein_level += 1
		Building.FIELDS:
			state.fields_level += 1
		Building.MEDITATION:
			state.meditation_level += 1
		Building.HALL:
			state.hall_repaired = true
	return true


## Extra qi speed the meditation hall gives at that level.
func meditation_bonus(level: int) -> float:
	if level <= 0 or meditation_bonus_by_level.is_empty():
		return 0.0
	return meditation_bonus_by_level[mini(level, meditation_bonus_by_level.size()) - 1]


## How much faster everyone gathers qi thanks to the meditation hall.
func qi_multiplier(state: GameState) -> float:
	return 1.0 + meditation_bonus(state.meditation_level)


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("buildings: '%s' must be an object" % key)
		return {}
	return value


# Numbers above zero that never go down. A missing section was already
# reported: its keys are not, again.
func _list(data: Dictionary, key: String, where: String) -> Array[float]:
	var numbers: Array[float] = []
	if data.is_empty():
		return numbers
	var raw: Variant = data.get(key)
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		errors.append("%s: '%s' must be a non-empty list" % [where, key])
		return numbers
	var previous := 0.0
	for entry: Variant in raw:
		var is_number := typeof(entry) == TYPE_FLOAT or typeof(entry) == TYPE_INT
		if not is_number or float(entry) <= 0.0 or float(entry) < previous:
			errors.append("%s: '%s' must hold numbers above zero that never go down" % [where, key])
			return []
		previous = float(entry)
		numbers.append(previous)
	return numbers
