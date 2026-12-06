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


## A realm without stages exists in the story but has no playable content yet.
func has_content() -> bool:
	return not stages.is_empty()


## Returns the stage with that number (1..9), or null.
func stage(number: int) -> StageDef:
	if number < 1 or number > stages.size():
		return null
	return stages[number - 1]


func total_qi_cost() -> int:
	var total := 0
	for stage_def in stages:
		total += stage_def.qi_cost
	return total
