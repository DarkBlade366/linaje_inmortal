class_name ReturnSummary
extends RefCounted
## What happened while the game was closed.

## Real time since the last save.
var seconds_away: float = 0.0
## Part of that time that counted for qi.
var seconds_counted: float = 0.0
## Part that went over the cap and was lost.
var seconds_lost: float = 0.0
var qi_gained: float = 0.0
var stages_gained: int = 0
var injury_ended: bool = false
## What the relatives did in that time.
var family := FamilyAdvance.new()
## The device clock is earlier than the last save: nothing was counted.
var clock_went_back: bool = false
## False for absences too short to be worth telling the player about.
var worth_showing: bool = false
## Events of the valley that appeared while away.
var events_appeared: int = 0
