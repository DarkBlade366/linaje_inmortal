class_name Session
extends RefCounted
## A game being played: the one place where time passes and the player acts.
##
## Guided cultivation changes the qi speed continuously (the impulse fades),
## so [method advance] cuts time at every moment the speed rule changes (the
## impulse runs out or stops being strong, the full bonus of the day is used
## up, an injury heals) and treats each piece exactly. One step of an hour and 3,600 steps of a second
## give the same result.

# Differences below this are rounding noise.
const EPSILON := 0.000000001

var state: GameState
## Called with the character at every stage risen, the moment it rises: the
## game rolls the streak of the new stage there.
var on_stage_risen: Callable = Callable()

var _rules: GameRules
var _table: RealmTable
var _cultivation: Cultivation
var _clock: Clock
var _buildings: BuildingRules
# Touches of the lap in progress. Not saved: a lap does not survive a restart.
var _lap_touches: int = 0
var _lap_hits: int = 0
# Qi overflowed by touches, waiting for the next moment of time. Not saved:
# the next frame takes it.
var _overflow_waiting: float = 0.0


func _init(game_state: GameState, table: RealmTable, rules: GameRules, clock: Clock, buildings: BuildingRules = null) -> void:
	_buildings = buildings
	state = game_state
	_table = table
	_rules = rules
	_clock = clock
	_cultivation = Cultivation.new(table, rules)
	if rules.circulation.full_foundation_share > 0.0:
		state.character.solid_worth = 1.0 / rules.circulation.full_foundation_share


## Circuit of guided cultivation for the character's stage, or null when
## there is none: guided cultivation has not opened yet, or the character
## cannot cultivate (a realm without content).
func circuit() -> CircuitDef:
	if not _rules.is_open(Unlocks.Feature.GUIDED_CULTIVATION, state):
		return null
	if _cultivation.stage_cost(state.character) == 0:
		return null
	return _rules.circulation.circuit_for_stage(state.character.stage)


## Extra qi share guided cultivation is giving right now: 0.5 means +50 %.
func bonus_now() -> float:
	return _bonus_cap() * state.circulation.impulse / _rules.circulation.max_impulse


func qi_per_hour() -> float:
	return _cultivation.qi_per_hour(state.character, bonus_now(), _multiplier())


## Lets [param seconds] pass with the game open.
func advance(seconds: float) -> AdvanceResult:
	var total := AdvanceResult.new()
	if _overflow_waiting > 0.0:
		total.overflow_qi = _cultivation.add_qi(state.character, _overflow_waiting, true, total, on_stage_risen)
		_overflow_waiting = 0.0
	if seconds <= 0.0:
		return total
	_start_new_day_if_needed()
	var rules := _rules.circulation
	var circulation := state.circulation
	var left := seconds
	while left > EPSILON:
		_snap(circulation, rules)
		var piece := left
		if state.character.is_injured():
			piece = minf(piece, state.character.injury_seconds_left)
		var bathing := state.bath_seconds_left > 0.0
		if bathing:
			piece = minf(piece, state.bath_seconds_left)
		var has_impulse := circulation.impulse > 0.0
		var is_solid := circulation.impulse > rules.solid_impulse
		if has_impulse:
			piece = minf(piece, circulation.impulse * rules.decay_seconds_per_point)
			if is_solid:
				piece = minf(piece, (circulation.impulse - rules.solid_impulse) * rules.decay_seconds_per_point)
			if circulation.active_seconds_today < rules.full_bonus_seconds_per_day:
				piece = minf(piece, rules.full_bonus_seconds_per_day - circulation.active_seconds_today)
		var faded := piece / rules.decay_seconds_per_point if has_impulse else 0.0
		var average_impulse := circulation.impulse - faded / 2.0
		var bonus := _bonus_cap() * average_impulse / rules.max_impulse
		var piece_result := _cultivation.advance(state.character, piece, bonus, is_solid, _multiplier(), on_stage_risen)
		total.qi_gained += piece_result.qi_gained
		total.stages_gained += piece_result.stages_gained
		total.injury_ended = total.injury_ended or piece_result.injury_ended
		if has_impulse:
			circulation.impulse = maxf(circulation.impulse - faded, 0.0)
			circulation.active_seconds_today += piece
		if bathing:
			state.bath_seconds_left = maxf(state.bath_seconds_left - piece, 0.0)
			if state.bath_seconds_left < EPSILON:
				state.bath_seconds_left = 0.0
		left -= piece
	_snap(circulation, rules)
	return total


## The player touched a point of the circuit, [param offset_seconds] away
## from the exact moment (early or late).
func touch(offset_seconds: float) -> TouchResult:
	var rules := _rules.circulation
	var distance := absf(offset_seconds)
	if distance <= rules.perfect_window_seconds:
		return _count_touch(TouchResult.Judgment.PERFECT, rules.impulse_perfect)
	if distance <= rules.good_window_seconds:
		return _count_touch(TouchResult.Judgment.GOOD, rules.impulse_good)
	return miss()


## The pulse went through a point and the player did not touch it in time.
func miss() -> TouchResult:
	return _count_touch(TouchResult.Judgment.MISS, -_rules.circulation.impulse_miss)


