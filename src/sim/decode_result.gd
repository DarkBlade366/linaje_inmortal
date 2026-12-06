class_name DecodeResult
extends RefCounted
## Outcome of turning saved data back into a game.

## Null when the data could not be used.
var state: GameState
var errors: PackedStringArray = []
## The save was written by a newer version of the game. It must be left
## untouched: it is not damaged, this game just cannot read it.
var from_newer_version: bool = false


func is_ok() -> bool:
	return state != null
