class_name Game
extends RefCounted
## The whole game without its screen: starting, passing time, acting, saving.
## The screen only shows what this says and forwards what the player does.

const AUTOSAVE_SECONDS := 30.0
## Names a game carries until the player chooses their own.
const DEFAULT_FAMILY_NAME := "Li"
const DEFAULT_NAME := "Wei"
## Stands for the player where a relative's id is expected.
const PLAYER := 0

var state: GameState
var session: Session
## Chance for the events of the valley. Tests replace it to decide them.
var event_dice: Dice:
	set(value):
		event_dice = value
		_events = ValleyEvents.new(_event_rules, _flames, _injuries, _power, value)
		_events.elders = _elders
		_events.cultivation = _cultivation
## Chance for the breakthroughs of the relatives: the family's own dice.
## Tests replace it to decide them.
var kin_dice: Dice:
	set(value):
		kin_dice = value
		_kin_breakthrough = Breakthrough.new(_table, _rules, value)
## Chance for the player's streak: a new pace at every stage risen. Without
## it the player has no streaks (tests that need exact amounts).
var pace_dice: Dice:
	set(value):
		pace_dice = value
		if session != null:
			session.on_stage_risen = _player_stage_roller()
## Chance for the tide of qi in the valley, rolled every day. Without it the
## valley is always calm (tests that need exact amounts).
var tide_dice: Dice
## Development only: game time runs this many times faster than real time.
var time_scale: float = 1.0

var _table: RealmTable
var _rules: GameRules
var _family_rules: FamilyRules
var _names: NameLists
var _tasks: TaskRules
var _buildings: BuildingRules
var _flames: Flames
var _power: PowerRules
var _elders: Elders
var _events: ValleyEvents
var _chapter: Chapter
var _event_rules: EventRules
var _injuries: Injuries
var _store: SaveStore
var _clock: Clock
var _dice: Dice
var _family_dice: Dice
var _cultivation: Cultivation
var _family: FamilyCultivation
var _breakthrough: Breakthrough
var _kin_breakthrough: Breakthrough
var _offline: OfflineProgress
var _blocked: bool = false
var _seconds_since_save: float = 0.0


func _init(table: RealmTable, rules: GameRules, family_rules: FamilyRules, names: NameLists, task_rules: TaskRules, building_rules: BuildingRules, flame_rules: FlameRules, power_rules: PowerRules, authority_rules: AuthorityRules, event_rules: EventRules, chapter_rules: ChapterRules, store: SaveStore, clock: Clock, dice: Dice, family_dice: Dice = null) -> void:
	_table = table
	_rules = rules
	_family_rules = family_rules
	_names = names
	_store = store
	_store.codec().full_foundation_share = rules.circulation.full_foundation_share
	_clock = clock
	_dice = dice
	_cultivation = Cultivation.new(table, rules)
	_breakthrough = Breakthrough.new(table, rules, dice)
	# The relatives roll dice of their own, so that a roll decided beforehand
	# for the player (tests, development tools) is never spent on them.
	_family_dice = family_dice if family_dice != null else Dice.new()
	kin_dice = _family_dice
	_tasks = task_rules
	_buildings = building_rules
	_flames = Flames.new(flame_rules)
	_injuries = Injuries.new(table, rules)
	_power = power_rules
	_elders = Elders.new(authority_rules)
	_chapter = Chapter.new(chapter_rules, power_rules, _elders, _injuries)
	_family = FamilyCultivation.new(_cultivation, family_rules, task_rules, Injuries.new(table, rules), _family_dice, building_rules, _flames, _elders, chapter_rules)
	_family.power = power_rules
	_family.body_from_progress = rules.unlock_progress[Unlocks.Feature.BATHS] if rules.unlock_progress.size() > Unlocks.Feature.BATHS else 0
	_offline = OfflineProgress.new(_cultivation, _family, rules, building_rules)
	_event_rules = event_rules
	# Events roll dice of their own, like the relatives.
	event_dice = Dice.new()


