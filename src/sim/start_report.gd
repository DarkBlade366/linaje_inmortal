class_name StartReport
extends RefCounted
## How the game started.

enum Status {
	## No save existed.
	NEW_GAME,
	## The save was read normally.
	CONTINUED,
	## The save was missing or damaged and the backup was used.
	RECOVERED,
	## Save and backup were damaged: they were set aside and a new game began.
	STARTED_OVER,
	## The save is from a newer version of the game. Nothing can be played
	## and nothing is written until the game is updated.
	BLOCKED,
}

var status: Status = Status.NEW_GAME
## What happened while the game was closed. Null without a previous save.
var summary: ReturnSummary
var problems: PackedStringArray = []
var set_aside: PackedStringArray = []
