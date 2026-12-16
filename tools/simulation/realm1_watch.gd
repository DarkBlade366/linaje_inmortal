class_name Realm1Watch
extends RefCounted
## Looks over a simulated game of the first realm and writes down what a
## tester would: when each part opens, which lessons of the guide spark and
## which notices come and how often, numbers that go wrong, events left
## waiting, how the power of the player and the relatives grows, and the
## chance against the heir of the Shen. It only reads the game; the only
## thing it changes is a copy of the guide's book, which in the real game
## lives in the screens.

## Hours of game time between two scans of every number in the save.
const SCAN_EVERY_HOURS := 0.25
## Hours without a new stage, while below the peak, that count as stuck.
const STUCK_HOURS := 24.0
## Names of the save that may hold a number below zero on purpose.
## (-1 in event_seconds_left and report_share means "not yet".)
const MAY_BE_NEGATIVE: Array[String] = ["from", "to", "rose", "event_seconds_left", "report_share"]

var game: Game
var power: PowerRules
var heir_marks: float = 0.0

## Problems found, one line each (the same kind once per game).
var problems: Array[String] = []
## Feature key -> {"hours", "stage"} when it first opened.
var opened: Dictionary = {}
## Lesson id -> {"hours", "stage"} when the guide would first tell it.
var lessons: Dictionary = {}
## Notice kind -> count, and each feature opened by a notice -> count.
var notice_kinds: Dictionary = {}
var opened_notices: Dictionary = {}
var story_notices: Dictionary = {}
## Stage -> the player's power the first time they stood on it.
var stage_power: Dictionary = {}
## The player's power and the chances against the heir at three moments.
var duel_at_demand: Dictionary = {}
var duel_at_peak: Dictionary = {}
var duel_fought: Dictionary = {}
## Contest chances of the youths' duels seen pending.
var youth_chances: Array[float] = []
## Event kind -> hours each one waited before it was answered.
var event_waits: Dictionary = {}
var lowest: Dictionary = {"stones": INF, "herbs": INF, "roots": INF}
var highest: Dictionary = {"stones": 0.0, "herbs": 0.0, "roots": 0.0}
## Hours the player stood on the peak, healthy, not able to break through,
## by the reason the game gave.
var peak_refusals: Dictionary = {}
## Hours at which the first relative reached the ceiling of bonuses.
var kin_ceiling_hours: float = -1.0
var stuck_hours: float = 0.0

var _guide: GuideBook
var _rules: GameRules
var _last_scan: float = -INF
var _last_hours: float = 0.0
var _last_stage_hours: float = 0.0
var _last_progress: int = 0
var _seen_notice: int = -1
var _event_since: Dictionary = {}
var _kinds_flagged: Dictionary = {}


func _init(played: Game, book: RuleBook) -> void:
	game = played
	power = book.power
	heir_marks = book.chapter.heir_marks
	_rules = book.rules
	# The guide's book reads and writes the lessons in the state, like the
	# screens do. It is given its own copy so the game's state is not changed.
	_guide = GuideBook.new(GuideLessons.load_from_file("res://data/guide.json"), GameState.new())
	_guide.happen("start")
	_take_lessons(0.0)


## The game this watch looks at was swapped for one read back from its save.
func follow(played: Game) -> void:
	game = played


## Looks at the game, [param hours] after it began.
func look(hours: float) -> void:
	var state := game.state
	var stage := Unlocks.progress_of(state.character)
	_resources(state)
	_open(hours)
	_guide_watch(hours)
	_notices(hours)
	_events(hours)
	_power_by_stage(hours)
	_peak(hours)
	_kin_ceiling(hours)
	if stage != _last_progress:
		_last_progress = stage
		_last_stage_hours = hours
	elif not game.is_at_realm_peak() and hours - _last_stage_hours > STUCK_HOURS and state.character.realm_order == 1:
		_flag("stuck", "no new stage for %.0f hours at stage %d (hour %.1f)" % [hours - _last_stage_hours, stage, hours])
	if hours - _last_scan >= SCAN_EVERY_HOURS:
		_last_scan = hours
		_scan(game.state, hours)
	_last_hours = hours


## Right before the player fights the heir.
func before_duel(hours: float) -> void:
	if duel_fought.is_empty():
		duel_fought = _duel_view(hours)
		duel_fought["real"] = game.duel_chance().total


## Everything written down, as plain data.
func to_dict() -> Dictionary:
	return {
		"problems": problems,
		"opened": opened,
		"lessons": lessons,
		"notice_kinds": notice_kinds,
		"opened_notices": opened_notices,
		"story_notices": story_notices,
		"stage_power": stage_power,
		"duel_at_demand": duel_at_demand,
		"duel_at_peak": duel_at_peak,
		"duel_fought": duel_fought,
		"youth_chances": youth_chances,
		"event_waits": event_waits,
		"event_unanswered": _event_since.keys(),
		"lowest": lowest,
		"highest": highest,
		"peak_refusals": peak_refusals,
		"kin_ceiling_hours": kin_ceiling_hours,
		"player": _sheet(game.state.character),
		"kin": _kin_sheets(),
		"elders": _elders(),
	}


