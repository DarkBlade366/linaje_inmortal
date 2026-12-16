extends SceneTree
## Audit of the long run through the realms of the mortal plane: plays one
## game with the real rules, like simulate.gd, and watches it as it goes.
##
##   godot --headless --path . -s tools/simulation/realm_audit.gd -- \
##       --profile=steady --seed=1 --until=5 --days=300 --after=20 \
##       --saves=user://prueba_sim_r25/
##
## It prints, as tab-separated lines that start with a tag:
##   ROW    a snapshot at every realm the player enters and every realm peak;
##   KIN    every relative at those moments;
##   SAVE   the size of the save and whether it reads back the same;
##   AWAY   what an absence of 8 hours and of 3 days brings back at that moment;
##   LOCK   contests between the player and relatives of other realms;
##   PROBLEM anything that breaks a rule the game promises;
##   EVENTS the events seen in each realm.
## --after=N keeps playing N days once the last realm is full.
## --saves=folder writes real save files there (and reads them back); it is
## left empty at the end.

const HOUR := 3600.0
const DAY := 86400.0
# Two numbers read back from a save this close are the same number.
const SAME := 1e-9

var _book: RuleBook
var _play: Playthrough
var _folder: String = ""
var _seen_realm: Dictionary[int, bool] = {}
var _seen_peak: Dictionary[int, bool] = {}
var _events_by_realm: Dictionary[int, Dictionary] = {}
var _problems: Dictionary[String, int] = {}
var _events_seen: Dictionary[int, bool] = {}
var _max_flame: float = 0.0
var _probe_count: int = 0


func _init() -> void:
	var options := _options()
	_book = RuleBook.load_all()
	if not _book.errors.is_empty():
		printerr("\n".join(_book.errors))
		quit(1)
		return
	var profile := PlayerProfile.by_name(options.get("profile", "steady"))
	profile.until_realm = int(options.get("until", "5"))
	var seed_number := int(options.get("seed", "1"))
	var days := float(options.get("days", "300"))
	var after := float(options.get("after", "0"))
	_folder = options.get("saves", "")
	_play = Playthrough.new(_book, profile, seed_number)
	_run(profile, days, after)
	_clean_folder()
	quit(0)


func _run(profile: PlayerProfile, days: float, after: float) -> void:
	var session := 0
	var top_reached_at := -1.0
	while _hours() < days * 24.0:
		_play.play_session()
		_watch("session")
		if _play.is_over() and top_reached_at < 0.0:
			top_reached_at = _hours()
			_snapshot("plane_top")
			if after <= 0.0:
				break
		if top_reached_at >= 0.0 and _hours() >= top_reached_at + after * 24.0:
			_snapshot("plane_top_after")
			break
		session += 1
		_play.stay_away(_play._seconds_until(profile.session_hours[session % profile.session_hours.size()]))
		_watch("away")
	_snapshot("end")
	for realm: int in _events_by_realm:
		var parts := PackedStringArray()
		for kind: String in _events_by_realm[realm]:
			parts.append("%s=%d" % [kind, _events_by_realm[realm][kind]])
		print("EVENTS\trealm=%d\t%s" % [realm, " ".join(parts)])
	for key: String in _problems:
		print("PROBLEMSUM\t%d\t%s" % [_problems[key], key])
	print("DONE\tdays=%.2f\tmax_flame=%.3f\tsaves=%d" % [_hours() / 24.0, _max_flame, (_play.game._store as NullStore).saves])


# Looks at the game after each session and each absence.
func _watch(when: String) -> void:
	var game := _play.game
	var state := game.state
	var realm := state.character.realm_order
	for event in state.events:
		if not _events_by_realm.has(realm):
			_events_by_realm[realm] = {}
		# Counted by the event's own identity, so a waiting one counts once.
		var stamp := event.get_instance_id()
		if not _events_seen.has(stamp):
			_events_seen[stamp] = true
			_events_by_realm[realm][event.kind] = _events_by_realm[realm].get(event.kind, 0) + 1
	_check_invariants(when)
	if not _seen_realm.has(realm):
		_seen_realm[realm] = true
		_snapshot("enter_%d" % realm)
	if game.is_at_realm_peak() and not _seen_peak.has(realm):
		_seen_peak[realm] = true
		_snapshot("peak_%d" % realm)


