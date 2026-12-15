extends GutTest
## Phase 2: the way into the game — title, new game, opening, and the place
## where the player plays — driven the way a player would, without a window.

const HOUR := 3600.0
const FOLDER := "user://test_app/"

var clock: FixedClock
var dice: FixedDice
var app: App


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	dice = FixedDice.new([0.0, 0.0, 0.5, 0.5, 0.9, 0.9, 0.0, 0.0])
	app = _open_app()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


# --- first launch -----------------------------------------------------------

func test_the_first_launch_opens_the_title_with_a_new_game_and_settings() -> void:
	assert_not_null(app.title)
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)
	assert_eq(app.title.main_button.text, "Nueva partida")
	assert_eq(app.title.main_button, app.title.new_game_button)
	assert_null(app.title.continue_button)
	assert_eq(app.title.settings_button.text, "Ajustes")
	assert_false(app.panel.is_open())
	assert_false(app.game.state.begun)


func test_beginning_asks_for_the_names_with_a_suggestion() -> void:
	app.title.main_button.pressed.emit()
	assert_null(app.title)
	assert_eq(app.new_game.given_field.text, "Mei")
	assert_eq(app.new_game.family_field.text, "Li")
	assert_eq(app.new_game.preview.text, "Li Mei")
	assert_false(app.new_game.begin_button.disabled)


func test_back_from_the_names_with_no_game_goes_to_the_title() -> void:
	app.title.main_button.pressed.emit()
	app.new_game.back_button.pressed.emit()
	assert_not_null(app.title)
	assert_null(app.story)
	assert_eq(app.title.mode, TitleScreen.Mode.NEW, "still nothing to continue")


func test_back_from_the_names_of_a_free_slot_goes_to_the_slots_and_keeps_the_open_game() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()
	app.slots_screen.start_buttons[2].pressed.emit()
	assert_not_null(app.new_game)
	app.new_game.back_button.pressed.emit()
	assert_not_null(app.slots_screen, "back where it came from")
	assert_eq(app.slots_screen.line_text(1), "Zhao Mei")
	assert_true(app.slots_screen.is_highlighted(1), "the game that was open is still the last one")
	assert_eq(app.slots_screen.line_text(2), "Libre", "nothing was begun there")
	app.slots_screen.back_button.pressed.emit()
	assert_eq(app.title.mode, TitleScreen.Mode.CONTINUE, "Continuar is still there")
	app.title.continue_button.pressed.emit()
	assert_eq(app.game.state.player_full_name(), "Zhao Mei")


func test_the_story_begins_only_once_the_lamp_burns() -> void:
	app.title.main_button.pressed.emit()
	app.new_game.begin_button.pressed.emit()
	assert_null(app.story, "the lamp is still lighting")
	assert_true(app.new_game.is_lighting())
	await wait_seconds(NewGameScreen.LIGHT_SECONDS + 0.2)
	assert_not_null(app.story)


func test_another_suggestion_can_be_asked_for() -> void:
	app.title.main_button.pressed.emit()
	app.new_game.suggest()
	assert_eq(app.new_game.preview.text, "Ma Yuqing")


func test_names_that_cannot_be_used_do_not_let_the_player_begin() -> void:
	app.title.main_button.pressed.emit()
	for bad: Array in [["", "Zhao"], ["Mei", ""], ["M3i", "Zhao"], ["   ", "Zhao"]]:
		app.new_game.set_names(bad[0], bad[1])
		assert_true(app.new_game.begin_button.disabled, str(bad))
		assert_ne(app.new_game.problem_label.text, "", "it says why: " + str(bad))
		assert_eq(app.new_game.preview.text, NewGameScreen.WAITING)
		app.new_game.submit()
		assert_null(app.story, "the story did not open")


func test_the_names_lead_to_the_opening_which_names_the_player() -> void:
	_choose_names("Mei", "Zhao")
	assert_not_null(app.story)
	assert_eq(app.story.page_number(), 1)
	assert_string_contains(app.story.page_text(), "la familia Zhao")
	app.story.advance()
	assert_string_contains(app.story.page_text(), "es tuyo, Mei")
	assert_false(app.game.state.begun, "the game has not begun yet")


func test_the_last_page_of_the_opening_begins_the_game() -> void:
	_choose_names("Mei", "Zhao")
	for _page in range(6):
		app.story.advance()
	assert_eq(app.story.page_number(), 7)
	app.story.advance()
	assert_null(app.story)
	assert_not_null(app.chapter_card, "the card of the chapter comes between the story and the game")
	assert_null(app.shell)
	assert_true(app.game.state.begun, "the game has begun under the card")
	assert_eq(_slot_1().load().state.player_full_name(), "Zhao Mei", "and is saved, in case the game closes on the card")
	app.finish_chapter_card()
	assert_null(app.chapter_card)
	assert_not_null(app.shell)
	assert_eq(app.game.state.player_full_name(), "Zhao Mei")
	assert_eq(app.panel.title_text(), "Etapa 1: Piel")


func test_the_opening_can_be_skipped() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip_button.pressed.emit()
	assert_not_null(app.chapter_card, "skipping the story still shows the card")
	app.finish_chapter_card()
	assert_not_null(app.shell)
	assert_true(app.game.state.begun)


func test_the_card_of_the_chapter_names_it_hides_the_corner_and_ends_by_itself() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip()
	var card := app.chapter_card
	assert_eq(card.number_label.text, "Capítulo 1")
	assert_eq(card.name_label.text, "El valle")
	assert_false(app.corner_button.visible, "nothing in the corner over the card")
	await wait_seconds(ChapterCard.SHOW_SECONDS + 0.3)
	assert_null(app.chapter_card, "the card ends by itself")
	assert_not_null(app.shell)
	assert_true(app.corner_button.visible)
	assert_eq(app.corner_button.kind, CornerIcon.Kind.MENU)
	assert_eq(app.panel.title_text(), "Etapa 1: Piel", "the arrival is told once the game shows")


