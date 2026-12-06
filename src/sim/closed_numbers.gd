class_name ClosedNumbers
extends RefCounted
## "Closed numbers" rule: every cost, production and bonus the player sees is
## rounded to two significant figures (100, 150, 2500; never 2563).

const SIGNIFICANT_FIGURES := 2


## Rounds [param value] to two significant figures. Zero and negatives give 0.
static func round_closed(value: float) -> int:
	if value <= 0.0:
		return 0
	var step := _step_for(value)
	return roundi(value / step) * step


## True when [param value] already is a closed number.
static func is_closed(value: int) -> bool:
	return value > 0 and round_closed(float(value)) == value


# Size of one unit of the last kept figure: 1 below 100, 10 below 1000, etc.
static func _step_for(value: float) -> int:
	var digits := str(int(value)).length()
	var step := 1
	for _i in range(maxi(digits - SIGNIFICANT_FIGURES, 0)):
		step *= 10
	return step
