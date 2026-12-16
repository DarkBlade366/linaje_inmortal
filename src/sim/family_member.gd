class_name FamilyMember
extends RefCounted
## A relative of the player: a cultivator plus what makes them a person.

enum Role { GREAT_UNCLE, UNCLE, ADULT, YOUTH, CHILD }
enum Sex { FEMALE, MALE }
## Twelve traits in six pairs of opposites: each trait sits next to its
## opposite, so nobody can have both of a pair.
enum Trait {
	DISCIPLINED, LAZY,
	PATIENT, RECKLESS,
	LOYAL, AMBITIOUS,
	SERENE, PROUD,
	GENEROUS, ENVIOUS,
	PRUDENT, RESENTFUL,
}
enum Element { METAL, WOOD, WATER, FIRE, EARTH }
## What a relative spends the day on. Without a task they cultivate.
enum Task { CULTIVATE, VEIN, FIELDS, MOUNTAINS, GUARD, TEACH, HALL }

## Which of the elders someone is. The player has to win them over.
enum Elder { NONE, LOWER_UNCLE, HIGHER_UNCLE, GREAT_UNCLE }
enum Pact { NONE, KEPT, BROKEN }

## Keys used in data files and saves, in the order of each enum.
const ELDER_KEYS: Array[String] = ["none", "lower_uncle", "higher_uncle", "great_uncle"]
const PACT_KEYS: Array[String] = ["none", "kept", "broken"]
const ROLE_KEYS: Array[String] = ["great_uncle", "uncle", "adult", "youth", "child"]
const SEX_KEYS: Array[String] = ["female", "male"]
const TRAIT_KEYS: Array[String] = [
	"disciplined", "lazy", "patient", "reckless", "loyal", "ambitious",
	"serene", "proud", "generous", "envious", "prudent", "resentful",
]
const ELEMENT_KEYS: Array[String] = ["metal", "wood", "water", "fire", "earth"]
const TASK_KEYS: Array[String] = ["cultivate", "vein", "fields", "mountains", "guard", "teach", "hall"]
const TRAITS_PER_MEMBER := 2
const MIN_SCORE := 1
const MAX_SCORE := 10
const MAX_LOYALTY := 100.0
## A loyal relative's loyalty does not fall below this.
const LOYAL_FLOOR := 40.0

## Place in the family, starting at 1. Never changes.
var id: int = 0
## Holds the given name and everything about cultivation.
var character := Character.new()
var role: Role = Role.ADULT
var sex: Sex = Sex.FEMALE
var age: int = 0
## 1 to 10. Not used in this realm.
var comprehension: int = MIN_SCORE
## 1 to 10. The player never sees it.
var fortune: int = MIN_SCORE
## 0 to 100.
var loyalty: float = 0.0
var traits: Array[Trait] = []
var element: Element = Element.METAL
## False for someone who has not started on the path, like the child.
var cultivates: bool = true
var task: Task = Task.CULTIVATE
## Time worked towards the next whole hour of the task. The risks of a task
## are rolled once for every hour worked.
var task_seconds: float = 0.0
## Which elder this is, if one. Set once, when the family is made.
var elder: Elder = Elder.NONE
## The player once reached this uncle's stage.
var demonstrated: bool = false
var pact: Pact = Pact.NONE
## The player did this elder a favor.
var favor_owed: bool = false
## Conversations the player has had with this elder, and the day of the last.
var talks: int = 0
var talked_day: String = ""
## Time cultivated without another task towards the next day of constancy.
var cultivating_seconds: float = 0.0
## Time worked towards the next whole day with a task.
var working_seconds: float = 0.0
## Whole days in a row with a task. A whole day of cultivating clears it.
var working_days: int = 0
## The day [member flame_up_today] and [member flame_down_today] count for.
var flame_day: String = ""
var flame_up_today: float = 0.0
var flame_down_today: float = 0.0
## Time and whole days this relative has waited at the peak of the realm for
## the materials of a breakthrough.
var waiting_seconds: float = 0.0
var waiting_days: int = 0
## What this elder demands more for having been kept waiting.
var wait_demand: float = 0.0
## This elder broke through while not obeying the player: demands more.
var surpassed: bool = false
## Breakthroughs this relative attempted and failed.
var failed_breakthroughs: int = 0
## Time left of a medicinal bath the player gave this relative.
var bath_seconds_left: float = 0.0
## The progress report. The day being counted: its time, the qi gathered and
## the qi someone alike with an even flame would have gathered.
var report_seconds: float = 0.0
var report_qi: float = 0.0
var report_expected: float = 0.0
## Share of the expected qi gathered in the last whole day. Below 0: none yet.
var report_share: float = -1.0
## What the report noted at the close of the last whole day: power, point of
## the path, grade of body, levels of lore and injury ({"power": 24, ...}).
var report_mark: Dictionary = {}
## How the power changed over the last whole day and why:
## {"from": 22, "to": 24, "why": ["stage", "body", "lore", "injury", "healed"]}.
## Empty until two days have been closed.
var report_change: Dictionary = {}
## Why their flame rose or fell, oldest first. Only the latest are kept.
var history: Array[FlameNote] = []
## False while nobody knows the talent: the child's, until the stele.
var talent_known: bool = true


## Changes the loyalty, between 0 and the maximum. A loyal relative never
## falls below [constant LOYAL_FLOOR] (one already below it stays where it is).
func change_loyalty(amount: float) -> void:
	var lowest := 0.0
	if amount < 0.0 and has_trait(Trait.LOYAL):
		lowest = minf(loyalty, LOYAL_FLOOR)
	loyalty = clampf(loyalty + amount, lowest, MAX_LOYALTY)


func has_trait(wanted: Trait) -> bool:
	return traits.has(wanted)


## The trait nobody can have together with [param of].
static func opposite(of: Trait) -> Trait:
	return (of ^ 1) as Trait


func is_working() -> bool:
	return task != Task.CULTIVATE


## True for the relatives the player has to win over.
func is_elder() -> bool:
	return role == Role.GREAT_UNCLE or role == Role.UNCLE
