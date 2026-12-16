class_name FamilyCultivation
extends RefCounted
## Moves time forward for the relatives: they cultivate on their own and,
## when they have a task, they work.
##
## They follow the same rule as the player ([Cultivation]). What is theirs is
## the pace (at every stage each one rolls how fast that stage will go) and
## the task: working halves their cultivation and gives the family stones,
## herbs, roots, teaching or care for the Hall.
##
## Time is cut at every moment something changes for a relative: an injury
## heals, a stage is completed, an hour of work is done, a day of constancy,
## of work, of waiting or of the progress report ends. So one long step
## and many short ones give the same result as long as the dice roll the same.

const HOUR := 3600.0
const DAY := 86400.0
# Differences below this are rounding noise.
const EPSILON := 0.000000001

var _cultivation: Cultivation
var _family_rules: FamilyRules
var _tasks: TaskRules
var _injuries: Injuries
var _dice: Dice
var _buildings: BuildingRules
var _flames: Flames
var _elders: Elders
var _chapter: ChapterRules
# The day of the step in progress.
var _today: String = ""
## The rules of power, to teach lores, temper the body and note the report.
## Left empty, work teaches nothing (some tests).
var power: PowerRules = null
## The point of the path the player must have reached for the mountains to
## temper the body (where the baths open). 0: never.
var body_from_progress: int = 0


func _init(cultivation: Cultivation, family_rules: FamilyRules, tasks: TaskRules, injuries: Injuries, dice: Dice, buildings: BuildingRules = null, flames: Flames = null, elders: Elders = null, chapter: ChapterRules = null) -> void:
	_chapter = chapter
	_elders = elders
	_flames = flames
	_buildings = buildings
	_cultivation = cultivation
	_family_rules = family_rules
	_tasks = tasks
	_injuries = injuries
	_dice = dice


## Lets [param seconds] pass for every relative of that game. [param today]
## is the day the changes of flame count for.
func advance_all(state: GameState, seconds: float, today: String = "") -> FamilyAdvance:
	var total := FamilyAdvance.new()
	for member in state.family:
		var result := advance(member, seconds, state, total, today)
		if result.stages_gained > 0:
			total.stages_by_member[member.id] = result.stages_gained
		if result.injury_ended:
			total.injuries_ended += 1
	# What one relative's rise does to the others is settled when the step
	# ends, once everyone has lived through it.
	if _flames != null:
		for member in state.family:
			for _stage in range(total.stages_by_member.get(member.id, 0)):
				var before := _flame_marks(state.family)
				_flames.stage_witnessed(member, state.family, today, total.stages_by_member)
				_count_marks(before, state.family, total)
	return total


