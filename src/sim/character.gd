class_name Character
extends RefCounted
## A cultivator: the player or any member of the force. Same rules for all.

## Spiritual root grade. Fixed at birth, can rarely improve.
enum Talent { TURBID, COMMON, CLEAR, PURE, CELESTIAL }

## Keys used in data files, in the order of [enum Talent].
const TALENT_KEYS: Array[String] = ["turbid", "common", "clear", "pure", "celestial"]
## The flame never slows cultivation below this.
const MIN_FLAME := 0.5
const MAX_FOUNDATION := 100.0

var name: String = ""
var realm_order: int = 1
var stage: int = 1
## Qi gathered towards completing the current stage.
var qi: float = 0.0
var talent: Talent = Talent.COMMON
## Drive to keep going. Multiplies cultivation speed and has no upper limit.
var flame: float = 1.0
## How solidly the current realm was cultivated, 0 to 100. Starts over in
## each realm.
var foundation: float = 0.0
## Time left until the current injury heals. 0 means not injured.
var injury_seconds_left: float = 0.0
## Injuries suffered in a row. Rising a stage, a successful breakthrough or
## dropping a stage bring it back to zero; healing does not.
var injury_streak: int = 0


func is_injured() -> bool:
	return injury_seconds_left > 0.0


func has_best_talent() -> bool:
	return talent == Talent.CELESTIAL
