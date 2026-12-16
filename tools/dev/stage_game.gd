extends SceneTree
## Development only: makes a game that has lived up to just before a stage of
## the first realm, to try that stage by hand. The automatic player of the
## simulation plays the real rules from the start (tasks, buildings, events,
## the story) until the player stands at the stage before, a few seconds from
## the next one. Every lesson of the guide spark up to there is taken as
## heard, so on opening the game the next stage comes live: its panel, its
## moment of the story, what opens and what the spark says of it.
##
## The game is written to its own folder of saves, never to the real slots.
## For the first stage the folder is left empty: the game opens as a new one,
## from the title. Use tools/dev/etapa.sh, which makes it and opens the game on it:
##   tools/dev/etapa.sh 3
## Or by hand:
##   godot --headless --path . -s tools/dev/stage_game.gd -- --stage=3 [--seed=7] [--profile=steady] [--folder=user://prueba_etapa/]

const HOUR := 3600.0
## Seconds of play the player is left from the next stage.
const SECONDS_TO_GO := 30.0
## Times a run that goes past the stage is played again with another seed.
const ATTEMPTS := 6
## Away, time passes in pieces this long, so a rise is seen when it happens.
const AWAY_PIECE := 600.0
## How much of the stage before is lived before the game is handed over.
const LIVED_SHARE := 0.9
const DEFAULT_FOLDER := "user://prueba_etapa/"
const MAX_DAYS := 60.0


func _initialize() -> void:
	var options := _options()
	var stage := int(options.get("stage", "0"))
	if stage < 1 or stage > RealmDef.STAGES_PER_REALM:
		printerr("Usage: --stage=1..%d [--seed=N] [--profile=occasional|steady|dedicated] [--folder=user://...]" % RealmDef.STAGES_PER_REALM)
		quit(1)
		return
	var folder := String(options.get("folder", DEFAULT_FOLDER))
	if not folder.begins_with("user://prueba"):
		printerr("The folder must be a user://prueba... one: the real saves are never touched.")
		quit(1)
		return
	var profile := PlayerProfile.by_name(String(options.get("profile", "steady")))
	if profile == null:
		printerr("Unknown profile")
		quit(1)
		return
	if stage == 1:
		# The first stage is the start itself: an empty folder, so the game
		# opens on the title, the names, the story and the whole opening.
		_clear(folder)
		print("STAGE GAME READY: a new game from the title, in %s" % folder)
		quit(0)
		return
	var made := make(stage, int(options.get("seed", "7")), profile)
	if made == null:
		quit(1)
		return
	if not _write(made, folder):
		quit(1)
		return
	print("STAGE GAME READY: stage %d of %s, %d stones, %d herbs, %d roots, %d relatives at work, in %s" % [
		made.character.stage + (0 if stage == 1 else 1), made.family_name, roundi(made.stones), roundi(made.herbs), made.roots, made.family.filter(func(m: FamilyMember) -> bool: return m.is_working()).size(), folder])
	quit(0)


## The state of a game played up to a few seconds before [param stage]
## (2 to 9). The automatic player opens the game at its hours and also each
## time a stage rises, so every stage before was lived (tasks given, events
## answered). A run that overshoots is played again with another seed.
static func make(stage: int, seed_number: int, profile: PlayerProfile) -> GameState:
	var book := RuleBook.load_all()
	if not book.errors.is_empty():
		printerr("\n".join(book.errors))
		return null
	var target := stage - 1
	var run: Playthrough = null
	for attempt in range(ATTEMPTS):
		run = Playthrough.new(book, profile, seed_number + attempt * 1000)
		if _play_to(run, profile, target, book.table):
			break
	var game := run.game
	var state := game.state
	if Unlocks.progress_of(state.character) < target:
		printerr("The automatic player did not reach stage %d in %d days" % [target, MAX_DAYS])
		return null
	if Unlocks.progress_of(state.character) > target:
		printerr("Warning: every run went past stage %d; the game is set back to it" % target)
	# Exactly at the stage before, a few seconds from the next one, healthy
	# and without a bath running, every moment of the story read.
	state.character.stage = target
	state.character.injury_seconds_left = 0.0
	state.bath_seconds_left = 0.0
	state.progress_peak = target
	for id in game.unread_moments().duplicate():
		game.moment_read(id)
	var cost := book.table.realm(1).stage(target).qi_cost
	state.character.qi = maxf(cost - game.session.qi_per_hour() * SECONDS_TO_GO / HOUR, 0.0)
	_hear_up_to(state, book, target)
	# What the notices told along the way was seen then.
	for notice in state.notices:
		notice.read = true
		notice.popped = true
	# The real game counts time from now on, not from the simulated days.
	state.saved_at = Time.get_unix_time_from_system()
	state.character.pace = 1.0
	return state