## Lets [param seconds] pass for one relative. What they produce goes to
## [param state] and is counted in [param total], when given.
func advance(member: FamilyMember, seconds: float, state: GameState = null, total: FamilyAdvance = null, today: String = "") -> AdvanceResult:
	var result := AdvanceResult.new()
	if seconds <= 0.0:
		return result
	if not member.cultivates:
		member.bath_seconds_left = maxf(member.bath_seconds_left - seconds, 0.0)
		return result
	var home := state if state != null else GameState.new()
	var ledger := total if total != null else FamilyAdvance.new()
	var character := member.character
	var left := seconds
	_today = today
	# While another channel is dug the fields give less; the step is cut at
	# the moment the water comes back.
	var digging := home.stream == ChapterRules.Stream.DIGGING
	while left > EPSILON:
		# A stage filled in one go (a cave) rises before any time runs on it.
		var settled := _cultivation.settle(character, result)
		for _stage in range(settled):
			character.pace = _family_rules.roll_pace(_dice, character.stage)
			if _flames != null:
				_note(_flames.stage_risen(member, today), ledger)
		var working := member.is_working()
		var multiplier := cultivation_multiplier(member, home)
		var piece := left
		if character.is_injured():
			piece = minf(piece, character.injury_seconds_left)
		if member.bath_seconds_left > 0.0:
			piece = minf(piece, member.bath_seconds_left)
		piece = minf(piece, _cultivation.seconds_to_finish_stage(character, 0.0, multiplier))
		if working:
			piece = minf(piece, HOUR - member.task_seconds)
		var elapsed := seconds - left
		var dry := home.stream == ChapterRules.Stream.DIVERTED or (digging and elapsed < home.stream_seconds_left - EPSILON)
		if digging and dry:
			piece = minf(piece, home.stream_seconds_left - elapsed)
		# Days of constancy and of abandonment only count for those who can
		# still advance. At the peak of the realm what counts is the wait for
		# the materials, when there is a realm to break into.
		var at_peak := _cultivation.is_at_realm_peak(character)
		var gathers := _cultivation.stage_cost(character) > 0 and not at_peak
		var keeps_days := _flames != null and gathers
		# At the peak of the last realm of the plane nobody waits for anything.
		var waits := at_peak and not character.is_injured() and _cultivation.has_next_realm(character)
		# Off the peak (a stage lost) the wait is over: a later one starts anew.
		if not at_peak and (member.waiting_days > 0 or member.waiting_seconds > 0.0):
			member.waiting_seconds = 0.0
			member.waiting_days = 0
			member.wait_demand = 0.0
		if waits:
			piece = minf(piece, DAY - member.waiting_seconds)
		if gathers:
			piece = minf(piece, DAY - member.report_seconds)
		# What moves this relative apart from their situation: the flame
		# and the pace of the stage. The report compares against neither.
		var drive := maxf(character.flame, Character.MIN_FLAME) * character.pace
		if keeps_days:
			var day_part := member.working_seconds if working else member.cultivating_seconds
			piece = minf(piece, _flames.rules.constancy_seconds - day_part if not working else DAY - day_part)
		# Measured before time passes: an injury that heals at the end of
		# this piece still slowed the whole of it.
		var share := _tasks.yield_of(member)
		if _elders != null:
			share *= _elders.yield_of(member, home)
		if dry and _chapter != null and member.task == FamilyMember.Task.FIELDS:
			share *= _chapter.stream_fields_share
		# Only qi gathered without another task builds foundation.
		var gathered := _cultivation.advance(character, piece, 0.0, 0.0 if working else 1.0, multiplier)
		result.qi_gained += gathered.qi_gained
		result.stages_gained += gathered.stages_gained
		result.injury_ended = result.injury_ended or gathered.injury_ended
		if gathers:
			_count_report(member, piece, gathered.qi_gained, drive)
		if waits:
			_count_wait(member, piece, home, today, ledger)
		for _stage in range(gathered.stages_gained):
			character.pace = _family_rules.roll_pace(_dice, character.stage)
			if _flames != null:
				_note(_flames.stage_risen(member, today), ledger)
		if keeps_days:
			_count_day(member, working, piece, today, ledger)
		if working:
			_produce(member, piece * share, home, ledger)
			member.task_seconds += piece
			if member.task_seconds >= HOUR - EPSILON:
				member.task_seconds = 0.0
				_finish_hour(member, home, ledger)
		if member.bath_seconds_left > 0.0:
			member.bath_seconds_left = maxf(member.bath_seconds_left - piece, 0.0)
			if member.bath_seconds_left < EPSILON:
				member.bath_seconds_left = 0.0
		left -= piece
	return result


## How much faster or slower than normal a relative cultivates: half with a
## task, faster for the young while someone teaches them, and faster for
## everyone with a meditation hall.
func cultivation_multiplier(member: FamilyMember, state: GameState) -> float:
	var multiplier := _family_rules.kin_speed
	if member.is_working():
		multiplier *= _tasks.working_cultivation_multiplier
	if member.role == FamilyMember.Role.YOUTH:
		multiplier *= 1.0 + _tasks.teach_bonus(state.count_on(FamilyMember.Task.TEACH))
	if _buildings != null:
		multiplier *= _buildings.qi_multiplier(state)
	if member.bath_seconds_left > 0.0:
		multiplier *= 1.0 + _tasks.bath_qi_bonus
	multiplier *= state.tide_multiplier
	return multiplier


# Adds the time lived to the day in progress. A whole day of cultivating
# feeds the flame and ends any run of days at work; from a certain day in a
# row at work, each one more weakens it.
func _count_day(member: FamilyMember, working: bool, seconds: float, today: String, ledger: FamilyAdvance) -> void:
	if working:
		member.working_seconds += seconds
		if member.working_seconds >= DAY - EPSILON:
			member.working_seconds = 0.0
			member.working_days += 1
			if member.working_days >= _flames.rules.abandonment_from_day:
				_note(_flames.abandonment(member, today), ledger)
		return
	member.cultivating_seconds += seconds
	if member.cultivating_seconds >= _flames.rules.constancy_seconds - EPSILON:
		member.cultivating_seconds = 0.0
		member.working_seconds = 0.0
		member.working_days = 0
		_note(_flames.constancy(member, today), ledger)


# Adds a stretch of cultivation to the day the report is counting. When the
# day is whole, what was gathered is compared with what was expected.
func _count_report(member: FamilyMember, seconds: float, qi: float, drive: float) -> void:
	member.report_seconds += seconds
	member.report_qi += qi
	member.report_expected += qi / drive
	if member.report_seconds >= DAY - EPSILON:
		if member.report_expected > 0.0:
			member.report_share = member.report_qi / member.report_expected
		_mark_power(member)
		member.report_seconds = 0.0
		member.report_qi = 0.0
		member.report_expected = 0.0


