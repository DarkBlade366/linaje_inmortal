class_name SaveCodec
extends RefCounted
## Turns a game into plain data for a save file and back.
##
## Every save carries a version. When the format changes, bump
## [member current_version] and register a step in [member migrations] that
## turns the previous version into the new one; old saves then upgrade
## themselves step by step when they are read.

## Version 2 (step 7): the foundation is saved as the two amounts of qi it
## comes from, and guided cultivation has its own section.
## Version 3 (phase 2): the family surname is saved apart from the given name,
## and the save knows whether the game has begun.
## Version 4 (phase 3): the relatives are saved, and every character saves the
## pace of its current stage.
## Version 5 (phase 3): the save remembers how far the player has come, so
## what opened stays open after dropping a stage.
## Version 6 (phase 4): what the family owns, and the task of each relative.
## Version 11 (phase 9): the wait and the breakthroughs of the relatives,
## and the day the progress report is counting.
## Version 12 (phase 10): the moments of the story, the stream, and how the
## matter of the Shen was settled.
## Version 13 (review of realm 1): the failed breakthroughs of each relative
## and the bath they are taking.
## Version 14 (variety): the tide of qi in the valley.
## Version 18: the lessons of the guide spark heard and waiting.
## Version 19 (power): each character's tempered body by realm, the hours
## that taught each lore, and each relative's power at the last report.
const VERSION := 19
## How far above the whole a solid part may be read back (rounding, not a
## broken save).
const SOLID_SLACK := 1e-9

# No pace is ever rolled outside these; a save beyond them is damaged.
const PACE_LOWEST := 0.1
const PACE_HIGHEST := 10.0
# No tide is ever rolled outside these.
const TIDE_LOWEST := 0.01
const TIDE_HIGHEST := 10.0

var current_version: int = VERSION
## Share of a realm's qi that, gathered with a strong impulse, makes the
## player's foundation whole (rules.json). Old saves that kept the foundation
## as a number are turned into qi with it, so that number is kept.
var full_foundation_share: float = 1.0
## Version number -> Callable(Dictionary) -> Dictionary that upgrades a save of
## that version to the next one.
var migrations: Dictionary[int, Callable] = {
	1: _upgrade_1_to_2,
	2: _upgrade_2_to_3,
	3: _upgrade_3_to_4,
	4: _upgrade_4_to_5,
	5: _upgrade_5_to_6,
	6: _upgrade_6_to_7,
	7: _upgrade_7_to_8,
	8: _upgrade_8_to_9,
	9: _upgrade_9_to_10,
	10: _upgrade_10_to_11,
	11: _upgrade_11_to_12,
	12: _upgrade_12_to_13,
	13: _upgrade_13_to_14,
	14: _upgrade_14_to_15,
	15: _upgrade_15_to_16,
	16: _upgrade_16_to_17,
	17: _upgrade_17_to_18,
	18: _upgrade_18_to_19,
}


func encode(state: GameState) -> Dictionary:
	var family: Array[Dictionary] = []
	for member in state.family:
		family.append(_encode_member(member))
	var events: Array[Dictionary] = []
	for event in state.events:
		events.append({"kind": event.kind, "subjects": event.subjects, "marks": event.marks})
	var notices: Array[Dictionary] = []
	for notice in state.notices:
		notices.append({
			"id": notice.id, "kind": notice.kind, "member": notice.member, "count": notice.count,
			"number": notice.number, "key": notice.key, "pending": notice.pending,
			"read": notice.read, "popped": notice.popped, "at": notice.at,
		})
	return {
		"version": current_version,
		"notices": notices,
		"next_notice_id": state.next_notice_id,
		"saved_at": state.saved_at,
		"family_name": state.family_name,
		"begun": state.begun,
		"progress_peak": state.progress_peak,
		"stones": state.stones,
		"herbs": state.herbs,
		"roots": state.roots,
		"vein_level": state.vein_level,
		"fields_level": state.fields_level,
		"meditation_level": state.meditation_level,
		"hall_repaired": state.hall_repaired,
		"hall_care_seconds": state.hall_care_seconds,
		"dealing": state.dealing,
		"debt": state.debt,
		"support_pills": state.support_pills,
		"bath_seconds_left": state.bath_seconds_left,
		"bath_bonus": state.bath_bonus,
		"tide_multiplier": state.tide_multiplier,
		"tide_day": state.tide_day,
		"events": events,
		"event_seconds_left": state.event_seconds_left,
		"recent_events": state.recent_events,
		"done_events": state.done_events,
		"child_wait_seconds": state.child_wait_seconds,
		"measured_child": state.measured_child,
		"good_events": state.good_events,
		"kin_breakthroughs": state.kin_breakthroughs,
		"story_seen": state.story_seen,
		"lessons_seen": state.lessons_seen,
		"lessons_waiting": state.lessons_waiting,
		"guide_peak": state.guide_peak,
		"guide_begun": state.guide_begun,
		"story_unread": state.story_unread,
		"stream": ChapterRules.STREAM_KEYS[state.stream],
		"stream_seconds_left": state.stream_seconds_left,
		"shen_settled": state.shen_settled,
		"debt_paid": state.debt_paid,
		"duel_won": state.duel_won,
		"revenge_won": state.revenge_won,
		"recognized_day": state.recognized_day,
		"recognized_member": state.recognized_member,
		"character": _encode_character(state.character),
		"circulation": {
			"impulse": state.circulation.impulse,
			"held": state.circulation.held,
			"day": state.circulation.day,
			"active_seconds_today": state.circulation.active_seconds_today,
			"good_laps_today": state.circulation.good_laps_today,
			"flame_gained_today": state.circulation.flame_gained_today,
		},
		"family": family,
	}


