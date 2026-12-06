class_name BeatResult
extends RefCounted
## One point of the circuit that was judged: touched or let go.

## Position of the point in the circuit, starting at 0.
var point_index: int = 0
var touch: TouchResult