## Loads the save, or begins a new game, and catches up with the time away.
func start() -> StartReport:
	var report := StartReport.new()
	var loaded := _store.load()
	report.problems = loaded.problems
	report.set_aside = loaded.set_aside
	_blocked = loaded.status == LoadResult.Status.NEWER_VERSION
	if _blocked:
		report.status = StartReport.Status.BLOCKED
		_use(_new_state())
		return report
	if loaded.has_state():
		var recovered := loaded.status == LoadResult.Status.RECOVERED_FROM_BACKUP
		report.status = StartReport.Status.RECOVERED if recovered else StartReport.Status.CONTINUED
		_use(loaded.state)
		if state.begun:
			# Games begun before relatives existed get theirs now.
			_ensure_family()
			report.summary = _catch_up()
		else:
			report.status = StartReport.Status.NEW_GAME
	else:
		var damaged := loaded.status == LoadResult.Status.CORRUPT
		report.status = StartReport.Status.STARTED_OVER if damaged else StartReport.Status.NEW_GAME
		_use(_new_state())
		_ensure_family()
	save_now()
	return report


## Marks the game as not begun: the player still has to choose the names and
## see the opening. Until [method begin], closing the game loses nothing and
## coming back counts no time.
func wait_for_beginning() -> void:
	if _blocked:
		return
	state.begun = false
	state.family.clear()
	save_now()


## The player chose the names and the story has opened: the game begins now.
## Returns false, changing nothing, when a name cannot be used.
func begin(given_name: String, family_name: String) -> bool:
	var clean_given := GameState.clean_name(given_name)
	var clean_family := GameState.clean_name(family_name)
	if _blocked or clean_given.is_empty() or clean_family.is_empty():
		return false
	state.character.name = clean_given
	state.family_name = clean_family
	state.begun = true
	_ensure_family()
	return save_now()


## True when the save belongs to a newer game: nothing is played or written.
func is_blocked() -> bool:
	return _blocked


## True when the player has come far enough for that feature.
func is_open(feature: Unlocks.Feature) -> bool:
	return _rules.is_open(feature, state)


## True when the character reached a realm that has no content yet.
func is_content_finished() -> bool:
	return _cultivation.stage_cost(state.character) == 0


func is_at_realm_peak() -> bool:
	return _cultivation.is_at_realm_peak(state.character)


func stage_cost() -> int:
	return _cultivation.stage_cost(state.character)


## False at the last realm of the plane: no breakthrough leads out of it.
func has_next_realm() -> bool:
	return _cultivation.has_next_realm(state.character)


## One frame of play. Saves on its own every so often, and right away when a
## stage rises or an injury heals.
func tick(real_seconds: float) -> TickReport:
	var report := TickReport.new()
	if _blocked or real_seconds <= 0.0:
		return report
	var game_seconds := real_seconds * maxf(time_scale, 0.0)
	var before := notice_marks()
	var tide_turned := _turn_tide()
	report.advance = session.advance(game_seconds)
	report.family = _family.advance_all(state, game_seconds, _clock.today())
	_elders.note_demonstrations(state)
	var appeared := _events.advance(state, game_seconds, is_open(Unlocks.Feature.EVENTS))
	_leader_rose(report.advance.stages_gained)
	_chapter.advance_dig(state, game_seconds)
	appeared += _chapter.advance(state)
	report.events_appeared = appeared
	Notices.note(state, _rules, before, notice_marks(), report.advance.stages_gained, report.advance.injury_ended, report.family, _clock.now())
	_seconds_since_save += real_seconds
	# A new tide is saved at once: closing the game must not roll it again.
	var something_happened := tide_turned or report.advance.stages_gained > 0 or report.advance.injury_ended or report.family.anything_happened() or appeared > 0
	if something_happened or _seconds_since_save >= AUTOSAVE_SECONDS:
		report.saved = save_now()
	return report


## Why the player (with [constant PLAYER]) or that relative cannot attempt
## the breakthrough right now: first what is wrong with them, then what the
## storehouse lacks.
func breakthrough_refusal(member_id: int = PLAYER) -> BreakthroughResult.Refusal:
	if _blocked:
		return BreakthroughResult.Refusal.CLOSED
	var who := _patient(member_id)
	if who == null:
		return BreakthroughResult.Refusal.NOBODY
	var refusal := _breakthrough.refusal_for(who)
	if refusal != BreakthroughResult.Refusal.NONE:
		return refusal
	if state.stones < breakthrough_cost_stones(member_id):
		return BreakthroughResult.Refusal.NOT_ENOUGH_STONES
	if state.roots < breakthrough_cost_roots(member_id):
		return BreakthroughResult.Refusal.NOT_ENOUGH_ROOTS
	return BreakthroughResult.Refusal.NONE


## The player's chance with that many support pills. A medicinal bath still
## running counts as preparation.
func breakthrough_chance(pills: int = 0) -> BreakthroughChance:
	return _breakthrough.chance_for(state.character, _preparation(pills))