func _flag(kind: String, line: String) -> void:
	if _kinds_flagged.has(kind):
		return
	_kinds_flagged[kind] = true
	problems.append(line)


func _resources(state: GameState) -> void:
	var now := {"stones": state.stones, "herbs": state.herbs, "roots": float(state.roots)}
	for key: String in now:
		lowest[key] = minf(lowest[key], now[key])
		highest[key] = maxf(highest[key], now[key])


func _open(hours: float) -> void:
	for feature: int in Unlocks.Feature.values():
		var key := Unlocks.KEYS[feature]
		if not opened.has(key) and game.is_open(feature):
			opened[key] = {"hours": hours, "stage": Unlocks.peak_of(game.state)}


# What the screens do for the guide (game_shell.gd): catch up with what
# opened, and tell the lessons of what shows. All are told at once here.
func _guide_watch(hours: float) -> void:
	var state := game.state
	_guide.catch_up(_rules, Unlocks.peak_of(state))
	if _anyone_injured():
		_guide.happen("injury")
	if state.hall_repaired:
		_guide.happen("hall_repaired")
	if not game.events().is_empty():
		_guide.happen("event")
	if not state.story_unread.is_empty() or not state.story_seen.is_empty():
		_guide.happen("story_moment")
	if state.stream != ChapterRules.Stream.NONE:
		_guide.happen("stream")
	if game.is_open(Unlocks.Feature.BREAKTHROUGH) and not game.breakthrough_requests().is_empty():
		_guide.happen("kin_asks")
	if game.duel_kind() != Chapter.Duel.NONE:
		_guide.happen("duel")
	if game.is_open(Unlocks.Feature.TASKS):
		_guide.happen("task_grid")
	if game.is_open(Unlocks.Feature.ELDERS):
		_guide.happen("tab:dealing")
	if state.character.realm_order > 1:
		_guide.happen("breakthrough_won")
		_guide.happen("realm")
	_take_lessons(hours)


func _take_lessons(hours: float) -> void:
	var guard := 0
	while guard < 100:
		guard += 1
		var id := _guide.take()
		if id.is_empty():
			return
		if lessons.has(id):
			_flag("lesson_twice:" + id, "the lesson %s came twice (hour %.1f)" % [id, hours])
		else:
			lessons[id] = {"hours": hours, "stage": Unlocks.peak_of(game.state) if game != null else 1}
		_guide.done(id)


func _anyone_injured() -> bool:
	if game.state.character.is_injured():
		return true
	for member in game.state.family:
		if member.character.is_injured():
			return true
	return false


func _notices(hours: float) -> void:
	var state := game.state
	for notice in state.notices:
		if notice.id <= _seen_notice:
			continue
		notice_kinds[notice.kind] = int(notice_kinds.get(notice.kind, 0)) + 1
		if notice.kind == Notice.OPENED:
			var key := str(notice.number)
			opened_notices[key] = int(opened_notices.get(key, 0)) + 1
			if opened_notices[key] > 1:
				_flag("opened_twice:" + key, "the notice of feature %s opening came twice (hour %.1f)" % [key, hours])
		elif notice.kind == Notice.STORY:
			var key := notice.key
			story_notices[key] = int(story_notices.get(key, 0)) + 1
			if story_notices[key] > 1:
				_flag("story_twice:" + key, "the notice of the story moment %s came twice (hour %.1f)" % [key, hours])
	for notice in state.notices:
		_seen_notice = maxi(_seen_notice, notice.id)


func _events(hours: float) -> void:
	var now := {}
	for event in game.events():
		var key := Notices.event_key(event)
		now[key] = event.kind
		if not _event_since.has(key):
			_event_since[key] = hours
			if event.kind == "youth_duel" and event.subjects.size() == 2:
				var one := game.state.member(event.subjects[0])
				var two := game.state.member(event.subjects[1])
				if one != null and two != null:
					youth_chances.append(power.contest_chance(one.character, two.character))
	for key: String in _event_since.keys():
		if not now.has(key):
			var kind := key.get_slice(":", 1) if key.contains(":") else key
			if not event_waits.has(kind):
				event_waits[kind] = []
			(event_waits[kind] as Array).append(hours - float(_event_since[key]))
			_event_since.erase(key)