func _encode_character(character: Character) -> Dictionary:
	return {
		"name": character.name,
		"realm_order": character.realm_order,
		"stage": character.stage,
		"qi": character.qi,
		"talent": Character.TALENT_KEYS[character.talent],
		"flame": character.flame,
		"pace": character.pace,
		"realm_qi_total": character.realm_qi_total,
		"realm_qi_solid": character.realm_qi_solid,
		"injury_seconds_left": character.injury_seconds_left,
		"injury_streak": character.injury_streak,
		"weak_foundation": character.weak_foundation,
		"look": character.look,
		"temper": character.temper,
		"lore_hours": character.lore_hours,
	}


func _encode_member(member: FamilyMember) -> Dictionary:
	var traits: Array[String] = []
	for one in member.traits:
		traits.append(FamilyMember.TRAIT_KEYS[one])
	var history: Array[Dictionary] = []
	for note in member.history:
		history.append({"cause": Flames.CAUSE_KEYS[note.cause], "rose": note.rose})
	return {
		"id": member.id,
		"role": FamilyMember.ROLE_KEYS[member.role],
		"sex": FamilyMember.SEX_KEYS[member.sex],
		"age": member.age,
		"comprehension": member.comprehension,
		"fortune": member.fortune,
		"loyalty": member.loyalty,
		"traits": traits,
		"element": FamilyMember.ELEMENT_KEYS[member.element],
		"cultivates": member.cultivates,
		"talent_known": member.talent_known,
		"task": FamilyMember.TASK_KEYS[member.task],
		"task_seconds": member.task_seconds,
		"elder": FamilyMember.ELDER_KEYS[member.elder],
		"demonstrated": member.demonstrated,
		"pact": FamilyMember.PACT_KEYS[member.pact],
		"favor_owed": member.favor_owed,
		"talks": member.talks,
		"talked_day": member.talked_day,
		"cultivating_seconds": member.cultivating_seconds,
		"working_seconds": member.working_seconds,
		"working_days": member.working_days,
		"flame_day": member.flame_day,
		"flame_up_today": member.flame_up_today,
		"flame_down_today": member.flame_down_today,
		"waiting_seconds": member.waiting_seconds,
		"waiting_days": member.waiting_days,
		"wait_demand": member.wait_demand,
		"surpassed": member.surpassed,
		"failed_breakthroughs": member.failed_breakthroughs,
		"bath_seconds_left": member.bath_seconds_left,
		"report_seconds": member.report_seconds,
		"report_qi": member.report_qi,
		"report_expected": member.report_expected,
		"report_share": member.report_share,
		"report_mark": member.report_mark,
		"report_change": member.report_change,
		"history": history,
		"character": _encode_character(member.character),
	}


