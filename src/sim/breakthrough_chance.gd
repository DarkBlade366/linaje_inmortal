class_name BreakthroughChance
extends RefCounted
## Chance of success of a breakthrough, with the share of each factor so the
## screen can show where it comes from. All values go from 0 to 1.

var base: float = 0.0
var flame_bonus: float = 0.0
var foundation_bonus: float = 0.0
var talent_bonus: float = 0.0
var preparation_bonus: float = 0.0
## Sum of the above, limited to the maximum the rules allow.
var total: float = 0.0