# An hour of a task teaches the lores of that task; in the mountains it also
# tempers the body, once the baths have opened.
func _learn(member: FamilyMember, state: GameState) -> void:
	if power == null:
		return
	power.add_lore(member.character, FamilyMember.TASK_KEYS[member.task], 1.0)
	if member.task == FamilyMember.Task.MOUNTAINS and body_from_progress > 0 \
			and state != null and Unlocks.peak_of(state) >= body_from_progress:
		power.add_temper(member.character, 1.0 / power.mountain_hours_per_point)


# The report closes a day: it notes the power and, against the day before,
# how much it changed and why.
func _mark_power(member: FamilyMember) -> void:
	if power == null:
		return
	var report := power.report(member.character)
	var mark := {
		"power": report.power,
		"progress": Unlocks.progress_of(member.character),
		"body": report.body_grade if not report.body_faded else 0,
		"lore": report.lore_total,
		"injured": report.injured,
	}
	member.report_change = {}
	if not member.report_mark.is_empty():
		var before := member.report_mark
		var why: Array[String] = []
		if int(mark["progress"]) != int(before.get("progress", 0)):
			why.append("stage")
		if int(mark["body"]) > int(before.get("body", 0)):
			why.append("body")
		if int(mark["lore"]) > int(before.get("lore", 0)):
			why.append("lore")
		if bool(mark["injured"]) and not bool(before.get("injured", false)):
			why.append("injury")
		elif not bool(mark["injured"]) and bool(before.get("injured", false)):
			why.append("healed")
		member.report_change = {"from": int(before.get("power", 0)), "to": report.power, "why": why}
	member.report_mark = mark


# Time at the peak of the realm, healthy, without the materials to break
# through. Every whole day of it weighs on the flame.
func _count_wait(member: FamilyMember, seconds: float, state: GameState, today: String, ledger: FamilyAdvance) -> void:
	member.waiting_seconds += seconds
	if member.waiting_seconds < DAY - EPSILON:
		return
	member.waiting_seconds = 0.0
	member.waiting_days += 1
	if _flames != null:
		_note(_flames.waiting(member, today), ledger)
	if _elders != null:
		_elders.waited_a_day(member, state)


func _note(change: float, ledger: FamilyAdvance) -> void:
	if change > 0.0:
		ledger.flames_rose += 1
	elif change < 0.0:
		ledger.flames_fell += 1


func _flame_marks(family: Array[FamilyMember]) -> Array[float]:
	var marks: Array[float] = []
	for member in family:
		marks.append(member.character.flame)
	return marks


func _count_marks(before: Array[float], family: Array[FamilyMember], ledger: FamilyAdvance) -> void:
	for index in range(family.size()):
		_note(family[index].character.flame - before[index], ledger)


## Lets [param seconds] pass without cultivating: only injuries heal.
func rest_all(family: Array[FamilyMember], seconds: float) -> int:
	var healed := 0
	for member in family:
		if _cultivation.rest(member.character, seconds):
			healed += 1
		# A bath runs out on real time too, like the player's.
		member.bath_seconds_left = maxf(member.bath_seconds_left - seconds, 0.0)
	return healed


# What [param worked_seconds] of full work give the family.
func _produce(member: FamilyMember, worked_seconds: float, state: GameState, ledger: FamilyAdvance) -> void:
	var hours := worked_seconds / HOUR
	match member.task:
		FamilyMember.Task.VEIN:
			state.stones += _tasks.vein_stones_per_hour * hours
			ledger.stones += _tasks.vein_stones_per_hour * hours
		FamilyMember.Task.FIELDS:
			state.herbs += _tasks.fields_herbs_per_hour * hours
			ledger.herbs += _tasks.fields_herbs_per_hour * hours
		FamilyMember.Task.MOUNTAINS:
			state.herbs += _tasks.mountains_herbs_per_hour * hours
			ledger.herbs += _tasks.mountains_herbs_per_hour * hours
		FamilyMember.Task.HALL:
			state.hall_care_seconds += worked_seconds
			while state.hall_care_seconds >= _tasks.hall_seconds_per_gain - EPSILON:
				state.hall_care_seconds = maxf(state.hall_care_seconds - _tasks.hall_seconds_per_gain, 0.0)
				ledger.loyalty_gained += _tasks.hall_loyalty_gain
				for relative in state.family:
					relative.change_loyalty(_tasks.hall_loyalty_gain)


# An hour of the task is done: its risks and its finds are rolled.
func _finish_hour(member: FamilyMember, state: GameState, ledger: FamilyAdvance) -> void:
	_learn(member, state)
	if member.task == FamilyMember.Task.MOUNTAINS and _dice.roll() < _tasks.root_chance_per_hour:
		var found := _tasks.roots_found(_dice)
		state.roots += found
		ledger.roots += found
		if found > 1:
			ledger.nests += 1
	var chance := _tasks.injury_chance_of(member)
	if chance > 0.0 and _dice.roll() < chance:
		_injuries.injure(member.character)
		ledger.injured.append(member.id)
		if _flames != null:
			_note(_flames.injured(member, _today), ledger)
