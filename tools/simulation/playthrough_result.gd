class_name PlaythroughResult
extends RefCounted
## What one simulated game came to. Times are real hours since the game began.

var profile: String = ""
var seed_number: int = 0
## False when the game ran out of days before the chapter closed.
var finished: bool = false
## Real hours the simulation ran for, to the end of its last session.
var hours_elapsed: float = 0.0
var hours_played: float = 0.0
## Hours that counted for qi: with the game open, plus the capped time away.
var hours_counted: float = 0.0
var hours_lost: float = 0.0
## When the player first stood on each stage: stage -> hours.
var stage_hours: Dictionary[int, float] = {}
## When the ninth stage was full, and what there was in the storehouse.
var peak_hours: float = -1.0
var stones_at_peak: float = 0.0
var roots_at_peak: int = 0
var debt_at_peak: float = 0.0
var first_attempt_hours: float = -1.0
var first_attempt_chance: float = 0.0
var attempts: int = 0
var breakthrough_hours: float = -1.0
var root_forged: bool = false
var settled_hours: float = -1.0
var closed_hours: float = -1.0
var stones_earned: float = 0.0
## Stones the family had earned when the ninth stage was full.
var earned_at_peak: float = 0.0
var stones_from_herbs: float = 0.0
var herbs_earned: float = 0.0
var roots_found: int = 0
var stones_on_buildings: float = 0.0
var stones_on_debt: float = 0.0
var buildings_bought: int = 0
var stones_left: float = 0.0
var herbs_left: float = 0.0
var events_answered: int = 0
var injuries: int = 0
var baths: int = 0
var duels: int = 0
var duels_won: int = 0
var duel_chance: float = 0.0
var kin_requests: int = 0
var kin_breakthroughs: int = 0
var elders_obeying: int = 0
var authority: float = 0.0
## Mean flame of the relatives who cultivate, at the start and at the end.
var flame_start: float = 0.0
var flame_end: float = 0.0
var player_flame: float = 0.0
## The player's foundation when the ninth stage was full.
var foundation: float = 0.0
## Relatives already asking to break through at that moment.
var kin_at_peak: int = 0


func days(hours: float) -> float:
	return hours / 24.0
