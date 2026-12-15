class_name Cultivation
extends RefCounted
## The single rule that moves time forward for a character.
##
## The same call serves one frame with the game open and hours with the game
## closed, so playing and coming back can never disagree.

const SECONDS_PER_HOUR := 3600.0
# Leftover injury time below this is rounding noise, not a real injury.
const INJURY_EPSILON := 0.000001
# Qi this close to completing a stage completes it: rounding noise must not
# leave a character a hair short forever.
const QI_EPSILON := 0.000000001

var _table: RealmTable
var _rules: GameRules


func _init(table: RealmTable, rules: GameRules) -> void:
	_table = table
	_rules = rules


## Qi the character gathers per hour right now. Halved while injured.
## [param bonus] is the extra share from guided cultivation: 0.5 means +50 %.
## [param multiplier] is anything else that speeds it up or slows it down,
## like having a task.
func qi_per_hour(character: Character, bonus: float = 0.0, multiplier: float = 1.0) -> float:
	var flame := maxf(character.flame, Character.MIN_FLAME)
	var speed := _rules.base_qi_per_hour * _rules.talent_multiplier(character.talent) * flame
	speed *= character.pace * multiplier
	speed *= 1.0 + maxf(bonus, 0.0)
	if character.is_injured():
		speed *= _rules.injury_speed_multiplier
	return speed


## Qi needed to complete the character's current stage. 0 when the realm has
## no playable content yet.
func stage_cost(character: Character) -> int:
	var stage_def := _current_stage(character)
	return stage_def.qi_cost if stage_def != null else 0


## Time the character needs to complete the current stage at the speed of
## this moment. INF when no qi can be gathered: a realm without content, or
## the last stage already complete.
func seconds_to_finish_stage(character: Character, bonus: float = 0.0, multiplier: float = 1.0) -> float:
	var cost := stage_cost(character)
	if cost == 0 or character.qi >= cost:
		return INF
	return (cost - character.qi) / qi_per_hour(character, bonus, multiplier) * SECONDS_PER_HOUR


## True when the last stage of the realm is complete: qi stops piling up and
## only a breakthrough lets the character continue.
func is_at_realm_peak(character: Character) -> bool:
	var cost := stage_cost(character)
	return cost > 0 and character.stage == RealmDef.STAGES_PER_REALM and character.qi >= cost


## True when the table has a realm above the character's: one with content
## or not. At the peak of the last realm of the plane there is nothing to
## break through into.
func has_next_realm(character: Character) -> bool:
	return _table.realm(character.realm_order + 1) != null


## Lets [param seconds] pass: gathers qi and rises every stage it pays for.
## Leftover qi carries into the next stage. An injury slows only the part of
## the time it lasts, and keeps healing even when no qi can be gathered.
## Zero or negative time does nothing.
## [param bonus] is the extra share from guided cultivation during this whole
## stretch, and [param solid] how much of its qi counts for the foundation
## (0 none, 1 all of it).
## [param on_stage_risen], when given, is called with the character at every
## stage risen, the moment it rises, so a new pace runs from then on.
func advance(character: Character, seconds: float, bonus: float = 0.0, solid: float = 0.0, multiplier: float = 1.0, on_stage_risen: Callable = Callable()) -> AdvanceResult:
	var result := AdvanceResult.new()
	if seconds <= 0.0:
		return result
	var injured_time := minf(seconds, character.injury_seconds_left)
	if injured_time > 0.0:
		_gather(character, injured_time, bonus, solid, multiplier, result, on_stage_risen)
		character.injury_seconds_left -= injured_time
		if character.injury_seconds_left <= INJURY_EPSILON:
			character.injury_seconds_left = 0.0
			result.injury_ended = true
	var healthy_time := seconds - injured_time
	if healthy_time > 0.0:
		_gather(character, healthy_time, bonus, solid, multiplier, result, on_stage_risen)
	return result