## Attempts the breakthrough with that many support pills and saves the
## outcome in the same instant, so closing the game cannot undo it.
func attempt_breakthrough(pills: int = 0) -> BreakthroughResult:
	var result := BreakthroughResult.new()
	result.refusal = breakthrough_refusal(PLAYER)
	if not result.was_attempted():
		return result
	var prep := _preparation(pills)
	var realm := _realm_of(PLAYER)
	var stage_before := Vector2i(state.character.realm_order, state.character.stage)
	result = _breakthrough.attempt(state.character, prep)
	# A new realm, or a stage lost to injuries, is a new stage with its streak.
	if pace_dice != null and Vector2i(state.character.realm_order, state.character.stage) != stage_before:
		_roll_player_pace(state.character)
	result.pills_spent = prep.support_pills
	state.support_pills -= prep.support_pills
	_pay_breakthrough(result, realm)
	session.stop_circulating()
	if result.success:
		_flames.breakthrough_seen(state.family, _clock.today())
		_chapter.advance(state)
	save_now()
	return result


## True when that relative stands at the peak of the realm, healthy, and
## asks the player for the materials to break through. At the peak of the
## last realm of the plane there is nothing to ask for.
func asks_breakthrough(member: FamilyMember) -> bool:
	return member != null and member.cultivates and _cultivation.is_at_realm_peak(member.character) \
			and not member.character.is_injured() and _cultivation.has_next_realm(member.character)


## The relatives asking for a breakthrough right now.
func breakthrough_requests() -> Array[FamilyMember]:
	var asking: Array[FamilyMember] = []
	for member in state.family:
		if asks_breakthrough(member):
			asking.append(member)
	return asking


## Gives a relative the materials: they attempt the breakthrough at once,
## without pills or baths. Saved in the same instant.
func grant_breakthrough(member_id: int) -> BreakthroughResult:
	var result := BreakthroughResult.new()
	result.refusal = breakthrough_refusal(member_id) if member_id != PLAYER else BreakthroughResult.Refusal.NOBODY
	if not result.was_attempted():
		return result
	var member := state.member(member_id)
	var today := _clock.today()
	var obeyed := _elders.standing(member, state) == Elders.Standing.OBEYS
	_elders.granted(member)
	var realm := _realm_of(member_id)
	result = _kin_breakthrough.attempt(member.character)
	_pay_breakthrough(result, realm)
	if result.success:
		_elders.broke_through(member, state, obeyed)
		_flames.breakthrough_seen(state.family, today, member)
		_flames.breakthrough_achieved(member, today)
	else:
		_flames.breakthrough_failed(member, today)
	save_now()
	return result


## What an attempt costs the player (with [constant PLAYER]) or that
## relative: stones, and roots of mist. It depends on the realm they are
## breaking out of.
func breakthrough_cost_stones(member_id: int = PLAYER) -> float:
	var realm := _realm_of(member_id)
	return realm.breakthrough_stones if realm != null else 0.0


func breakthrough_cost_roots(member_id: int = PLAYER) -> int:
	var realm := _realm_of(member_id)
	return realm.breakthrough_roots if realm != null else 0


## Roots of mist a failed attempt takes.
func breakthrough_roots_lost(member_id: int = PLAYER) -> int:
	var realm := _realm_of(member_id)
	return realm.roots_lost_on_failure if realm != null else 0


## What the progress report says of that relative's last whole day.
func progress_verdict(member_id: int) -> FamilyRules.Verdict:
	var member := state.member(member_id)
	if member == null or not member.cultivates or not is_open(Unlocks.Feature.PROGRESS_REPORT):
		return FamilyRules.Verdict.UNKNOWN
	return _family_rules.verdict_of(member.report_share)


# What the player prepared: the pills chosen, as far as there are, and the
# bath if it is still running.
func _preparation(pills: int) -> BreakthroughPrep:
	var prep := BreakthroughPrep.new()
	prep.support_pills = clampi(pills, 0, state.support_pills)
	prep.medicinal_bath = state.bath_seconds_left > 0.0
	return prep


# The realm that character stands in now, or null.
func _realm_of(member_id: int) -> RealmDef:
	var who := _patient(member_id)
	return _table.realm(who.realm_order) if who != null else null


