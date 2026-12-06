class_name AuthorityRules
extends RefCounted
## Numbers of the player's authority and of what each elder demands, read
## from data/authority.json. Loading never crashes: problems go to
## [member errors].

var head_lamp: float
var hall_repaired: float
var legitimacy_max: float
var power_per_stage: float
var power_max: float
var per_building_level: float
var max_from_buildings: float
var achievements_max: float
var per_good_event: float
var max_from_events: float
## What each relative who broke through to the next realm adds to achievements.
var per_kin_breakthrough: float
## What the story adds to achievements: the stream back, and the Shen settled.
var stream_resolved: float
var shen_settled: float
var favor_per_elder: float
var favors_max: float
var broken_pact_dealing: float
var dealing_max: float
## What each elder demands, in the order of [enum FamilyMember.Elder]
## (nothing for someone who is not an elder).
var demands: Array[float] = [0.0, 0.0, 0.0, 0.0]
var trait_loyal: float
var trait_proud: float
var trait_ambitious: float
## An elder short by this much or less obeys halfway.
var half_within: float
## Share of the normal output of an elder who does not fully obey.
var unwilling_yield: float
var demonstration: float
var pact: float
var pact_broken: float
var shared_goal: float
var shared_goal_stage: int
var bond_step: float
var talks_per_step: int
var bond_max: float
## What an elder who does not obey demands more for each day kept waiting
## for a breakthrough, and the most that can add up.
var wait_per_day: float
var wait_max: float
## What an elder who did not obey demands more after breaking through.
var surpassed: float
var lowest_demand: float
var errors: PackedStringArray = []


static func load_from_file(path: String) -> AuthorityRules:
	var rules := AuthorityRules.new()
	if not FileAccess.file_exists(path):
		rules.errors.append("file not found: %s" % path)
		return rules
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		rules.errors.append("%s must hold an object" % path)
		return rules
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> AuthorityRules:
	var rules := AuthorityRules.new()
	var legitimacy := rules._section(data, "legitimacy")
	rules.head_lamp = rules._number(legitimacy, "head_lamp", "legitimacy")
	rules.hall_repaired = rules._number(legitimacy, "hall_repaired", "legitimacy")
	rules.legitimacy_max = rules._number(legitimacy, "max", "legitimacy")
	var power := rules._section(data, "power")
	rules.power_per_stage = rules._number(power, "per_stage", "power")
	rules.power_max = rules._number(power, "max", "power")
	var achievements := rules._section(data, "achievements")
	rules.per_building_level = rules._number(achievements, "per_building_level", "achievements")
	rules.max_from_buildings = rules._number(achievements, "max_from_buildings", "achievements")
	rules.achievements_max = rules._number(achievements, "max", "achievements")
	rules.per_good_event = rules._number(achievements, "per_good_event", "achievements")
	rules.max_from_events = rules._number(achievements, "max_from_events", "achievements")
	rules.per_kin_breakthrough = rules._number(achievements, "per_kin_breakthrough", "achievements")
	rules.stream_resolved = rules._number(achievements, "stream_resolved", "achievements")
	rules.shen_settled = rules._number(achievements, "shen_settled", "achievements")
	var favors := rules._section(data, "favors")
	rules.favor_per_elder = rules._number(favors, "per_elder", "favors")
	rules.favors_max = rules._number(favors, "max", "favors")
	var dealing := rules._section(data, "dealing")
	rules.broken_pact_dealing = rules._number(dealing, "broken_pact", "dealing")
	rules.dealing_max = rules._number(dealing, "max", "dealing")
	var elders := rules._section(data, "elders")
	for kind in range(1, FamilyMember.ELDER_KEYS.size()):
		rules.demands[kind] = rules._number(elders, FamilyMember.ELDER_KEYS[kind], "elders")
	var traits := rules._section(data, "traits")
	rules.trait_loyal = rules._number(traits, "loyal", "traits", true)
	rules.trait_proud = rules._number(traits, "proud", "traits", true)
	rules.trait_ambitious = rules._number(traits, "ambitious", "traits", true)
	var standing := rules._section(data, "standing")
	rules.half_within = rules._number(standing, "half_within", "standing")
	rules.unwilling_yield = rules._number(standing, "unwilling_yield", "standing")
	if rules.unwilling_yield > 1.0:
		rules.errors.append("authority.standing: 'unwilling_yield' must be a number above 0 and up to 1")
	var ways := rules._section(data, "ways")
	rules.demonstration = rules._number(ways, "demonstration", "ways")
	rules.pact = rules._number(ways, "pact", "ways")
	rules.pact_broken = rules._number(ways, "pact_broken", "ways")
	rules.shared_goal = rules._number(ways, "shared_goal", "ways")
	rules.shared_goal_stage = int(rules._number(ways, "shared_goal_stage", "ways"))
	rules.bond_step = rules._number(ways, "bond_step", "ways")
	rules.talks_per_step = int(rules._number(ways, "talks_per_step", "ways"))
	rules.bond_max = rules._number(ways, "bond_max", "ways")
	rules.wait_per_day = rules._number(ways, "wait_per_day", "ways")
	rules.wait_max = rules._number(ways, "wait_max", "ways")
	rules.surpassed = rules._number(ways, "surpassed", "ways")
	rules.lowest_demand = rules._number({"lowest_demand": data.get("lowest_demand")}, "lowest_demand", "")
	return rules


func is_valid() -> bool:
	return errors.is_empty()


func _section(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
		errors.append("authority: '%s' must be an object" % key)
		return {}
	return value


# A section that is missing was already reported: its keys are not, again.
func _number(data: Dictionary, key: String, where: String, any_sign: bool = false) -> float:
	if data.is_empty():
		return 0.0
	var value: Variant = data.get(key)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	var place := "authority.%s" % where if not where.is_empty() else "authority"
	if not is_number or (not any_sign and float(value) <= 0.0):
		errors.append("%s: '%s' must be a number%s" % [place, key, "" if any_sign else " above 0"])
		return 0.0
	return float(value)
