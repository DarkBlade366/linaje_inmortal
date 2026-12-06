class_name Dice
extends RefCounted
## Source of chance. Tests replace it to decide every outcome.

var _generator := RandomNumberGenerator.new()


## Returns a number from 0 (included) to 1 (excluded).
func roll() -> float:
	# randf() can return exactly 1.0; a roll of 1 must never beat any chance.
	return minf(_generator.randf(), 0.999999)
