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
const SECONDS_TO_GO := 20.0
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
## (2 to 9).
static func make(stage: int, seed_number: int, profile: PlayerProfile) -> GameState:
	var book := RuleBook.load_all()
	if not book.errors.is_empty():
		printerr("\n".join(book.errors))
		return null
	var run := Playthrough.new(book, profile, seed_number)
	var game := run.game
	var state := game.state
	if stage > 1:
		var session := 0
		var began := run.clock.now()
		while Unlocks.progress_of(state.character) < stage - 1 and run.clock.now() - began < MAX_DAYS * 24.0 * HOUR:
			run.play_session()
			if Unlocks.progress_of(state.character) >= stage - 1:
				break
			session += 1
			run.stay_away(_until(run, profile, session))
		if Unlocks.progress_of(state.character) < stage - 1:
			printerr("The automatic player did not reach stage %d in %d days" % [stage - 1, MAX_DAYS])
			return null
		# Exactly at the stage before, a few seconds from the next one, healthy
		# and without a bath running, every moment of the story read.
		state.character.stage = stage - 1
		state.character.injury_seconds_left = 0.0
		state.bath_seconds_left = 0.0
		state.progress_peak = stage - 1
		for id in game.unread_moments().duplicate():
			game.moment_read(id)
		var cost := book.table.realm(1).stage(stage - 1).qi_cost
		state.character.qi = maxf(cost - game.session.qi_per_hour() * SECONDS_TO_GO / HOUR, 0.0)
	_hear_up_to(state, book.rules)
	# What the notices told along the way was seen then.
	for notice in state.notices:
		notice.read = true
		notice.popped = true
	# The real game counts time from now on, not from the simulated days.
	state.saved_at = Time.get_unix_time_from_system()
	state.character.pace = 1.0
	return state


# Every lesson of the spark up to here is taken as heard, the greeting of an
# old game too: only what the next stage brings is told.
static func _hear_up_to(state: GameState, rules: GameRules) -> void:
	var lessons := GuideLessons.load_from_file("res://data/guide.json")
	var book := GuideBook.new(lessons, state)
	state.guide_begun = false
	book.begin_old_game(rules, Unlocks.peak_of(state))
	for id in state.lessons_waiting.duplicate():
		book.done(id)
	state.lessons_waiting.clear()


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
