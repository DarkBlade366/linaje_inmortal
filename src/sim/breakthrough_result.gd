class_name BreakthroughResult
extends RefCounted
## Outcome of asking for a breakthrough.

## Why an attempt cannot be made.
enum Refusal {
	NONE,
	NOT_AT_REALM_PEAK,
	INJURED,
	NO_NEXT_REALM,
	CLOSED,
	NOBODY,
	NOT_ENOUGH_STONES,
	NOT_ENOUGH_ROOTS,
}

## NONE when the attempt was made.
var refusal: Refusal = Refusal.NONE
var chance: BreakthroughChance
var success: bool = false
## Two or more support pills were used.
var forced: bool = false
## The talent rose one grade (only on a success that was not forced).
var root_forged: bool = false
## Set when the attempt failed.
var injury: InjuryResult
## What the attempt took from the storehouse.
var stones_spent: float = 0.0
var roots_spent: int = 0
var pills_spent: int = 0


func was_attempted() -> bool:
	return refusal == Refusal.NONE