# The stones are spent either way; a failure spares some of the roots.
# [param realm] is the one the attempt started from.
func _pay_breakthrough(result: BreakthroughResult, realm: RealmDef) -> void:
	result.stones_spent = realm.breakthrough_stones
	result.roots_spent = realm.breakthrough_roots if result.success else realm.roots_lost_on_failure
	state.stones -= result.stones_spent
	state.roots -= result.roots_spent


## Gives a relative a task. Changing is immediate and costs nothing.
func assign_task(member_id: int, task: FamilyMember.Task) -> TaskRules.Refusal:
	if _blocked or not is_open(Unlocks.Feature.TASKS):
		return TaskRules.Refusal.CLOSED
	var refusal := task_refusal(member_id, task)
	var member := state.member(member_id)
	if refusal != TaskRules.Refusal.NONE or member.task == task:
		return refusal
	_elders.before_moving(member, task, state)
	member.task = task
	member.task_seconds = 0.0
	if _tasks.injury_chance(task) > 0.0:
		_flames.sent_to_danger(member, _clock.today())
	save_now()
	return TaskRules.Refusal.NONE


## Why that relative cannot be given that task right now, if so. Does not
## look at whether tasks are open yet.
func task_refusal(member_id: int, task: FamilyMember.Task) -> TaskRules.Refusal:
	var member := state.member(member_id)
	if member == null:
		return TaskRules.Refusal.NOBODY
	if not member.cultivates:
		return TaskRules.Refusal.CANNOT_WORK
	if member.task == task:
		return TaskRules.Refusal.NONE
	if _elders.standing(member, state) == Elders.Standing.REFUSES:
		return TaskRules.Refusal.ELDER_REFUSES
	var slots := _tasks.slots(task, state)
	if slots != TaskRules.UNLIMITED and state.count_on(task) >= slots:
		return TaskRules.Refusal.NO_SLOT
	if task == FamilyMember.Task.TEACH and not _can_teach(member):
		return TaskRules.Refusal.CANNOT_TEACH
	return TaskRules.Refusal.NONE


## Heals an injury at once with herbs: the player's with [param member_id]
## 0, or a relative's.
func heal(member_id: int) -> TaskRules.Refusal:
	if _blocked:
		return TaskRules.Refusal.CLOSED
	var refusal := heal_refusal(member_id)
	if refusal != TaskRules.Refusal.NONE:
		return refusal
	state.herbs -= _tasks.heal_cost_herbs
	_patient(member_id).injury_seconds_left = 0.0
	if member_id != PLAYER:
		_elders.owe_favor(state.member(member_id))
	save_now()
	return TaskRules.Refusal.NONE


func heal_refusal(member_id: int) -> TaskRules.Refusal:
	var patient := _patient(member_id)
	if patient == null:
		return TaskRules.Refusal.NOBODY
	if not patient.is_injured():
		return TaskRules.Refusal.NOT_INJURED
	if state.herbs < _tasks.heal_cost_herbs:
		return TaskRules.Refusal.NOT_ENOUGH_HERBS
	return TaskRules.Refusal.NONE


## How many relatives can have that task at once, or TaskRules.UNLIMITED.
func task_slots(task: FamilyMember.Task) -> int:
	return _tasks.slots(task, state)


func heal_cost() -> float:
	return _tasks.heal_cost_herbs


## How fast a relative cultivates compared with someone without a task.
func cultivation_multiplier(member: FamilyMember) -> float:
	return _family.cultivation_multiplier(member, state)


## Recognises a relative before the family: their flame and their loyalty
## rise. Once a day, and never the same one two days in a row.
func recognize(member_id: int) -> Flames.Refusal:
	if _blocked:
		return Flames.Refusal.CLOSED
	var refusal := _flames.recognize(state, member_id, _clock.today())
	if refusal == Flames.Refusal.NONE:
		save_now()
	return refusal


## How much loyalty recognising someone gives them.
func recognition_loyalty() -> int:
	return roundi(_flames.rules.recognition_loyalty)


func recognition_refusal(member_id: int) -> Flames.Refusal:
	if _blocked:
		return Flames.Refusal.CLOSED
	return _flames.recognition_refusal(state, member_id, _clock.today())


## The power of the player (with [constant PLAYER]) or of a relative, in marks.
func power_of(member_id: int) -> int:
	var who := _patient(member_id)
	return _power.power_of(who) if who != null else 0


## The power of a healthy character at that stage of that realm, in marks.
func base_power(realm_order: int, stage: int) -> int:
	return _power.base_power(realm_order, stage)


