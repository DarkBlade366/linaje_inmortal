class_name Playthrough
extends RefCounted
## One whole game played by an [AutoPlayer] with the real rules: sessions at
## the hours of the profile, the game closed in between.

const HOUR := 3600.0
const DECIDE_EVERY := 60.0
const PLAIN_STEP := 10.0

var game: Game
var clock: SimClock
var player: AutoPlayer
var result: PlaythroughResult

var _profile: PlayerProfile
var _began: float = 0.0
# Realm each relative stood in at the last look, and when they entered the
# realm they stand in now (-1 when they were already in it at the start).
var _kin_realm: Dictionary[int, int] = {}
var _kin_entered: Dictionary[int, float] = {}
var _cultivation: Cultivation


func _init(book: RuleBook, profile: PlayerProfile, seed_number: int) -> void:
	_profile = profile
	_cultivation = Cultivation.new(book.table, book.rules)
	clock = SimClock.new()
	clock.pass_seconds(profile.session_hours[0] * HOUR)
	_began = clock.now()
	game = book.new_game(clock, SeededDice.new(seed_number), SeededDice.new(seed_number * 7919 + 1), SeededDice.new(seed_number * 104729 + 2), SeededDice.new(seed_number * 32452843 + 4), SeededDice.new(seed_number * 49979687 + 5))
	game.start()
	result = PlaythroughResult.new()
	result.profile = profile.name
	result.seed_number = seed_number
	result.flame_start = _mean_flame()
	result.stage_hours[1] = 0.0
	player = AutoPlayer.new(game, profile, result, SeededDice.new(seed_number * 15485863 + 3))
	player.before_breakthrough = _note


## Plays until the chapter closes (or, when the profile wants to go further,
## until the ninth stage of that realm is full), or for that many days at most.
func run(max_days: float = 30.0) -> PlaythroughResult:
	var session := 0
	while not is_over() and _hours() < max_days * 24.0:
		play_session()
		if is_over():
			break
		session += 1
		stay_away(_seconds_until(_profile.session_hours[session % _profile.session_hours.size()]))
	_close()
	return result


## True when the game has gone as far as the profile wants.
func is_over() -> bool:
	if _profile.until_realm <= 0:
		return game.is_chapter_closed()
	return result.realm_peak_hours.has(_profile.until_realm)


## The player opens the game, plays for as long as the profile says, and
## closes it.
func play_session() -> void:
	_decide()
	var total := _profile.session_minutes * 60.0
	var guided := minf(_profile.guided_minutes * 60.0, total) if _profile.guided != PlayerProfile.Guided.NONE else 0.0
	var played := 0.0
	var since_decision := 0.0
	while played < total - 0.000001:
		var circuit := game.session.circuit()
		var guiding := played < guided and circuit != null
		var step := minf(circuit.seconds_between_points if guiding else PLAIN_STEP, total - played)
		if guiding and _profile.guided == PlayerProfile.Guided.CALM:
			game.session.hold(step)
		_tick(step)
		if guiding and _profile.guided == PlayerProfile.Guided.ACTIVE:
			player.beat()
		played += step
		since_decision += step
		if since_decision >= DECIDE_EVERY:
			since_decision = 0.0
			_decide()
	game.session.stop_circulating()
	_decide()
	game.save_now()


## The game stays closed for that long, and catches up on coming back.
func stay_away(seconds: float) -> void:
	if seconds <= 0.0:
		return
	clock.pass_seconds(seconds)
	var summary := game.resume()
	result.hours_counted += summary.seconds_counted / HOUR
	result.hours_lost += summary.seconds_lost / HOUR
	_count(summary.family)
	_note()


func _tick(seconds: float) -> void:
	clock.pass_seconds(seconds)
	var report := game.tick(seconds)
	result.hours_played += seconds / HOUR
	result.hours_counted += seconds / HOUR
	_count(report.family)
	_note()


func _count(family: FamilyAdvance) -> void:
	result.stones_earned += family.stones
	result.herbs_earned += family.herbs
	result.roots_found += family.roots
	result.injuries += family.injured.size()


