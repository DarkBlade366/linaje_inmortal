class_name OfflineProgress
extends RefCounted
## Catches the game up with the time it spent closed.
##
## It does not have rules of its own: it measures the absence and hands it to
## [method Cultivation.advance], the same rule used while playing.

var _cultivation: Cultivation
var _family: FamilyCultivation
var _rules: GameRules
var _buildings: BuildingRules


func _init(cultivation: Cultivation, family: FamilyCultivation, rules: GameRules, buildings: BuildingRules = null) -> void:
	_buildings = buildings
	_cultivation = cultivation
	_family = family
	_rules = rules


## The moment a save written at [param now] keeps. A clock put back a little
## (less than the cap) does not move it back: otherwise the time would count
## again once the clock is set right. Put back by more than the cap, the clock
## is taken as it is, since going back and forth then gives no more than
## the cap that any return gives.
func save_moment(state: GameState, now: float) -> float:
	if now < state.saved_at and state.saved_at - now <= _rules.offline_cap_seconds:
		return state.saved_at
	return now


## Applies the time between the last save and [param now] to the game, and
## moves the save moment to [param now] so the same time is never counted twice.
## [param on_stage_risen] is called at every stage the player rises.
func apply(state: GameState, now: float, today: String = "", on_stage_risen: Callable = Callable()) -> ReturnSummary:
	var summary := ReturnSummary.new()
	var is_new_game := state.saved_at <= 0.0
	var elapsed := 0.0 if is_new_game else now - state.saved_at
	state.saved_at = save_moment(state, now)
	if elapsed < 0.0:
		summary.clock_went_back = true
		return summary
	summary.seconds_away = elapsed
	summary.seconds_counted = minf(elapsed, _rules.offline_cap_seconds)
	summary.seconds_lost = elapsed - summary.seconds_counted
	summary.worth_showing = elapsed >= _rules.offline_min_seconds_for_summary
	var multiplier := _buildings.qi_multiplier(state) if _buildings != null else 1.0
	multiplier *= state.tide_multiplier
	# A bath taken before leaving keeps working for as long as it lasts.
	var bathed := minf(state.bath_seconds_left, summary.seconds_counted)
	var in_bath := _cultivation.advance(state.character, bathed, 0.0, 0.0, multiplier * (1.0 + state.bath_bonus), on_stage_risen)
	var advanced := _cultivation.advance(state.character, summary.seconds_counted - bathed, 0.0, 0.0, multiplier, on_stage_risen)
	advanced.injury_ended = advanced.injury_ended or in_bath.injury_ended
	state.bath_seconds_left = maxf(state.bath_seconds_left - elapsed, 0.0)
	summary.qi_gained = advanced.qi_gained + in_bath.qi_gained
	summary.stages_gained = advanced.stages_gained + in_bath.stages_gained
	# Injuries heal on real time, also during the hours that gather no qi.
	var healed_while_lost := _cultivation.rest(state.character, summary.seconds_lost)
	summary.injury_ended = advanced.injury_ended or healed_while_lost
	# The relatives live under the same cap and heal on the same real time.
	summary.family = _family.advance_all(state, summary.seconds_counted, today)
	summary.family.injuries_ended += _family.rest_all(state.family, summary.seconds_lost)
	# The impulse of guided cultivation fades while away and gives no bonus.
	# A held full bar stays full: its hour runs only with the game open.
	var faded := elapsed / _rules.circulation.decay_seconds_per_point
	var floor_left := _rules.circulation.max_impulse if state.circulation.held else 0.0
	state.circulation.impulse = maxf(state.circulation.impulse - faded, minf(floor_left, state.circulation.impulse))
	return summary