func decode(data: Dictionary) -> DecodeResult:
	var result := DecodeResult.new()
	var version := _whole(data.get("version"))
	if version < 1:
		result.errors.append("'version' must be a whole number above zero")
		return result
	if version > current_version:
		result.from_newer_version = true
		result.errors.append("the save is from version %d and this game reads up to version %d" % [version, current_version])
		return result
	var upgraded := data
	while version < current_version:
		if not migrations.has(version):
			result.errors.append("there is no way to upgrade a save from version %d" % version)
			return result
		upgraded = migrations[version].call(upgraded)
		version += 1
	var state := GameState.new()
	state.saved_at = _number(upgraded.get("saved_at"), "saved_at", 0.0, INF, result.errors)
	if typeof(upgraded.get("family_name")) != TYPE_STRING:
		result.errors.append("'family_name' must be a text")
	else:
		state.family_name = upgraded.get("family_name")
	if typeof(upgraded.get("begun")) != TYPE_BOOL:
		result.errors.append("'begun' must be true or false")
	else:
		state.begun = upgraded.get("begun")
	state.progress_peak = _whole_in(upgraded.get("progress_peak"), "progress_peak", 1, 1_000_000, result.errors)
	state.stones = _number(upgraded.get("stones"), "stones", 0.0, INF, result.errors)
	state.herbs = _number(upgraded.get("herbs"), "herbs", 0.0, INF, result.errors)
	state.roots = _whole_in(upgraded.get("roots"), "roots", 0, 1_000_000, result.errors)
	state.vein_level = _whole_in(upgraded.get("vein_level"), "vein_level", 1, 1_000, result.errors)
	state.fields_level = _whole_in(upgraded.get("fields_level"), "fields_level", 1, 1_000, result.errors)
	state.meditation_level = _whole_in(upgraded.get("meditation_level"), "meditation_level", 0, 1_000, result.errors)
	if typeof(upgraded.get("hall_repaired")) != TYPE_BOOL:
		result.errors.append("'hall_repaired' must be true or false")
	else:
		state.hall_repaired = upgraded.get("hall_repaired")
	state.hall_care_seconds = _number(upgraded.get("hall_care_seconds"), "hall_care_seconds", 0.0, INF, result.errors)
	state.dealing = _number(upgraded.get("dealing"), "dealing", 0.0, INF, result.errors)
	state.debt = _number(upgraded.get("debt"), "debt", 0.0, INF, result.errors)
	state.support_pills = _whole_in(upgraded.get("support_pills"), "support_pills", 0, 1_000_000, result.errors)
	state.bath_seconds_left = _number(upgraded.get("bath_seconds_left"), "bath_seconds_left", 0.0, INF, result.errors)
	state.bath_bonus = _number(upgraded.get("bath_bonus"), "bath_bonus", 0.0, INF, result.errors)
	state.tide_multiplier = _number(upgraded.get("tide_multiplier"), "tide_multiplier", TIDE_LOWEST, TIDE_HIGHEST, result.errors)
	if typeof(upgraded.get("tide_day")) != TYPE_STRING:
		result.errors.append("'tide_day' must be a text")
	else:
		state.tide_day = upgraded.get("tide_day")
	state.event_seconds_left = _number(upgraded.get("event_seconds_left"), "event_seconds_left", -1.0, INF, result.errors)
	state.child_wait_seconds = _number(upgraded.get("child_wait_seconds"), "child_wait_seconds", 0.0, INF, result.errors)
	state.measured_child = _whole_in(upgraded.get("measured_child"), "measured_child", 0, 1_000_000, result.errors)
	state.good_events = _whole_in(upgraded.get("good_events"), "good_events", 0, 1_000_000, result.errors)
	state.kin_breakthroughs = _whole_in(upgraded.get("kin_breakthroughs"), "kin_breakthroughs", 0, 1_000_000, result.errors)
	state.story_seen = _moments(upgraded.get("story_seen"), "story_seen", result.errors)
	state.lessons_seen = _lesson_ids(upgraded.get("lessons_seen"), "lessons_seen", result.errors)
	state.lessons_waiting = _lesson_ids(upgraded.get("lessons_waiting"), "lessons_waiting", result.errors)
	state.guide_peak = _whole_in(upgraded.get("guide_peak"), "guide_peak", 1, 1_000_000, result.errors)
	state.guide_begun = _flag(upgraded.get("guide_begun"), "'guide_begun'", result.errors)
	state.story_unread = _moments(upgraded.get("story_unread"), "story_unread", result.errors)
	for id in state.story_unread:
		if not state.story_seen.has(id):
			result.errors.append("'story_unread' cannot hold a moment that 'story_seen' does not")
			break
	state.stream = _key_index(upgraded.get("stream"), ChapterRules.STREAM_KEYS, "'stream'", result.errors) as ChapterRules.Stream
	state.stream_seconds_left = _number(upgraded.get("stream_seconds_left"), "stream_seconds_left", 0.0, INF, result.errors)
	state.shen_settled = _flag(upgraded.get("shen_settled"), "'shen_settled'", result.errors)
	state.debt_paid = _number(upgraded.get("debt_paid"), "debt_paid", 0.0, INF, result.errors)
	state.duel_won = _flag(upgraded.get("duel_won"), "'duel_won'", result.errors)
	state.revenge_won = _flag(upgraded.get("revenge_won"), "'revenge_won'", result.errors)
	state.recent_events = _event_kinds(upgraded.get("recent_events"), "recent_events", result.errors)
	state.done_events = _event_kinds(upgraded.get("done_events"), "done_events", result.errors)
	_decode_events(upgraded.get("events"), state, result.errors)
	_decode_notices(upgraded.get("notices"), state, result.errors)
	state.next_notice_id = _whole_in(upgraded.get("next_notice_id"), "next_notice_id", 1, 1_000_000_000, result.errors)
	for notice in state.notices:
		if notice.id >= state.next_notice_id:
			result.errors.append("'next_notice_id' must be above every notice's id")
			break
	if typeof(upgraded.get("recognized_day")) != TYPE_STRING:
		result.errors.append("'recognized_day' must be a text")
	else:
		state.recognized_day = upgraded.get("recognized_day")
	state.recognized_member = _whole_in(upgraded.get("recognized_member"), "recognized_member", 0, 1_000_000, result.errors)
	var raw_character: Variant = upgraded.get("character")
	if typeof(raw_character) != TYPE_DICTIONARY:
		result.errors.append("'character' must be an object")
		return result
	_decode_character(raw_character, state.character, "character", result.errors)
	var raw_circulation: Variant = upgraded.get("circulation")
	if typeof(raw_circulation) != TYPE_DICTIONARY:
		result.errors.append("'circulation' must be an object")
		return result
	_decode_circulation(raw_circulation, state.circulation, result.errors)
	_decode_family(upgraded.get("family"), state, result.errors)
	if result.errors.is_empty():
		result.state = state
	return result


