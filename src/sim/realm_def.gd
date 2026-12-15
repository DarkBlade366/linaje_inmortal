class_name RealmDef
extends RefCounted
## One realm of a plane, as written in the content table.

const STAGES_PER_REALM := 9

var order: int
var id: String
var name: String
var meaning: String
## Qi cost of stage 1. Later stages grow from it (see [member qi_cost_growth]).
var base_qi_cost: int
## How many times more each stage costs than the previous one, before rounding.
var qi_cost_growth: float
var stages: Array[StageDef] = []
## True when what its stages open is only planned: written in the design but
## not in the game yet. The stages can be cultivated all the same.
var unlocks_planned: bool = false
## The names of the nine stages of a realm the story knows but that has no
## content yet (its stages, once written, name themselves).
var stage_names: PackedStringArray = []
## What every attempt to break through out of this realm costs: each realm
## asks for more than the one before. The stones are always spent; of the
## roots, all on a success and only some on a failure. All zero when the
## table says nothing.
var breakthrough_stones: float = 0.0
var breakthrough_roots: int = 0
var roots_lost_on_failure: int = 0


## A realm without stages exists in the story but has no playable content yet.
func has_content() -> bool:
	return not stages.is_empty()


## Returns the stage with that number (1..9), or null.
func stage(number: int) -> StageDef:
	if number < 1 or number > stages.size():
		return null
	return stages[number - 1]


## The name of a stage, from its content or from the names known in advance.
## Empty when neither says.
func stage_name(number: int) -> String:
	var known := stage(number)
	if known != null:
		return known.name
	if number >= 1 and number <= stage_names.size():
		return stage_names[number - 1]
	return ""


func total_qi_cost() -> int:
	var total := 0
	for stage_def in stages:
		total += stage_def.qi_cost
	return total
