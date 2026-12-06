class_name TouchResult
extends RefCounted
## What one touch (or one missed point) did in guided cultivation.

enum Judgment { IGNORED, PERFECT, GOOD, MISS }

## IGNORED when guided cultivation is not available right now.
var judgment: Judgment = Judgment.IGNORED
## This touch closed a lap of the circuit.
var lap_finished: bool = false
var lap_was_good: bool = false
var flame_gained: float = 0.0