func _decode_character(data: Dictionary, character: Character, where: String, errors: PackedStringArray) -> void:
	var raw_name: Variant = data.get("name")
	if typeof(raw_name) != TYPE_STRING:
		errors.append("%s: 'name' must be a text" % where)
	else:
		character.name = raw_name
	character.realm_order = _whole_in(data.get("realm_order"), "%s: realm_order" % where, 1, 1_000_000, errors)
	character.stage = _whole_in(data.get("stage"), "%s: stage" % where, 1, RealmDef.STAGES_PER_REALM, errors)
	character.qi = _number(data.get("qi"), "%s: qi" % where, 0.0, INF, errors)
	var talent_index := Character.TALENT_KEYS.find(str(data.get("talent")))
	if typeof(data.get("talent")) != TYPE_STRING or talent_index == -1:
		errors.append("%s: 'talent' must be one of %s" % [where, ", ".join(Character.TALENT_KEYS)])
	else:
		character.talent = talent_index as Character.Talent
	character.flame = _number(data.get("flame"), "%s: flame" % where, Character.MIN_FLAME, INF, errors)
	character.pace = _number(data.get("pace"), "%s: pace" % where, PACE_LOWEST, PACE_HIGHEST, errors)
	var errors_before_total := errors.size()
	character.realm_qi_total = _number(data.get("realm_qi_total"), "%s: realm_qi_total" % where, 0.0, INF, errors)
	# A broken total is reported once; it must not also blame the solid part.
	var solid_limit := character.realm_qi_total if errors.size() == errors_before_total else INF
	# A save written before the solid part was held under the whole may hold
	# it a rounding hair above: that is taken back, not called broken.
	var solid_raw: Variant = data.get("realm_qi_solid")
	if solid_limit < INF and (solid_raw is float or solid_raw is int) \
			and float(solid_raw) > solid_limit and float(solid_raw) <= solid_limit * (1.0 + SOLID_SLACK) + SOLID_SLACK:
		solid_raw = solid_limit
	character.realm_qi_solid = _number(solid_raw, "%s: realm_qi_solid" % where, 0.0, solid_limit, errors)
	character.injury_seconds_left = _number(data.get("injury_seconds_left"), "%s: injury_seconds_left" % where, 0.0, INF, errors)
	character.injury_streak = _whole_in(data.get("injury_streak"), "%s: injury_streak" % where, 0, 1_000_000, errors)
	character.weak_foundation = _flag(data.get("weak_foundation"), "%s: 'weak_foundation'" % where, errors)
	var raw_look: Variant = data.get("look")
	if typeof(raw_look) != TYPE_DICTIONARY:
		errors.append("%s: 'look' must be an object" % where)
	else:
		character.look = (raw_look as Dictionary).duplicate(true)
	character.temper = _amounts(data.get("temper"), "%s: temper" % where, true, errors)
	character.lore_hours = _amounts(data.get("lore_hours"), "%s: lore_hours" % where, false, errors)


# An object kept as it is (what the report remembers of a day).
func _object(raw: Variant, label: String, errors: PackedStringArray) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s must be an object" % _quoted(label))
		return {}
	return (raw as Dictionary).duplicate(true)


# An object of amounts of at least 0 by key; with [param by_realm] each key
# is the number of a realm.
func _amounts(raw: Variant, label: String, by_realm: bool, errors: PackedStringArray) -> Dictionary[String, float]:
	var out: Dictionary[String, float] = {}
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s must be an object" % _quoted(label))
		return out
	for key: Variant in raw:
		if typeof(key) != TYPE_STRING or (by_realm and (not (key as String).is_valid_int() or int(key) < 1)):
			errors.append("%s: '%s' is not %s" % [_quoted(label), str(key), "a realm" if by_realm else "a known key"])
			continue
		out[key] = _number((raw as Dictionary)[key], "%s.%s" % [label, key], 0.0, INF, errors)
	return out


# A list of moments of the story the game knows, none of them twice.
# The ids of lessons of the guide, each once. An id the guide no longer has
# is kept: it does no harm, and a later version may bring it back.
func _lesson_ids(raw: Variant, key: String, errors: PackedStringArray) -> Array[String]:
	var ids: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'%s' must be a list" % key)
		return ids
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING or (entry as String).is_empty() or ids.has(entry):
			errors.append("'%s' must hold the ids of lessons, each once" % key)
			return []
		ids.append(entry)
	return ids


func _moments(raw: Variant, key: String, errors: PackedStringArray) -> Array[String]:
	var ids: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'%s' must be a list" % key)
		return ids
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING or not ChapterRules.MOMENTS.has(entry) or ids.has(entry):
			errors.append("'%s' must hold moments out of %s, each once" % [key, ", ".join(ChapterRules.MOMENTS)])
			return []
		ids.append(entry)
	return ids


# The relatives. A broken one is reported with its place in the list.
func _decode_family(raw: Variant, state: GameState, errors: PackedStringArray) -> void:
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'family' must be a list")
		return
	var seen_ids := {}
	for index in range((raw as Array).size()):
		var where := "family[%d]" % index
		if typeof(raw[index]) != TYPE_DICTIONARY:
			errors.append("%s must be an object" % where)
			continue
		var member := _decode_member(raw[index], where, errors)
		if seen_ids.has(member.id):
			errors.append("%s: 'id' repeats the one of another relative" % where)
		seen_ids[member.id] = true
		state.family.append(member)