func _check_invariants(when: String) -> void:
	var game := _play.game
	var state := game.state
	for value in [state.stones, state.herbs, state.debt]:
		if is_nan(value) or is_inf(value) or value < -SAME:
			_problem("resource not finite or negative (%s): stones=%s herbs=%s debt=%s" % [when, state.stones, state.herbs, state.debt])
	if state.roots < 0:
		_problem("roots below zero: %d" % state.roots)
	_check_character("player", state.character)
	for member in state.family:
		if member.cultivates:
			_check_character("kin %d" % member.id, member.character)
			_max_flame = maxf(_max_flame, member.character.flame)
	_max_flame = maxf(_max_flame, state.character.flame)
	if game.has_next_realm():
		if game.breakthrough_cost_stones() <= 0.0 or game.breakthrough_cost_roots() <= 0:
			_problem("breakthrough out of realm %d costs nothing" % state.character.realm_order)
	else:
		if game.breakthrough_refusal() == BreakthroughResult.Refusal.NONE:
			_problem("breakthrough offered at the top of the plane")
	for member in game.breakthrough_requests():
		if not game.has_next_realm() and member.character.realm_order >= state.character.realm_order and _book.table.realm(member.character.realm_order + 1) == null:
			_problem("a relative asks for a breakthrough out of the last realm")
		if game.breakthrough_cost_stones(member.id) <= 0.0 or game.breakthrough_cost_roots(member.id) <= 0:
			_problem("a relative's breakthrough out of realm %d costs nothing" % member.character.realm_order)
	_check_locks()


func _check_character(who: String, character: Character) -> void:
	var cost := _play._cultivation.stage_cost(character)
	if cost <= 0:
		_problem("%s stands in realm %d stage %d with no stage cost" % [who.get_slice(" ", 0), character.realm_order, character.stage])
		return
	if is_nan(character.qi) or character.qi < -SAME:
		_problem("%s qi is broken: %s" % [who.get_slice(" ", 0), character.qi])
	if character.qi > cost * (1.0 + SAME) + SAME:
		_problem("%s qi above the stage cost (realm %d stage %d): %s > %d" % [who.get_slice(" ", 0), character.realm_order, character.stage, character.qi, cost])
	if character.realm_qi_solid > character.realm_qi_total + 1e-6:
		_problem("%s solid qi above the total" % who.get_slice(" ", 0))
	if is_nan(character.flame) or character.flame < Character.MIN_FLAME - SAME:
		_problem("%s flame out of bounds: %s" % [who.get_slice(" ", 0), character.flame])
	var report := _book.power.report(character)
	if report.power <= 0:
		_problem("%s power is zero" % who.get_slice(" ", 0))
	if report.bonus > report.ceiling + SAME:
		_problem("%s bonus above the ceiling" % who.get_slice(" ", 0))


# Between characters of different realms the one below never wins more than
# the lock allows.
func _check_locks() -> void:
	var state := _play.game.state
	var me := state.character
	for member in state.family:
		if not member.cultivates or member.character.realm_order == me.realm_order:
			continue
		var them := member.character
		var gap := absi(Unlocks.progress_of(me) - Unlocks.progress_of(them))
		var limit: float = _book.power.realm_lock[clampi(gap - 1, 0, _book.power.realm_lock.size() - 1)]
		var mine := _book.power.contest_chance(me, them)
		var theirs := _book.power.contest_chance(them, me)
		var below_chance := mine if Unlocks.progress_of(me) < Unlocks.progress_of(them) else theirs
		if below_chance > limit + SAME:
			_problem("lock broken: gap %d, below wins %.3f > %.3f" % [gap, below_chance, limit])
		if absf(mine + theirs - 1.0) > 1e-6:
			_problem("contest chances do not add up to 1 between realms: %.4f + %.4f (gap %d)" % [mine, theirs, gap])


