class_name RiggedDice
extends Dice
## Dice whose next roll can be decided beforehand. Used by the development
## tools to try out a success or a failure on demand; otherwise it rolls
## like normal dice.

const SURE_SUCCESS := 0.0
const SURE_FAILURE := 0.999999

var _forced_roll: float = -1.0


## Makes the next roll a sure success or a sure failure. Only that one.
func force_next(success: bool) -> void:
	_forced_roll = SURE_SUCCESS if success else SURE_FAILURE


func has_forced_roll() -> bool:
	return _forced_roll >= 0.0


func roll() -> float:
	if not has_forced_roll():
		return super.roll()
	var forced := _forced_roll
	_forced_roll = -1.0
	return forced
