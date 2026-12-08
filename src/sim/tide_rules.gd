class_name TideRules
extends RefCounted
## The tide of qi in the valley: every day it may run favorable or adverse
## and speed up or slow down everyone's cultivation. Read from the "tide"
## section of data/rules.json by [GameRules].

enum Kind { CALM, FAVORABLE, ADVERSE }

## Chance of a favorable day, and of an adverse one. The rest are calm.
var favorable_chance: float
var adverse_chance: float
## Extra speed of a favorable day at the first stage of a realm and at the
## last one. It grows in between: the further along, the stronger the tide.
var favorable_first_stage: float
var favorable_last_stage: float
## Speed lost on an adverse day, the same way.
var adverse_first_stage: float
var adverse_last_stage: float


## Multiplier of the qi speed for a day, with the player at [param stage].
func roll(dice: Dice, stage: int) -> float:
	var along := clampf(float(stage - 1) / float(RealmDef.STAGES_PER_REALM - 1), 0.0, 1.0)
	var spot := dice.roll()
	if spot < favorable_chance:
		return 1.0 + lerpf(favorable_first_stage, favorable_last_stage, along)
	if spot < favorable_chance + adverse_chance:
		return 1.0 - lerpf(adverse_first_stage, adverse_last_stage, along)
	return 1.0


static func kind_of(multiplier: float) -> Kind:
	if multiplier > 1.0:
		return Kind.FAVORABLE
	if multiplier < 1.0:
		return Kind.ADVERSE
	return Kind.CALM
