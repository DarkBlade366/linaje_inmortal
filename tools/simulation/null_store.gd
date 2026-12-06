class_name NullStore
extends SaveStore
## A save that goes nowhere: simulated games write no files.

var saves: int = 0


func save(_state: GameState) -> bool:
	saves += 1
	return true


func erase() -> void:
	pass


func load() -> LoadResult:
	return LoadResult.new()
