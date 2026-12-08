class_name AdvanceResult
extends RefCounted
## What happened to a character while time passed.

## Qi actually gathered. Excludes qi that had nowhere to go.
var qi_gained: float = 0.0
var stages_gained: int = 0
## True when an injury healed during this stretch of time.
var injury_ended: bool = false
## Part of [member qi_gained] that came from touches overflowing a full bar.
var overflow_qi: float = 0.0
