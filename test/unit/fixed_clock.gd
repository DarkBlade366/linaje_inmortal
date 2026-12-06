class_name FixedClock
extends Clock
## Clock for tests: stands still until the test moves it.

var time: float


func _init(start: float = 1796515200.0) -> void:
	time = start


func now() -> float:
	return time


func pass_seconds(seconds: float) -> void:
	time += seconds