# Plays until the player stands at [param target] with most of it lived
# ([constant LIVED_SHARE] of its qi); false when it went past it or ran out of
# days. Away, time passes in short pieces, shorter near the end of the stage,
# and the player comes back as soon as a stage rises.
static func _play_to(run: Playthrough, profile: PlayerProfile, target: int, table: RealmTable) -> bool:
	var state := run.game.state
	var cost := table.realm(1).stage(target).qi_cost
	var lived := func() -> bool:
		return Unlocks.progress_of(state.character) == target and state.character.qi >= cost * LIVED_SHARE
	var began := run.clock.now()
	var session := 0
	while not lived.call() and Unlocks.progress_of(state.character) <= target \
			and run.clock.now() - began < MAX_DAYS * 24.0 * HOUR:
		run.play_session()
		session += 1
		var at := Unlocks.progress_of(state.character)
		var wait := _until(run, profile, session)
		while wait > 0.0 and Unlocks.progress_of(state.character) == at and not lived.call():
			var piece := minf(wait, AWAY_PIECE)
			if at == target:
				var per_second := maxf(run.game.session.qi_per_hour() / HOUR, 0.000001)
				piece = minf(piece, maxf((cost * LIVED_SHARE - state.character.qi) / per_second, 1.0))
			run.stay_away(piece)
			wait -= piece
	return Unlocks.progress_of(state.character) == target


# What the spark told up to here is taken as heard: the opening, what opened
# before the stage, and what came with it (a first visit, the first event, the
# first injury, the stream) when it could have come already. What belongs to
# the stage to try, or has not happened (a relative asking, the duel, a
# breakthrough), is still to come.
static func _hear_up_to(state: GameState, book: RuleBook, peak: int) -> void:
	var lessons := GuideLessons.load_from_file("res://data/guide.json")
	var opens := func(feature: Unlocks.Feature) -> bool: return book.rules.unlock_progress[feature] <= peak
	var moment := func(id: String) -> bool: return book.chapter.moment_stages.get(id, 99) <= peak
	var came: Dictionary[String, bool] = {
		"start": true, "old_game": true,
		"enter:hall": opens.call(Unlocks.Feature.HALL),
		"enter:valley": opens.call(Unlocks.Feature.EVENTS),
		"enter:storage": opens.call(Unlocks.Feature.EVENTS),
		"event": opens.call(Unlocks.Feature.EVENTS),
		"task_grid": opens.call(Unlocks.Feature.TASKS),
		"injury": opens.call(Unlocks.Feature.TASKS),
		"tab:dealing": opens.call(Unlocks.Feature.ELDERS),
		"pact_shown": opens.call(Unlocks.Feature.ELDERS),
		"hall_repaired": state.hall_repaired,
		"story_moment": moment.call("uncles_challenge"),
		"stream": moment.call("stream"),
	}
	state.guide_begun = true
	state.guide_peak = peak
	state.lessons_waiting.clear()
	state.lessons_seen.clear()
	for id in lessons.order:
		var when := lessons.lesson(id).when
		# A lesson of a chain comes with its head: the opening, or a stage's tour.
		if when == "chain":
			when = lessons.lesson(lessons.head_of(id)).when
		var heard := bool(came.get(when, false))
		if when.begins_with("open:"):
			var feature := Unlocks.KEYS.find(when.trim_prefix("open:"))
			heard = feature >= 0 and book.rules.unlock_progress[feature] <= peak
		if heard:
			state.lessons_seen.append(id)


static func _until(run: Playthrough, profile: PlayerProfile, session: int) -> float:
	var hour := profile.session_hours[session % profile.session_hours.size()]
	var now_hour := fmod(run.clock.now() / HOUR, 24.0)
	var wait := hour - now_hour
	if wait <= 0.0:
		wait += 24.0
	return wait * HOUR


static func _write(state: GameState, folder: String) -> bool:
	_clear(folder)
	var slots := SaveSlots.new(folder)
	var store := slots.store(1)
	if store == null or not store.save(state):
		printerr("The game could not be written to %s" % folder)
		return false
	return true


# Empties a folder of saves made by this tool, whatever it holds.
static func _clear(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for sub in dir.get_directories():
		_clear(folder.path_join(sub))
		dir.remove(sub)
	for file in dir.get_files():
		dir.remove(file)


func _options() -> Dictionary:
	var out := {}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--") and argument.contains("="):
			var parts := argument.trim_prefix("--").split("=", true, 1)
			out[parts[0]] = parts[1]
	return out