func test_each_part_of_the_beginning_has_its_music() -> void:
	assert_not_null(app.title)
	assert_eq(app.sound.music_track, "title", "the calm piece under the title")
	_choose_names("Mei", "Zhao")
	assert_eq(app.sound.music_track, "story", "the sad piece through the story")
	app.story.skip()
	assert_eq(app.sound.music_track, "story", "and on through the chapter card")
	app.finish_chapter_card()
	assert_eq(app.sound.music_track, "valley", "the soft piece of the valley under the game")


func test_ending_the_card_twice_shows_the_game_once() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip()
	var card := app.chapter_card
	app.finish_chapter_card()
	var shell := app.shell
	card.finish()
	app.finish_chapter_card()
	assert_same(app.shell, shell, "the game is not rebuilt")


func test_the_lamps_follow_the_story() -> void:
	_choose_names("Mei", "Zhao")
	assert_eq(app.story.picture.lamp, StoryPage.Lamp.OUT)
	for _page in range(3):
		app.story.advance()
	assert_eq(app.story.picture.lamp, StoryPage.Lamp.LIT)
	app.story.advance()
	assert_eq(app.story.picture.old_lamp, StoryPage.OldLamp.LEANING)


# --- playing ----------------------------------------------------------------

func test_the_game_is_played_inside_the_shell() -> void:
	_begin_game()
	app.panel.press()
	var screen := app.shell.cultivation
	assert_eq(screen._name_label.text, "Zhao Mei")
	app.shell.advance(HOUR / 2.0)
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001)
	assert_eq(screen._qi_label.text, "50 / 100 qi")


func test_guided_cultivation_is_there_from_the_start() -> void:
	_begin_game()
	app.panel.press()
	var screen := app.shell.cultivation
	assert_true(screen._impulse_bar.visible)
	assert_string_contains(screen._circuit_view.hint, "Toca un punto")
	screen.tap_point(0)
	assert_true(screen.runner.is_running())


func test_one_huge_frame_counts_no_more_than_a_second() -> void:
	_begin_game()
	app.panel.press()
	var qi := app.game.state.character.qi
	var one_second := app.game.state.character.qi
	app.shell._process(1.0)
	one_second = app.game.state.character.qi - qi
	qi = app.game.state.character.qi
	app.shell._process(3600.0)
	assert_almost_eq(app.game.state.character.qi - qi, one_second, 0.0001,
			"coming back from the background is counted by the return, not by the frame")


func test_the_hall_opens_at_the_second_stage() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	assert_true(shell.nav.is_open(GameShell.PLACE_FAMILY))
	assert_false(shell.nav.is_open(GameShell.PLACE_HALL))
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP, "it stays where it was")
	assert_eq(app.panel.title_text(), "Todavía no")
	assert_string_contains(app.panel.body_text(), "se abre en la etapa 2")
	app.panel.press()
	shell.advance(HOUR)
	assert_eq(app.game.state.character.stage, 2)
	assert_eq(app.panel.title_text(), "Etapa 2: Carne")
	assert_string_contains(app.panel.body_text(), "Se abre: El Salón de las Lámparas y el valle, con sus sucesos.")
	app.panel.press()
	assert_true(shell.nav.is_open(GameShell.PLACE_HALL))
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.nav.current(), GameShell.PLACE_HALL)
	assert_true(shell.hall.visible)


func test_the_hall_stays_open_after_dropping_back_to_the_first_stage() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(HOUR)
	app.panel.press()
	app.game.state.character.stage = 1
	app.shell.advance(1.0)
	assert_true(app.shell.nav.is_open(GameShell.PLACE_HALL))


func test_the_bar_moves_between_the_three_places() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)
	assert_true(shell.cultivation.visible)
	assert_false(shell.family.visible)
	assert_false(shell.hall.visible)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY)
	assert_true(shell.family.visible)
	assert_false(shell.cultivation.visible)
	app.game.state.progress_peak = 2
	shell.advance(0.001)
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_true(shell.hall.visible)
	assert_false(shell.family.visible)
	assert_false(app.panel.is_open())


# --- coming back ------------------------------------------------------------

func test_leaving_before_the_opening_ends_starts_from_the_names_again() -> void:
	_choose_names("Mei", "Zhao")
	app.story.advance()
	_close_app()
	clock.pass_seconds(10.0 * HOUR)
	app = _open_app()
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)
	assert_eq(app.game.state.character.qi, 0.0, "no time counted")
	assert_false(app.panel.is_open())


func test_coming_back_goes_straight_into_the_game_and_tells_what_happened() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	_close_app()
	clock.pass_seconds(2.0 * HOUR)
	app = _open_app()
	assert_null(app.title, "the title is not shown when there is a game going")
	assert_not_null(app.shell)
	assert_eq(app.panel.title_text(), "Mientras no estabas")
	assert_string_contains(app.panel.body_text(), "Qi reunido: 200")


func test_the_title_offers_to_continue_and_says_where_the_player_is() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(2.0 * HOUR)
	app.panel.press()
	_return_to_title()
	assert_eq(app.title.mode, TitleScreen.Mode.CONTINUE)
	assert_eq(app.title.main_button.text, "Continuar")
	assert_eq(app.title.summary, "Zhao Mei · Temple del Cuerpo, etapa 2")
	assert_false(app.panel.is_open(), "nothing is told on the title")


func test_the_time_spent_on_the_title_also_counts() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	clock.pass_seconds(HOUR / 2.0)
	app.title.main_button.pressed.emit()
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001)


func test_leaving_the_app_on_the_title_loses_no_time() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	clock.pass_seconds(HOUR / 6.0)
	app.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	clock.pass_seconds(HOUR / 6.0)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	clock.pass_seconds(HOUR / 6.0)
	app.title.main_button.pressed.emit()
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001, "the whole half hour counts")


# --- save slots -------------------------------------------------------------