func _power_by_stage(hours: float) -> void:
	var character := game.state.character
	if character.realm_order != 1:
		return
	var key := str(character.stage)
	if not stage_power.has(key):
		var report := power.report(character)
		stage_power[key] = {"hours": hours, "power": report.power, "body": report.body_grade, "temper": report.body_points}
	if duel_at_demand.is_empty() and game.state.story_seen.has(ChapterRules.MOMENT_DEMAND):
		duel_at_demand = _duel_view(hours)


func _peak(hours: float) -> void:
	if game.state.character.realm_order != 1 or not game.is_at_realm_peak():
		return
	if duel_at_peak.is_empty():
		duel_at_peak = _duel_view(hours)
	var refusal := game.breakthrough_refusal()
	if refusal != BreakthroughResult.Refusal.NONE:
		var key: String = BreakthroughResult.Refusal.keys()[refusal]
		peak_refusals[key] = float(peak_refusals.get(key, 0.0)) + maxf(hours - _last_hours, 0.0)


# The player's power and their chance against the heir, bare, with a bath,
# with a sponsor and with both, and what the bare base alone would give.
func _duel_view(hours: float) -> Dictionary:
	var character := game.state.character
	var report := power.report(character)
	var chapter := ChapterRules.new()
	chapter.chance_per_percent = power.chance_per_percent
	var base := float(power.base_power(character.realm_order, character.stage))
	var own := float(report.power)
	return {
		"hours": hours,
		"stage": character.stage,
		"injured": report.injured,
		"base": base,
		"power": own,
		"body": report.body_grade,
		"temper": report.body_points,
		"bare_no_body": chapter.chance_against(base, heir_marks),
		"bare": chapter.chance_against(own, heir_marks),
		"bath": chapter.chance_against(own * 1.1, heir_marks),
		"sponsor": chapter.chance_against(own * 1.1, heir_marks),
		"both": chapter.chance_against(own * 1.2, heir_marks),
		"has_sponsor": _has_sponsor(),
	}


func _has_sponsor() -> bool:
	for member in game.state.family:
		if member.role == FamilyMember.Role.UNCLE and game.elder_standing(member.id) == Elders.Standing.OBEYS:
			return true
	return false


func _kin_ceiling(hours: float) -> void:
	if kin_ceiling_hours >= 0.0:
		return
	for member in game.state.family:
		if member.cultivates and power.report(member.character).at_ceiling:
			kin_ceiling_hours = hours
			return


func _sheet(character: Character) -> Dictionary:
	var report := power.report(character)
	return {
		"realm": character.realm_order,
		"stage": character.stage,
		"power": report.power,
		"base": report.base,
		"body": report.body_grade,
		"temper": report.body_points,
		"lore": report.lore_levels,
		"lore_total": report.lore_total,
		"bonus_before": report.bonus_before_ceiling,
		"bonus": report.bonus,
		"at_ceiling": report.at_ceiling,
	}


func _kin_sheets() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for member in game.state.family:
		if not member.cultivates:
			continue
		var sheet := _sheet(member.character)
		sheet["role"] = FamilyMember.ROLE_KEYS[member.role]
		sheet["task"] = FamilyMember.TASK_KEYS[member.task]
		list.append(sheet)
	return list


func _elders() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for member in game.state.family:
		if member.is_elder():
			list.append({
				"elder": FamilyMember.ELDER_KEYS[member.elder],
				"demand": game.elder_demand(member.id),
				"standing": Elders.Standing.keys()[game.elder_standing(member.id)],
				"talks": member.talks,
				"pact": FamilyMember.PACT_KEYS[member.pact],
			})
	return list


# Every number the save holds: none may be NaN, endless or, unless it is a
# change, below zero.
func _scan(state: GameState, hours: float) -> void:
	var codec := SaveCodec.new()
	_scan_value(codec.encode(state), "", hours)


func _scan_value(value: Variant, path: String, hours: float) -> void:
	match typeof(value):
		TYPE_DICTIONARY:
			for key: Variant in value:
				_scan_value(value[key], path + "." + str(key), hours)
		TYPE_ARRAY:
			for index in range((value as Array).size()):
				_scan_value(value[index], path + "[%d]" % index, hours)
		TYPE_FLOAT, TYPE_INT:
			var number := float(value)
			var name := path.get_slice(".", path.get_slice_count(".") - 1)
			var shape := path.replace("0", "").replace("1", "").replace("2", "").replace("3", "").replace("4", "").replace("5", "").replace("6", "").replace("7", "").replace("8", "").replace("9", "")
			if is_nan(number) or is_inf(number):
				_flag("nan:" + shape, "%s is %s (hour %.1f)" % [path, str(number), hours])
			elif number < -1e-6 and not MAY_BE_NEGATIVE.has(name):
				_flag("negative:" + shape, "%s is below zero: %f (hour %.1f)" % [path, number, hours])
