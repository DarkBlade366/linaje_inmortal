class_name FamilyRules
extends RefCounted
## Numbers that make the starting family, read from data/family.json.
## Loading never crashes: problems go to [member errors].

## How bright a lamp of the Hall burns: all the player ever sees of a flame.
enum Lamp { DIM, STEADY, BRIGHT }
## What the pace of a stage looks like from outside.
enum Mood { BOTTLENECK, NORMAL, INSIGHT }
## What the progress report says of a relative's last whole day.
enum Verdict { UNKNOWN, MUCH_LESS, LESS, EXPECTED, MORE, MUCH_MORE }

# Chances that should add up to 1 may be off by this much.
const CHANCE_EPSILON := 0.000001

## Chance of each talent grade, indexed by [enum Character.Talent].
var talent_chances: Array[float] = []
var flame_lowest: float
var flame_highest: float
## A family without a modest talent burning at least this bright gets one.
var hidden_gem_from: float
var hidden_gem_flame: float
## Range of the pace at the first stage of a realm and at the last one. It
## widens in between: the further along, the more a stage can surprise.
var pace_lowest_first: float
var pace_lowest_last: float
var pace_highest_first: float
var pace_highest_last: float
## A stage slower than this reads as a bottleneck; faster than the other, as
## an insight.
var bottleneck_below: float
var insight_above: float
## Flames from which a lamp burns steady, and bright.
var lamp_steady_from: float
var lamp_bright_from: float
## Relatives start with their stage filled up to this share, at random.
var start_max_qi_share: float
var start_foundation: float
## The child's talent is clear with this chance, pure otherwise.
var child_clear_chance: float
## How fast the relatives gather qi next to the player: the head of the
## family carries the lamp and goes ahead. 1 when the tables say nothing.
var kin_speed: float = 1.0
## The progress report: how the qi of a day compares with what was expected.
## From each of these shares on, the verdict changes.
var report_much_more: float
var report_more: float
var report_less: float
var report_much_less: float
## In the order of [enum FamilyMember.Role].
var roles: Array[RoleRules] = []
var errors: PackedStringArray = []


static func load_from_file(path: String) -> FamilyRules:
	var rules := FamilyRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> FamilyRules:
	var rules := FamilyRules.new()
	rules._read_talents(rules._section(data, "talent_chances", "family"))
	var flame := rules._section(data, "flame", "family")
	rules.flame_lowest = rules._positive(flame, "lowest", "family.flame")
	rules.flame_highest = rules._positive(flame, "highest", "family.flame")
	rules.hidden_gem_from = rules._positive(flame, "hidden_gem_from", "family.flame")
	rules.hidden_gem_flame = rules._positive(flame, "hidden_gem_flame", "family.flame")
	if rules.flame_lowest > rules.flame_highest:
		rules.errors.append("family.flame: 'lowest' cannot be above 'highest'")
	if rules.flame_lowest > 0.0 and rules.flame_lowest < Character.MIN_FLAME:
		rules.errors.append("family.flame: 'lowest' cannot be below %s" % str(Character.MIN_FLAME))
	if rules.hidden_gem_flame < rules.hidden_gem_from:
		rules.errors.append("family.flame: 'hidden_gem_flame' cannot be below 'hidden_gem_from'")
	var pace := rules._section(data, "pace", "family")
	rules.pace_lowest_first = rules._positive(pace, "lowest_first_stage", "family.pace")
	rules.pace_lowest_last = rules._positive(pace, "lowest_last_stage", "family.pace")
	rules.pace_highest_first = rules._positive(pace, "highest_first_stage", "family.pace")
	rules.pace_highest_last = rules._positive(pace, "highest_last_stage", "family.pace")
	for lowest in [rules.pace_lowest_first, rules.pace_lowest_last]:
		if lowest > 1.0:
			rules.errors.append("family.pace: the lowest pace cannot be above 1")
	for highest in [rules.pace_highest_first, rules.pace_highest_last]:
		if highest > 0.0 and highest < 1.0:
			rules.errors.append("family.pace: the highest pace cannot be below 1")
	rules.bottleneck_below = rules._positive(pace, "bottleneck_below", "family.pace")
	rules.insight_above = rules._positive(pace, "insight_above", "family.pace")
	if rules.bottleneck_below > 1.0 or (rules.insight_above > 0.0 and rules.insight_above < 1.0):
		rules.errors.append("family.pace: 'bottleneck_below' cannot be above 1 and 'insight_above' cannot be below 1")
	var lamp := rules._section(data, "lamp", "family")
	rules.lamp_steady_from = rules._positive(lamp, "steady_from", "family.lamp")
	rules.lamp_bright_from = rules._positive(lamp, "bright_from", "family.lamp")
	if rules.lamp_steady_from > rules.lamp_bright_from:
		rules.errors.append("family.lamp: 'steady_from' cannot be above 'bright_from'")
	var start := rules._section(data, "start", "family")
	rules.start_max_qi_share = rules._fraction(start, "max_qi_share", "family.start")
	if rules.start_max_qi_share >= 1.0:
		rules.errors.append("family.start: 'max_qi_share' must be below 1")
	rules.start_foundation = rules._number_in(start, "foundation", "family.start", 0.0, Character.MAX_FOUNDATION)
	rules.child_clear_chance = rules._fraction(data, "child_clear_chance", "family")
	var report := rules._section(data, "report", "family")
	rules.report_much_more = rules._positive(report, "much_more", "family.report")
	rules.report_more = rules._positive(report, "more", "family.report")
	rules.report_less = rules._positive(report, "less", "family.report")
	rules.report_much_less = rules._positive(report, "much_less", "family.report")
	if not (rules.report_much_less <= rules.report_less and rules.report_less <= rules.report_more and rules.report_more <= rules.report_much_more):
		rules.errors.append("family.report: the shares must go up from 'much_less' to 'much_more'")
	if data.has("kin_speed"):
		var speed: Variant = data["kin_speed"]
		if (typeof(speed) != TYPE_FLOAT and typeof(speed) != TYPE_INT) or float(speed) <= 0.0 or float(speed) > 1.0:
			rules.errors.append("family: 'kin_speed' must be a number above 0 and up to 1")
		else:
			rules.kin_speed = float(speed)
	var raw_roles := rules._section(data, "roles", "family")
	for key: String in FamilyMember.ROLE_KEYS:
		rules.roles.append(rules._read_role(raw_roles, key))
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func role(wanted: FamilyMember.Role) -> RoleRules:
	return roles[wanted]


