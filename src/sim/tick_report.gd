class_name TickReport
extends RefCounted
## What one frame of play did.

var advance := AdvanceResult.new()
var family := FamilyAdvance.new()
var saved: bool = false
## Events of the valley (and of the chapter) that appeared in this frame.
var events_appeared: int = 0
