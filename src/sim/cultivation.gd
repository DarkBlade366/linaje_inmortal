class_name Cultivation
extends RefCounted
## The single rule that moves time forward for a character.
##
## The same call serves one frame with the game open and hours with the game
## closed, so playing and coming back can never disagree.

const SECONDS_PER_HOUR := 3600.0

var _table: RealmTable
var _rules: GameRules


func _init(table: RealmTable, rules: GameRules) -> void:
	_table = table
	_rules = rules


## Qi the character gathers per hour right now.
func qi_per_hour(character: Character) -> float:
	var flame := maxf(character.flame, Character.MIN_FLAME)
	return _rules.base_qi_per_hour * _rules.talent_multiplier(character.talent) * flame


## Qi needed to complete the character's current stage. 0 when the realm has
## no playable content yet.
func stage_cost(character: Character) -> int:
	var stage_def := _current_stage(character)
	return stage_def.qi_cost if stage_def != null else 0


## True when the last stage of the realm is complete: qi stops piling up and
## only a breakthrough lets the character continue.
func is_at_realm_peak(character: Character) -> bool:
	var cost := stage_cost(character)
	return cost > 0 and character.stage == RealmDef.STAGES_PER_REALM and character.qi >= cost


## Lets [param seconds] pass: gathers qi and rises every stage it pays for.
## Leftover qi carries into the next stage. Zero or negative time does nothing.
func advance(character: Character, seconds: float) -> AdvanceResult:
	var result := AdvanceResult.new()
	if seconds <= 0.0 or stage_cost(character) == 0:
		return result
	var qi_before := character.qi
	var spent_on_stages := 0.0
	character.qi += qi_per_hour(character) * seconds / SECONDS_PER_HOUR
	while character.qi >= stage_cost(character):
		var cost := stage_cost(character)
		if character.stage == RealmDef.STAGES_PER_REALM:
			character.qi = cost
			break
		character.qi -= cost
		spent_on_stages += cost
		character.stage += 1
		result.stages_gained += 1
	result.qi_gained = character.qi + spent_on_stages - qi_before
	return result


func _current_stage(character: Character) -> StageDef:
	var realm_def := _table.realm(character.realm_order)
	if realm_def == null:
		return null
	return realm_def.stage(character.stage)
