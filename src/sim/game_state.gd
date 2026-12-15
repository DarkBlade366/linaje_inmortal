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
## What the family still owes the Shen.
var debt: float = 0.0
## Support pills in the storehouse, for a breakthrough.
var support_pills: int = 0
## Time left of the player's medicinal bath, and how much faster it makes
## the qi gather while it lasts (0.5 means +50 %).
var bath_seconds_left: float = 0.0
var bath_bonus: float = 0.0
## Tide of qi in the valley today: what everyone's qi speed is multiplied by,
## and the day it was rolled for.
var tide_multiplier: float = 1.0
var tide_day: String = ""
## Events of the valley waiting for the player, oldest first.
var events: Array[PendingEvent] = []
## Counted time until the next event appears. Below 0: not decided yet.
var event_seconds_left: float = -1.0
## The latest events answered, so they do not come again right away.
var recent_events: Array[String] = []
## Events that happen only once and already did.
var done_events: Array[String] = []
## Counted time the child's birthday waits before coming up again.
var child_wait_seconds: float = 0.0
## Id of the child once taken to the stele (0: not yet).
var measured_child: int = 0
## Events the family remembers as well resolved.
var good_events: int = 0
## Moments of the story that already came, and those of them the screen
## has not told yet, oldest first.
var story_seen: Array[String] = []
var story_unread: Array[String] = []
## Where the matter of the stream stands, and the counted time left to dig
## another channel.
var stream: ChapterRules.Stream = ChapterRules.Stream.NONE
var stream_seconds_left: float = 0.0
## The matter of the Shen is over: the debt was paid, or the duel won.
var shen_settled: bool = false
## Stones paid towards the debt so far.
var debt_paid: float = 0.0
## The duel for the debt was won; the duel of revenge was won.
var duel_won: bool = false
var revenge_won: bool = false
## Relatives who have broken through to the next realm.
var kin_breakthroughs: int = 0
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
## The lessons of the guide spark already heard, and those waiting their turn
## (GuideBook keeps them).
var lessons_seen: Array[String] = []
var lessons_waiting: Array[String] = []
## How far up the path the guide has looked, to tell what opened since.
var guide_peak: int = 1
## False for a game kept before the spark spoke, until it is greeted.
var guide_begun: bool = true
## Moment of the last save, in seconds since 1970 (UTC). 0 for a new game.
var saved_at: float = 0.0
## What the game has told the player, oldest first (Notices keeps them).
var notices: Array[Notice] = []
var next_notice_id: int = 1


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
