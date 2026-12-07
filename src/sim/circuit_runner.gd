class_name CircuitRunner
extends RefCounted
## Moves the qi pulse around the circuit and decides which point each touch
## belongs to. It always runs on real time, never on accelerated game time.
##
## The pulse reaches one point after another at a steady pace. Each arrival
## is a "beat" that gets judged exactly once: by a touch, or as untouched
## when the pulse leaves the point behind. Untouched points cost no impulse;
## the pulse stops after a few of them in a row.

var _session: Session
var _rules: CirculationRules
var _running: bool = false
var _time: float = 0.0
# The beat waiting to be judged: which point, and when the pulse reaches it.
var _beat_point: int = 0
var _beat_arrival: float = 0.0
var _beat_started: float = 0.0
var _untouched_in_a_row: int = 0


func _init(session: Session, rules: GameRules) -> void:
	_session = session
	_rules = rules.circulation


func is_running() -> bool:
	return _running


## Starts the pulse from the first point. Returns false when guided
## cultivation is not available.
func start() -> bool:
	var circuit := _session.circuit()
	if circuit == null:
		return false
	_session.stop_circulating()
	_running = true
	_time = 0.0
	_beat_point = 0
	_beat_started = 0.0
	_beat_arrival = circuit.seconds_between_points
	_untouched_in_a_row = 0
	return true


func stop() -> void:
	_running = false
	_session.stop_circulating()


## Point the pulse is heading to.
func next_point() -> int:
	return _beat_point


## How far the pulse is on its way to [method next_point]: 0 leaving the
## previous point, 1 arriving. Goes a little over 1 while the point can still
## be touched late.
func progress_to_next_point() -> float:
	var span := _beat_arrival - _beat_started
	if not _running or span <= 0.0:
		return 0.0
	return (_time - _beat_started) / span


## Lets real time pass. Returns the points the pulse left behind untouched.
## The pulse stops by itself after a few points in a row without a touch.
func update(real_seconds: float) -> Array[BeatResult]:
	var missed: Array[BeatResult] = []
	if not _running or real_seconds <= 0.0:
		return missed
	_time += real_seconds
	while _running and _time > _beat_arrival + _rules.good_window_seconds:
		missed.append(_judge(_session.pass_by()))
		_untouched_in_a_row += 1
		if _session.circuit() == null or _untouched_in_a_row >= _rules.untouched_to_stop:
			stop()
	return missed


## The player touched a point. A touch on the wrong point, or far too early,
## is a miss for the point the pulse was heading to. Returns null when the
## pulse is not running.
func tap(point_index: int) -> BeatResult:
	if not _running:
		return null
	_untouched_in_a_row = 0
	if point_index != _beat_point:
		return _judge(_session.miss())
	return _judge(_session.touch(_time - _beat_arrival))


# Closes the current beat and sets up the next one.
func _judge(touch: TouchResult) -> BeatResult:
	var result := BeatResult.new()
	result.point_index = _beat_point
	result.touch = touch
	var circuit := _session.circuit()
	if circuit == null:
		_running = false
		return result
	_beat_point = (_beat_point + 1) % circuit.points
	_beat_started = _beat_arrival
	_beat_arrival += circuit.seconds_between_points
	return result