## How many relatives the starting family has.
func family_size() -> int:
	var total := 0
	for role_rules in roles:
		total += role_rules.stages.size()
	return total


func lamp_of(flame: float) -> Lamp:
	if flame >= lamp_bright_from:
		return Lamp.BRIGHT
	return Lamp.STEADY if flame >= lamp_steady_from else Lamp.DIM


func mood_of(pace: float) -> Mood:
	if pace < bottleneck_below:
		return Mood.BOTTLENECK
	return Mood.INSIGHT if pace > insight_above else Mood.NORMAL


## What the report says of a day in which a relative gathered that share of
## the qi expected of them. Below 0: there is no whole day to speak of yet.
func verdict_of(share: float) -> Verdict:
	if share < 0.0:
		return Verdict.UNKNOWN
	if share >= report_much_more:
		return Verdict.MUCH_MORE
	if share > report_more:
		return Verdict.MORE
	if share >= report_less:
		return Verdict.EXPECTED
	return Verdict.LESS if share > report_much_less else Verdict.MUCH_LESS


## A flame under the general rule: the middle is common, the ends are rare.
func roll_flame(dice: Dice) -> float:
	return flame_lowest + (flame_highest - flame_lowest) * (dice.roll() + dice.roll()) / 2.0


## How fast someone goes through [param stage], around 1: 1 is the most
## common value and both ends are rare. The ends move apart stage by stage.
func roll_pace(dice: Dice, stage: int) -> float:
	var along := clampf(float(stage - 1) / float(RealmDef.STAGES_PER_REALM - 1), 0.0, 1.0)
	var lowest := lerpf(pace_lowest_first, pace_lowest_last, along)
	var highest := lerpf(pace_highest_first, pace_highest_last, along)
	var spot := dice.roll() + dice.roll()
	if spot < 1.0:
		return lowest + (1.0 - lowest) * spot
	return 1.0 + (highest - 1.0) * (spot - 1.0)


func _read_talents(data: Dictionary) -> void:
	var total := 0.0
	for key: String in Character.TALENT_KEYS:
		var chance := _fraction(data, key, "family.talent_chances")
		talent_chances.append(chance)
		total += chance
	if not data.is_empty() and absf(total - 1.0) > CHANCE_EPSILON:
		errors.append("family.talent_chances: the chances must add up to 1")


