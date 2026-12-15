extends GutTest
## Phase 11: sound. The stand-in notes, the settings of the device, the board
## every sound goes through, and the moments of the game that are heard.

const FOLDER := "user://test_sound/"
const HOUR := 3600.0

var app: App
var board: SoundBoard
var state: GameState


func before_each() -> void:
	_clear()
	app = null
	board = null


func after_each() -> void:
	if app != null:
		remove_child(app)
		app.free()
	if board != null:
		remove_child(board)
		board.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _board() -> SoundBoard:
	board = SoundBoard.new()
	add_child(board)
	return board


# Opens the game the way a player does, up to the place where it is played.
func _play() -> void:
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.family_dice = SeededDice.new(21)
	app.arguments = DevArguments.new()
	add_child(app)
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	state = app.game.state
	state.event_seconds_left = 100000.0 * HOUR
	app.sound.heard.clear()


# Decides the next rolls of the player's dice.
func _plan(rolls: Array[float]) -> void:
	var dice := app.dice as FixedDice
	dice.rolls = rolls
	dice.rolls_made = 0


func _reach(stage: int) -> void:
	state.character.stage = stage
	app.shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()
	app.sound.heard.clear()


# --- the stand-in notes ----------------------------------------------------------

func test_a_note_lasts_what_it_says() -> void:
	var stream := ToneMaker.make([[440.0, 0.5, 0.5]])
	assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(stream.mix_rate, ToneMaker.RATE)
	assert_false(stream.stereo)
	assert_eq(stream.data.size(), ToneMaker.RATE)
	assert_almost_eq(stream.get_length(), 0.5, 0.001)


func test_notes_follow_one_another() -> void:
	var notes := [[440.0, 0.1, 0.5], [0.0, 0.05, 0.0], [660.0, 0.2, 0.5]]
	assert_almost_eq(ToneMaker.seconds_of(notes), 0.35, 0.000001)
	assert_almost_eq(ToneMaker.make(notes).get_length(), 0.35, 0.001)


func test_a_note_starts_and_ends_in_silence_and_never_clips() -> void:
	var data := ToneMaker.make([[880.0, 0.2, 1.0]]).data
	assert_eq(data.decode_s16(0), 0)
	assert_lt(absi(data.decode_s16(data.size() - 2)), 40, "it fades out: no click at the end")
	var loudest := 0
	for index in range(0, data.size(), 2):
		loudest = maxi(loudest, absi(data.decode_s16(index)))
	assert_gt(loudest, 8000, "it is heard")
	assert_lte(loudest, 32767)


func test_a_silence_and_a_note_of_no_loudness_are_silent() -> void:
	for note: Array in [[0.0, 0.1, 1.0], [440.0, 0.1, 0.0]]:
		var data := ToneMaker.make([note]).data
		for index in range(0, data.size(), 2):
			if data.decode_s16(index) != 0:
				fail_test("%s is not silent" % str(note))
				return
	pass_test("both are silent")


func test_notes_of_no_length_or_none_at_all_make_an_empty_sound() -> void:
	assert_eq(ToneMaker.make([]).data.size(), 0)
	assert_eq(ToneMaker.make([[440.0, 0.0, 1.0], [440.0, -1.0, 1.0]]).data.size(), 0)
	assert_eq(ToneMaker.seconds_of([[440.0, -1.0, 1.0]]), 0.0)


# --- the settings ------------------------------------------------------------------

func test_the_usual_settings_are_heard() -> void:
	var settings := SoundSettings.new()
	assert_eq(settings.music, 0.43, "the music is soft unless asked")
	assert_eq(settings.effects, 0.8)
	assert_false(settings.muted)
	assert_false(settings.music_is_silent())
	assert_false(settings.effects_are_silent())


func test_without_a_file_the_settings_are_the_usual_ones() -> void:
	var settings := SoundSettings.load_from(FOLDER)
	assert_eq(settings.music, SoundSettings.DEFAULT_MUSIC)
	assert_eq(settings.effects, SoundSettings.DEFAULT_EFFECTS)
	assert_false(settings.muted)


