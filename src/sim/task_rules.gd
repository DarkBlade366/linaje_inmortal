class_name TaskRules
extends RefCounted
## Numbers of the family's tasks and resources, read from data/tasks.json.
## Loading never crashes: problems go to [member errors].

## Why a task was not assigned or an injury was not healed.
enum Refusal { NONE, CLOSED, NOBODY, CANNOT_WORK, NO_SLOT, CANNOT_TEACH, NOT_INJURED, NOT_ENOUGH_HERBS, ELDER_REFUSES, BATH_ACTIVE }

const UNLIMITED := -1

## Cultivation speed of someone who has a task other than cultivating.
var working_cultivation_multiplier: float
var vein_stones_per_hour: float
var fields_herbs_per_hour: float
var mountains_herbs_per_hour: float
var root_chance_per_hour: float
## Chance that a root found is a whole nest, and how many roots a nest holds
## (any whole number between both, each as likely).
var nest_chance: float
var nest_roots_lowest: int
var nest_roots_highest: int
var mountains_injury_chance_per_hour: float
var mountains_slots: int
var guard_injury_chance_per_hour: float
var guard_slots: int
## How much more often the reckless get injured at a risky task, and the
## prudent (2 is twice as often, 0.5 half).
var reckless_injury: float
var prudent_injury: float
## Extra cultivation speed of the young with one teacher, with two, and so
## on. As many teachers as entries.
var teach_bonus_by_teachers: Array[float] = []
## How many stages above the most advanced youth a teacher has to be.
var teach_min_stages_above: int
var hall_loyalty_gain: float
var hall_seconds_per_gain: float
var hall_slots: int
var yield_injured: float
var low_loyalty_below: float
var yield_low_loyalty: float
var heal_cost_herbs: float
var bath_cost_herbs: float
## Extra qi speed of the player during a bath: 0.5 means +50 %.
var bath_qi_bonus: float
var bath_seconds: float
var start_stones: float
var start_vein_level: int
var start_fields_level: int
var errors: PackedStringArray = []


static func load_from_file(path: String) -> TaskRules:
	var rules := TaskRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> TaskRules:
	var rules := TaskRules.new()
	rules.working_cultivation_multiplier = rules._fraction(data, "working_cultivation_multiplier", "tasks")
	var vein := rules._section(data, "vein")
	rules.vein_stones_per_hour = rules._positive(vein, "stones_per_hour", "tasks.vein")
	var fields := rules._section(data, "fields")
	rules.fields_herbs_per_hour = rules._positive(fields, "herbs_per_hour", "tasks.fields")
	var mountains := rules._section(data, "mountains")
	rules.mountains_herbs_per_hour = rules._positive(mountains, "herbs_per_hour", "tasks.mountains")
	rules.root_chance_per_hour = rules._fraction(mountains, "root_chance_per_hour", "tasks.mountains")
	rules.nest_chance = rules._fraction(mountains, "nest_chance", "tasks.mountains")
	rules._read_nest_roots(mountains)
	rules.mountains_injury_chance_per_hour = rules._fraction(mountains, "injury_chance_per_hour", "tasks.mountains")
	rules.mountains_slots = rules._whole(mountains, "slots", "tasks.mountains")
	var guard := rules._section(data, "guard")
	rules.guard_injury_chance_per_hour = rules._fraction(guard, "injury_chance_per_hour", "tasks.guard")
	rules.guard_slots = rules._whole(guard, "slots", "tasks.guard")
	var by_trait := rules._section(data, "injury_by_trait")
	rules.reckless_injury = rules._positive(by_trait, "reckless", "tasks.injury_by_trait")
	rules.prudent_injury = rules._positive(by_trait, "prudent", "tasks.injury_by_trait")
	var teach := rules._section(data, "teach")
	rules._read_teach_bonus(teach)
	rules.teach_min_stages_above = rules._whole(teach, "min_stages_above", "tasks.teach")
	var hall := rules._section(data, "hall")
	rules.hall_loyalty_gain = rules._positive(hall, "loyalty_gain", "tasks.hall")
	rules.hall_seconds_per_gain = rules._positive(hall, "hours_per_gain", "tasks.hall") * 3600.0
	rules.hall_slots = rules._whole(hall, "slots", "tasks.hall")
	var yields := rules._section(data, "yield")
	rules.yield_injured = rules._fraction(yields, "injured", "tasks.yield")
	rules.low_loyalty_below = rules._positive(yields, "low_loyalty_below", "tasks.yield")
	rules.yield_low_loyalty = rules._fraction(yields, "low_loyalty", "tasks.yield")
	rules.heal_cost_herbs = rules._positive(data, "heal_cost_herbs", "tasks")
	var bath := rules._section(data, "bath")
	rules.bath_cost_herbs = rules._positive(bath, "cost_herbs", "tasks.bath")
	rules.bath_qi_bonus = rules._positive(bath, "qi_bonus", "tasks.bath")
	rules.bath_seconds = rules._positive(bath, "hours", "tasks.bath") * 3600.0
	var start := rules._section(data, "start")
	rules.start_stones = rules._number(start, "stones", "tasks.start", 0.0, INF, true)
	rules.start_vein_level = rules._whole(start, "vein_level", "tasks.start")
	rules.start_fields_level = rules._whole(start, "fields_level", "tasks.start")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


