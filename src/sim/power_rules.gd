class_name PowerRules
extends RefCounted
## The power of a character, in marks: one number that lets them be
## compared. Read from data/power.json. Loading never crashes: problems go
## to [member errors].
##
## Power comes from the realm and the stage; on top of that base go bonuses
## (the tempered body and the lores in the first realm), each held under its
## cap and all of them under the ceiling of the realm; an injury lowers the
## whole. The flame is not part of it: otherwise power would give the flame
## away. What lasts only a while (a bath running, a sponsor) is not either:
## the duel adds it apart, so rankings show the steady power.

## Marks of the first stage of the first realm.
var first_stage_marks: float
## Each stage is worth this many times the one before.
var stage_growth: float
## The first stage of each realm is worth this many times that of the realm
## before: the first number leads from the first realm into the second, the
## next one into the third, and so on. Realms beyond the list grow like the
## last one. data/power.json may give a single number for every jump.
var realm_growth: Array[float] = []
var injured_multiplier: float
## The most all bonuses may add together, by realm (0.2 = +20 %); realms
## beyond the list take the last.
var bonus_ceiling: Array[float] = []
## What a grade from the realm before is worth against one of this realm.
var earlier_realm_worth: float = 0.5
## Between two characters of different realms, the most the one below may
## win, by how many stages apart they are (1, 2, 3 or more: the last).
var realm_lock: Array[float] = []
## In a contest, how much each 1 % of power ahead adds to the even chance.
var chance_per_percent: float = 0.0
## Body: share a grade adds, grades by realm, points the grades of the first
## realm ask (summed), how many times more each realm asks, and the points a
## bath and the hours in the mountains give.
var body_share_per_grade: float = 0.0
var body_grades: Array[int] = []
var body_points: Array[float] = []
var body_points_growth: float = 1.0
var bath_points: float = 0.0
var mountain_hours_per_point: float = 0.0
## Lores: which tasks teach each one (key -> task keys), hours each level asks
## (one after another), how many levels together make one share, and the cap.
var lore_kinds: Dictionary[String, Array] = {}
var lore_hours: Array[float] = []
var lore_levels_per_share: int = 2
var lore_share: float = 0.0
var lore_cap: float = 0.0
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
	rules.realm_growth = rules._growths(data, "realm_growth")
	rules.injured_multiplier = rules._positive(data, "injured_multiplier")
	if rules.injured_multiplier > 1.0:
		rules.errors.append("power: 'injured_multiplier' must be a number above 0 and up to 1")
	rules.bonus_ceiling = rules._shares(data, "bonus_ceiling")
	rules.earlier_realm_worth = rules._share(data, "earlier_realm_worth")
	rules.realm_lock = rules._shares(data, "realm_lock", true)
	rules.chance_per_percent = rules._positive(data, "chance_per_percent")
	var body: Dictionary = rules._section(data, "body")
	rules.body_share_per_grade = rules._share(body, "share_per_grade", "power.body")
	for grades: float in rules._numbers(body, "grades", "power.body", false):
		rules.body_grades.append(int(grades))
	rules.body_points = rules._numbers(body, "points", "power.body")
	rules.body_points_growth = rules._positive(body, "points_growth", "power.body")
	rules.bath_points = rules._positive(body, "bath_points", "power.body")
	rules.mountain_hours_per_point = rules._positive(body, "mountain_hours_per_point", "power.body")
	for grades in rules.body_grades:
		if grades > rules.body_points.size():
			rules.errors.append("power.body: 'points' must list as many grades as the most 'grades' asks")
			break
	var lore: Dictionary = rules._section(data, "lore")
	var kinds: Variant = lore.get("kinds")
	if typeof(kinds) != TYPE_DICTIONARY or (kinds as Dictionary).is_empty():
		rules.errors.append("power.lore: 'kinds' must be an object")
	else:
		for key: Variant in kinds:
			var tasks: Variant = kinds[key]
			var list: Array = []
			if typeof(tasks) == TYPE_ARRAY:
				for task: Variant in tasks:
					if typeof(task) == TYPE_STRING and FamilyMember.TASK_KEYS.has(task):
						list.append(task)
			if list.is_empty() or list.size() != (tasks as Array).size():
				rules.errors.append("power.lore: '%s' must list tasks the game knows" % key)
			rules.lore_kinds[str(key)] = list
	rules.lore_hours = rules._numbers(lore, "hours", "power.lore")
	rules.lore_levels_per_share = int(rules._positive(lore, "levels_per_share", "power.lore"))
	rules.lore_share = rules._share(lore, "share", "power.lore")
	rules.lore_cap = rules._share(lore, "cap", "power.lore")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


## Marks of a healthy character at that stage, as a closed number.
func base_power(realm_order: int, stage: int) -> int:
	var marks := first_stage_marks * pow(stage_growth, stage - 1)
	for jump in range(realm_order - 1):
		marks *= growth_into(jump + 2)
	return ClosedNumbers.round_closed(marks)


