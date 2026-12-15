class_name EventRules
extends RefCounted
## The events of the valley: their texts, their options and their numbers,
## read from data/events.json. Loading never crashes: problems go to
## [member errors].

## Every event the game knows how to play. The file must have them all.
const KINDS: Array[String] = [
	"overtraining", "herb_dispute", "beast", "merchant", "child_seven", "shen_offer",
	"vein_crack", "herb_thief", "youth_duel", "blight", "wanderer", "sick_child",
	"hidden_cave", "old_herb", "awakening", "master", "collapse",
]
## Rare finds: each happens once a game at most, from its stage on, and they
## come more often the further the player is.
const RARE_KINDS: Array[String] = ["hidden_cave", "old_herb", "awakening", "master", "collapse"]

var seconds_between_lowest: float
var seconds_between_highest: float
var max_waiting: int
var no_repeat_last: int
## What the family owes the Shen when the game begins.
var debt: float
## Chance that an event is a rare find, when one can come: at the first stage
## of a realm and at the last one, growing in between.
var rare_chance_first_stage: float
var rare_chance_last_stage: float
var errors: PackedStringArray = []

var _events: Dictionary = {}


static func load_from_file(path: String) -> EventRules:
	var rules := EventRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> EventRules:
	var rules := EventRules.new()
	var between: Variant = data.get("hours_between")
	if typeof(between) != TYPE_ARRAY or (between as Array).size() != 2 or not rules._is_positive(between[0]) or not rules._is_positive(between[1]) or float(between[0]) > float(between[1]):
		rules.errors.append("events: 'hours_between' must be two numbers above 0, the lowest first")
	else:
		rules.seconds_between_lowest = float(between[0]) * 3600.0
		rules.seconds_between_highest = float(between[1]) * 3600.0
	rules.max_waiting = int(rules._positive(data, "max_waiting", "events"))
	rules.no_repeat_last = int(rules._positive(data, "no_repeat_last", "events"))
	rules.debt = rules._positive(data, "debt", "events")
	var rare: Variant = data.get("rare_chance")
	var rare_ok := typeof(rare) == TYPE_ARRAY and (rare as Array).size() == 2 and rules._is_positive(rare[0]) and rules._is_positive(rare[1])
	if not rare_ok or float(rare[0]) > float(rare[1]) or float(rare[1]) > 1.0:
		rules.errors.append("events: 'rare_chance' must be two chances above 0 and up to 1, the lowest first")
	else:
		rules.rare_chance_first_stage = float(rare[0])
		rules.rare_chance_last_stage = float(rare[1])
	var events: Variant = data.get("events")
	if typeof(events) != TYPE_DICTIONARY:
		rules.errors.append("events: 'events' must be an object")
		return rules
	for kind in KINDS:
		rules._read_event(kind, events.get(kind))
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func title(kind: String) -> String:
	return _events[kind]["title"]


func text(kind: String) -> String:
	return _events[kind]["text"]


func number(kind: String, key: String) -> float:
	return float(_events[kind]["numbers"][key])


func label(kind: String, option: String) -> String:
	return _events[kind]["options"][option]["label"]


## What is at stake: its {key} are the event's own numbers, so the words
## never tell another amount than the one the answer takes or gives.
func stake(kind: String, option: String) -> String:
	var words: String = _events[kind]["options"][option]["stake"]
	var numbers: Dictionary = _events[kind].get("numbers", {})
	for key: String in numbers:
		var value := float(numbers[key])
		words = words.replace("{%s}" % key, Format.whole(value) if is_equal_approx(value, roundf(value)) else Format.decimal(value))
	return words


func result(kind: String, option: String, outcome: String) -> String:
	return _events[kind]["options"][option]["results"][outcome]


func option_keys(kind: String) -> Array:
	return (_events[kind]["options"] as Dictionary).keys()


func _read_event(kind: String, raw: Variant) -> void:
	var where := "events.%s" % kind
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s must be an object" % where)
		return
	for key: String in ["title", "text"]:
		if typeof(raw.get(key)) != TYPE_STRING or (raw.get(key) as String).is_empty():
			errors.append("%s: '%s' must be a text" % [where, key])
	var numbers: Variant = raw.get("numbers")
	if typeof(numbers) != TYPE_DICTIONARY:
		errors.append("%s: 'numbers' must be an object" % where)
	else:
		for key: String in numbers:
			if not _is_positive(numbers[key]):
				errors.append("%s.numbers: '%s' must be a number above 0" % [where, key])
	var options: Variant = raw.get("options")
	if typeof(options) != TYPE_DICTIONARY or (options as Dictionary).is_empty():
		errors.append("%s: 'options' must be an object" % where)
	else:
		for key: String in options:
			var option: Variant = options[key]
			var is_option := typeof(option) == TYPE_DICTIONARY
			if not is_option or typeof(option.get("label")) != TYPE_STRING or typeof(option.get("stake")) != TYPE_STRING or typeof(option.get("results")) != TYPE_DICTIONARY or (option.get("results") as Dictionary).is_empty():
				errors.append("%s.options.%s must have a 'label', a 'stake' and its 'results'" % [where, key])
	_events[kind] = raw


func _is_positive(value: Variant) -> bool:
	return (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and float(value) > 0.0


func _positive(data: Dictionary, key: String, where: String) -> float:
	if not _is_positive(data.get(key)):
		errors.append("%s: '%s' must be a number above 0" % [where, key])
		return 0.0
	return float(data.get(key))
