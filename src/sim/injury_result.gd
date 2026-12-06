class_name InjuryResult
extends RefCounted
## What an injury did to a character.

## Injuries in a row after this one. 0 when the streak was just used up.
var streak: int = 0
var dropped_stage: bool = false