# The player looks at the game and acts; what the elders think is written
# down here, where it can change, and not at every instant.
func _decide() -> void:
	player.decide()
	_note()
	for count in range(1, _obeying() + 1):
		if not result.obeyed_hours.has(count):
			result.obeyed_hours[count] = _hours()


# Writes down the moments the game reaches for the first time.
func _note() -> void:
	var state := game.state
	var now := _hours()
	if state.character.realm_order == 1:
		for stage in range(2, state.character.stage + 1):
			if not result.stage_hours.has(stage):
				result.stage_hours[stage] = now
		if result.peak_hours < 0.0 and game.is_at_realm_peak():
			result.peak_hours = now
			result.stones_at_peak = state.stones
			result.roots_at_peak = state.roots
			result.debt_at_peak = state.debt
			result.earned_at_peak = result.stones_earned
			result.foundation = state.character.foundation()
			result.kin_at_peak = game.breakthrough_requests().size()
	if result.first_attempt_hours < 0.0 and result.attempts > 0:
		result.first_attempt_hours = now
	if result.breakthrough_hours < 0.0 and state.character.realm_order > 1:
		result.breakthrough_hours = now
	if result.settled_hours < 0.0 and state.shen_settled:
		result.settled_hours = now
	if result.closed_hours < 0.0 and game.is_chapter_closed():
		result.closed_hours = now
	var realm := state.character.realm_order
	if not result.realm_hours.has(realm):
		result.realm_hours[realm] = now
	if not result.realm_peak_hours.has(realm) and game.is_at_realm_peak():
		result.realm_peak_hours[realm] = now
	_note_kin(now)


# Writes down when relatives enter a realm and how long the ones who started
# a realm under the eyes of the simulation took to fill it.
func _note_kin(now: float) -> void:
	for member in game.state.family:
		if not member.cultivates:
			continue
		var character := member.character
		var realm := character.realm_order
		var known := _kin_realm.has(member.id)
		if not known or _kin_realm[member.id] != realm:
			# Those already in a realm at the first look did not start it here.
			_kin_entered[member.id] = now if known or now > 0.0 else -1.0
			_kin_realm[member.id] = realm
			if known and member.role != FamilyMember.Role.GREAT_UNCLE and not result.kin_realm_hours.has(realm):
				result.kin_realm_hours[realm] = now
		var entered: float = _kin_entered[member.id]
		if entered >= 0.0 and _cultivation.is_at_realm_peak(character):
			var key := realm * 100 + member.id
			if not result.kin_fill_hours.has(key):
				result.kin_fill_hours[key] = now - entered


func _close() -> void:
	var state := game.state
	_note()
	result.finished = game.is_chapter_closed()
	result.hours_elapsed = _hours()
	result.stones_left = state.stones
	result.herbs_left = state.herbs
	result.authority = game.authority().total()
	result.elders_obeying = _obeying()
	result.flame_end = _mean_flame()
	result.player_flame = state.character.flame
	_count_kin_level()


func _count_kin_level() -> void:
	var sum := 0.0
	var count := 0
	for member in game.state.family:
		if member.role == FamilyMember.Role.GREAT_UNCLE:
			result.great_uncle_level = Unlocks.progress_of(member.character)
		if not member.cultivates or member.role == FamilyMember.Role.GREAT_UNCLE:
			continue
		var level := (member.character.realm_order - 1) * RealmDef.STAGES_PER_REALM + member.character.stage
		result.kin_best_stage = maxi(result.kin_best_stage, level)
		sum += level
		count += 1
	result.kin_stage_mean = sum / count if count > 0 else 0.0


func _obeying() -> int:
	var count := 0
	for member in game.state.family:
		if member.is_elder() and game.elder_standing(member.id) == Elders.Standing.OBEYS:
			count += 1
	return count


func _mean_flame() -> float:
	var sum := 0.0
	var count := 0
	for member in game.state.family:
		if member.cultivates:
			sum += member.character.flame
			count += 1
	return sum / count if count > 0 else 0.0


func _hours() -> float:
	return (clock.now() - _began) / HOUR


# Seconds from now to the next time the clock shows that hour of the day.
func _seconds_until(hour: float) -> float:
	var wait := hour - clock.hour_of_day()
	if wait <= 0.000001:
		wait += 24.0
	return wait * HOUR
