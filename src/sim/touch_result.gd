class_name TouchResult
extends RefCounted
## What one touch (or one missed point) did in guided cultivation.

enum Judgment { IGNORED, PERFECT, GOOD, MISS, UNTOUCHED }

## IGNORED when guided cultivation is not available right now. UNTOUCHED
## when the pulse went by a point with no touch: it costs no impulse, but the
## point is not a hit for the lap.
var judgment: Judgment = Judgment.IGNORED
## This touch closed a lap of the circuit.
var lap_finished: bool = false
var lap_was_good: bool = false
var flame_gained: float = 0.0