## How many times the first stage of that realm is worth the first stage of
## the realm before it (2 = from the first realm into the second).
func growth_into(realm_order: int) -> float:
	if realm_growth.is_empty() or realm_order < 2:
		return 1.0
	return realm_growth[mini(realm_order - 2, realm_growth.size() - 1)]


## Steady power, in marks: base, bonuses and state, as a whole number.
func power_of(character: Character) -> int:
	return report(character).power


## How the power of [param character] is made, line by line.
func report(character: Character) -> PowerReport:
	var out := PowerReport.new()
	out.realm_order = character.realm_order
	out.stage = character.stage
	out.base = base_power(character.realm_order, character.stage)
	_body_into(character, out)
	_lore_into(character, out)
	out.ceiling = ceiling_of(character.realm_order)
	out.bonus_before_ceiling = out.body_share + out.lore_share
	out.bonus = minf(out.bonus_before_ceiling, out.ceiling)
	out.at_ceiling = out.bonus_before_ceiling >= out.ceiling - 1e-9 and out.ceiling > 0.0
	out.injured = character.is_injured()
	out.state_multiplier = injured_multiplier if out.injured else 1.0
	out.power = roundi(out.base * (1.0 + out.bonus) * out.state_multiplier)
	out.worth_progress = worth_of(out.power, Unlocks.progress_of(character))
	return out


## The most all bonuses may add in that realm.
func ceiling_of(realm_order: int) -> float:
	if bonus_ceiling.is_empty():
		return 0.0
	return bonus_ceiling[clampi(realm_order - 1, 0, bonus_ceiling.size() - 1)]


## The highest point of the path whose bare base [param power] reaches,
## looking from [param progress] (the character's own point) up and down.
func worth_of(power: int, progress: int) -> int:
	var point := maxi(progress, 1)
	while point > 1 and _base_at(point) > power:
		point -= 1
	while _base_at(point + 1) <= power:
		point += 1
	return point


## Marks of the bare base at a point of the path (1 = stage 1 of realm 1).
func base_at(progress: int) -> int:
	return _base_at(progress)


## The chance of [param mine] beating [param theirs], held by the lock of the
## realm: between different realms, whoever is below wins at most what the
## lock allows for the stages between them, whatever bonuses, baths or
## injuries say. Within one realm the chance is left as it is.
func locked_chance(chance: float, mine: Character, theirs: Character) -> float:
	if mine == null or theirs == null or mine.realm_order == theirs.realm_order or realm_lock.is_empty():
		return chance
	var mine_at := Unlocks.progress_of(mine)
	var theirs_at := Unlocks.progress_of(theirs)
	var limit := realm_lock[clampi(absi(theirs_at - mine_at) - 1, 0, realm_lock.size() - 1)]
	if mine_at < theirs_at:
		return minf(chance, limit)
	return maxf(chance, 1.0 - limit)


## The chance of [param mine] beating [param theirs] in a contest of steady
## power: even at the same power, all or nothing from a fifth apart, and held
## by the lock of the realm.
func contest_chance(mine: Character, theirs: Character) -> float:
	var mine_power := float(power_of(mine))
	var theirs_power := float(power_of(theirs))
	var chance := 1.0
	if theirs_power > 0.0:
		chance = clampf(0.5 + chance_per_percent * (mine_power - theirs_power) / theirs_power * 100.0, 0.0, 1.0)
	elif mine_power <= 0.0:
		chance = 0.5
	return locked_chance(chance, mine, theirs)


## Grades of tempered body a realm has.
func body_grades_in(realm_order: int) -> int:
	if body_grades.is_empty():
		return 0
	return body_grades[clampi(realm_order - 1, 0, body_grades.size() - 1)]


## Points of temper a realm's grade asks, summed from the start of the realm.
## 0 for a grade the realm does not have.
func body_points_for(grade: int, realm_order: int) -> float:
	if grade < 1 or grade > body_grades_in(realm_order) or grade > body_points.size():
		return 0.0
	return body_points[grade - 1] * pow(body_points_growth, realm_order - 1)


## The grade [param points] of temper reach in that realm.
func body_grade_of(points: float, realm_order: int) -> int:
	var grade := 0
	while grade < body_grades_in(realm_order) and points >= body_points_for(grade + 1, realm_order) - 1e-9:
		grade += 1
	return grade


## Adds points of temper to the realm [param character] stands in.
func add_temper(character: Character, points: float) -> void:
	var key := str(character.realm_order)
	character.temper[key] = character.temper.get(key, 0.0) + points


## The lores an hour of that task teaches.
func lores_of(task_key: String) -> Array[String]:
	var out: Array[String] = []
	for kind in lore_kinds:
		if lore_kinds[kind].has(task_key):
			out.append(kind)
	return out


## Adds [param hours] of the task [param task_key] to every lore it teaches.
func add_lore(character: Character, task_key: String, hours: float) -> void:
	for kind in lores_of(task_key):
		character.lore_hours[kind] = character.lore_hours.get(kind, 0.0) + hours


