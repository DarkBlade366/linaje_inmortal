class_name CirculationRules
extends RefCounted
## Numbers of guided cultivation, read from the "circulation" section of
## data/rules.json by [GameRules].

## Ordered by [member CircuitDef.up_to_stage]; the last one covers stage nine.
var circuits: Array[CircuitDef] = []
## A touch this close to the exact moment is perfect.
var perfect_window_seconds: float
## A touch this close is good; farther than this is a miss.
var good_window_seconds: float
var impulse_perfect: float
var impulse_good: float
## Impulse lost with a miss.
var impulse_miss: float
var max_impulse: float
## Seconds the impulse takes to lose one point on its own.
var decay_seconds_per_point: float
## Extra qi share with full impulse, during the first active stretch of the day.
var bonus_first_hour: float
## Extra qi share with full impulse once that stretch is used up.
var bonus_after: float
## Active seconds per day that get the full bonus.
var full_bonus_seconds_per_day: float
## Qi gathered with more impulse than this counts for the foundation.
var solid_impulse: float
## Share of the qi of a realm that, gathered with a strong impulse, makes
## the player's foundation whole. Most qi comes with the game closed.
var full_foundation_share: float
## Share of touches that must not be misses for a lap to be a good lap.
var good_lap_ratio: float
## The pulse stops after this many points in a row go by untouched. They do
## not cost impulse: stopping is not a mistake, only a wrong touch is.
var untouched_to_stop: int
## Touches can push the impulse past the full bar up to this: the overpower.
## It fades on its own and gives its share more (at 150, half as much again
## as at 100).
var over_impulse: float
## While a full impulse is held without overpower, this share of the qi it
## brings counts for the foundation (reaching it took play; holding it takes
## none). With overpower it all counts.
var held_solid_share: float
## Impulse per second gained by holding the finger in calm mode.
var calm_fill_per_second: float
## Calm mode cannot push the impulse above this.
var calm_max_impulse: float
## Flame gained with the first good lap of the day.
var flame_first_good_lap: float
## Flame gained with every [member extra_laps_per_flame] good laps after it.
var flame_per_extra_laps: float
var extra_laps_per_flame: int
## Most flame that can be gained in one day.
var flame_daily_cap: float


## Circuit used at that stage, or null when no circuit covers it.
func circuit_for_stage(stage: int) -> CircuitDef:
	for circuit in circuits:
		if stage <= circuit.up_to_stage:
			return circuit
	return null