## How the power of the player or a relative is made, line by line.
func power_report(member_id: int) -> PowerReport:
	var who := _patient(member_id)
	return _power.report(who) if who != null else PowerReport.new()


## How the power of that relative changed over the last whole day and why
## ({"from", "to", "why"}); empty when the report is closed or has nothing.
func power_change(member_id: int) -> Dictionary:
	var member := state.member(member_id)
	if member == null or not member.cultivates or not is_open(Unlocks.Feature.PROGRESS_REPORT):
		return {}
	return member.report_change


## The marks of the bare base at that point of the path.
func base_at(progress: int) -> int:
	return _power.base_at(progress)


func family_power() -> int:
	return _power.family_power(state)


## The player's authority before the family, part by part.
func authority() -> AuthorityReport:
	return _elders.authority(state)


## The authority that elder demands right now. 0 for who is not an elder.
func elder_demand(member_id: int) -> float:
	var member := state.member(member_id)
	return _elders.demand(member, state) if member != null else 0.0


func elder_standing(member_id: int) -> Elders.Standing:
	var member := state.member(member_id)
	return _elders.standing(member, state) if member != null else Elders.Standing.OBEYS


## What the conversations have lowered that elder's demand so far.
func elder_bond(member_id: int) -> float:
	var member := state.member(member_id)
	return _elders.bond(member) if member != null else 0.0


func shares_goal(member_id: int) -> bool:
	var member := state.member(member_id)
	return member != null and _elders.shares_goal(member, state)


## A conversation with an elder: once a day with each.
func talk(member_id: int) -> Elders.Refusal:
	var refusal := talk_refusal(member_id)
	if refusal == Elders.Refusal.NONE:
		_elders.talk(state, member_id, _clock.today())
		save_now()
	return refusal


func talk_refusal(member_id: int) -> Elders.Refusal:
	if _blocked or not is_open(Unlocks.Feature.ELDERS):
		return Elders.Refusal.CLOSED
	return _elders.talk_refusal(state, member_id, _clock.today())


## Agrees the pact of the vein with the uncle who wants it.
func make_pact(member_id: int) -> Elders.Refusal:
	var refusal := pact_refusal(member_id)
	if refusal == Elders.Refusal.NONE:
		_elders.make_pact(state, member_id, _tasks.slots(FamilyMember.Task.VEIN, state))
		save_now()
	return refusal


func pact_refusal(member_id: int) -> Elders.Refusal:
	if _blocked or not is_open(Unlocks.Feature.ELDERS):
		return Elders.Refusal.CLOSED
	return _elders.pact_refusal(state, member_id, _tasks.slots(FamilyMember.Task.VEIN, state))


## True when giving that relative that task would break a pact.
func would_break_pact(member_id: int, task: FamilyMember.Task) -> bool:
	return _elders.would_break_pact(state.member(member_id), task)


## The events of the valley waiting for an answer, oldest first.
func events() -> Array[PendingEvent]:
	return state.events


func event_title(index: int) -> String:
	return _events.title(state.events[index], state)


func event_text(index: int) -> String:
	return _events.text(state.events[index], state)


func event_options(index: int) -> Array[EventOption]:
	return _events.options(state.events[index], state)


## Answers an event. Returns what happened, in words, or "" when that
## answer cannot be given. Saved at once: an answer cannot be taken back.
func choose_event(index: int, option: int) -> String:
	if _blocked:
		return ""
	var outcome := _events.choose(state, index, option, _clock.today())
	if not outcome.is_empty():
		# An event can clear what was left of the debt.
		_chapter.settle_if_paid(state)
		_chapter.advance(state)
		save_now()
	return outcome


## Development: an event that could come now appears at once (the valley
## must be open). False when none can.
func dev_bring_event() -> bool:
	if not is_open(Unlocks.Feature.EVENTS):
		return false
	var before := notice_marks()
	var brought := _events.bring(state)
	Notices.note(state, _rules, before, notice_marks(), 0, false, null, now())
	return brought


## Development: enough of everything to try what costs.
func dev_give() -> void:
	state.stones += 100.0
	state.herbs += 50.0
	state.roots += 5
	state.support_pills += 2


## Development and tests: makes that event appear now, if it can.
func force_event(kind: String) -> bool:
	var before := notice_marks()
	var forced := _events.force(state, kind)
	Notices.note(state, _rules, before, notice_marks(), 0, false, null, now())
	return forced


## Moments of the story that came and the screen has not told yet.
func unread_moments() -> Array[String]:
	return state.story_unread