## How many relatives can have that task at once, or [constant UNLIMITED].
func slots(task: FamilyMember.Task, state: GameState) -> int:
	match task:
		FamilyMember.Task.VEIN:
			return state.vein_level
		FamilyMember.Task.FIELDS:
			return state.fields_level
		FamilyMember.Task.MOUNTAINS:
			return mountains_slots
		FamilyMember.Task.GUARD:
			return guard_slots
		FamilyMember.Task.TEACH:
			return teach_bonus_by_teachers.size()
		FamilyMember.Task.HALL:
			return hall_slots
	return UNLIMITED


## Extra cultivation speed the young get from that many teachers.
func teach_bonus(teachers: int) -> float:
	if teachers <= 0 or teach_bonus_by_teachers.is_empty():
		return 0.0
	return teach_bonus_by_teachers[mini(teachers, teach_bonus_by_teachers.size()) - 1]


## Share of the normal output a relative gives right now.
func yield_of(member: FamilyMember) -> float:
	var share := 1.0
	if member.character.is_injured():
		share *= yield_injured
	if member.loyalty < low_loyalty_below:
		share *= yield_low_loyalty
	return share


## Chance of an injury in each hour of that task.
func injury_chance(task: FamilyMember.Task) -> float:
	match task:
		FamilyMember.Task.MOUNTAINS:
			return mountains_injury_chance_per_hour
		FamilyMember.Task.GUARD:
			return guard_injury_chance_per_hour
	return 0.0


## Chance of an injury in each hour of the relative's task, with what their
## character adds: the reckless get hurt more often, the prudent less.
func injury_chance_of(member: FamilyMember) -> float:
	var chance := injury_chance(member.task)
	if member.has_trait(FamilyMember.Trait.RECKLESS):
		chance *= reckless_injury
	if member.has_trait(FamilyMember.Trait.PRUDENT):
		chance *= prudent_injury
	return minf(chance, 1.0)


func _read_teach_bonus(teach: Dictionary) -> void:
	if teach.is_empty():
		return
	var raw: Variant = teach.get("bonus_by_teachers")
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		errors.append("tasks.teach: 'bonus_by_teachers' must be a non-empty list")
		return
	var previous := 0.0
	for entry: Variant in raw:
		var is_number := typeof(entry) == TYPE_FLOAT or typeof(entry) == TYPE_INT
		if not is_number or float(entry) <= 0.0 or float(entry) < previous:
			errors.append("tasks.teach: 'bonus_by_teachers' must hold numbers above zero that never go down")
			return
		previous = float(entry)
		teach_bonus_by_teachers.append(previous)


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("tasks: '%s' must be an object" % key)
		return {}
	return value


func _positive(data: Dictionary, key: String, where: String) -> float:
	return _number(data, key, where, 0.0, INF, false)


# Above 0 and up to 1.
func _fraction(data: Dictionary, key: String, where: String) -> float:
	return _number(data, key, where, 0.0, 1.0, false)


func _whole(data: Dictionary, key: String, where: String) -> int:
	if data.is_empty():
		return 0
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)) or float(value) <= 0.0:
		errors.append("%s: '%s' must be a whole number above zero" % [where, key])
		return 0
	return int(value)


# Two whole numbers from 2 up, the first not above the second.
func _read_nest_roots(mountains: Dictionary) -> void:
	if mountains.is_empty():
		return
	var raw: Variant = mountains.get("nest_roots")
	var ok := typeof(raw) == TYPE_ARRAY and (raw as Array).size() == 2
	if ok:
		for value: Variant in raw:
			var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
			ok = ok and is_number and float(value) == floorf(float(value)) and float(value) >= 2.0
	ok = ok and float(raw[0]) <= float(raw[1])
	if not ok:
		errors.append("tasks.mountains: 'nest_roots' must be two whole numbers from 2 up, the first not above the second")
		return
	nest_roots_lowest = int(raw[0])
	nest_roots_highest = int(raw[1])


## Roots in one find: usually one, sometimes a whole nest.
func roots_found(dice: Dice) -> int:
	if dice.roll() >= nest_chance:
		return 1
	var sizes := nest_roots_highest - nest_roots_lowest + 1
	return nest_roots_lowest + mini(int(dice.roll() * sizes), sizes - 1)


# A section that is missing was already reported: its keys are not, again.
func _number(data: Dictionary, key: String, where: String, lowest: float, highest: float, lowest_allowed: bool) -> float:
	if data.is_empty():
		return 0.0
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	var too_low := is_number and (float(value) < lowest or (not lowest_allowed and float(value) == lowest))
	if not is_number or too_low or float(value) > highest:
		var limit := "above" if not lowest_allowed else "of at least"
		if highest == INF:
			errors.append("%s: '%s' must be a number %s %s" % [where, key, limit, str(lowest)])
		else:
			errors.append("%s: '%s' must be a number %s %s and up to %s" % [where, key, limit, str(lowest), str(highest)])
		return 0.0
	return float(value)