func test_the_settings_come_back_as_they_were_saved() -> void:
	var settings := SoundSettings.new()
	settings.music = 0.25
	settings.effects = 0.0
	settings.muted = true
	assert_true(settings.save_to(FOLDER))
	var back := SoundSettings.load_from(FOLDER)
	assert_eq(back.music, 0.25)
	assert_eq(back.effects, 0.0)
	assert_true(back.muted)


func test_saving_twice_keeps_the_last() -> void:
	var settings := SoundSettings.new()
	settings.music = 0.1
	settings.save_to(FOLDER)
	settings.music = 0.9
	settings.save_to(FOLDER)
	assert_eq(SoundSettings.load_from(FOLDER).music, 0.9)


func test_volumes_out_of_range_are_brought_back() -> void:
	var settings := SoundSettings.new()
	settings.music = 7.0
	settings.effects = -3.0
	settings.save_to(FOLDER)
	var back := SoundSettings.load_from(FOLDER)
	assert_eq(back.music, 1.0)
	assert_eq(back.effects, 0.0)


func test_a_damaged_file_gives_the_usual_settings() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var texts: Array[String] = ["", "not json {", "[1, 2]", "{\"sound\": 5}", "{\"sound\": {\"music\": \"loud\", \"effects\": null, \"muted\": 3}}"]
	for text in texts:
		var file := FileAccess.open(FOLDER + SoundSettings.FILE_NAME, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var settings := SoundSettings.load_from(FOLDER)
		assert_eq(settings.music, SoundSettings.DEFAULT_MUSIC, text)
		assert_eq(settings.effects, SoundSettings.DEFAULT_EFFECTS, text)
		assert_false(settings.muted, text)


func test_silence_comes_from_the_mute_or_from_a_volume_of_zero() -> void:
	var settings := SoundSettings.new()
	settings.music = 0.0
	assert_true(settings.music_is_silent())
	assert_false(settings.effects_are_silent())
	settings.muted = true
	assert_true(settings.effects_are_silent())


func test_the_general_volume_starts_full_and_no_row_is_silenced() -> void:
	var settings := SoundSettings.new()
	assert_eq(settings.general, 1.0)
	assert_false(settings.music_muted)
	assert_false(settings.effects_muted)


func test_what_is_heard_is_the_general_volume_times_that_of_each_row() -> void:
	var settings := SoundSettings.new()
	settings.general = 0.5
	settings.music = 0.6
	settings.effects = 1.0
	assert_almost_eq(settings.music_db(), linear_to_db(0.3), 0.0001)
	assert_almost_eq(settings.effects_db(), linear_to_db(0.5), 0.0001)
	settings.general = 0.0
	assert_true(settings.music_is_silent(), "general at zero silences everything")
	assert_true(settings.effects_are_silent())


func test_each_row_can_be_silenced_on_its_own_without_losing_its_volume() -> void:
	var settings := SoundSettings.new()
	settings.music_muted = true
	assert_true(settings.music_is_silent())
	assert_false(settings.effects_are_silent(), "the effects keep sounding")
	assert_eq(settings.music, SoundSettings.DEFAULT_MUSIC, "the volume is kept to come back to")
	settings.music_muted = false
	settings.effects_muted = true
	assert_false(settings.music_is_silent())
	assert_true(settings.effects_are_silent())


func test_the_general_volume_and_each_silence_come_back_as_saved() -> void:
	var settings := SoundSettings.new()
	settings.general = 0.35
	settings.music_muted = true
	settings.effects_muted = true
	assert_true(settings.save_to(FOLDER))
	var back := SoundSettings.load_from(FOLDER)
	assert_eq(back.general, 0.35)
	assert_true(back.music_muted)
	assert_true(back.effects_muted)
	assert_false(back.muted)


func test_settings_saved_before_the_rows_had_their_own_silence_still_read() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var file := FileAccess.open(FOLDER + SoundSettings.FILE_NAME, FileAccess.WRITE)
	file.store_string("{\"sound\": {\"music\": 0.4, \"effects\": 0.7, \"muted\": true}}")
	file.close()
	var back := SoundSettings.load_from(FOLDER)
	assert_true(back.muted, "the old silence for everything is the general silence")
	assert_eq(back.general, 1.0)
	assert_eq(back.music, 0.4)
	assert_eq(back.effects, 0.7)
	assert_false(back.music_muted)
	assert_false(back.effects_muted)


func test_damaged_new_values_fall_back_to_the_usual_ones() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var file := FileAccess.open(FOLDER + SoundSettings.FILE_NAME, FileAccess.WRITE)
	file.store_string("{\"sound\": {\"general\": \"loud\", \"music_muted\": 1, \"effects_muted\": \"yes\"}}")
	file.close()
	var back := SoundSettings.load_from(FOLDER)
	assert_eq(back.general, SoundSettings.DEFAULT_GENERAL)
	assert_false(back.music_muted)
	assert_false(back.effects_muted)


func test_full_volume_is_zero_decibels_and_half_is_quieter() -> void:
	var settings := SoundSettings.new()
	settings.music = 1.0
	settings.effects = 0.5
	assert_almost_eq(settings.music_db(), 0.0, 0.0001)
	assert_almost_eq(settings.effects_db(), -6.0206, 0.001)
	settings.effects = 0.0
	assert_lt(settings.effects_db(), -60.0, "and never minus infinity")


# --- the board ----------------------------------------------------------------------

func test_every_cue_has_notes_that_can_be_played() -> void:
	_board()
	assert_eq(SoundBoard.CUES.size(), 20)
	for cue_name: String in SoundBoard.CUES:
		# The notes stand in whenever the file is missing, so they must work
		# even for the cues that have a file today.
		var seconds := ToneMaker.seconds_of(SoundBoard.CUES[cue_name])
		assert_between(seconds, 0.03, 2.0, cue_name)
		assert_almost_eq(ToneMaker.make(SoundBoard.CUES[cue_name]).get_length(), seconds, 0.01, cue_name)
		var stream := board.stream_of(cue_name)
		assert_not_null(stream, cue_name)
		if not board.has_file(cue_name):
			assert_almost_eq(stream.get_length(), seconds, 0.01, cue_name)
		assert_true(board.play(cue_name), cue_name)


func test_the_sound_of_a_cue_is_made_once() -> void:
	_board()
	assert_same(board.stream_of("stage_up"), board.stream_of("stage_up"))


func test_a_cue_that_does_not_exist_plays_nothing() -> void:
	_board()
	assert_false(board.play("thunder"))
	assert_eq(board.heard, [] as Array[String])


func test_the_board_remembers_what_was_asked_lately() -> void:
	_board()
	board.play("coins")
	board.play("heal")
	assert_eq(board.heard, ["coins", "heal"] as Array[String])
	for _time in range(SoundBoard.REMEMBERED + 5):
		board.play("button")
	assert_eq(board.heard.size(), SoundBoard.REMEMBERED)


## The cues with a real file today (see assets/SOUND_CREDITS.md and docs
## 006-Arte-y-Sonido/001-sonido). Adding a file makes this fail on purpose,
## to keep the list of assets up to date.
const REAL_FILES: Array[String] = ["button", "title_bell", "lamp_light", "lamp_crackle", "spark_chime"]


func test_only_the_chosen_cues_have_real_files_and_the_rest_stand_in() -> void:
	_board()
	for cue_name: String in SoundBoard.CUES:
		if cue_name in REAL_FILES:
			assert_true(board.has_file(cue_name), cue_name)
			assert_eq(board.stream_of(cue_name).resource_path, SoundBoard.SOUNDS_FOLDER + cue_name + ".wav", "plays its file: " + cue_name)
		else:
			assert_false(board.has_file(cue_name), "%s has a file: update the list of assets" % cue_name)
			assert_true(board.stream_of(cue_name) is AudioStreamWAV)


func test_the_real_sounds_are_short_where_they_must_be() -> void:
	_board()
	assert_between(board.stream_of("button").get_length(), 0.2, 1.0, "a touch must not drag")
	assert_between(board.stream_of("title_bell").get_length(), 5.0, 20.0, "the bell rings out")
	assert_between(board.stream_of("lamp_light").get_length(), 0.2, 1.0, "as long as the lamp takes to light")


func test_the_title_story_and_valley_tracks_are_real_music_that_loops() -> void:
	_board()
	for track: String in ["title", "story", "valley"]:
		assert_true(board.play_music(track), track)
		assert_eq(board.music_track, track)
		# the valley's is a loop made to be repeated without a seam, shorter
		var shortest := 30.0 if track == "valley" else 60.0
		assert_between(board._music.stream.get_length(), shortest, 300.0, "%s is a whole piece, not a short sound" % track)
		var music := board._music.stream as AudioStreamOggVorbis
		assert_not_null(music, "%s is an ogg" % track)
		assert_true(music.loop, "%s loops by itself, with no gap" % track)


func test_the_bell_rings_when_the_title_appears() -> void:
	_board()
	board.heard.clear()
	var title := TitleScreen.new()
	add_child_autofree(title)
	assert_has(board.heard, "title_bell")


func test_the_flame_sounds_once_when_the_lamp_starts_to_light() -> void:
	_board()
	var screen := NewGameScreen.new()
	add_child_autofree(screen)
	board.heard.clear()
	screen.set_names("", "Zhao")
	screen.submit()
	assert_does_not_have(board.heard, "lamp_light", "names that cannot be used light nothing")
	screen.set_names("Xin", "Zhao")
	screen.submit()
	assert_eq(board.heard.count("lamp_light"), 1)
	screen.submit()
	screen.finish_lighting()
	assert_eq(board.heard.count("lamp_light"), 1, "pressing again or finishing at once does not sound it again")


func test_the_board_has_a_bus_for_music_and_one_for_effects() -> void:
	_board()
	assert_gte(AudioServer.get_bus_index(SoundBoard.BUS_MUSIC), 0)
	assert_gte(AudioServer.get_bus_index(SoundBoard.BUS_EFFECTS), 0)
	var buses := AudioServer.bus_count
	remove_child(board)
	board.free()
	_board()
	assert_eq(AudioServer.bus_count, buses, "a second board adds no buses")


func test_the_settings_set_how_loud_each_bus_is() -> void:
	_board()
	var settings := SoundSettings.new()
	settings.music = 1.0
	settings.effects = 0.5
	board.apply(settings)
	var music := AudioServer.get_bus_index(SoundBoard.BUS_MUSIC)
	var effects := AudioServer.get_bus_index(SoundBoard.BUS_EFFECTS)
	assert_almost_eq(AudioServer.get_bus_volume_db(music), 0.0, 0.001)
	assert_almost_eq(AudioServer.get_bus_volume_db(effects), -6.0206, 0.001)
	assert_false(AudioServer.is_bus_mute(music))
	settings.muted = true
	board.apply(settings)
	assert_true(AudioServer.is_bus_mute(music))
	assert_true(AudioServer.is_bus_mute(effects))
	settings.muted = false
	settings.effects = 0.0
	board.apply(settings)
	assert_false(AudioServer.is_bus_mute(music))
	assert_true(AudioServer.is_bus_mute(effects))


func test_a_silenced_board_still_counts_what_was_asked() -> void:
	_board()
	var settings := SoundSettings.new()
	settings.muted = true
	board.apply(settings)
	assert_true(board.play("coins"))
	assert_eq(board.heard, ["coins"] as Array[String])


func test_the_music_is_a_soft_bed_under_the_effects() -> void:
	_board()
	assert_eq(board._music.volume_db, SoundBoard.MUSIC_BED_DB)
	assert_lt(SoundBoard.MUSIC_BED_DB, -10.0, "well under everything else")
	for voice in board._voices:
		assert_eq(voice.volume_db, 0.0, "the effects are not lowered")


func test_music_without_a_file_is_silence() -> void:
	_board()
	assert_false(board.play_music("no_such_track"))
	assert_eq(board.music_track, "")
	assert_false(board.play_music(""))


func test_screens_ask_the_board_in_use_and_nobody_when_there_is_none() -> void:
	SoundBoard.cue("coins")
	pass_test("asking without a board does nothing")
	_board()
	SoundBoard.cue("coins")
	assert_eq(board.heard, ["coins"] as Array[String])
	remove_child(board)
	board.free()
	board = null
	assert_null(SoundBoard.current)
	SoundBoard.cue("coins")


# --- what is heard in the game -------------------------------------------------------

func test_every_button_clicks() -> void:
	_play()
	app.shell.nav.choose(GameShell.PLACE_FAMILY)
	app.sound.heard.clear()
	app.corner_button.pressed.emit()
	assert_eq(app.sound.heard, ["panel", "button"] as Array[String], "the menu is a panel, heard as it opens")
	app.panel.press_text("Ajustes")
	assert_eq(app.sound.heard, ["panel", "button", "button"] as Array[String])
	app.sound_panel.close_button.pressed.emit()
	assert_eq(app.sound.heard, ["panel", "button", "button", "button"] as Array[String])


func test_a_panel_is_heard_when_it_opens() -> void:
	_play()
	app.panel.notice("Aviso", "Algo pasó.")
	assert_eq(app.sound.heard, ["panel"] as Array[String])
	app.panel.press()
	assert_eq(app.sound.heard, ["panel", "button"] as Array[String])


func test_each_touch_sounds_like_its_judgment() -> void:
	_play()
	var screen := app.shell.cultivation
	screen.tap_point(0)
	assert_eq(app.sound.heard, [] as Array[String], "the first touch only starts the pulse")
	var circuit := app.game.session.circuit()
	screen.runner.update(circuit.seconds_between_points)
	screen.tap_point(screen.runner.next_point())
	assert_eq(app.sound.heard, ["touch_perfect"] as Array[String])
	screen.runner.update(circuit.seconds_between_points + 0.2)
	screen.tap_point(screen.runner.next_point())
	assert_eq(app.sound.heard, ["touch_perfect", "touch_good"] as Array[String])
	screen.tap_point((screen.runner.next_point() + 2) % circuit.points)
	assert_eq(app.sound.heard[-1], "touch_miss", "the wrong point")


func test_a_good_lap_rings_at_its_end() -> void:
	_play()
	var screen := app.shell.cultivation
	screen.tap_point(0)
	var circuit := app.game.session.circuit()
	for _point in range(circuit.points):
		screen.runner.update(circuit.seconds_between_points)
		screen.tap_point(screen.runner.next_point())
	assert_eq(app.sound.heard.count("touch_perfect"), circuit.points)
	assert_eq(app.sound.heard[-1], "lap_good")
	assert_eq(app.sound.heard.count("lap_good"), 1)


func test_rising_a_stage_is_heard() -> void:
	_play()
	state.character.qi = float(app.game.stage_cost()) - 0.001
	app.shell.advance(1.0)
	assert_true(app.sound.heard.has("stage_up"))


func test_paying_for_a_building_jingles_and_failing_to_does_not() -> void:
	_play()
	_reach(4)
	app.shell.nav.choose(GameShell.PLACE_VALLEY)
	state.stones = 0.0
	app.sound.heard.clear()
	app.shell.valley.improve(BuildingRules.Building.FIELDS)
	assert_false(app.sound.heard.has("coins"))
	state.stones = 10.0
	app.shell.valley.improve(BuildingRules.Building.FIELDS)
	assert_true(app.sound.heard.has("coins"))


func test_an_event_that_appears_is_heard_once() -> void:
	_play()
	_reach(3)
	assert_true(app.game.force_event("merchant"))
	app.shell.advance(0.001)
	assert_eq(app.sound.heard.count("event"), 1)
	app.shell.advance(0.001)
	assert_eq(app.sound.heard.count("event"), 1, "it does not ring at every frame")


func test_a_moment_of_the_story_is_heard_when_it_is_told() -> void:
	_play()
	state.character.stage = 3
	app.shell.advance(0.001)
	assert_eq(app.sound.heard.count("moment"), 0, "it waits in the notices")
	app.shell.tell_moment("uncles_challenge")
	assert_eq(app.sound.heard.count("moment"), 1)
	assert_true(app.panel.is_open())


func test_the_breakthrough_sounds_like_its_outcome() -> void:
	_play()
	_reach(9)
	state.character.qi = float(app.game.stage_cost())
	state.stones = 40.0
	state.roots = 6
	var screen := app.shell.cultivation
	_plan([0.999])
	screen._attempt_breakthrough()
	assert_true(app.sound.heard.has("breakthrough_lost"))
	state.character.injury_seconds_left = 0.0
	_plan([0.0, 0.999])
	screen._attempt_breakthrough()
	assert_true(app.sound.heard.has("breakthrough_won"))


func test_the_sound_panel_changes_the_settings_and_keeps_them() -> void:
	_play()
	app.open_sound()
	assert_true(app.sound_panel.is_open())
	assert_eq(app.sound_panel.bars["music"].value, SoundSettings.DEFAULT_MUSIC)
	assert_eq(app.sound_panel.bars["effects"].value, SoundSettings.DEFAULT_EFFECTS)
	assert_false(app.sound_panel.speakers["general"].button_pressed)
	app.sound_panel.bars["music"].value = 0.2
	app.sound_panel.bars["effects"].value = 0.5
	assert_eq(app.sound.settings.music, 0.2)
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(SoundBoard.BUS_EFFECTS)), -6.0206, 0.001)
	app.sound_panel.speakers["general"].button_pressed = true
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundBoard.BUS_MUSIC)))
	app.sound_panel.close()
	assert_false(app.sound_panel.is_open())
	var kept := SoundSettings.load_from(FOLDER)
	assert_eq(kept.music, 0.2)
	assert_eq(kept.effects, 0.5)
	assert_true(kept.muted)


