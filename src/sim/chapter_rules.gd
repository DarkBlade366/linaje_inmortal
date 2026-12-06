class_name ChapterRules
extends RefCounted
## Numbers of the story of the first chapter: when each moment comes, the
## stream the Shen divert, the debt and the duel. Read from
## data/chapter.json. Loading never crashes: problems go to [member errors].

## Where the matter of the stream stands.
enum Stream { NONE, DIVERTED, DIGGING, RESOLVED }

const STREAM_KEYS: Array[String] = ["none", "diverted", "digging", "resolved"]
## The moments that come when the player reaches a stage, in order.
const STAGED_MOMENTS: Array[String] = ["uncles_challenge", "stream", "tale", "shen_demand"]
const MOMENT_STREAM := "stream"
const MOMENT_DEMAND := "shen_demand"
## Comes when the matter of the Shen is settled and the player has broken through.
const MOMENT_END := "chapter_end"
const MOMENTS: Array[String] = ["uncles_challenge", "stream", "tale", "shen_demand", "chapter_end"]

## Progress of the player (see [Unlocks]) at which each staged moment comes.
var moment_stages: Dictionary[String, int] = {}
var stream_pay_stones: float
## Power of the men the Shen keep at the dam.
var stream_shen_marks: float
## Share of power each relative on guard adds when facing them: 0.1 is +10 %.
var stream_guard_power: float
var stream_dig_seconds: float
## Share of their normal output the fields give without the stream.
var stream_fields_share: float
var stream_dealing_gain: float
var debt_installment: float
var heir_marks: float
## Chance of winning a duel gained for each 1 % of power above the rival.
var chance_per_percent: float
var duel_bath_power: float
var duel_sponsor_power: float
## Stones the debt grows by when the duel for it is lost.
var duel_loss_debt: float
var errors: PackedStringArray = []


static func load_from_file(path: String) -> ChapterRules:
	var rules := ChapterRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> ChapterRules:
	var rules := ChapterRules.new()
	var moments := rules._section(data, "moments")
	var previous := 0
	for id in STAGED_MOMENTS:
		var stage := int(rules._positive(moments, id, "chapter.moments"))
		if not moments.is_empty() and stage < previous:
			rules.errors.append("chapter.moments: '%s' cannot come before the moment above it" % id)
		previous = stage
		rules.moment_stages[id] = stage
	var stream := rules._section(data, "stream")
	rules.stream_pay_stones = rules._positive(stream, "pay_stones", "chapter.stream")
	rules.stream_shen_marks = rules._positive(stream, "shen_marks", "chapter.stream")
	rules.stream_guard_power = rules._positive(stream, "guard_power", "chapter.stream")
	rules.stream_dig_seconds = rules._positive(stream, "dig_hours", "chapter.stream") * 3600.0
	rules.stream_fields_share = rules._positive(stream, "fields_share", "chapter.stream")
	if rules.stream_fields_share > 1.0:
		rules.errors.append("chapter.stream: 'fields_share' must be a number above 0 and up to 1")
	rules.stream_dealing_gain = rules._positive(stream, "dealing_gain", "chapter.stream")
	var debt := rules._section(data, "debt")
	rules.debt_installment = rules._positive(debt, "installment", "chapter.debt")
	var duel := rules._section(data, "duel")
	rules.heir_marks = rules._positive(duel, "heir_marks", "chapter.duel")
	rules.chance_per_percent = rules._positive(duel, "chance_per_percent", "chapter.duel")
	rules.duel_bath_power = rules._positive(duel, "bath_power", "chapter.duel")
	rules.duel_sponsor_power = rules._positive(duel, "sponsor_power", "chapter.duel")
	rules.duel_loss_debt = rules._positive(duel, "loss_debt", "chapter.duel")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


## Chance of beating a rival of [param theirs] marks with [param mine]:
## even at the same power, and all or nothing from a fifth apart.
func chance_against(mine: float, theirs: float) -> float:
	if theirs <= 0.0:
		return 1.0
	var percent_ahead := (mine - theirs) / theirs * 100.0
	return clampf(0.5 + chance_per_percent * percent_ahead, 0.0, 1.0)


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("chapter: '%s' must be an object" % key)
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