func _snapshot(label: String) -> void:
	var game := _play.game
	var state := game.state
	var me := state.character
	var report := game.power_report(Game.PLAYER)
	var authority := game.authority()
	var elders := PackedStringArray()
	for member in state.family:
		if member.is_elder():
			elders.append("%s:%s(d%.0f)" % [FamilyMember.ELDER_KEYS[member.elder], Elders.Standing.keys()[game.elder_standing(member.id)], game.elder_demand(member.id)])
	var flames: Array[float] = []
	var realms: Dictionary[int, int] = {}
	for member in state.family:
		if member.cultivates:
			flames.append(member.character.flame)
			realms[member.character.realm_order] = realms.get(member.character.realm_order, 0) + 1
	var mean := 0.0
	for flame in flames:
		mean += flame
	mean = mean / flames.size() if not flames.is_empty() else 0.0
	print("ROW\t%s\tday=%.2f\trealm=%d\tstage=%d\tqi=%.1f/%d\tflame=%.3f\tfound=%.1f\tpower=%d(base %d body %.0f%%%s lore %.0f%% bonus %.0f%%/ceil %.0f%%)\tstones=%.0f\therbs=%.0f\troots=%d\tpills=%d\tdebt=%.0f\tkin_realms=%s\tkin_flame_mean=%.3f\tkin_flame_max=%.3f\trequests=%d\tauthority=%.0f\telders=%s\tkin_breakthroughs=%d\tattempts=%d\tfamily_power=%d\tchance=%.2f/%.2f(1 pill)" % [
		label, _hours() / 24.0, me.realm_order, me.stage, me.qi, game.stage_cost(), me.flame, me.foundation(),
		report.power, report.base, report.body_share * 100.0, " faded" if report.body_faded else "", report.lore_share * 100.0, report.bonus * 100.0, report.ceiling * 100.0,
		state.stones, state.herbs, state.roots, state.support_pills, state.debt, str(realms), mean, flames.max() if not flames.is_empty() else 0.0,
		game.breakthrough_requests().size(), authority.total(), ",".join(elders), state.kin_breakthroughs, _play.result.attempts, game.family_power(), game.breakthrough_chance(0).total, game.breakthrough_chance(1).total])
	for member in state.family:
		var c := member.character
		var r := game.power_report(member.id)
		print("KIN\t%s\tid=%d\t%s\tcult=%s\ttask=%s\trealm=%d\tstage=%d\tqi=%.0f/%d\tflame=%.3f\tpower=%d\tbody=%.0f%%%s\tlore=%.0f%%\twaiting_days=%d\tfailed=%d\tinjured=%s\tasks=%s" % [
			label, member.id, FamilyMember.ROLE_KEYS[member.role], member.cultivates, FamilyMember.TASK_KEYS[member.task], c.realm_order, c.stage, c.qi, _play._cultivation.stage_cost(c),
			c.flame, r.power, r.body_share * 100.0, " faded" if r.body_faded else "", r.lore_share * 100.0, member.waiting_days, member.failed_breakthroughs, c.is_injured(), game.asks_breakthrough(member)])
	_check_save(label)
	_probe_away(label)


# Writes the game as the store does, reads it back and writes it again: both
# must say the same. With a folder, also through real files.
func _check_save(label: String) -> void:
	var codec := SaveCodec.new()
	codec.full_foundation_share = _book.rules.circulation.full_foundation_share
	var first := codec.encode(_play.game.state)
	var text := JSON.stringify(first, "\t", false, true)
	var parsed: Variant = JSON.parse_string(text)
	var decoded := codec.decode(parsed)
	var ok := decoded.is_ok()
	var differences := PackedStringArray()
	if ok:
		_compare(first, codec.encode(decoded.state), "", differences)
	var largest := _largest(first, "")
	print("SAVE\t%s\tbytes=%d\tcompact_bytes=%d\tdecoded=%s\tdifferences=%d\t%s\tlargest=%s" % [label, text.to_utf8_buffer().size(), JSON.stringify(first).to_utf8_buffer().size(), ok, differences.size(), "; ".join(differences.slice(0, 4)), largest])
	if not ok:
		_problem("save does not read back at %s: %s" % [label, "; ".join(decoded.errors)])
	elif not differences.is_empty():
		_problem("save reads back different at %s" % label)
	if not _folder.is_empty():
		var store := SaveStore.new(_folder, codec)
		if not store.save(_play.game.state):
			_problem("could not write the save file at %s" % label)
		else:
			var loaded := store.load()
			if not loaded.has_state():
				_problem("save file did not load at %s: %s" % [label, "; ".join(loaded.problems)])