func test_letting_go_of_the_effects_bar_plays_a_touch_to_hear_it() -> void:
	_play()
	app.open_sound()
	app.sound.heard.clear()
	var effects: HSlider = app.sound_panel.bars["effects"]
	effects.value = 0.3
	effects.value = 0.35
	assert_eq(app.sound.heard, [] as Array[String], "not at every step of the bar")
	effects.drag_ended.emit(true)
	assert_eq(app.sound.heard, ["button"] as Array[String])
	effects.drag_ended.emit(false)
	assert_eq(app.sound.heard, ["button"] as Array[String], "nothing when the bar was not moved")
	(app.sound_panel.bars["music"] as HSlider).drag_ended.emit(true)
	assert_eq(app.sound.heard, ["button"] as Array[String], "the music bar is heard through the music")


func test_silencing_the_music_row_mutes_only_the_music_bus() -> void:
	_play()
	app.open_sound()
	(app.sound_panel.speakers["music"] as Button).button_pressed = true
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundBoard.BUS_MUSIC)))
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundBoard.BUS_EFFECTS)))
	assert_true(SoundSettings.load_from(FOLDER).music_muted, "kept at once")


func test_opening_the_sound_panel_changes_nothing_by_itself() -> void:
	_play()
	app.open_sound()
	app.sound_panel.close()
	assert_false(FileAccess.file_exists(FOLDER + SoundSettings.FILE_NAME))