## The screen told that moment: it will not come up again.
func moment_read(id: String) -> void:
	if _blocked or not state.story_unread.has(id):
		return
	_chapter.read(state, id)
	save_now()


func stream() -> ChapterRules.Stream:
	return state.stream


## Share of their normal output the fields give right now.
func fields_share() -> float:
	return _chapter.rules.stream_fields_share if _chapter.stream_is_cut(state) else 1.0


func stream_refusal() -> Chapter.Refusal:
	return Chapter.Refusal.CLOSED if _blocked else _chapter.stream_refusal(state)


func stream_pay_cost() -> float:
	return _chapter.rules.stream_pay_stones


## Game hours that opening another channel for the stream takes.
func stream_dig_hours() -> float:
	return _chapter.rules.stream_dig_seconds / 3600.0


## The numbers of authority and of the elders, for the texts that tell them.
func authority_rules() -> AuthorityRules:
	return _elders.rules


## How the lamp of that relative burns in the Hall (a FamilyRules.Lamp), or
## -1 while the Hall is too broken to tell, or for nobody by that id.
func lamp_of(id: int) -> int:
	var member := state.member(id)
	if member == null or not state.hall_repaired:
		return -1
	return _family_rules.lamp_of(member.character.flame)


## Pays the Shen to open the dam.
func pay_stream() -> Chapter.Refusal:
	return _settled(Chapter.Refusal.CLOSED if _blocked else _chapter.pay_stream(state))


## Starts digging another channel.
func dig_stream() -> Chapter.Refusal:
	return _settled(Chapter.Refusal.CLOSED if _blocked else _chapter.dig_stream(state))


func stream_chance() -> DuelChance:
	return _chapter.stream_chance(state)


## Stands before the dam of the Shen, with the player's own dice.
func face_shen() -> DuelResult:
	return _fought(_chapter.face_shen(state, _dice) if not _blocked else null)


## Stones the debt grows by when the duel for it is lost.
func duel_loss_debt() -> float:
	return _chapter.rules.duel_loss_debt


func debt_installment() -> float:
	return _chapter.rules.debt_installment


## Why that many stones cannot be paid towards the debt. Zero asks for all.
func debt_refusal(amount: float = 0.0) -> Chapter.Refusal:
	return Chapter.Refusal.CLOSED if _blocked else _chapter.debt_refusal(state, amount)


## Pays that many stones towards the debt with the Shen. Zero pays it all.
func pay_debt(amount: float = 0.0) -> Chapter.Refusal:
	return _settled(Chapter.Refusal.CLOSED if _blocked else _chapter.pay_debt(state, amount))


## The duel the player can ask of the heir of the Shen right now.
func duel_kind() -> Chapter.Duel:
	return Chapter.Duel.NONE if _blocked else _chapter.duel_kind(state)


## True once the player stands above the realm of the Shen heir: he no
## longer accepts a duel.
func outgrew_heir() -> bool:
	return _chapter.outgrew_heir(state)


func duel_chance() -> DuelChance:
	return _chapter.duel_chance(state)


## Fights the heir of the Shen, with the player's own dice.
func duel() -> DuelResult:
	return _fought(_chapter.duel(state, _dice) if not _blocked else null)


func is_chapter_closed() -> bool:
	return _chapter.is_closed(state)


# Something of the chapter was done: what follows from it comes, and it is
# saved in the same instant.
func _settled(refusal: Chapter.Refusal) -> Chapter.Refusal:
	if refusal == Chapter.Refusal.NONE:
		_chapter.advance(state)
		save_now()
	return refusal


# [param result] is null when the game cannot be played.
func _fought(result: DuelResult) -> DuelResult:
	if result == null:
		result = DuelResult.new()
		result.refusal = Chapter.Refusal.CLOSED
		return result
	if result.was_fought():
		session.stop_circulating()
		_chapter.advance(state)
		save_now()
	return result


## A medicinal bath: for a while the player gathers qi faster.
func take_bath() -> TaskRules.Refusal:
	var refusal := bath_refusal()
	if refusal != TaskRules.Refusal.NONE:
		return refusal
	state.herbs -= _tasks.bath_cost_herbs
	state.bath_seconds_left = _tasks.bath_seconds
	state.bath_bonus = _tasks.bath_qi_bonus
	_power.add_temper(state.character, _power.bath_points)
	save_now()
	return TaskRules.Refusal.NONE


