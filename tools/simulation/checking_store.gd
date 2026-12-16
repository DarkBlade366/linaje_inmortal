class_name CheckingStore
extends NullStore
## A save that goes nowhere but proves every save could be read back: each
## save is turned into JSON text, read again with the real codec and turned
## back into data, and both must be the same. It also keeps the last save,
## so a simulated game can be reloaded from it like a real one.

## The last save, as the JSON text a phone would write.
var last_text: String = ""
## What went wrong, one line each, kept short: no more than [constant MAX_PROBLEMS].
var problems: PackedStringArray = []
## Saves that were checked.
var checked: int = 0
## Check one save in this many (1 checks them all).
var check_every: int = 1
## Saves read back with some number off only in its last digits.
var rounded: int = 0

const MAX_PROBLEMS := 20


func save(state: GameState) -> bool:
	saves += 1
	var data := codec().encode(state)
	last_text = JSON.stringify(data, "", true, true)
	if saves % maxi(check_every, 1) == 0:
		_check(last_text)
	return true


## The last save read back, as the game would read it from a file.
func load() -> LoadResult:
	var result := LoadResult.new()
	if last_text.is_empty():
		return result
	var decoded := _decode(last_text)
	if decoded == null or not decoded.is_ok():
		result.status = LoadResult.Status.CORRUPT
		if decoded != null:
			result.problems = decoded.errors
		return result
	result.status = LoadResult.Status.OK
	result.state = decoded.state
	return result


func _check(text: String) -> void:
	checked += 1
	var decoded := _decode(text)
	if decoded == null:
		_problem("the save is not JSON")
		return
	if not decoded.is_ok():
		_problem("the save does not load: " + "; ".join(decoded.errors))
		return
	var again := JSON.stringify(codec().encode(decoded.state), "", true, true)
	if again == text:
		return
	# Godot's JSON may read a long number back one last digit off; that is
	# not a broken save. Anything more is.
	var where := _differs(JSON.parse_string(text), JSON.parse_string(again), "")
	if not where.is_empty():
		_problem("the save changes when read back at " + where + ": " + _first_difference(text, again))
	else:
		rounded += 1


func _decode(text: String) -> DecodeResult:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return codec().decode(parsed)


func _problem(line: String) -> void:
	if problems.size() < MAX_PROBLEMS:
		problems.append(line)


# Where two pieces of read-back data differ by more than rounding, or "".
static func _differs(a: Variant, b: Variant, path: String) -> String:
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		var x := float(a)
		var y := float(b)
		return "" if absf(x - y) <= 1e-9 * maxf(1.0, maxf(absf(x), absf(y))) else path
	if typeof(a) != typeof(b):
		return path
	if typeof(a) == TYPE_DICTIONARY:
		var left: Dictionary = a
		var right: Dictionary = b
		if left.size() != right.size():
			return path
		for key: Variant in left:
			if not right.has(key):
				return path + "." + str(key)
			var inner := _differs(left[key], right[key], path + "." + str(key))
			if not inner.is_empty():
				return inner
		return ""
	if typeof(a) == TYPE_ARRAY:
		var left: Array = a
		var right: Array = b
		if left.size() != right.size():
			return path
		for index in range(left.size()):
			var inner := _differs(left[index], right[index], path + "[%d]" % index)
			if not inner.is_empty():
				return inner
		return ""
	return "" if a == b else path


# A short view of where two texts part.
static func _first_difference(a: String, b: String) -> String:
	var at := 0
	while at < mini(a.length(), b.length()) and a[at] == b[at]:
		at += 1
	var from := maxi(at - 60, 0)
	return "...%s... | ...%s..." % [a.substr(from, 120), b.substr(from, 120)]
