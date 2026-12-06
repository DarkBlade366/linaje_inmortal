class_name LoadResult
extends RefCounted
## Outcome of reading the save files.

enum Status {
	## No save exists: this is a first launch.
	NOT_FOUND,
	## The save was read normally.
	OK,
	## The save was missing or damaged and the backup was used instead.
	RECOVERED_FROM_BACKUP,
	## Neither the save nor the backup could be used. They were set aside.
	CORRUPT,
	## The save belongs to a newer version of the game. Nothing was touched.
	NEWER_VERSION,
}

var status: Status = Status.NOT_FOUND
## Null unless the status is OK or RECOVERED_FROM_BACKUP.
var state: GameState
## What went wrong with each file that could not be used.
var problems: PackedStringArray = []
## Damaged files that were renamed, never deleted, so they can be inspected.
var set_aside: PackedStringArray = []


func has_state() -> bool:
	return state != null