## The pulse went by a point and the player did not touch it: no impulse is
## lost, but the point counts in the lap as not hit.
func pass_by() -> TouchResult:
	return _count_touch(TouchResult.Judgment.UNTOUCHED, 0.0)


## Calm mode: holding the finger for [param seconds] fills the impulse up to
## a lower ceiling, with no timing and no laps.
func hold(seconds: float) -> void:
	if seconds <= 0.0 or circuit() == null:
		return
	_start_new_day_if_needed()
	var rules := _rules.circulation
	var circulation := state.circulation
	if circulation.impulse >= rules.calm_max_impulse:
		return
	circulation.impulse = minf(circulation.impulse + rules.calm_fill_per_second * seconds, rules.calm_max_impulse)


## The player stopped circulating: the lap in progress is dropped.
func stop_circulating() -> void:
	_lap_touches = 0
	_lap_hits = 0


func _count_touch(judgment: TouchResult.Judgment, impulse_change: float) -> TouchResult:
	var result := TouchResult.new()
	var current_circuit := circuit()
	if current_circuit == null:
		return result
	_start_new_day_if_needed()
	result.judgment = judgment
	var circulation := state.circulation
	var rules := _rules.circulation
	var excess := circulation.impulse + impulse_change - rules.max_impulse
	circulation.impulse = clampf(circulation.impulse + impulse_change, 0.0, rules.max_impulse)
	if excess > EPSILON:
		result.overflow_qi = _overflow(excess)
		_overflow_waiting += result.overflow_qi
	_lap_touches += 1
	if judgment == TouchResult.Judgment.PERFECT or judgment == TouchResult.Judgment.GOOD:
		_lap_hits += 1
	if _lap_touches >= current_circuit.points:
		result.lap_finished = true
		result.lap_was_good = float(_lap_hits) / float(_lap_touches) >= _rules.circulation.good_lap_ratio - EPSILON
		stop_circulating()
		if result.lap_was_good:
			result.flame_gained = _count_good_lap()
	return result


# Qi overflowed by [param excess] impulse that did not fit in the full bar:
# a share of a whole perfect touch, at the speed of the full bar, halved with
# the bonus after the full-bonus stretch of the day.
func _overflow(excess: float) -> float:
	var rules := _rules.circulation
	var share := excess / rules.impulse_perfect * _bonus_cap() / rules.bonus_first_hour
	var amount := share * rules.overflow_seconds_per_perfect * qi_per_hour() / Cultivation.SECONDS_PER_HOUR
	# At the last stage of the realm only what still fits can overflow.
	var character := state.character
	if character.stage == RealmDef.STAGES_PER_REALM:
		amount = minf(amount, maxf(_cultivation.stage_cost(character) - character.qi - _overflow_waiting, 0.0))
	return amount


# Counts a good lap and returns the flame it gave: the first of the day gives
# the most, then a little every so many laps, up to the daily cap.
func _count_good_lap() -> float:
	var rules := _rules.circulation
	var circulation := state.circulation
	circulation.good_laps_today += 1
	var gain := 0.0
	if circulation.good_laps_today == 1:
		gain = rules.flame_first_good_lap
	elif (circulation.good_laps_today - 1) % rules.extra_laps_per_flame == 0:
		gain = rules.flame_per_extra_laps
	gain = clampf(gain, 0.0, rules.flame_daily_cap - circulation.flame_gained_today)
	if gain < EPSILON:
		return 0.0
	circulation.flame_gained_today += gain
	state.character.flame += gain
	return gain


## What the meditation hall multiplies the player's qi speed by.
func hall_multiplier() -> float:
	return _buildings.qi_multiplier(state) if _buildings != null else 1.0


## What a medicinal bath multiplies the player's qi speed by right now.
func bath_multiplier() -> float:
	return 1.0 + state.bath_bonus if state.bath_seconds_left > 0.0 else 1.0


## What the tide of qi in the valley multiplies everyone's speed by today.
func tide_multiplier() -> float:
	return state.tide_multiplier


# What the family's buildings, a medicinal bath and the tide of the valley do
# to the player's qi speed.
func _multiplier() -> float:
	return hall_multiplier() * bath_multiplier() * tide_multiplier()


func _bonus_cap() -> float:
	var rules := _rules.circulation
	if state.circulation.active_seconds_today < rules.full_bonus_seconds_per_day:
		return rules.bonus_first_hour
	return rules.bonus_after


func _start_new_day_if_needed() -> void:
	var today := _clock.today()
	var circulation := state.circulation
	if circulation.day == today:
		return
	circulation.day = today
	circulation.active_seconds_today = 0.0
	circulation.good_laps_today = 0
	circulation.flame_gained_today = 0.0


# Lands exactly on the values where the rule changes, so rounding noise never
# leaves the impulse a hair above a threshold forever.
func _snap(circulation: CirculationState, rules: CirculationRules) -> void:
	if circulation.impulse < EPSILON:
		circulation.impulse = 0.0
	elif absf(circulation.impulse - rules.solid_impulse) < EPSILON:
		circulation.impulse = rules.solid_impulse
	if absf(circulation.active_seconds_today - rules.full_bonus_seconds_per_day) < EPSILON:
		circulation.active_seconds_today = rules.full_bonus_seconds_per_day
