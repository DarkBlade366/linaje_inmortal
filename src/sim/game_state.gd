class_name GameState
extends RefCounted
## Everything that has to survive between sessions.

const NAME_MAX_LENGTH := 12

var character := Character.new()
var circulation := CirculationState.new()
## The player's relatives, elders first. Empty until the game begins.
var family: Array[FamilyMember] = []
## What the family owns. Kept with their fractions; shown rounded down.
var stones: float = 0.0
var herbs: float = 0.0
var roots: int = 0
var vein_level: int = 1
var fields_level: int = 1
## 0 until the meditation hall is built.
var meditation_level: int = 0
## False while the Hall of Lamps is too run-down to tell the lamps apart.
var hall_repaired: bool = false
## Time of care the Hall has received towards the next rise in loyalty.
var hall_care_seconds: float = 0.0
## How fairly the player has dealt with the family. Never below 0.
var dealing: float = 0.0
## Day ("YYYY-MM-DD") of the last recognition, and who received it (0: nobody).
var recognized_day: String = ""
var recognized_member: int = 0
## Surname of the player's family. The character's own name is its given name.
var family_name: String = ""
## False from the moment a new game is created until the player has chosen
## the names and seen the opening of the story. No time passes before that.
var begun: bool = true
## The highest point of the path the player has reached (see [Unlocks]).
var progress_peak: int = 1
## Moment of the last save, in seconds since 1970 (UTC). 0 for a new game.
var saved_at: float = 0.0


## The relative with that id, or null.
func member(id: int) -> FamilyMember:
	for relative in family:
		if relative.id == id:
			return relative
	return null


## How many relatives have that task.
func count_on(task: FamilyMember.Task) -> int:
	var count := 0
	for relative in family:
		if relative.task == task:
			count += 1
	return count


## The player's name as it is written: surname first.
func player_full_name() -> String:
	return ("%s %s" % [family_name, character.name]).strip_edges()


## Cleans a name typed by the player. Returns "" when it cannot be used:
## empty, too long, or with characters that are not letters.
static func clean_name(typed: String) -> String:
	var cleaned := typed.strip_edges()
	if cleaned.is_empty() or cleaned.length() > NAME_MAX_LENGTH:
		return ""
	for index in range(cleaned.length()):
		var letter := cleaned[index]
		var is_letter := letter.to_upper() != letter.to_lower()
		if not is_letter and letter != " " and letter != "-" and letter != "'":
			return ""
	return cleaned