func test_a_new_game_is_saved_in_slot_1_and_remembered() -> void:
	_begin_game()
	assert_eq(app.slot, 1)
	assert_eq(app.slots.last_slot(), 1)
	assert_eq(_slot_1().load().state.player_full_name(), "Zhao Mei")
	assert_false(FileAccess.file_exists(FOLDER + "save.json"), "nothing is saved outside the slots")


func test_a_game_from_before_slots_moves_to_slot_1_and_continues() -> void:
	_close_app()
	# An install from before slots: only the old save, no slot folders yet.
	TestFolders.clear(FOLDER)
	var old := GameState.new()
	old.family_name = "Li"
	old.character.name = "Wei"
	old.character.stage = 3
	old.saved_at = clock.now()
	SaveStore.new(FOLDER).save(old)
	app = _open_app()
	assert_false(FileAccess.file_exists(FOLDER + "save.json"))
	assert_eq(app.slot, 1)
	assert_not_null(app.shell, "the moved game is entered straight away")
	assert_eq(app.game.state.player_full_name(), "Li Wei")
	assert_eq(app.game.state.character.stage, 3)
	assert_eq(app.slots.last_slot(), 1)


func test_the_slot_played_last_is_the_one_opened_and_saved() -> void:
	_close_app()
	var slots := SaveSlots.new(FOLDER)
	var other := GameState.new()
	other.family_name = "Wang"
	other.character.name = "Lan"
	other.character.stage = 5
	other.saved_at = clock.now()
	slots.store(2).save(other)
	slots.remember(2)
	app = _open_app()
	assert_eq(app.slot, 2)
	assert_not_null(app.shell)
	assert_eq(app.game.state.player_full_name(), "Wang Lan")
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(slots.summary(2).player_name, "Wang Lan")
	assert_eq(slots.summary(1).status, SlotSummary.Status.EMPTY, "slot 1 is not touched")


func test_a_remembered_slot_that_is_empty_opens_as_a_new_game() -> void:
	_close_app()
	SaveSlots.new(FOLDER).remember(3)
	app = _open_app()
	assert_eq(app.slot, 3)
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)


# --- the screen of the slots ------------------------------------------------

func test_with_a_game_somewhere_a_new_game_shows_the_slots() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()
	assert_not_null(app.slots_screen)
	assert_eq(app.slots_screen.line_text(1), "Zhao Mei")
	assert_eq(app.slots_screen.detail_text(1), "Temple del Cuerpo, etapa 1")
	assert_eq(app.slots_screen.when_text(1), "Jugada hace un momento")
	assert_true(app.slots_screen.play_buttons.has(1))
	assert_true(app.slots_screen.erase_buttons.has(1))
	assert_false(app.slots_screen.start_buttons.has(1), "a slot with a game must be erased first")
	for free in [2, 3]:
		assert_eq(app.slots_screen.line_text(free), "Libre")
		assert_true(app.slots_screen.start_buttons.has(free))
		assert_false(app.slots_screen.play_buttons.has(free))
		assert_false(app.slots_screen.erase_buttons.has(free))


func test_the_slots_say_how_long_ago_each_was_played() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	clock.pass_seconds(2.0 * HOUR)
	app.title.new_game_button.pressed.emit()
	assert_string_contains(app.slots_screen.when_text(1), "Jugada hace 2 h")


func test_a_new_game_in_another_slot_leaves_the_first_one_alone() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()
	app.slots_screen.start_buttons[2].pressed.emit()
	assert_eq(app.slot, 2)
	assert_not_null(app.new_game)
	app.new_game.set_names("Lan", "Wang")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	assert_eq(app.game.state.player_full_name(), "Wang Lan")
	assert_eq(app.slots.last_slot(), 2)
	assert_eq(app.slots.summary(1).player_name, "Zhao Mei")
	assert_eq(app.slots.summary(2).player_name, "Wang Lan")


func test_the_game_opens_the_slot_played_last_next_time() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()
	app.slots_screen.start_buttons[3].pressed.emit()
	app.new_game.set_names("Lan", "Wang")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	_close_app()
	app = _open_app()
	assert_not_null(app.shell)
	assert_eq(app.slot, 3)
	assert_eq(app.game.state.player_full_name(), "Wang Lan")


func test_playing_another_slot_opens_its_game() -> void:
	_two_games()
	app.slots_screen.play_buttons[1].pressed.emit()
	assert_not_null(app.shell)
	assert_eq(app.slot, 1)
	assert_eq(app.game.state.player_full_name(), "Zhao Mei")
	assert_eq(app.slots.last_slot(), 1)


func test_playing_the_slot_already_open_continues_it() -> void:
	_two_games()
	var open_game := app.game
	app.slots_screen.play_buttons[2].pressed.emit()
	assert_not_null(app.shell)
	assert_eq(app.game, open_game, "the game already open is not read again")


func test_a_slot_says_which_one_is_being_played() -> void:
	_two_games()
	assert_not_null(app.slots_screen)
	app.show_slots()
	var shown := app.slots_screen
	assert_eq(shown.current, 2)


func test_erasing_asks_first_and_declining_keeps_the_game() -> void:
	_two_games()
	app.slots_screen.erase_buttons[1].pressed.emit()
	assert_true(app.erase_window.is_open())
	assert_false(app.panel.is_open(), "no generic panel any more")
	assert_eq(app.erase_window.name_label.text, "Zhao Mei")
	assert_string_starts_with(app.erase_window.place_label.text, "Ranura 1 · ")
	assert_string_starts_with(app.erase_window.when_label.text, "Jugada hace")
	assert_eq(app.erase_window.lamp.burning, 1.0, "its lamp burns")
	app.erase_window.keep_button.pressed.emit()
	assert_false(app.erase_window.is_open())
	assert_eq(app.slots.summary(1).player_name, "Zhao Mei")
	assert_not_null(app.slots_screen)


