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
## How fast the current stage goes, around 1. The player always goes at 1;
## relatives roll a new pace at every stage.
var pace: float = 1.0
## Qi gathered in the current realm, and the part of it gathered with a
## strong impulse. Both start over in each realm.
var realm_qi_total: float = 0.0
var realm_qi_solid: float = 0.0
## Time left until the current injury heals. 0 means not injured.
var injury_seconds_left: float = 0.0
## Injuries suffered in a row. Rising a stage, a successful breakthrough or
## dropping a stage bring it back to zero; healing does not.
var injury_streak: int = 0
## The last breakthrough was forced with pills: the new realm stands on a
## weak foundation. Nothing reads it until that realm has content.
var weak_foundation: bool = false
## How the person looks in 3D: what the character generator drew for them
## (body, age, pieces, colours...), kept so they look the same every time,
## even after new clothes join the generator. Empty until it is drawn.
var look: Dictionary = {}
## Points of tempered body by the realm they were gathered in ("1" -> 7.0):
## baths and hours in the mountains. A realm's grades count whole in that
## realm and for half in the next (data/power.json, body).
var temper: Dictionary[String, float] = {}
## Hours of work that taught each lore ("herbs" -> 30.0). They never fade.
var lore_hours: Dictionary[String, float] = {}
## How many times its weight solid qi counts for the foundation. 1 for the
## relatives; more for the player, whose qi mostly comes with the game
## closed. Not saved: the session sets it from the rules.
var solid_worth: float = 1.0


func is_injured() -> bool:
	return injury_seconds_left > 0.0


func has_best_talent() -> bool:
	return talent == Talent.CELESTIAL


## How solidly the current realm was cultivated, 0 to 100: the share of its
## qi that was gathered solidly, each part of it counting [member solid_worth]
## times.
func foundation() -> float:
	if realm_qi_total <= 0.0:
		return 0.0
	return clampf(MAX_FOUNDATION * realm_qi_solid * solid_worth / realm_qi_total, 0.0, MAX_FOUNDATION)