## Lets [param seconds] pass without cultivating: only injuries heal. Used
## for the part of an absence that is too long to count for qi.
## Returns true when an injury healed.
func rest(character: Character, seconds: float) -> bool:
	if seconds <= 0.0 or not character.is_injured():
		return false
	character.injury_seconds_left -= minf(seconds, character.injury_seconds_left)
	if character.injury_seconds_left <= INJURY_EPSILON:
		character.injury_seconds_left = 0.0
		return true
	return false


## Adds a lump of qi at once and rises every stage it pays for, like time
## passing, calling [param on_stage_risen] at each stage risen, at that stage.
## Returns how much of it found a place.
func add_qi(character: Character, amount: float, solid: float, result: AdvanceResult, on_stage_risen: Callable = Callable()) -> float:
	var before := result.qi_gained
	var left := amount
	while left > 0.0:
		var cost := stage_cost(character)
		var room := cost - character.qi
		if cost == 0 or character.stage == RealmDef.STAGES_PER_REALM or left < room:
			_add(character, left, solid, result)
			break
		var stages_before := result.stages_gained
		_add(character, maxf(room, 0.0), solid, result)
		left -= maxf(room, 0.0)
		if result.stages_gained == stages_before:
			break
		if on_stage_risen.is_valid():
			on_stage_risen.call(character)
	return result.qi_gained - before


## Rises the stage at once when its qi is already complete (something filled
## it in one go), so the time that follows runs at the next stage. Returns
## how many stages rose.
func settle(character: Character, result: AdvanceResult) -> int:
	var stages_before := result.stages_gained
	_add(character, 0.0, false, result)
	return result.stages_gained - stages_before


# Gathers qi for a stretch of time in which nothing but the pace can change.
# With [param on_stage_risen], the stretch is cut where each stage completes
# and the rest of it runs at the pace the new stage was given.
func _gather(character: Character, seconds: float, bonus: float, solid: float, multiplier: float, result: AdvanceResult, on_stage_risen: Callable = Callable()) -> void:
	if not on_stage_risen.is_valid():
		_add(character, qi_per_hour(character, bonus, multiplier) * seconds / SECONDS_PER_HOUR, solid, result)
		return
	var left := seconds
	while left > 0.0:
		var speed := qi_per_hour(character, bonus, multiplier)
		var cost := stage_cost(character)
		if cost == 0 or speed <= 0.0 or is_at_realm_peak(character):
			_add(character, speed * left / SECONDS_PER_HOUR, solid, result)
			return
		var to_finish := maxf(cost - character.qi, 0.0) / speed * SECONDS_PER_HOUR
		if to_finish >= left or character.stage == RealmDef.STAGES_PER_REALM:
			_add(character, speed * left / SECONDS_PER_HOUR, solid, result)
			return
		var stages_before := result.stages_gained
		_add(character, cost - character.qi, solid, result)
		left -= to_finish
		if result.stages_gained > stages_before:
			on_stage_risen.call(character)


func _add(character: Character, amount: float, solid: float, result: AdvanceResult) -> void:
	if stage_cost(character) == 0:
		return
	var qi_before := character.qi
	var spent_on_stages := 0.0
	character.qi += amount
	while character.qi >= stage_cost(character) - QI_EPSILON:
		var cost := stage_cost(character)
		if character.stage == RealmDef.STAGES_PER_REALM:
			character.qi = cost
			break
		character.qi = maxf(character.qi - cost, 0.0)
		spent_on_stages += cost
		character.stage += 1
		character.injury_streak = 0
		result.stages_gained += 1
	var gained := character.qi + spent_on_stages - qi_before
	result.qi_gained += gained
	character.realm_qi_total += gained
	character.realm_qi_solid += gained * solid


func _current_stage(character: Character) -> StageDef:
	var realm_def := _table.realm(character.realm_order)
	if realm_def == null:
		return null
	return realm_def.stage(character.stage)