func test_erasing_waits_for_the_lamp_to_go_out() -> void:
	_two_games()
	app.slots_screen.erase_buttons[1].pressed.emit()
	app.erase_window.erase_button.pressed.emit()
	assert_true(app.erase_window.is_erasing())
	assert_eq(app.slots.summary(1).player_name, "Zhao Mei", "nothing is erased while the lamp goes out")
	await wait_seconds(EraseWindow.GOING_OUT_SECONDS + 0.3)
	assert_eq(app.slots.summary(1).status, SlotSummary.Status.EMPTY, "erased once it is out")
	assert_false(app.erase_window.is_open())
	assert_eq(app.slots_screen.line_text(1), "Libre")


func test_erasing_another_slot_keeps_the_open_game() -> void:
	_two_games()
	app.slots_screen.erase_buttons[1].pressed.emit()
	app.erase_window.erase_button.pressed.emit()
	app.erase_window.finish_erasing()
	assert_eq(app.slots.summary(1).status, SlotSummary.Status.EMPTY)
	assert_not_null(app.slots_screen, "the slots are shown again, up to date")
	assert_eq(app.slots_screen.line_text(1), "Libre")
	assert_eq(app.slot, 2)
	assert_eq(app.game.state.player_full_name(), "Wang Lan")


func test_erasing_the_open_slot_leaves_a_fresh_game_there() -> void:
	_two_games()
	app.slots_screen.erase_buttons[2].pressed.emit()
	app.erase_window.erase_button.pressed.emit()
	app.erase_window.finish_erasing()
	assert_eq(app.slots.summary(2).status, SlotSummary.Status.EMPTY)
	assert_false(app.game.state.begun)
	app.slots_screen.back_button.pressed.emit()
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)


func test_going_back_from_the_slots_shows_the_title() -> void:
	_two_games()
	app.slots_screen.back_button.pressed.emit()
	assert_not_null(app.title)
	assert_eq(app.title.mode, TitleScreen.Mode.CONTINUE)


func test_a_damaged_slot_can_be_started_again_without_deleting_its_files() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	var third := app.slots.folder(3)
	DirAccess.make_dir_recursive_absolute(third)
	_write(third + "save.json", "broken")
	app.title.new_game_button.pressed.emit()
	assert_eq(app.slots_screen.line_text(3), "Partida dañada")
	assert_true(app.slots_screen.start_buttons.has(3))
	assert_true(app.slots_screen.erase_buttons.has(3))
	app.slots_screen.start_buttons[3].pressed.emit()
	assert_eq(app.panel.title_text(), "No se pudo leer tu partida")
	assert_not_null(app.new_game)
	var kept := 0
	for file_name in DirAccess.get_files_at(third):
		if file_name.contains(SaveStore.CORRUPT_MARK):
			kept += 1
	assert_eq(kept, 1, "set aside, not deleted")