# What an absence of 8 hours and of 3 days gives back from this very moment:
# the second must give exactly what the first does (the cap).
func _probe_away(label: String) -> void:
	if _folder.is_empty():
		return
	var gains: Array[float] = []
	var stages: Array[int] = []
	var counted: Array[float] = []
	var kin_stages: Array[int] = []
	for away in [8.0 * HOUR, 72.0 * HOUR]:
		_probe_count += 1
		var folder := _folder.path_join("probe_%d" % _probe_count)
		var codec := SaveCodec.new()
		var store := SaveStore.new(folder, codec)
		_play.game.state.saved_at = _play.clock.now()
		store.save(_play.game.state)
		var clock := SimClock.new()
		clock.time = _play.clock.now() + away
		var probe := Game.new(_book.table, _book.rules, _book.family, _book.names, _book.tasks, _book.buildings, _book.flame, _book.power, _book.authority, _book.events, _book.chapter, store, clock, SeededDice.new(7), SeededDice.new(11))
		probe.event_dice = SeededDice.new(13)
		var started := probe.start()
		if started.summary == null:
			_problem("the probe did not continue the save at %s (status %d)" % [label, started.status])
			store.erase()
			continue
		gains.append(started.summary.qi_gained)
		stages.append(started.summary.stages_gained)
		counted.append(started.summary.seconds_counted / HOUR)
		var risen := 0
		for count: int in started.summary.family.stages_by_member.values():
			risen += count
		kin_stages.append(risen)
		store.erase()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
	if gains.size() == 2:
		print("AWAY\t%s\tqi_8h=%.0f\tstages_8h=%d\tkin_stages_8h=%d\tqi_72h=%.0f\tcounted_72h=%.2fh\tstage_cost=%d" % [label, gains[0], stages[0], kin_stages[0], gains[1], counted[1], _play.game.stage_cost()])
		if counted[1] > 8.0 + 1e-6:
			_problem("absence counted beyond the 8 hour cap at %s" % label)
		if absf(gains[0] - gains[1]) > 1e-6 * maxf(gains[0], 1.0):
			_problem("3 days away gave other qi than 8 hours at %s: %.3f vs %.3f" % [label, gains[0], gains[1]])


func _compare(a: Variant, b: Variant, path: String, out: PackedStringArray) -> void:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		for key: Variant in a:
			if not (b as Dictionary).has(key):
				out.append("%s/%s missing" % [path, key])
			else:
				_compare(a[key], b[key], "%s/%s" % [path, key], out)
		for key: Variant in b:
			if not (a as Dictionary).has(key):
				out.append("%s/%s added" % [path, key])
		return
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			out.append("%s size %d vs %d" % [path, (a as Array).size(), (b as Array).size()])
			return
		for index in range((a as Array).size()):
			_compare(a[index], b[index], "%s[%d]" % [path, index], out)
		return
	var numbers := [TYPE_INT, TYPE_FLOAT]
	if numbers.has(typeof(a)) and numbers.has(typeof(b)):
		if absf(float(a) - float(b)) > SAME * maxf(1.0, absf(float(a))):
			out.append("%s %s vs %s" % [path, a, b])
		return
	if a != b:
		out.append("%s %s vs %s" % [path, str(a).left(40), str(b).left(40)])


# The largest number kept anywhere in the save, and where.
func _largest(data: Variant, path: String) -> String:
	var best := [0.0, ""]
	_largest_into(data, path, best)
	return "%s=%s" % [best[1], String.num(best[0], 3)]


func _largest_into(data: Variant, path: String, best: Array) -> void:
	match typeof(data):
		TYPE_DICTIONARY:
			for key: Variant in data:
				if str(key) == "saved_at":
					continue
				_largest_into(data[key], "%s/%s" % [path, key], best)
		TYPE_ARRAY:
			for index in range((data as Array).size()):
				_largest_into(data[index], "%s[]" % path, best)
		TYPE_INT, TYPE_FLOAT:
			if absf(float(data)) > best[0]:
				best[0] = absf(float(data))
				best[1] = path


# Every problem is printed the first three times its kind shows up (the kind
# is the text before the first colon), then only counted.
func _problem(text: String) -> void:
	var kind := text.get_slice(":", 0)
	if _problems.get(kind, 0) < 3:
		print("PROBLEM\tday=%.2f\t%s" % [_hours() / 24.0, text])
	_problems[kind] = _problems.get(kind, 0) + 1


func _clean_folder() -> void:
	if _folder.is_empty():
		return
	var store := SaveStore.new(_folder)
	store.erase()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_folder))


func _hours() -> float:
	return _play._hours()


func _options() -> Dictionary:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options