func _decode_member(data: Dictionary, where: String, errors: PackedStringArray) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = _whole_in(data.get("id"), "%s: id" % where, 1, 1_000_000, errors)
	member.role = _key_index(data.get("role"), FamilyMember.ROLE_KEYS, "%s: 'role'" % where, errors) as FamilyMember.Role
	member.sex = _key_index(data.get("sex"), FamilyMember.SEX_KEYS, "%s: 'sex'" % where, errors) as FamilyMember.Sex
	member.element = _key_index(data.get("element"), FamilyMember.ELEMENT_KEYS, "%s: 'element'" % where, errors) as FamilyMember.Element
	member.age = _whole_in(data.get("age"), "%s: age" % where, 0, 1_000_000, errors)
	member.comprehension = _whole_in(data.get("comprehension"), "%s: comprehension" % where, FamilyMember.MIN_SCORE, FamilyMember.MAX_SCORE, errors)
	member.fortune = _whole_in(data.get("fortune"), "%s: fortune" % where, FamilyMember.MIN_SCORE, FamilyMember.MAX_SCORE, errors)
	member.loyalty = _number(data.get("loyalty"), "%s: loyalty" % where, 0.0, FamilyMember.MAX_LOYALTY, errors)
	member.cultivates = _flag(data.get("cultivates"), "%s: 'cultivates'" % where, errors)
	member.talent_known = _flag(data.get("talent_known"), "%s: 'talent_known'" % where, errors)
	member.task = _key_index(data.get("task"), FamilyMember.TASK_KEYS, "%s: 'task'" % where, errors) as FamilyMember.Task
	member.task_seconds = _number(data.get("task_seconds"), "%s: task_seconds" % where, 0.0, FamilyCultivation.HOUR, errors)
	member.elder = _key_index(data.get("elder"), FamilyMember.ELDER_KEYS, "%s: 'elder'" % where, errors) as FamilyMember.Elder
	member.pact = _key_index(data.get("pact"), FamilyMember.PACT_KEYS, "%s: 'pact'" % where, errors) as FamilyMember.Pact
	member.demonstrated = _flag(data.get("demonstrated"), "%s: 'demonstrated'" % where, errors)
	member.favor_owed = _flag(data.get("favor_owed"), "%s: 'favor_owed'" % where, errors)
	member.talks = _whole_in(data.get("talks"), "%s: talks" % where, 0, 1_000_000, errors)
	if typeof(data.get("talked_day")) != TYPE_STRING:
		errors.append("%s: 'talked_day' must be a text" % where)
	else:
		member.talked_day = data.get("talked_day")
	member.cultivating_seconds = _number(data.get("cultivating_seconds"), "%s: cultivating_seconds" % where, 0.0, FamilyCultivation.DAY, errors)
	member.working_seconds = _number(data.get("working_seconds"), "%s: working_seconds" % where, 0.0, FamilyCultivation.DAY, errors)
	member.working_days = _whole_in(data.get("working_days"), "%s: working_days" % where, 0, 1_000_000, errors)
	if typeof(data.get("flame_day")) != TYPE_STRING:
		errors.append("%s: 'flame_day' must be a text" % where)
	else:
		member.flame_day = data.get("flame_day")
	member.flame_up_today = _number(data.get("flame_up_today"), "%s: flame_up_today" % where, 0.0, INF, errors)
	member.flame_down_today = _number(data.get("flame_down_today"), "%s: flame_down_today" % where, 0.0, INF, errors)
	member.waiting_seconds = _number(data.get("waiting_seconds"), "%s: waiting_seconds" % where, 0.0, FamilyCultivation.DAY, errors)
	member.waiting_days = _whole_in(data.get("waiting_days"), "%s: waiting_days" % where, 0, 1_000_000, errors)
	member.wait_demand = _number(data.get("wait_demand"), "%s: wait_demand" % where, 0.0, INF, errors)
	member.surpassed = _flag(data.get("surpassed"), "%s: 'surpassed'" % where, errors)
	member.failed_breakthroughs = _whole_in(data.get("failed_breakthroughs"), "%s: failed_breakthroughs" % where, 0, 1_000_000, errors)
	member.bath_seconds_left = _number(data.get("bath_seconds_left"), "%s: bath_seconds_left" % where, 0.0, INF, errors)
	member.report_seconds = _number(data.get("report_seconds"), "%s: report_seconds" % where, 0.0, FamilyCultivation.DAY, errors)
	member.report_qi = _number(data.get("report_qi"), "%s: report_qi" % where, 0.0, INF, errors)
	member.report_expected = _number(data.get("report_expected"), "%s: report_expected" % where, 0.0, INF, errors)
	member.report_share = _number(data.get("report_share"), "%s: report_share" % where, -1.0, INF, errors)
	member.report_mark = _object(data.get("report_mark"), "%s: report_mark" % where, errors)
	member.report_change = _object(data.get("report_change"), "%s: report_change" % where, errors)
	_decode_history(data.get("history"), member, where, errors)
	_decode_traits(data.get("traits"), member, where, errors)
	var raw_character: Variant = data.get("character")
	if typeof(raw_character) != TYPE_DICTIONARY:
		errors.append("%s: 'character' must be an object" % where)
	else:
		_decode_character(raw_character, member.character, "%s.character" % where, errors)
	return member


