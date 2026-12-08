class_name SlotSummary
extends RefCounted
## What one save slot holds, read without changing anything.

enum Status {
	## Nothing saved, or a game whose opening was never finished.
	EMPTY,
	## A game that can be played.
	READY,
	## The save was damaged but its backup holds a game that can be played.
	RECOVERED,
	## Neither the save nor its backup can be read.
	DAMAGED,
	## The save belongs to a newer version of the game.
	NEWER_VERSION,
}

var slot: int = 0
var status: Status = Status.EMPTY
## Empty unless there is a game.
var player_name: String = ""
var realm_order: int = 0
var stage: int = 0
## Unix time of the last save; 0 unless there is a game.
var saved_at: float = 0.0


## True when the slot holds a game that can be entered.
func is_playable() -> bool:
	return status == Status.READY or status == Status.RECOVERED
