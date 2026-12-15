class_name CirculationState
extends RefCounted
## What guided cultivation remembers between sessions.

## Momentum built by touching the circuit in time, 0 to the maximum.
var impulse: float = 0.0
## Whether a full impulse is being held: filled to the full bar, it stays
## full while the full-bonus stretch of the day lasts (only what is above it,
## the overpower, fades).
var held: bool = false
## Local date the daily counters belong to, as "YYYY-MM-DD". Empty at first.
var day: String = ""
## Seconds spent with some impulse today.
var active_seconds_today: float = 0.0
var good_laps_today: int = 0
var flame_gained_today: float = 0.0