func test_a_slot_from_a_newer_version_offers_nothing() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	var second := app.slots.store(2)
	second.save(app.game.state)
	_write(second.save_path(), FileAccess.get_file_as_string(second.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99'))
	app.title.new_game_button.pressed.emit()
	assert_eq(app.slots_screen.line_text(2), "De una versión más nueva")
	assert_false(app.slots_screen.play_buttons.has(2))
	assert_false(app.slots_screen.start_buttons.has(2))
	assert_false(app.slots_screen.erase_buttons.has(2), "erasing it would lose a game the player can still update for")
	app.play_slot(2)
	app.start_in_slot(2)
	app.ask_to_erase(2)
	assert_not_null(app.slots_screen, "nothing happened")
	assert_false(app.panel.is_open())
	assert_false(app.erase_window.is_open())


func test_a_slot_with_a_game_cannot_be_started_over_without_erasing() -> void:
	_two_games()
	app.start_in_slot(1)
	assert_not_null(app.slots_screen)
	assert_eq(app.slots.summary(1).player_name, "Zhao Mei")


func test_a_blocked_game_still_lets_the_player_start_in_another_slot() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	_close_app()
	var store := _slot_1()
	_write(store.save_path(), FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99'))
	app = _open_app()
	assert_eq(app.title.mode, TitleScreen.Mode.BLOCKED)
	app.title.new_game_button.pressed.emit()
	assert_not_null(app.slots_screen, "the blocked slot is shown, so the slots are offered")
	app.slots_screen.start_buttons[2].pressed.emit()
	assert_not_null(app.new_game)
	assert_false(app.game.is_blocked())


func test_leaving_the_app_on_the_slots_loses_no_time() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	clock.pass_seconds(HOUR / 6.0)
	app.title.new_game_button.pressed.emit()
	app.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	clock.pass_seconds(HOUR / 6.0)
	app.slots_screen.play_buttons[1].pressed.emit()
	assert_almost_eq(app.game.state.character.qi, 100.0 / 3.0, 0.001)


# --- problems with the save -------------------------------------------------

func test_a_save_from_a_newer_game_leaves_no_way_in() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	_close_app()
	var store := _slot_1()
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99')
	_write(store.save_path(), text)
	app = _open_app()
	assert_eq(app.title.mode, TitleScreen.Mode.BLOCKED)
	assert_null(app.title.continue_button)
	assert_not_null(app.title.notice_label)
	app.continue_game()
	assert_null(app.shell)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(FileAccess.get_file_as_string(store.save_path()), text)


func test_a_damaged_save_is_told_and_a_new_game_begins() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	app.game.save_now()
	_close_app()
	var store := _slot_1()
	_write(store.save_path(), "broken")
	_write(store.backup_path(), "broken")
	app = _open_app()
	assert_eq(app.panel.title_text(), "No se pudo leer tu partida")
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)


func test_a_save_recovered_from_the_backup_is_told_when_continuing() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	app.game.save_now()
	_close_app()
	_write(_slot_1().save_path(), "broken")
	app = _open_app()
	assert_not_null(app.shell)
	assert_eq(app.panel.title_text(), "Partida recuperada")
	app.panel.press()
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_not_null(app.shell)
	assert_false(app.panel.is_open(), "it is told once, not every time the player comes back from the title")


func test_closing_the_window_saves() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(HOUR / 2.0)
	clock.pass_seconds(HOUR / 2.0)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_almost_eq(_slot_1().load().state.character.qi, 50.0, 0.001)


# --- the menu inside the game ----------------------------------------------

func test_the_corner_says_menu_while_playing_and_settings_elsewhere() -> void:
	assert_false(app.corner_button.visible, "the title has settings in its own menu")
	app.title.main_button.pressed.emit()
	assert_true(app.corner_button.visible)
	assert_eq(app.corner_button.kind, CornerIcon.Kind.GEAR, "the gear on the names")
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	assert_not_null(app.story)
	assert_false(app.corner_button.visible, "nothing in the corner over the story")
	app.story.advance()
	assert_false(app.corner_button.visible, "on any page")
	app.story.skip()
	app.finish_chapter_card()
	assert_eq(app.corner_button.kind, CornerIcon.Kind.MENU)
	app.panel.press()
	_return_to_title()
	assert_false(app.corner_button.visible)
	app.title.main_button.pressed.emit()
	assert_eq(app.corner_button.kind, CornerIcon.Kind.MENU)


func test_settings_on_the_title_opens_the_sound_settings() -> void:
	app.title.settings_button.pressed.emit()
	assert_true(app.sound_panel.visible)
	assert_false(app.panel.is_open())
	assert_not_null(app.title)


func test_outside_the_game_the_corner_opens_the_settings() -> void:
	app.title.main_button.pressed.emit()
	assert_not_null(app.new_game)
	app.corner_button.pressed.emit()
	assert_true(app.sound_panel.visible)
	assert_false(app.panel.is_open())


func test_the_menu_offers_settings_the_title_and_going_on() -> void:
	_begin_game()
	app.panel.press()
	app.corner_button.pressed.emit()
	assert_true(app.panel.is_open(), "the pulse waits while the menu is open, as with any panel")
	assert_eq(app.panel.title_text(), "Menú")
	assert_eq(app.panel.button_texts(), PackedStringArray(["Ajustes", "Guía de la chispa: sí", "Volver al menú principal", "Seguir jugando"]),
		"the guide's switch too; what it said is offered once it has said something")


func test_going_on_closes_the_menu_and_stays_in_the_game() -> void:
	_begin_game()
	app.panel.press()
	app.open_menu()
	assert_true(app.panel.press_text("Seguir jugando"))
	assert_false(app.panel.is_open())
	assert_not_null(app.shell)


func test_the_pulse_waits_while_the_settings_are_open() -> void:
	_begin_game()
	app.panel.press()
	var screen := app.shell.cultivation
	app.game.state.circulation.impulse = 50.0
	screen.tap_point(0)
	assert_true(screen.runner.is_running())
	app.open_menu()
	app.panel.press_text("Ajustes")
	assert_false(app.panel.is_open(), "the menu gave way to the settings")
	assert_true(app.sound_panel.is_open())
	screen.show_tick(app.game.tick(5.0), 5.0)
	assert_eq(screen.runner.next_point(), 0, "no point was left behind while the settings were open")
	screen.tap_point(1)
	assert_eq(screen.runner.next_point(), 0, "and no touch goes through them")
	app.sound_panel.close()
	screen.show_tick(app.game.tick(1.2), 1.2)
	screen.tap_point(0)
	assert_eq(screen.runner.next_point(), 1, "the pulse went on from where it was")


func test_settings_from_the_menu_opens_the_sound_settings() -> void:
	_begin_game()
	app.panel.press()
	app.open_menu()
	app.panel.press_text("Ajustes")
	assert_false(app.panel.is_open())
	assert_true(app.sound_panel.visible)
	assert_not_null(app.shell)


func test_going_back_to_the_title_saves_the_game_first() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(HOUR / 2.0)
	_return_to_title()
	assert_null(app.shell)
	assert_not_null(app.title)
	assert_almost_eq(_slot_1().load().state.character.qi, 50.0, 0.001)


func test_going_back_and_forth_counts_the_time_once() -> void:
	# Ten minutes at a time: well below the 100 qi that would raise the stage
	# and open its panel in front of the menu.
	_begin_game()
	app.panel.press()
	app.shell.advance(HOUR / 6.0)
	clock.pass_seconds(HOUR / 6.0)
	_return_to_title()
	clock.pass_seconds(HOUR / 6.0)
	app.title.main_button.pressed.emit()
	assert_almost_eq(app.game.state.character.qi, 100.0 / 3.0, 0.001, "ten minutes playing and ten on the title")
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_almost_eq(app.game.state.character.qi, 100.0 / 3.0, 0.001, "no time passed: nothing more")
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_close_app()
	app = _open_app()
	assert_almost_eq(app.game.state.character.qi, 100.0 / 3.0, 0.001)


func test_a_new_game_does_not_tell_its_first_stage_again_after_the_title() -> void:
	_begin_game()
	assert_eq(app.panel.title_text(), "Etapa 1: Piel")
	app.panel.press()
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_false(app.panel.is_open())


func test_going_back_to_the_title_outside_the_game_does_nothing() -> void:
	app.return_to_title()
	assert_not_null(app.title)
	_choose_names("Mei", "Zhao")
	app.return_to_title()
	assert_not_null(app.story, "only the game being played goes back to the title")


# --- development arguments --------------------------------------------------

func test_the_title_can_be_asked_for_with_a_game_going() -> void:
	_begin_game()
	app.panel.press()
	app.game.save_now()
	_close_app()
	app = _open_app(DevArguments.parse(["--screen=title"]))
	assert_not_null(app.title)
	assert_eq(app.title.mode, TitleScreen.Mode.CONTINUE)


func test_the_arguments_are_read_from_their_text() -> void:
	var parsed := DevArguments.parse(["--save-folder=user://x/", "--shot=/tmp/a.png", "--shot-after=2.5", "--screen=story", "--story-page=4", "--skip-panels", "--start-pulse", "--unknown"])
	assert_eq(parsed.save_folder, "user://x/")
	assert_eq(parsed.shot_path, "/tmp/a.png")
	assert_eq(parsed.shot_after, 2.5)
	assert_eq(parsed.screen, "story")
	assert_eq(parsed.story_page, 4)
	assert_true(parsed.skip_panels)
	assert_true(parsed.start_pulse)


func test_the_game_can_be_opened_on_a_place_and_a_sheet() -> void:
	var parsed := DevArguments.parse(["--screen=play", "--skip-panels", "--place=family", "--member=4"])
	assert_eq(parsed.place, "family")
	assert_eq(parsed.member, 4)
	_close_app()
	app = _open_app(parsed)
	assert_eq(app.shell.nav.current(), GameShell.PLACE_FAMILY)
	assert_eq(app.shell.family.shown_member(), 4)
	_close_app()
	app = _open_app(DevArguments.parse(["--screen=play", "--skip-panels", "--place=nowhere", "--stage=4"]))
	assert_eq(app.game.state.character.stage, 4)
	assert_true(app.game.is_open(Unlocks.Feature.TASKS))
	# An unknown place is ignored: the game opens where it was left, the family
	# chosen on the first opening.
	assert_eq(app.shell.nav.current(), GameShell.PLACE_FAMILY, "an unknown place is ignored")


func test_the_game_can_be_opened_straight_into_playing() -> void:
	_close_app()
	app = _open_app(DevArguments.parse(["--screen=play", "--skip-panels"]))
	assert_not_null(app.shell)
	assert_false(app.panel.is_open())
	assert_eq(app.game.state.player_full_name(), "Li Wei")


# --- helpers ----------------------------------------------------------------

func test_leaving_a_screen_fades_it_away_under_the_new_one() -> void:
	app.show_title()
	var leaving := app.title
	leaving.main_button.pressed.emit()
	assert_null(app.title, "the app has moved on at once")
	var arrived: Control = app._stage.get_child(app._stage.get_child_count() - 1)
	assert_ne(arrived, leaving)
	assert_true(is_instance_valid(leaving), "the old screen is still there, fading")
	assert_eq(leaving.process_mode, Node.PROCESS_MODE_DISABLED, "nothing in it runs any more")
	var blocker: Control = leaving.get_child(leaving.get_child_count() - 1)
	assert_eq(blocker.mouse_filter, Control.MOUSE_FILTER_STOP, "and nothing in it can be touched")
	assert_lt(leaving.get_index(), arrived.get_index(), "the new screen is on top")
	await wait_seconds(App.FADE_SECONDS / 2.0)
	assert_between(leaving.modulate.a, 0.01, 0.99, "half faded")
	await wait_seconds(App.FADE_SECONDS / 2.0 + 0.15)
	assert_false(is_instance_valid(leaving), "freed once faded")
	assert_almost_eq(arrived.modulate.a, 1.0, 0.001, "the new one has fully appeared")


func test_quick_changes_of_screen_leave_only_the_last_one() -> void:
	app.show_title()
	app.show_slots()
	app.show_title()
	app.show_slots()
	await wait_seconds(App.FADE_SECONDS + 0.2)
	var screens := app._stage.get_children()
	assert_eq(screens.size(), 1)
	assert_eq(screens[0], app.slots_screen)
	assert_almost_eq(app.slots_screen.modulate.a, 1.0, 0.001)


func test_a_fading_game_no_longer_plays() -> void:
	_begin_game()
	app.panel.press()
	var leaving := app.shell
	assert_not_null(leaving)
	_return_to_title()
	var qi_then := app.game.state.character.qi
	await wait_frames(10)
	assert_true(is_instance_valid(leaving))
	assert_eq(leaving.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_eq(app.game.state.character.qi, qi_then, "the old game screen does not keep the game going, or that time would count twice")


func _choose_names(given_name: String, family_name: String) -> void:
	app.title.main_button.pressed.emit()
	app.new_game.set_names(given_name, family_name)
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()


func _begin_game() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip()
	app.finish_chapter_card()


# Zhao Mei in slot 1 and Wang Lan in slot 2, which is open; the slots are shown.
func _two_games() -> void:
	_begin_game()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()
	app.slots_screen.start_buttons[2].pressed.emit()
	app.new_game.set_names("Lan", "Wang")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	_return_to_title()
	app.title.new_game_button.pressed.emit()


func _return_to_title() -> void:
	app.open_menu()
	assert_true(app.panel.press_text("Volver al menú principal"))
	assert_not_null(app.title)


func test_the_real_game_rolls_streaks_for_the_player() -> void:
	_close_app()
	dice = null
	app = _open_app()
	assert_not_null(app.game.pace_dice, "nothing was decided beforehand: real chance")
	assert_not_null(app.game.tide_dice)
	_close_app()
	dice = FixedDice.new()
	app = _open_app()
	assert_null(app.game.pace_dice, "a test that decides the dice gets no streaks unless it asks")
	assert_null(app.game.tide_dice, "nor tides")
	_close_app()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = clock
	app.dice = dice
	app.pace_dice = FixedDice.new([0.5, 0.5])
	app.arguments = DevArguments.new()
	add_child(app)
	assert_eq(app.game.pace_dice, app.pace_dice)


# --- the places of the game and the one it was left in ------------------------

func _shown_places() -> Array[String]:
	var nav := app.shell.nav
	nav.set_unfolded(true)
	var ids: Array[String] = []
	# From the round button up.
	var kids := nav.get_children()
	kids.reverse()
	for child: Node in kids:
		if child is NavBar.Place and (child as Control).visible:
			ids.append((child as NavBar.Place).id)
	nav.set_unfolded(false)
	return ids


func test_the_buttons_show_each_place_once_it_opens_and_the_valley_lies_under_them() -> void:
	_begin_game()
	assert_eq(_shown_places(), [GameShell.PLACE_CULTIVATION, GameShell.PLACE_FAMILY] as Array[String],
		"at stage 1 only what there is: no lock for what is to come")
	app.game.state.progress_peak = 2
	app.shell.advance(0.001)
	assert_eq(_shown_places(), [GameShell.PLACE_CULTIVATION, GameShell.PLACE_FAMILY, GameShell.PLACE_HALL, GameShell.PLACE_STORAGE, GameShell.PLACE_VALLEY] as Array[String],
		"the valley's events with them, from stage 2")
	assert_eq(app.shell.nav.title(GameShell.PLACE_STORAGE), "Almacén")
	# The map and the valley's list are places with no button: the map is
	# under all, the list opens from it.
	assert_true(app.shell.nav.is_open(GameShell.PLACE_MAP))
	assert_eq(app.shell.nav.home, GameShell.PLACE_MAP)


func test_a_new_game_starts_on_the_map() -> void:
	_begin_game()
	assert_eq(app.shell.nav.current(), GameShell.PLACE_MAP)
	assert_true(app.shell.map.visible)
	assert_false(app.shell.cultivation.visible)


func test_the_storehouse_opens_with_the_valley_and_shows_what_is_kept() -> void:
	_begin_game()
	app.panel.press()
	assert_false(app.shell.nav.is_open(GameShell.PLACE_STORAGE))
	app.game.state.character.stage = 2
	app.game.state.herbs = 12.0
	app.shell.advance(0.001)
	assert_true(app.shell.nav.is_open(GameShell.PLACE_STORAGE))
	assert_eq(app.shell.nav.is_open(GameShell.PLACE_STORAGE), app.shell.nav.is_open(GameShell.PLACE_VALLEY))
	app.shell.nav.choose(GameShell.PLACE_STORAGE)
	assert_true(app.shell.storage.visible)
	assert_false(app.shell.valley.visible)
	assert_eq(app.shell.storage.amount_text("herbs"), "12")
	app.game.state.herbs = 15.0
	app.shell.advance(0.001)
	assert_eq(app.shell.storage.amount_text("herbs"), "15", "it follows the game while on screen")


func test_the_storehouse_lists_each_thing_with_its_icon_and_the_debt_in_ember() -> void:
	_begin_game()
	app.panel.press()
	var storage := app.shell.storage
	storage.refresh()
	assert_eq(storage.store_text(), "Piedras espirituales: 5\nHierbas: 0\nRaíces de niebla: 0\nPíldoras de apoyo: 0\nDeuda con los Shen: 60 piedras")
	# Each thing on a tile of its own, with its painted icon.
	for thing: Array in StorageScreen.THINGS:
		var icons := storage.tile(thing[0]).find_children("*", "TextureRect", true, false)
		assert_eq(icons.size(), 1, thing[0])
		assert_eq((icons[0] as TextureRect).texture, GameIcons.texture(thing[0]))
	assert_eq(storage.debt_amount().text, "60 piedras")
	assert_eq(storage.debt_amount().get_theme_color("font_color"), Style.EMBER)
	assert_eq(storage.debt_share(), 0.0, "nothing paid yet")
	app.game.state.debt = 0.0
	storage.refresh()
	assert_eq(storage.debt_text(), "Deuda con los Shen: 0 piedras")
	assert_eq(storage.debt_amount().text, "Saldada")
	assert_eq(storage.debt_amount().get_theme_color("font_color"), Style.INK_DIM)
	assert_eq(storage.debt_share(), -1.0, "no bar once it is paid")


func test_the_game_opens_again_in_the_place_it_was_left_in() -> void:
	_begin_game()
	app.panel.press()
	app.game.state.character.stage = 2
	app.shell.advance(0.001)
	app.shell.nav.choose(GameShell.PLACE_VALLEY)
	assert_eq(SaveSlots.new(FOLDER).place(1), GameShell.PLACE_VALLEY)
	app.game.save_now()
	_close_app()
	app = _open_app()
	assert_not_null(app.shell)
	# The valley's list was left: the game opens on the map it hangs from.
	assert_eq(app.shell.nav.current(), GameShell.PLACE_MAP)
	assert_true(app.shell.map.visible)
	assert_false(app.shell.valley.visible)
	assert_false(app.shell.cultivation.visible)


func test_coming_back_from_the_title_goes_to_the_place_it_was_left_in() -> void:
	_begin_game()
	app.panel.press()
	app.game.state.character.stage = 2
	app.shell.advance(0.001)
	app.shell.nav.choose(GameShell.PLACE_STORAGE)
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_eq(app.shell.nav.current(), GameShell.PLACE_STORAGE)


func test_a_place_left_in_that_is_not_open_starts_on_the_map() -> void:
	_begin_game()
	app.panel.press()
	SaveSlots.new(FOLDER).remember_place(1, GameShell.PLACE_HALL)
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_false(app.shell.nav.is_open(GameShell.PLACE_HALL))
	assert_eq(app.shell.nav.current(), GameShell.PLACE_MAP)


func test_a_place_that_does_not_exist_starts_on_the_map() -> void:
	_begin_game()
	app.panel.press()
	SaveSlots.new(FOLDER).remember_place(1, "dragon_lair")
	_return_to_title()
	app.title.main_button.pressed.emit()
	assert_eq(app.shell.nav.current(), GameShell.PLACE_MAP)


func test_each_slot_remembers_its_own_place() -> void:
	_two_games()
	var saved := SaveSlots.new(FOLDER)
	saved.remember_place(1, GameShell.PLACE_FAMILY)
	assert_eq(saved.place(2), "")
	app.slots_screen.play_buttons[2].pressed.emit()
	assert_eq(app.shell.nav.current(), GameShell.PLACE_MAP, "slot 2 was never left anywhere")


func test_the_valleys_map_reads_its_models_with_no_flag_given() -> void:
	_begin_game()
	app.panel.press()
	assert_eq(app.shell.valley_models, ValleyMap.models_dir(), "art_bases/ when on this machine, else none")
	_close_app()
	app = _open_app(DevArguments.parse(PackedStringArray(["--map3d=/some/where"])))
	assert_eq(app.shell.valley_models, "/some/where", "--map3d=dir reads another folder")


## The store of slot 1, where a game begun in a test is saved.
func _slot_1() -> SaveStore:
	return SaveSlots.new(FOLDER).store(1)


func _open_app(arguments: DevArguments = null) -> App:
	var opened: App = load("res://src/ui/app.tscn").instantiate()
	opened.look_pack = ""  # straight to the names: the look-maker has its own tests
	opened.save_folder = FOLDER
	opened.clock = clock
	opened.dice = dice
	opened.family_dice = SeededDice.new(1)
	opened.arguments = arguments if arguments != null else DevArguments.new()
	add_child(opened)
	return opened


func _close_app() -> void:
	remove_child(app)
	app.free()


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clear() -> void:
	if is_instance_valid(app) and app.get_parent() == self:
		_close_app()
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func test_closing_a_place_or_touching_it_again_shows_the_map() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)
	assert_true(shell.back_button.visible, "a place shows the way back")
	shell.back_button.pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)
	assert_true(shell.map.visible)
	assert_false(shell.cultivation.visible)
	assert_false(shell.back_button.visible, "the map needs no way back")
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.nav.place(GameShell.PLACE_CULTIVATION).pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP, "touching the place on screen closes it")