# A list of kinds of event the game knows.
func _event_kinds(raw: Variant, key: String, errors: PackedStringArray) -> Array[String]:
	var kinds: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'%s' must be a list" % key)
		return kinds
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING or not EventRules.KINDS.has(entry):
			errors.append("'%s' must hold kinds of event out of %s" % [key, ", ".join(EventRules.KINDS)])
			return []
		kinds.append(entry)
	return kinds


func _decode_events(raw: Variant, state: GameState, errors: PackedStringArray) -> void:
	var message := "'events' must hold entries with a known 'kind', 'subjects' as whole numbers and 'marks' as texts"
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'events' must be a list")
		return
	for entry: Variant in raw:
		var good := typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("kind")) == TYPE_STRING and EventRules.KINDS.has(entry.get("kind"))
		good = good and typeof(entry.get("subjects")) == TYPE_ARRAY and typeof(entry.get("marks")) == TYPE_ARRAY
		var event := PendingEvent.new()
		if good:
			event.kind = entry.get("kind")
			for id: Variant in entry.get("subjects"):
				good = good and _whole(id) >= 1
				event.subjects.append(_whole(id))
			for mark: Variant in entry.get("marks"):
				good = good and typeof(mark) == TYPE_STRING
				event.marks.append(str(mark))
		if not good:
			state.events.clear()
			errors.append(message)
			return
		state.events.append(event)


# What the game told the player. A broken list is dropped whole and reported.
func _decode_notices(raw: Variant, state: GameState, errors: PackedStringArray) -> void:
	var message := "'notices' must hold entries with a known 'kind', whole 'id', 'member', 'count' and 'number', a text 'key', flags 'pending', 'read' and 'popped', and a time 'at'"
	if typeof(raw) != TYPE_ARRAY:
		errors.append("'notices' must be a list")
		return
	var seen := {}
	for entry: Variant in raw:
		var good := typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("kind")) == TYPE_STRING and Notice.KINDS.has(entry.get("kind"))
		if good:
			good = typeof(entry.get("key")) == TYPE_STRING and _whole(entry.get("id")) >= 1 and _whole(entry.get("member")) >= 0
			good = good and _whole(entry.get("count")) >= 1 and _whole(entry.get("number")) >= 0
			for flag: String in ["pending", "read", "popped"]:
				good = good and typeof(entry.get(flag)) == TYPE_BOOL
			var at: Variant = entry.get("at")
			good = good and (typeof(at) == TYPE_FLOAT or typeof(at) == TYPE_INT) and float(at) >= 0.0
			good = good and not seen.has(_whole(entry.get("id")))
		if not good:
			state.notices.clear()
			errors.append(message)
			return
		var notice := Notice.new()
		notice.id = _whole(entry.get("id"))
		notice.kind = entry.get("kind")
		notice.member = _whole(entry.get("member"))
		notice.count = _whole(entry.get("count"))
		notice.number = _whole(entry.get("number"))
		notice.key = entry.get("key")
		notice.pending = entry.get("pending")
		notice.read = entry.get("read")
		notice.popped = entry.get("popped")
		notice.at = float(entry.get("at"))
		seen[notice.id] = true
		state.notices.append(notice)


func _decode_history(raw: Variant, member: FamilyMember, where: String, errors: PackedStringArray) -> void:
	if typeof(raw) != TYPE_ARRAY:
		errors.append("%s: 'history' must be a list" % where)
		return
	for entry: Variant in raw:
		var is_note := typeof(entry) == TYPE_DICTIONARY
		var cause := Flames.CAUSE_KEYS.find(str(entry.get("cause"))) if is_note else -1
		if cause == -1 or typeof(entry.get("cause")) != TYPE_STRING or typeof(entry.get("rose")) != TYPE_BOOL:
			member.history.clear()
			errors.append("%s: 'history' must hold entries with a 'cause' out of %s and 'rose' true or false" % [where, ", ".join(Flames.CAUSE_KEYS)])
			return
		var note := FlameNote.new()
		note.cause = cause as Flames.Cause
		note.rose = entry.get("rose")
		member.history.append(note)


func _decode_traits(raw: Variant, member: FamilyMember, where: String, errors: PackedStringArray) -> void:
	var message := "%s: 'traits' must be %d different traits that are not opposites, out of %s" % [where, FamilyMember.TRAITS_PER_MEMBER, ", ".join(FamilyMember.TRAIT_KEYS)]
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != FamilyMember.TRAITS_PER_MEMBER:
		errors.append(message)
		return
	for entry: Variant in raw:
		var index := FamilyMember.TRAIT_KEYS.find(str(entry))
		var known := typeof(entry) == TYPE_STRING and index != -1
		if not known or member.traits.has(index) or member.traits.has(FamilyMember.opposite(index as FamilyMember.Trait)):
			member.traits.clear()
			errors.append(message)
			return
		member.traits.append(index as FamilyMember.Trait)


# Place of a key in its list, or 0 with an error when it is not one of them.
func _key_index(value: Variant, keys: Array[String], label: String, errors: PackedStringArray) -> int:
	var index := keys.find(str(value))
	if typeof(value) != TYPE_STRING or index == -1:
		errors.append("%s must be one of %s" % [label, ", ".join(keys)])
		return 0
	return index


