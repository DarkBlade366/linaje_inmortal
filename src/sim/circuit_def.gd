class_name CircuitDef
extends RefCounted
## The path the qi pulse follows in guided cultivation, for a range of stages.

## Last stage of the realm that uses this circuit.
var up_to_stage: int
var points: int
var seconds_between_points: float


## Time the pulse takes to go around once.
func lap_seconds() -> float:
	return points * seconds_between_points