func test_the_events_waiting_show_on_the_menu_and_open_from_it() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	app.game.state.character.stage = 3
	shell.advance(0.001)
	shell.show_map()
	assert_eq(shell.nav.badge_text(GameShell.PLACE_VALLEY), "", "no events, no number")
	assert_true(app.game.force_event("beast"))
	shell.advance(0.001)
	var n := app.game.events().size()
	assert_eq(shell.nav.badge_text(GameShell.PLACE_VALLEY), str(n))
	assert_gte(shell.nav.waiting(), n, "the folded menu counts them too")
	shell.nav.menu.pressed.emit()
	shell.nav.place(GameShell.PLACE_VALLEY).pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_VALLEY)
	assert_true(shell.valley.visible)


func test_the_resources_float_over_the_top_with_no_band() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	assert_eq(shell.resources.get_parent(), shell.map.get_parent(), "over the places, not above them")
	assert_eq(shell.map.offset_top, 0.0, "the map reaches the very top")
	for place: Control in [shell.cultivation, shell.family, shell.hall, shell.storage, shell.valley]:
		assert_eq(place.offset_top, float(ResourceBar.HEIGHT), "%s starts below the resources" % place.name)
	assert_eq(shell.resources.mouse_filter, Control.MOUSE_FILTER_IGNORE, "touches go through to the map")
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_gt(shell.resources.get_index(), shell.family.get_index(), "the resources over the place shown")
	assert_lt(shell.resources.get_index(), shell.nav.get_index(), "under the round buttons")


