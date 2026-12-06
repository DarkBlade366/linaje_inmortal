class_name FixedDice
extends Dice
## Dice for tests: returns the rolls it was given, in order.

var rolls: Array[float] = []
var rolls_made: int = 0


func _init(planned_rolls: Array[float] = []) -> void:
	rolls = planned_rolls


func roll() -> float:
	assert(rolls_made < rolls.size(), "the test rolled the dice more times than planned")
	rolls_made += 1
	return rolls[rolls_made - 1]