func _flag(value: Variant, label: String, errors: PackedStringArray) -> bool:
	if typeof(value) != TYPE_BOOL:
		errors.append("%s must be true or false" % label)
		return false
	return value


func _decode_circulation(data: Dictionary, circulation: CirculationState, errors: PackedStringArray) -> void:
	circulation.impulse = _number(data.get("impulse"), "circulation: impulse", 0.0, INF, errors)
	circulation.held = _flag(data.get("held"), "circulation: held", errors)
	var raw_day: Variant = data.get("day")
	if typeof(raw_day) != TYPE_STRING:
		errors.append("circulation: 'day' must be a text")
	else:
		circulation.day = raw_day
	circulation.active_seconds_today = _number(data.get("active_seconds_today"), "circulation: active_seconds_today", 0.0, INF, errors)
	circulation.good_laps_today = _whole_in(data.get("good_laps_today"), "circulation: good_laps_today", 0, 1_000_000, errors)
	circulation.flame_gained_today = _number(data.get("flame_gained_today"), "circulation: flame_gained_today", 0.0, INF, errors)


# Version 1 saved the foundation as a single 0-100 number and knew nothing
# about guided cultivation.
func _upgrade_1_to_2(data: Dictionary) -> Dictionary:
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		var foundation: Variant = character.get("foundation")
		var is_number := typeof(foundation) == TYPE_FLOAT or typeof(foundation) == TYPE_INT
		character["realm_qi_total"] = Character.MAX_FOUNDATION
		character["realm_qi_solid"] = clampf(float(foundation), 0.0, Character.MAX_FOUNDATION) * full_foundation_share if is_number else -1.0
		character.erase("foundation")
	data["circulation"] = {
		"impulse": 0.0,
		"day": "",
		"active_seconds_today": 0.0,
		"good_laps_today": 0,
		"flame_gained_today": 0.0,
	}
	return data


# Version 2 saved the whole name in one text, surname first, and every game
# had already begun.
func _upgrade_2_to_3(data: Dictionary) -> Dictionary:
	data["begun"] = true
	data["family_name"] = ""
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY and typeof(character.get("name")) == TYPE_STRING:
		var whole_name: String = character.get("name")
		var space := whole_name.find(" ")
		if space > 0:
			data["family_name"] = whole_name.substr(0, space)
			character["name"] = whole_name.substr(space + 1)
	return data


# Version 3 knew nothing about relatives nor about the pace of a stage. The
# relatives are made by the game the first time it opens such a save.
func _upgrade_3_to_4(data: Dictionary) -> Dictionary:
	data["family"] = []
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		character["pace"] = 1.0
	return data


# Version 4 did not remember how far the player had come: it is where the
# character stands now.
func _upgrade_4_to_5(data: Dictionary) -> Dictionary:
	data["progress_peak"] = 1
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		var realm := _whole(character.get("realm_order"))
		var stage := _whole(character.get("stage"))
		if realm >= 1 and stage >= 1:
			data["progress_peak"] = (realm - 1) * RealmDef.STAGES_PER_REALM + stage
	return data


# Version 5 had no resources and no tasks. The family owned the 5 stones
# every game began with, and the great-uncle already looked after the Hall.
func _upgrade_5_to_6(data: Dictionary) -> Dictionary:
	data["stones"] = 5.0
	data["herbs"] = 0.0
	data["roots"] = 0
	data["vein_level"] = 1
	data["fields_level"] = 1
	data["hall_care_seconds"] = 0.0
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY:
				member["task"] = "hall" if member.get("role") == "great_uncle" else "cultivate"
				member["task_seconds"] = 0.0
	return data


# Version 6 had no meditation hall, and the Hall of Lamps was never repaired.
func _upgrade_6_to_7(data: Dictionary) -> Dictionary:
	data["meditation_level"] = 0
	data["hall_repaired"] = false
	return data


# Version 7 did not follow the relatives' flame: no days counted, no history,
# and nobody recognised yet.
func _upgrade_7_to_8(data: Dictionary) -> Dictionary:
	data["recognized_day"] = ""
	data["recognized_member"] = 0
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY:
				member["cultivating_seconds"] = 0.0
				member["working_seconds"] = 0.0
				member["working_days"] = 0
				member["flame_day"] = ""
				member["flame_up_today"] = 0.0
				member["flame_down_today"] = 0.0
				member["history"] = []
	return data


# Version 8 had no dealings with the elders. Which elder each one is gets
# decided when the game opens the save.
func _upgrade_8_to_9(data: Dictionary) -> Dictionary:
	data["dealing"] = 0.0
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY:
				member["elder"] = "none"
				member["demonstrated"] = false
				member["pact"] = "none"
				member["favor_owed"] = false
				member["talks"] = 0
				member["talked_day"] = ""
	return data


# Version 9 had no events, no pills and no baths, and the debt with the
# Shen was not written down: it was the 60 stones every game begins with.
func _upgrade_9_to_10(data: Dictionary) -> Dictionary:
	data["debt"] = 60.0
	data["support_pills"] = 0
	data["bath_seconds_left"] = 0.0
	data["bath_bonus"] = 0.0
	data["events"] = []
	data["event_seconds_left"] = -1.0
	data["recent_events"] = []
	data["done_events"] = []
	data["child_wait_seconds"] = 0.0
	data["measured_child"] = 0
	data["good_events"] = 0
	return data


