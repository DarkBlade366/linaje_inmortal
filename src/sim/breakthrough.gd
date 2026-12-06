class_name Breakthrough
extends RefCounted
## Passing from one realm to the next.

var _table: RealmTable
var _rules: GameRules
var _cultivation: Cultivation
var _injuries: Injuries
var _dice: Dice


func _init(table: RealmTable, rules: GameRules, dice: Dice) -> void:
	_table = table
	_rules = rules
	_dice = dice
	_cultivation = Cultivation.new(table, rules)
	_injuries = Injuries.new(table, rules)


## Why the character cannot attempt a breakthrough now, or NONE if it can.
func refusal_for(character: Character) -> BreakthroughResult.Refusal:
	if not _cultivation.is_at_realm_peak(character):
		return BreakthroughResult.Refusal.NOT_AT_REALM_PEAK
	if character.is_injured():
		return BreakthroughResult.Refusal.INJURED
	if _table.realm(character.realm_order + 1) == null:
		return BreakthroughResult.Refusal.NO_NEXT_REALM
	return BreakthroughResult.Refusal.NONE


## Chance of success right now, factor by factor.
func chance_for(character: Character, prep: BreakthroughPrep = null) -> BreakthroughChance:
	var chance := BreakthroughChance.new()
	chance.base = _rules.breakthrough_base_chance
	var flame_above_one := maxf(character.flame - 1.0, 0.0)
	chance.flame_bonus = minf(flame_above_one * _rules.flame_bonus_per_point, _rules.max_flame_bonus)
	chance.foundation_bonus = _rules.max_foundation_bonus * character.foundation() / Character.MAX_FOUNDATION
	chance.talent_bonus = _rules.max_talent_bonus * character.talent / Character.Talent.CELESTIAL
	if prep != null:
		if prep.medicinal_bath:
			chance.preparation_bonus += _rules.bath_bonus
		chance.preparation_bonus += _rules.support_pill_bonus * maxi(prep.support_pills, 0)
	var sum := chance.base + chance.flame_bonus + chance.foundation_bonus + chance.talent_bonus + chance.preparation_bonus
	chance.total = minf(sum, _rules.max_breakthrough_chance)
	return chance


## Attempts the breakthrough. On success the character enters the next realm
## at stage 1. On failure it is injured and keeps its qi.
func attempt(character: Character, prep: BreakthroughPrep = null) -> BreakthroughResult:
	var result := BreakthroughResult.new()
	result.refusal = refusal_for(character)
	if not result.was_attempted():
		return result
	result.chance = chance_for(character, prep)
	result.forced = prep != null and prep.support_pills >= _rules.forced_from_pills
	result.success = _dice.roll() < result.chance.total
	if result.success:
		result.root_forged = _try_root_forge(character, result.forced)
		_enter_next_realm(character)
		character.weak_foundation = result.forced
	else:
		result.injury = _injuries.injure(character)
	return result


# A clean success with a lively flame and a good foundation may raise the
# talent one grade. Rolls the dice only when the character qualifies.
func _try_root_forge(character: Character, forced: bool) -> bool:
	if forced or character.has_best_talent():
		return false
	if character.flame < _rules.root_forge_min_flame or character.foundation() < _rules.root_forge_min_foundation:
		return false
	if _dice.roll() >= _rules.root_forge_chance:
		return false
	character.talent = (character.talent + 1) as Character.Talent
	return true


func _enter_next_realm(character: Character) -> void:
	character.realm_order += 1
	character.stage = 1
	character.qi = 0.0
	character.realm_qi_total = 0.0
	character.realm_qi_solid = 0.0
	character.injury_streak = 0