func _read_role(raw_roles: Dictionary, key: String) -> RoleRules:
	var where := "family.roles.%s" % key
	var role_rules := RoleRules.new()
	role_rules.role = FamilyMember.ROLE_KEYS.find(key) as FamilyMember.Role
	if raw_roles.is_empty():
		return role_rules
	var data := _section(raw_roles, key, "family.roles")
	if data.is_empty():
		return role_rules
	var age := _range(data, "age", where, 0.0, 1000.0)
	role_rules.age_lowest = int(age[0])
	role_rules.age_highest = int(age[1])
	role_rules.realm_order = int(_number_in(data, "realm", where, 1.0, 1_000_000.0))
	var raw_stages: Variant = data.get("stages")
	if typeof(raw_stages) != TYPE_ARRAY or (raw_stages as Array).is_empty():
		errors.append("%s: 'stages' must be a non-empty list" % where)
	else:
		for raw_stage: Variant in raw_stages:
			var is_number := typeof(raw_stage) == TYPE_FLOAT or typeof(raw_stage) == TYPE_INT
			if not is_number or float(raw_stage) != floorf(float(raw_stage)) or float(raw_stage) < 1.0 or float(raw_stage) > RealmDef.STAGES_PER_REALM:
				errors.append("%s: 'stages' must hold whole numbers from 1 to %d" % [where, RealmDef.STAGES_PER_REALM])
			else:
				role_rules.stages.append(int(raw_stage))
	if data.has("flame"):
		var flame := _range(data, "flame", where, Character.MIN_FLAME, 100.0)
		role_rules.flame_lowest = flame[0]
		role_rules.flame_highest = flame[1]
	var loyalty := _range(data, "loyalty", where, 0.0, FamilyMember.MAX_LOYALTY)
	role_rules.loyalty_lowest = loyalty[0]
	role_rules.loyalty_highest = loyalty[1]
	if typeof(data.get("cultivates")) != TYPE_BOOL:
		errors.append("%s: 'cultivates' must be true or false" % where)
	else:
		role_rules.cultivates = data.get("cultivates")
	if data.has("task"):
		var task_index := FamilyMember.TASK_KEYS.find(str(data.get("task")))
		if typeof(data.get("task")) != TYPE_STRING or task_index == -1:
			errors.append("%s: 'task' must be one of %s" % [where, ", ".join(FamilyMember.TASK_KEYS)])
		else:
			role_rules.task = task_index as FamilyMember.Task
	return role_rules


func _section(data: Dictionary, key: String, where: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("%s: '%s' must be an object" % [where, key])
		return {}
	return value


func _positive(data: Dictionary, key: String, where: String) -> float:
	return _number_in(data, key, where, 0.0, INF, false)


# A number from 0 to 1, both included.
func _fraction(data: Dictionary, key: String, where: String) -> float:
	return _number_in(data, key, where, 0.0, 1.0)


func _number_in(data: Dictionary, key: String, where: String, lowest: float, highest: float, lowest_allowed: bool = true) -> float:
	if data.is_empty():
		return 0.0
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	var too_low := is_number and (float(value) < lowest or (not lowest_allowed and float(value) == lowest))
	if not is_number or too_low or float(value) > highest:
		if highest == INF:
			errors.append("%s: '%s' must be a number above %s" % [where, key, str(lowest)])
		else:
			errors.append("%s: '%s' must be a number from %s to %s" % [where, key, str(lowest), str(highest)])
		return 0.0
	return float(value)


# Two numbers, the lowest first, both inside the limits.
func _range(data: Dictionary, key: String, where: String, lowest: float, highest: float) -> Array[float]:
	var value: Variant = data.get(key)
	var broken: Array[float] = [0.0, 0.0]
	var message := "%s: '%s' must be two numbers from %s to %s, the lowest first" % [where, key, str(lowest), str(highest)]
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		errors.append(message)
		return broken
	for part: Variant in value:
		var is_number := typeof(part) == TYPE_FLOAT or typeof(part) == TYPE_INT
		if not is_number or float(part) < lowest or float(part) > highest:
			errors.append(message)
			return broken
	if float(value[0]) > float(value[1]):
		errors.append(message)
		return broken
	return [float(value[0]), float(value[1])]
