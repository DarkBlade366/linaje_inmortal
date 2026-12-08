class_name FamilyAdvance
extends RefCounted
## What happened to the relatives while time passed.

## Member id -> stages that relative rose. Only those who rose appear.
var stages_by_member: Dictionary[int, int] = {}
var injuries_ended: int = 0
var stones: float = 0.0
var herbs: float = 0.0
var roots: int = 0
## How many of the finds were whole nests of roots.
var nests: int = 0
## Ids of the relatives injured at work, once per injury.
var injured: Array[int] = []
var loyalty_gained: float = 0.0
## How many times a relative's flame rose, and fell.
var flames_rose: int = 0
var flames_fell: int = 0


func total_stages() -> int:
	var total := 0
	for id: int in stages_by_member:
		total += stages_by_member[id]
	return total


func anything_happened() -> bool:
	return not stages_by_member.is_empty() or injuries_ended > 0 or roots > 0 or not injured.is_empty() or loyalty_gained > 0.0 or flames_rose > 0 or flames_fell > 0