func test_the_settings_outlive_starting_the_game_over() -> void:
	_play()
	app.open_sound()
	app.sound_panel.bars["effects"].value = 0.3
	app.game.erase_and_restart()
	assert_eq(SoundSettings.load_from(FOLDER).effects, 0.3)
	remove_child(app)
	app.free()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.arguments = DevArguments.new()
	add_child(app)
	assert_eq(app.sound.settings.effects, 0.3, "and they are read when the game opens")


func test_the_rain_plays_under_the_scene_as_strong_as_asked_and_stops() -> void:
	_board()
	assert_true(board.play_ambience("story_rain", 0.5))
	assert_eq(board.ambience_track, "story_rain")
	assert_almost_eq(board.ambience_level, 0.5, 0.001)
	assert_true(board.play_ambience("story_rain", 1.5), "the same track, louder")
	assert_almost_eq(board.ambience_level, 1.0, 0.001, "never past full")
	assert_false(board.play_ambience("story_rain", 0.0))
	assert_eq(board.ambience_track, "", "none at all stops it")
	assert_false(board.play_ambience("thunder", 1.0), "no such file: silence")
	assert_eq(board.ambience_track, "")
	assert_between(board.stream_of("spark_chime").get_length(), 0.5, 3.0, "a chime that rings out")
	assert_between(board.stream_of("lamp_crackle").get_length(), 0.5, 2.0, "a crackle, not a fire that goes on")
