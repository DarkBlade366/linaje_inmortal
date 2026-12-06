class_name InjuryResult
extends RefCounted
## What an injury did to a character.

## Injuries in a row after this one. 0 when the streak was just used up.
var streak: int = 0
var dropped_stage: bool = false
## True when the character was in the first stage of the realm and, instead
## of dropping, lost the qi gathered in it.
var lost_stage_qi: bool = false
