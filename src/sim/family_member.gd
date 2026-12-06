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

## Keys used in data files and saves, in the order of each enum.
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
## False while nobody knows the talent: the child's, until the stele.
var talent_known: bool = true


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