# Version 10 knew nothing of relatives asking for a breakthrough, nor of the
# progress report: nobody had waited and no day had been counted.
func _upgrade_10_to_11(data: Dictionary) -> Dictionary:
	data["kin_breakthroughs"] = 0
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		character["weak_foundation"] = false
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY:
				member["waiting_seconds"] = 0.0
				member["waiting_days"] = 0
				member["wait_demand"] = 0.0
				member["surpassed"] = false
				member["report_seconds"] = 0.0
				member["report_qi"] = 0.0
				member["report_expected"] = 0.0
				member["report_share"] = -1.0
				if typeof(member.get("character")) == TYPE_DICTIONARY:
					member["character"]["weak_foundation"] = false
	return data


# Version 11 knew nothing of the story beyond its opening: no moment had
# come, the stream ran, and the Shen were owed whatever the debt said. The
# moments of the stages already reached come when the game opens the save.
func _upgrade_11_to_12(data: Dictionary) -> Dictionary:
	data["story_seen"] = []
	data["story_unread"] = []
	data["stream"] = "none"
	data["stream_seconds_left"] = 0.0
	data["shen_settled"] = false
	data["debt_paid"] = 0.0
	data["duel_won"] = false
	data["revenge_won"] = false
	return data


func _upgrade_12_to_13(data: Dictionary) -> Dictionary:
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY:
				member["failed_breakthroughs"] = 0
				member["bath_seconds_left"] = 0.0
	return data


func _upgrade_13_to_14(data: Dictionary) -> Dictionary:
	data["tide_multiplier"] = 1.0
	data["tide_day"] = ""
	return data


# Version 15 keeps how each person looks in 3D. Older games have no look
# yet: it is drawn the first time the valley shows them.
func _upgrade_14_to_15(data: Dictionary) -> Dictionary:
	var character: Variant = data.get("character")
	if typeof(character) == TYPE_DICTIONARY:
		character["look"] = {}
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) == TYPE_DICTIONARY and typeof(member.get("character")) == TYPE_DICTIONARY:
				member["character"]["look"] = {}
	return data


# Version 16 keeps the notices. Older games have none yet.
func _upgrade_15_to_16(data: Dictionary) -> Dictionary:
	data["notices"] = []
	data["next_notice_id"] = 1
	return data


# Version 17 holds a full impulse through the full-bonus stretch of the day.
func _upgrade_16_to_17(data: Dictionary) -> Dictionary:
	var circulation: Variant = data.get("circulation")
	if typeof(circulation) == TYPE_DICTIONARY:
		circulation["held"] = false
	return data


# Whole number, or -1 when the value is not one.
func _whole(value: Variant) -> int:
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)):
		return -1
	return int(value)


func _whole_in(value: Variant, key: String, lowest: int, highest: int, errors: PackedStringArray) -> int:
	var whole := _whole(value)
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or float(value) != floorf(float(value)) or whole < lowest or whole > highest:
		errors.append("%s must be a whole number from %d to %d" % [_quoted(key), lowest, highest])
		return lowest
	return whole


func _number(value: Variant, label: String, lowest: float, highest: float, errors: PackedStringArray) -> float:
	var is_number := typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
	if not is_number or is_nan(float(value)) or float(value) < lowest or float(value) > highest:
		if highest == INF:
			errors.append("%s must be a number of at least %s" % [_quoted(label), str(lowest)])
		else:
			errors.append("%s must be a number from %s to %s" % [_quoted(label), str(lowest), str(highest)])
		return lowest
	return float(value)


# "character: stage" -> "character: 'stage'"; "saved_at" -> "'saved_at'".
func _quoted(label: String) -> String:
	var parts := label.split(": ")
	if parts.size() == 2:
		return "%s: '%s'" % [parts[0], parts[1]]
	return "'%s'" % label


# Version 18 keeps the lessons of the guide spark. An older game has heard
# none; the guide greets it once and takes what it already knows as heard.
func _upgrade_17_to_18(data: Dictionary) -> Dictionary:
	data["lessons_seen"] = []
	data["lessons_waiting"] = []
	var peak: Variant = data.get("progress_peak")
	data["guide_peak"] = peak if typeof(peak) in [TYPE_INT, TYPE_FLOAT] and float(peak) >= 1.0 else 1
	data["guide_begun"] = false
	return data


# Version 19 gives every character an untempered body and no lore, and every
# relative nothing remembered by the report yet.
func _upgrade_18_to_19(data: Dictionary) -> Dictionary:
	var player: Variant = data.get("character")
	if typeof(player) == TYPE_DICTIONARY:
		player["temper"] = {}
		player["lore_hours"] = {}
	var family: Variant = data.get("family")
	if typeof(family) == TYPE_ARRAY:
		for member: Variant in family:
			if typeof(member) != TYPE_DICTIONARY:
				continue
			member["report_mark"] = {}
			member["report_change"] = {}
			var character: Variant = member.get("character")
			if typeof(character) == TYPE_DICTIONARY:
				character["temper"] = {}
				character["lore_hours"] = {}
	return data
