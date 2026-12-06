class_name FamilyCultivation
extends RefCounted
## Moves time forward for the relatives, who cultivate on their own.
##
## They follow the same rule as the player ([Cultivation]). What is theirs is
## the pace: at every stage each one rolls how fast that stage will go. Time
## is cut at the moment a stage is completed, so one long step and many short
## ones give the same result as long as the dice roll the same paces.

# Differences below this are rounding noise.
const EPSILON := 0.000000001

var _cultivation: Cultivation
var _family_rules: FamilyRules
var _dice: Dice


func _init(cultivation: Cultivation, family_rules: FamilyRules, dice: Dice) -> void:
	_cultivation = cultivation
	_family_rules = family_rules
	_dice = dice


## Lets [param seconds] pass for every relative.
func advance_all(family: Array[FamilyMember], seconds: float) -> FamilyAdvance:
	var total := FamilyAdvance.new()
	for member in family:
		var result := advance(member, seconds)
		if result.stages_gained > 0:
			total.stages_by_member[member.id] = result.stages_gained
		if result.injury_ended:
			total.injuries_ended += 1
	return total


## Lets [param seconds] pass for one relative.
func advance(member: FamilyMember, seconds: float) -> AdvanceResult:
	var total := AdvanceResult.new()
	if seconds <= 0.0 or not member.cultivates:
		return total
	var character := member.character
	var left := seconds
	while left > EPSILON:
		var piece := left
		if character.is_injured():
			piece = minf(piece, character.injury_seconds_left)
		piece = minf(piece, _cultivation.seconds_to_finish_stage(character))
		# No relative has another task yet, so all their qi builds foundation.
		var result := _cultivation.advance(character, piece, 0.0, true)
		total.qi_gained += result.qi_gained
		total.stages_gained += result.stages_gained
		total.injury_ended = total.injury_ended or result.injury_ended
		for _stage in range(result.stages_gained):
			character.pace = _family_rules.roll_pace(_dice)
		left -= piece
	return total


## Lets [param seconds] pass without cultivating: only injuries heal.
func rest_all(family: Array[FamilyMember], seconds: float) -> int:
	var healed := 0
	for member in family:
		if _cultivation.rest(member.character, seconds):
			healed += 1
	return healed