func test_the_round_buttons_show_over_the_map_and_in_every_place() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	shell.show_map()
	assert_true(shell.nav.visible, "over the map")
	assert_same(shell.nav.get_parent(), shell.map.get_parent(), "floating on the map, not in a bar under it")
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_true(shell.nav.visible, "inside a place too, to go straight to another")
	assert_true(shell.back_button.visible, "with the valley disc at the other corner")
	shell.nav.set_unfolded(true)
	assert_false(shell.nav.place(GameShell.PLACE_FAMILY).visible, "the place on screen is not offered")
	assert_true(shell.nav.place(GameShell.PLACE_CULTIVATION).visible)
	shell.nav.place(GameShell.PLACE_CULTIVATION).pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION, "from Familia to Cultivo in one touch")
	assert_true(shell.cultivation.visible)
	shell.show_map()
	shell.map.show_person(ForceLooks.PLAYER)
	assert_false(shell.nav.visible, "a card is alone over the map")
	shell.map.close_person()
	assert_true(shell.nav.visible)


func test_the_map_has_no_list_button_of_its_own() -> void:
	_begin_game()
	app.panel.press()
	app.game.state.progress_peak = 2
	app.shell.advance(0.001)
	assert_null(app.shell.map.find_child("ListButton", true, false))
	assert_null(app.shell.map.find_child("EventsButton", true, false))


