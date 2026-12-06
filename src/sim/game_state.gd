class_name GameState
extends RefCounted
## Everything that has to survive between sessions.

const NAME_MAX_LENGTH := 12

var character := Character.new()
var circulation := CirculationState.new()
## The player's relatives, elders first. Empty until the game begins.
var family: Array[FamilyMember] = []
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
