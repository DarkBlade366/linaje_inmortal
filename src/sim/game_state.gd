class_name GameState
extends RefCounted
## Everything that has to survive between sessions.

var character := Character.new()
var circulation := CirculationState.new()
## Moment of the last save, in seconds since 1970 (UTC). 0 for a new game.
var saved_at: float = 0.0