# --- the path of cultivation ------------------------------------------------

func test_the_power_of_the_force_floats_by_the_resources() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(0.001)
	assert_eq(app.shell.resources.power_chip.text, Format.whole(app.game.family_power()))


func test_touching_the_power_opens_the_ranking_of_the_force() -> void:
	_begin_game()
	app.panel.press()
	app.shell.resources.power_chip.pressed.emit()
	assert_true(app.shell.path_sheet.visible)
	assert_eq(app.shell.path_sheet.tab, PathSheet.Tab.RANKING)
	assert_eq(app.shell.path_sheet.ranked_realm, PathSheet.WHOLE_FORCE)
	assert_true(app.corner_button.disabled, "the menu's button lies under the veil")
	app.shell.path_sheet.close_button.pressed.emit()
	assert_false(app.shell.path_sheet.visible)
	assert_false(app.corner_button.disabled)


func test_the_path_button_of_cultivo_opens_the_realms() -> void:
	_begin_game()
	app.panel.press()
	app.shell.nav.choose("cultivation")
	app.shell.cultivation.path_button.pressed.emit()
	assert_true(app.shell.path_sheet.visible)
	assert_eq(app.shell.path_sheet.tab, PathSheet.Tab.REALMS)
	# Over everything but the guide spark, which can speak of it.
	assert_eq(app.shell.path_sheet.get_index(), app.shell.path_sheet.get_parent().get_child_count() - 2, "over everything")
	assert_eq(app.shell.guide.get_index(), app.shell.path_sheet.get_index() + 1, "the spark over it")


# The screen fills any phone, taller or wider than 9:16: the drawing grows
# with the window instead of leaving black bands at the sides.
func test_the_screen_grows_to_fill_any_window_without_black_bands() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")