func bath_refusal(member_id: int = PLAYER) -> TaskRules.Refusal:
	if _blocked or not is_open(Unlocks.Feature.BATHS):
		return TaskRules.Refusal.CLOSED
	if member_id != PLAYER:
		var member := state.member(member_id)
		if member == null:
			return TaskRules.Refusal.NOBODY
		if not member.cultivates:
			return TaskRules.Refusal.CANNOT_WORK
		if member.bath_seconds_left > 0.0:
			return TaskRules.Refusal.BATH_ACTIVE
	elif state.bath_seconds_left > 0.0:
		return TaskRules.Refusal.BATH_ACTIVE
	if state.herbs < _tasks.bath_cost_herbs:
		return TaskRules.Refusal.NOT_ENOUGH_HERBS
	return TaskRules.Refusal.NONE


## Gives a relative a medicinal bath: they cultivate faster for a while,
## whatever their task. The same herbs and the same bath as the player's.
func bathe(member_id: int) -> TaskRules.Refusal:
	var refusal := bath_refusal(member_id) if member_id != PLAYER else TaskRules.Refusal.NOBODY
	if refusal != TaskRules.Refusal.NONE:
		return refusal
	state.herbs -= _tasks.bath_cost_herbs
	state.member(member_id).bath_seconds_left = _tasks.bath_seconds
	_power.add_temper(state.member(member_id).character, _power.bath_points)
	save_now()
	return TaskRules.Refusal.NONE


func bath_cost() -> float:
	return _tasks.bath_cost_herbs


## Extra qi speed of a bath (0.5 is +50 %) and how long it lasts.
func bath_bonus() -> float:
	return _tasks.bath_qi_bonus


func bath_seconds() -> float:
	return _tasks.bath_seconds


## Pays for the next level of a building. It is built at once.
func improve(building: BuildingRules.Building) -> BuildingRules.Refusal:
	if _blocked or not is_open(Unlocks.Feature.BUILDINGS):
		return BuildingRules.Refusal.CLOSED
	var refusal := _buildings.refusal(building, state)
	if refusal == BuildingRules.Refusal.NONE:
		_buildings.improve(building, state)
		save_now()
	return refusal


## Why that building cannot be improved right now, if so.
func improve_refusal(building: BuildingRules.Building) -> BuildingRules.Refusal:
	if _blocked or not is_open(Unlocks.Feature.BUILDINGS):
		return BuildingRules.Refusal.CLOSED
	return _buildings.refusal(building, state)


func building_level(building: BuildingRules.Building) -> int:
	return _buildings.level_of(building, state)


func building_max_level(building: BuildingRules.Building) -> int:
	return _buildings.max_level(building)


## Stones the next level of that building costs, or 0 when there is none.
func building_cost(building: BuildingRules.Building) -> float:
	return _buildings.next_cost(building, state)


## Extra qi speed the meditation hall gives at that level: 0.1 means +10 %.
func meditation_bonus(level: int) -> float:
	return _buildings.meditation_bonus(level)


## Writes the game now. Call it when the game goes to the background or closes.
func save_now() -> bool:
	if _blocked:
		return false
	state.saved_at = _offline.save_moment(state, _clock.now())
	Unlocks.note(state)
	_seconds_since_save = 0.0
	return _store.save(state)


## The game came back from the background, where phones stop it: catches up
## with the time since the last save, the same way a fresh start does. Call
## it only after a pause that saved; while the game runs that time is already
## counted by [method tick].
func resume() -> ReturnSummary:
	if _blocked:
		return ReturnSummary.new()
	var summary := _catch_up()
	session.stop_circulating()
	save_now()
	return summary


## Development only: behaves as if the game had been closed for that long.
func simulate_absence(seconds: float) -> ReturnSummary:
	if _blocked or seconds <= 0.0:
		return ReturnSummary.new()
	state.saved_at = _clock.now() - seconds
	return resume()


## Development only: deletes the save and begins a new game.
func erase_and_restart() -> void:
	_store.erase()
	_blocked = false
	_use(_new_state())
	_ensure_family()
	save_now()


func _use(game_state: GameState) -> void:
	state = game_state
	_elders.name_elders(state.family)
	session = Session.new(state, _table, _rules, _clock, _buildings)
	session.on_stage_risen = _player_stage_roller()
	_seconds_since_save = 0.0


