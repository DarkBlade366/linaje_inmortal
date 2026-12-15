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
## Baths the player gave to relatives.
var kin_baths: int = 0
var duels: int = 0
var duels_won: int = 0
var duel_chance: float = 0.0
var kin_requests: int = 0
var kin_breakthroughs: int = 0
var elders_obeying: int = 0
## When that many elders first obeyed at once: count -> hours.
var obeyed_hours: Dictionary[int, float] = {}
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


## Everything above as plain data, to write one game on one line.
func to_dict() -> Dictionary:
	var data := {}
	for property in get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			data[property.name] = get(property.name)
	return data


static func from_dict(data: Dictionary) -> PlaythroughResult:
	var result := PlaythroughResult.new()
	for property in result.get_property_list():
		if not (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not data.has(property.name):
			continue
		var value: Variant = data[property.name]
		if property.type == TYPE_DICTIONARY:
			# JSON turns the keys into text: they are whole numbers here.
			var target: Dictionary = result.get(property.name)
			for key: Variant in value:
				target[int(key)] = float(value[key])
		elif property.type == TYPE_INT:
			result.set(property.name, int(value))
		else:
			result.set(property.name, value)
	return result
## Mean stage of the relatives who cultivate at the end, counted across
## realms (stage 1 of the second realm is 10). The great-uncle is left out:
## he does not advance.
var kin_stage_mean: float = 0.0
## Highest stage of a relative at the end, counted the same way.
var kin_best_stage: int = 0
## Rare finds answered.
var rare_finds: int = 0
## When the player first stood in each realm: realm -> hours.
var realm_hours: Dictionary[int, float] = {}
## When the ninth stage of each realm was first full: realm -> hours.
var realm_peak_hours: Dictionary[int, float] = {}
## When a relative (not the great-uncle) first entered each realm.
var kin_realm_hours: Dictionary[int, float] = {}
## Hours a relative took from entering a realm to filling its ninth stage,
## for every relative who did both during the game: realm * 100 + id -> hours.
var kin_fill_hours: Dictionary[int, float] = {}
## Where the great-uncle stands at the end, counted across realms.
var great_uncle_level: int = 0
