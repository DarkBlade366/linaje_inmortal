class_name AuthorityReport
extends RefCounted
## The player's authority before the family, part by part. 0 to 100.

var legitimacy: float = 0.0
var power: float = 0.0
var achievements: float = 0.0
var favors: float = 0.0
var dealing: float = 0.0


func total() -> float:
	return legitimacy + power + achievements + favors + dealing
