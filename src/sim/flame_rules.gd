class_name FlameRules
extends RefCounted
## Numbers of how the relatives' flame rises and falls, read from
## data/flame.json. Loading never crashes: problems go to [member errors].

## The flame never goes below this.
var lowest: float
## The most a flame can rise, and fall, in one day.
var daily_cap_up: float
var daily_cap_down: float
## How many changes each relative remembers.
var history_size: int
var constancy_gain: float
## Time cultivating without another task that earns the constancy gain.
var constancy_seconds: float
var stage_up: float
## What the young gain when the player rises a stage.
var leader_stage_up_youths: float
var breakthrough_seen: float
var recognition_gain: float
var recognition_loyalty: float
var abandonment_loss: float
## Day in a row with another task from which the flame starts to fade.
var abandonment_from_day: int
var injury: float
## What each day of waiting for the materials of a breakthrough costs.
var waiting: float
var breakthrough_failed: float
## A breakthrough achieved after at least one failed attempt.
var rise_after_failure: float
var generous_gift: float
var envy: float
var prudent_danger: float
var errors: PackedStringArray = []


static func load_from_file(path: String) -> FlameRules:
	var rules := FlameRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> FlameRules:
	var rules := FlameRules.new()
	rules.lowest = rules._positive(data, "lowest", "flame")
	rules.daily_cap_up = rules._positive(data, "daily_cap_up", "flame")
	rules.daily_cap_down = rules._positive(data, "daily_cap_down", "flame")
	rules.history_size = rules._whole(data, "history_size", "flame")
	rules.stage_up = rules._positive(data, "stage_up", "flame")
	rules.leader_stage_up_youths = rules._positive(data, "leader_stage_up_youths", "flame")
	rules.breakthrough_seen = rules._positive(data, "breakthrough_seen", "flame")
	rules.injury = rules._positive(data, "injury", "flame")
	rules.waiting = rules._positive(data, "waiting", "flame")
	rules.breakthrough_failed = rules._positive(data, "breakthrough_failed", "flame")
	rules.rise_after_failure = rules._positive(data, "rise_after_failure", "flame")
	var constancy := rules._section(data, "constancy")
	rules.constancy_gain = rules._positive(constancy, "gain", "flame.constancy")
	rules.constancy_seconds = rules._positive(constancy, "hours", "flame.constancy") * 3600.0
	var recognition := rules._section(data, "recognition")
	rules.recognition_gain = rules._positive(recognition, "gain", "flame.recognition")
	rules.recognition_loyalty = rules._positive(recognition, "loyalty", "flame.recognition")
	var abandonment := rules._section(data, "abandonment")
	rules.abandonment_loss = rules._positive(abandonment, "loss", "flame.abandonment")
	rules.abandonment_from_day = rules._whole(abandonment, "from_day", "flame.abandonment")
	var traits := rules._section(data, "traits")
	rules.generous_gift = rules._positive(traits, "generous_gift", "flame.traits")
	rules.envy = rules._positive(traits, "envy", "flame.traits")
	rules.prudent_danger = rules._positive(traits, "prudent_danger", "flame.traits")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("flame: '%s' must be an object" % key)
		return {}
	return value


# A section that is missing was already reported: its keys are not, again.
func _positive(data: Dictionary, key: String, where: String) -> float:
	if data.is_empty():
		return 0.0
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) <= 0.0:
		errors.append("%s: '%s' must be a number above 0" % [where, key])
		return 0.0
	return float(value)


func _whole(data: Dictionary, key: String, where: String) -> int:
	var value := _positive(data, key, where)
	if value != floorf(value):
		errors.append("%s: '%s' must be a whole number above zero" % [where, key])
		return 0
	return int(value)
