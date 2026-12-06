class_name OfflineProgress
extends RefCounted
## Catches the game up with the time it spent closed.
##
## It does not have rules of its own: it measures the absence and hands it to
## [method Cultivation.advance], the same rule used while playing.

var _cultivation: Cultivation
var _rules: GameRules


func _init(cultivation: Cultivation, rules: GameRules) -> void:
	_cultivation = cultivation
	_rules = rules


## Applies the time between the last save and [param now] to the game, and
## moves the save moment to [param now] so the same time is never counted twice.
func apply(state: GameState, now: float) -> ReturnSummary:
	var summary := ReturnSummary.new()
	var is_new_game := state.saved_at <= 0.0
	var elapsed := 0.0 if is_new_game else now - state.saved_at
	state.saved_at = now
	if elapsed < 0.0:
		summary.clock_went_back = true
		return summary
	summary.seconds_away = elapsed
	summary.seconds_counted = minf(elapsed, _rules.offline_cap_seconds)
	summary.seconds_lost = elapsed - summary.seconds_counted
	summary.worth_showing = elapsed >= _rules.offline_min_seconds_for_summary
	var advanced := _cultivation.advance(state.character, summary.seconds_counted)
	summary.qi_gained = advanced.qi_gained
	summary.stages_gained = advanced.stages_gained
	# Injuries heal on real time, also during the hours that gather no qi.
	var healed_while_lost := _cultivation.rest(state.character, summary.seconds_lost)
	summary.injury_ended = advanced.injury_ended or healed_while_lost
	# The impulse of guided cultivation fades while away and gives no bonus.
	var faded := elapsed / _rules.circulation.decay_seconds_per_point
	state.circulation.impulse = maxf(state.circulation.impulse - faded, 0.0)
	return summary
