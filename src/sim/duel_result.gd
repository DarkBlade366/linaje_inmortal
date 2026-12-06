class_name DuelResult
extends RefCounted
## Outcome of a contest of power: facing the Shen at the dam, or the duel
## with their heir.

## NONE when it was fought.
var refusal: Chapter.Refusal = Chapter.Refusal.NONE
var kind: Chapter.Duel = Chapter.Duel.NONE
var chance: DuelChance
var won: bool = false
## Set when it was lost.
var injury: InjuryResult
## Stones that came back (a duel of revenge won).
var stones_back: float = 0.0
## Stones the debt grew by (a duel for the debt lost).
var debt_added: float = 0.0


func was_fought() -> bool:
	return refusal == Chapter.Refusal.NONE
