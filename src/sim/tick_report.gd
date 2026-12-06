class_name TickReport
extends RefCounted
## What one frame of play did.

var advance := AdvanceResult.new()
var family := FamilyAdvance.new()
var saved: bool = false