## The level (0 to the number of levels) that many hours of a lore reach.
func lore_level_of(hours: float) -> int:
	var level := 0
	var asked := 0.0
	while level < lore_hours.size():
		asked += lore_hours[level]
		if hours < asked - 1e-9:
			break
		level += 1
	return level


## The hours of a lore its next level asks, summed from none (0 at the top).
func lore_hours_for(level: int) -> float:
	if level < 1 or level > lore_hours.size():
		return 0.0
	var asked := 0.0
	for index in range(level):
		asked += lore_hours[index]
	return asked


## The power of everyone who is on the path: the relatives and the player.
func family_power(state: GameState) -> int:
	var total := power_of(state.character)
	for member in state.family:
		if member.cultivates:
			total += power_of(member.character)
	return total


# The best grade of body that counts in the realm the character stands in:
# a grade of this realm whole, one of the realm before at its worth.
func _body_into(character: Character, out: PowerReport) -> void:
	var realm := character.realm_order
	out.body_cap = body_grades_in(realm) * body_share_per_grade
	out.body_realm = realm
	out.body_points = character.temper.get(str(realm), 0.0)
	var here := body_grade_of(out.body_points, realm)
	out.body_next_points = body_points_for(here + 1, realm)
	out.body_grade = here
	out.body_share = here * body_share_per_grade
	if realm > 1 and character.temper.has(str(realm - 1)):
		var before := body_grade_of(character.temper[str(realm - 1)], realm - 1)
		var worth := before * body_share_per_grade * earlier_realm_worth
		if worth > out.body_share:
			out.body_grade = before
			out.body_realm = realm - 1
			out.body_faded = true
			out.body_share = worth
	out.body_share = minf(out.body_share, out.body_cap)


func _lore_into(character: Character, out: PowerReport) -> void:
	out.lore_cap = lore_cap
	for kind in lore_kinds:
		var level := lore_level_of(character.lore_hours.get(kind, 0.0))
		out.lore_levels[kind] = level
		out.lore_total += level
	out.lore_share = minf(floori(float(out.lore_total) / maxi(lore_levels_per_share, 1)) * lore_share, lore_cap)


func _base_at(progress: int) -> int:
	var realm := (progress - 1) / RealmDef.STAGES_PER_REALM + 1
	var stage := (progress - 1) % RealmDef.STAGES_PER_REALM + 1
	return base_power(realm, stage)


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY:
		errors.append("power: '%s' must be an object" % key)
		return {}
	return value


# A share from 0 to 1.
func _share(data: Dictionary, key: String, where: String = "power") -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) < 0.0 or float(value) > 1.0:
		errors.append("%s: '%s' must be a number from 0 to 1" % [where, key])
		return 0.0
	return float(value)


# A non-empty list of shares from 0 to 1; [param falling] asks each to be no
# more than the one before.
func _shares(data: Dictionary, key: String, falling: bool = false) -> Array[float]:
	var value: Variant = data.get(key)
	var list: Array[float] = []
	if typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			var is_number := typeof(item) == TYPE_FLOAT or typeof(item) == TYPE_INT
			if not is_number or float(item) < 0.0 or float(item) > 1.0 \
					or (falling and not list.is_empty() and float(item) > list[-1]):
				list.clear()
				break
			list.append(float(item))
	if list.is_empty():
		errors.append("power: '%s' must be a non-empty list of numbers from 0 to 1%s" % [key, ", each no more than the one before" if falling else ""])
	return list


# A non-empty list of numbers above 0; [param rising] asks each to be at
# least the one before.
func _numbers(data: Dictionary, key: String, where: String, rising: bool = true) -> Array[float]:
	var value: Variant = data.get(key)
	var list: Array[float] = []
	if typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			var is_number := typeof(item) == TYPE_FLOAT or typeof(item) == TYPE_INT
			if not is_number or float(item) <= 0.0 or (rising and not list.is_empty() and float(item) < list[-1]):
				list.clear()
				break
			list.append(float(item))
	if list.is_empty():
		errors.append("%s: '%s' must be a non-empty list of numbers above 0%s" % [where, key, ", none below the one before" if rising else ""])
	return list


# One number above 0 for every jump, or a non-empty list of them in order.
func _growths(data: Dictionary, key: String) -> Array[float]:
	var value: Variant = data.get(key)
	var list: Array[float] = []
	if typeof(value) == TYPE_ARRAY:
		for item: Variant in value:
			var is_number := typeof(item) == TYPE_FLOAT or typeof(item) == TYPE_INT
			if not is_number or float(item) <= 0.0:
				list.clear()
				break
			list.append(float(item))
		if list.is_empty():
			errors.append("power: '%s' must be a number above 0 or a non-empty list of them" % key)
		return list
	var single := _positive(data, key)
	if single > 0.0:
		list.append(single)
	return list


func _positive(data: Dictionary, key: String, where: String = "power") -> float:
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) <= 0.0:
		errors.append("%s: '%s' must be a number above 0" % [where, key])
		return 0.0
	return float(value)
