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
			character.qi = 0.0
			result.lost_stage_qi = true
	result.streak = character.injury_streak
	return result


func _drop_one_stage(character: Character) -> void:
	character.stage -= 1
	var lower_stage := _table.realm(character.realm_order).stage(character.stage)
	character.qi = lower_stage.qi_cost * _rules.qi_kept_after_drop
