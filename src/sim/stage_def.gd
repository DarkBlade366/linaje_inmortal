class_name StageDef
extends RefCounted
## One of the nine stages of a realm, as written in the content table.

var number: int
var name: String
var tempers: String
var unlocks: String
## Computed from the realm formula and rounded to a closed number.
var qi_cost: int