# The time the game was closed or in the background: the same rules as while
# playing, then what it brought is noted for the player.
func _catch_up() -> ReturnSummary:
	var before := notice_marks()
	var summary := _offline.apply(state, _clock.now(), _clock.today(), _player_stage_roller())
	_turn_tide()
	_after_absence(summary)
	Notices.note(state, _rules, before, notice_marks(), summary.stages_gained, summary.injury_ended, summary.family, _clock.now())
	return summary


## The time now, as the notices count it.
func now() -> float:
	return _clock.now()


## What the notices compare from one moment to the next. Relatives asking to
## break through count only once breaking through is open.
## The numbers the guide spark reads out ({key} in data/guide.json), from the
## rules and the state, so its words never fall behind the numbers.
func guide_values() -> Dictionary:
	return {
		"parientes": state.family.size(),
		"curar": roundi(heal_cost()),
		"banio": roundi(bath_cost()),
		"horas_banio": roundi(bath_seconds() / 3600.0),
		"horas_fuera": roundi(_rules.offline_cap_seconds / 3600.0),
		"horas_lesion": roundi(_rules.injury_duration_seconds / 3600.0),
		"lesiones": _rules.injury_streak_to_drop_stage,
		"forzado": _rules.forced_from_pills,
		"sucesos": _event_rules.max_waiting,
		"deuda": roundi(state.debt),
		"charlas": authority_rules().talks_per_step,
		"reino": _table.realm(state.character.realm_order).name,
	}


func notice_marks() -> Dictionary:
	var asking: Array[int] = []
	if is_open(Unlocks.Feature.BREAKTHROUGH):
		for member in breakthrough_requests():
			asking.append(member.id)
	return Notices.marks(state, asking)


# What the time away brought besides qi: the young saw the player rise, and
# the valley went on having its events.
func _after_absence(summary: ReturnSummary) -> void:
	_leader_rose(summary.stages_gained)
	_elders.note_demonstrations(state)
	summary.events_appeared = _events.advance(state, summary.seconds_counted, is_open(Unlocks.Feature.EVENTS))
	_chapter.advance_dig(state, summary.seconds_counted)
	_chapter.advance(state)


## How the player's current stage is going: a bottleneck, an insight, or
## nothing to tell.
func player_mood() -> FamilyRules.Mood:
	return _family_rules.mood_of(state.character.pace)


# A new day brings a new tide. The time away was already counted at the tide
# that was in force when the player left.
func _turn_tide() -> bool:
	var today := _clock.today()
	if state.tide_day == today:
		return false
	state.tide_day = today
	state.tide_multiplier = _rules.tide.roll(tide_dice, state.character.stage) if tide_dice != null else 1.0
	return true


# What the player's cultivation calls at every stage risen: a new streak.
# Nothing without dice for it.
func _player_stage_roller() -> Callable:
	return _roll_player_pace if pace_dice != null else Callable()


func _roll_player_pace(character: Character) -> void:
	character.pace = _family_rules.roll_pace(pace_dice, character.stage)


# The young take heart every time the player rises a stage.
func _leader_rose(stages: int) -> void:
	for _stage in range(stages):
		_flames.leader_stage_risen(state.family, _clock.today())


func _patient(member_id: int) -> Character:
	if member_id == PLAYER:
		return state.character
	var member := state.member(member_id)
	return member.character if member != null else null


# Only elders and adults teach, and only from well above the young.
func _can_teach(member: FamilyMember) -> bool:
	if member.role != FamilyMember.Role.ADULT and not member.is_elder():
		return false
	var best_youth := 0
	for relative in state.family:
		if relative.role == FamilyMember.Role.YOUTH:
			best_youth = maxi(best_youth, Unlocks.progress_of(relative.character))
	return Unlocks.progress_of(member.character) >= best_youth + _tasks.teach_min_stages_above


# A game that has begun always has its relatives. They are made once and
# saved with the game.
func _ensure_family() -> void:
	if not state.begun or not state.family.is_empty():
		return
	var generator := FamilyGenerator.new(_family_rules, _names, _table, _family_dice)
	state.family = generator.generate([state.character.name])
	_elders.name_elders(state.family)


func _new_state() -> GameState:
	var fresh := GameState.new()
	fresh.character.name = DEFAULT_NAME
	fresh.family_name = DEFAULT_FAMILY_NAME
	fresh.stones = _tasks.start_stones
	fresh.vein_level = _tasks.start_vein_level
	fresh.fields_level = _tasks.start_fields_level
	fresh.debt = _event_rules.debt
	return fresh
