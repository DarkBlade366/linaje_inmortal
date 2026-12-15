class_name Injuries
extends RefCounted
## Injury rules. Any source counts: a failed breakthrough, a qi deviation,
## an accident or a fight.

var _table: RealmTable
var _rules: GameRules


func _init(table: RealmTable, rules: GameRules) -> void:
	_table = table
	_rules = rules


## Injures the character. A new injury restarts the healing time; it does not
## pile up on top of an old one. The third injury in a row drops one stage.
## In the first stage of a realm there is nothing to drop to (a realm is never
## lost), so the qi of that stage starts over instead.
func injure(character: Character) -> InjuryResult:
	var result := InjuryResult.new()
	character.injury_seconds_left = _rules.injury_duration_seconds
	character.injury_streak += 1
	if character.injury_streak >= _rules.injury_streak_to_drop_stage:
		character.injury_streak = 0
		if character.stage > 1:
			_drop_one_stage(character)
			result.dropped_stage = true
		else:
			_forget(character, character.qi)
			character.qi = 0.0
			result.lost_stage_qi = true
	result.streak = character.injury_streak
	return result


func _drop_one_stage(character: Character) -> void:
	character.stage -= 1
	var lower_stage := _table.realm(character.realm_order).stage(character.stage)
	var kept := lower_stage.qi_cost * _rules.qi_kept_after_drop
	_forget(character, character.qi + lower_stage.qi_cost - kept)
	character.qi = kept


# Qi lost to a drop no longer counts among what was gathered in the realm,
# so earning it again does not thin the foundation. The solid part goes down
# in the same share: the drop does not choose which qi it takes.
func _forget(character: Character, lost: float) -> void:
	if lost <= 0.0 or character.realm_qi_total <= 0.0:
		return
	var left := maxf(character.realm_qi_total - lost, 0.0)
	character.realm_qi_solid *= left / character.realm_qi_total
	character.realm_qi_total = left
	# Rounding can leave the solid part a hair above the whole: never let it.
	character.realm_qi_solid = minf(character.realm_qi_solid, character.realm_qi_total)
