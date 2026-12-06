class_name Unlocks
extends RefCounted
## What the game opens as the player goes up the path.
##
## Progress is one number: the stages climbed since the start, counting the
## realms below. What opened stays open: dropping a stage closes nothing.

enum Feature {
	CULTIVATE, FAMILY, HALL, GUIDED_CULTIVATION, TASKS, BUILDINGS, ELDERS,
	BATHS, PROGRESS_REPORT, BREAKTHROUGH_PREP, BREAKTHROUGH, EVENTS,
}

## Keys used in data/rules.json, in the order of [enum Feature].
const KEYS: Array[String] = [
	"cultivate", "family", "hall", "guided_cultivation", "tasks", "buildings",
	"elders", "baths", "progress_report", "breakthrough_prep", "breakthrough", "events",
]


## How far up the path a character is: stage 1 of the first realm is 1.
static func progress_of(character: Character) -> int:
	return (character.realm_order - 1) * RealmDef.STAGES_PER_REALM + character.stage


## The highest point the player has ever reached.
static func peak_of(state: GameState) -> int:
	return maxi(state.progress_peak, progress_of(state.character))


## Remembers how far the player has come. Call it before saving.
static func note(state: GameState) -> void:
	state.progress_peak = peak_of(state)
