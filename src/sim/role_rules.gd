class_name RoleRules
extends RefCounted
## How the relatives of one role are made.

var role: FamilyMember.Role
var age_lowest: int
var age_highest: int
var realm_order: int
## One relative per entry, each starting at that stage.
var stages: Array[int] = []
## Flame of this role, or both 0 to use the general rule.
var flame_lowest: float = 0.0
var flame_highest: float = 0.0
var loyalty_lowest: float
var loyalty_highest: float
var cultivates: bool = true
## What relatives of this role do when the game begins.
var task: FamilyMember.Task = FamilyMember.Task.CULTIVATE


func has_own_flame() -> bool:
	return flame_highest > 0.0
