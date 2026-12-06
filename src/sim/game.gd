class_name Game
extends RefCounted
## The whole game without its screen: starting, passing time, acting, saving.
## The screen only shows what this says and forwards what the player does.

const AUTOSAVE_SECONDS := 30.0
## Names a game carries until the player chooses their own.
const DEFAULT_FAMILY_NAME := "Li"
const DEFAULT_NAME := "Wei"

var state: GameState
var session: Session
## Development only: game time runs this many times faster than real time.
var time_scale: float = 1.0

var _table: RealmTable
var _rules: GameRules
var _store: SaveStore
var _clock: Clock
var _dice: Dice
var _cultivation: Cultivation
var _breakthrough: Breakthrough
var _offline: OfflineProgress
var _blocked: bool = false
var _seconds_since_save: float = 0.0


func _init(table: RealmTable, rules: GameRules, store: SaveStore, clock: Clock, dice: Dice) -> void:
	_table = table
	_rules = rules
	_store = store
	_clock = clock
	_dice = dice
	_cultivation = Cultivation.new(table, rules)
	_breakthrough = Breakthrough.new(table, rules, dice)
	_offline = OfflineProgress.new(_cultivation, rules)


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
			report.summary = _offline.apply(state, _clock.now())
		else:
			report.status = StartReport.Status.NEW_GAME
	else:
		var damaged := loaded.status == LoadResult.Status.CORRUPT
		report.status = StartReport.Status.STARTED_OVER if damaged else StartReport.Status.NEW_GAME
		_use(_new_state())
	save_now()
	return report


## Marks the game as not begun: the player still has to choose the names and
## see the opening. Until [method begin], closing the game loses nothing and
## coming back counts no time.
func wait_for_beginning() -> void:
	if _blocked:
		return
	state.begun = false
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
	return save_now()


## True when the save belongs to a newer game: nothing is played or written.
func is_blocked() -> bool:
	return _blocked


## True when the character reached a realm that has no content yet.
func is_content_finished() -> bool:
	return _cultivation.stage_cost(state.character) == 0


func is_at_realm_peak() -> bool:
	return _cultivation.is_at_realm_peak(state.character)


func stage_cost() -> int:
	return _cultivation.stage_cost(state.character)


## One frame of play. Saves on its own every so often, and right away when a
## stage rises or an injury heals.
func tick(real_seconds: float) -> TickReport:
	var report := TickReport.new()
	if _blocked or real_seconds <= 0.0:
		return report
	report.advance = session.advance(real_seconds * maxf(time_scale, 0.0))
	_seconds_since_save += real_seconds
	var something_happened := report.advance.stages_gained > 0 or report.advance.injury_ended
	if something_happened or _seconds_since_save >= AUTOSAVE_SECONDS:
		report.saved = save_now()
	return report


func breakthrough_refusal() -> BreakthroughResult.Refusal:
	return _breakthrough.refusal_for(state.character)


func breakthrough_chance() -> BreakthroughChance:
	return _breakthrough.chance_for(state.character)


## Attempts the breakthrough and saves the outcome in the same instant, so
## closing the game cannot undo it.
func attempt_breakthrough() -> BreakthroughResult:
	if _blocked:
		var refused := BreakthroughResult.new()
		refused.refusal = BreakthroughResult.Refusal.NOT_AT_REALM_PEAK
		return refused
	var result := _breakthrough.attempt(state.character)
	if result.was_attempted():
		session.stop_circulating()
		save_now()
	return result


## Writes the game now. Call it when the game goes to the background or closes.
func save_now() -> bool:
	if _blocked:
		return false
	state.saved_at = _clock.now()
	_seconds_since_save = 0.0
	return _store.save(state)


## The game came back from the background, where phones stop it: catches up
## with the time since the last save, the same way a fresh start does. Call
## it only after a pause that saved; while the game runs that time is already
## counted by [method tick].
func resume() -> ReturnSummary:
	if _blocked:
		return ReturnSummary.new()
	var summary := _offline.apply(state, _clock.now())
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
	save_now()


func _use(game_state: GameState) -> void:
	state = game_state
	session = Session.new(state, _table, _rules, _clock)
	_seconds_since_save = 0.0


func _new_state() -> GameState:
	var fresh := GameState.new()
	fresh.character.name = DEFAULT_NAME
	fresh.family_name = DEFAULT_FAMILY_NAME
	return fresh
