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

func test_the_first_launch_opens_the_title_with_one_way_in() -> void:
	assert_not_null(app.title)
	assert_eq(app.title.mode, TitleScreen.Mode.NEW)
	assert_eq(app.title.main_button.text, "Comenzar")
	assert_null(app.title.start_over_button)
	assert_false(app.panel.is_open())
	assert_false(app.game.state.begun)


func test_beginning_asks_for_the_names_with_a_suggestion() -> void:
	app.title.main_button.pressed.emit()
	assert_null(app.title)
	assert_eq(app.new_game.given_field.text, "Mei")
	assert_eq(app.new_game.family_field.text, "Li")
	assert_eq(app.new_game.preview.text, "Li Mei")
	assert_false(app.new_game.begin_button.disabled)


func test_another_suggestion_can_be_asked_for() -> void:
	app.title.main_button.pressed.emit()
	app.new_game.suggest()
	assert_eq(app.new_game.preview.text, "Ma Yuqing")


func test_names_that_cannot_be_used_do_not_let_the_player_begin() -> void:
	app.title.main_button.pressed.emit()
	for bad: Array in [["", "Zhao"], ["Mei", ""], ["M3i", "Zhao"], ["   ", "Zhao"]]:
		app.new_game.set_names(bad[0], bad[1])
		assert_true(app.new_game.begin_button.disabled, str(bad))
		assert_string_contains(app.new_game.preview.text, "Solo letras")
		app.new_game.submit()
		assert_null(app.story, "the story did not open")


func test_the_names_lead_to_the_opening_which_names_the_player() -> void:
	_choose_names("Mei", "Zhao")
	assert_not_null(app.story)
	assert_eq(app.story.page_number(), 1)
	assert_string_contains(app.story.page_text(), "la familia Zhao")
	app.story.advance()
	assert_string_contains(app.story.page_text(), "es tuyo, Mei")
	assert_eq(app.story.next_button.text, "Seguir")
	assert_false(app.game.state.begun, "the game has not begun yet")


func test_the_last_page_of_the_opening_begins_the_game() -> void:
	_choose_names("Mei", "Zhao")
	for _page in range(5):
		app.story.advance()
	assert_eq(app.story.page_number(), 6)
	assert_eq(app.story.next_button.text, "Empezar")
	app.story.advance()
	assert_null(app.story)
	assert_not_null(app.shell)
	assert_true(app.game.state.begun)
	assert_eq(app.game.state.player_full_name(), "Zhao Mei")
	assert_eq(app.panel.title_text(), "Etapa 1: Piel")
	assert_eq(_slot_1().load().state.player_full_name(), "Zhao Mei")


func test_the_opening_can_be_skipped() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip_button.pressed.emit()
	assert_not_null(app.shell)
	assert_true(app.game.state.begun)


func test_the_lamps_follow_the_story() -> void:
	_choose_names("Mei", "Zhao")
	assert_eq(app.story._art.lamp, StoryPage.Lamp.OUT)
	for _page in range(3):
		app.story.advance()
	assert_eq(app.story._art.lamp, StoryPage.Lamp.LIT)
	app.story.advance()
	assert_eq(app.story._art.old_lamp, StoryPage.OldLamp.LEANING)


# --- playing ----------------------------------------------------------------

func test_the_game_is_played_inside_the_shell() -> void:
	_begin_game()
	app.panel.press()
	var screen := app.shell.cultivation
	assert_eq(screen._name_label.text, "Zhao Mei")
	app.shell.advance(HOUR / 2.0)
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001)
	assert_eq(screen._qi_label.text, "50 / 100 de qi")


func test_guided_cultivation_is_there_from_the_start() -> void:
	_begin_game()
	app.panel.press()
	var screen := app.shell.cultivation
	assert_true(screen._impulse_bar.visible)
	assert_string_contains(screen._circuit_view.hint, "Toca un punto")
	screen.tap_point(0)
	assert_true(screen.runner.is_running())


func test_the_hall_opens_at_the_second_stage() -> void:
	_begin_game()
	app.panel.press()
	var shell := app.shell
	assert_true(shell.nav.is_open(GameShell.PLACE_FAMILY))
	assert_false(shell.nav.is_open(GameShell.PLACE_HALL))
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION, "it stays where it was")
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


func test_starting_over_asks_first() -> void:
	_begin_game()
	app.panel.press()
	app.shell.advance(HOUR / 2.0)
	_return_to_title()
	app.title.start_over_button.pressed.emit()
	assert_eq(app.panel.title_text(), "Empezar de nuevo")
	app.panel.press(false)
	assert_not_null(app.title, "declining changes nothing")
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001)
	app.title.start_over_button.pressed.emit()
	app.panel.press()
	assert_not_null(app.new_game)
	assert_eq(app.game.state.character.qi, 0.0)
	assert_false(app.game.state.begun)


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
	assert_null(app.title.main_button)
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
	assert_eq(app.corner_button.text, "Ajustes", "on the title")
	_choose_names("Mei", "Zhao")
	assert_eq(app.corner_button.text, "Ajustes", "in the opening")
	app.story.skip()
	assert_eq(app.corner_button.text, "Menú")
	app.panel.press()
	_return_to_title()
	assert_eq(app.corner_button.text, "Ajustes")


func test_on_the_title_the_corner_opens_the_settings() -> void:
	app.corner_button.pressed.emit()
	assert_true(app.sound_panel.visible)
	assert_false(app.panel.is_open())


func test_the_menu_offers_settings_the_title_and_going_on() -> void:
	_begin_game()
	app.panel.press()
	app.corner_button.pressed.emit()
	assert_true(app.panel.is_open(), "the pulse waits while the menu is open, as with any panel")
	assert_eq(app.panel.title_text(), "Menú")
	assert_eq(app.panel.button_texts(), PackedStringArray(["Ajustes", "Volver al menú principal", "Seguir jugando"]))


func test_going_on_closes_the_menu_and_stays_in_the_game() -> void:
	_begin_game()
	app.panel.press()
	app.open_menu()
	assert_true(app.panel.press_text("Seguir jugando"))
	assert_false(app.panel.is_open())
	assert_not_null(app.shell)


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
	assert_eq(app.shell.nav.current(), GameShell.PLACE_CULTIVATION, "an unknown place is ignored")


func test_the_game_can_be_opened_straight_into_playing() -> void:
	_close_app()
	app = _open_app(DevArguments.parse(["--screen=play", "--skip-panels"]))
	assert_not_null(app.shell)
	assert_false(app.panel.is_open())
	assert_eq(app.game.state.player_full_name(), "Li Wei")


# --- helpers ----------------------------------------------------------------

func _choose_names(given_name: String, family_name: String) -> void:
	app.title.main_button.pressed.emit()
	app.new_game.set_names(given_name, family_name)
	app.new_game.begin_button.pressed.emit()


func _begin_game() -> void:
	_choose_names("Mei", "Zhao")
	app.story.skip()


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
	app.save_folder = FOLDER
	app.clock = clock
	app.dice = dice
	app.pace_dice = FixedDice.new([0.5, 0.5])
	app.arguments = DevArguments.new()
	add_child(app)
	assert_eq(app.game.pace_dice, app.pace_dice)


## The store of slot 1, where a game begun in a test is saved.
func _slot_1() -> SaveStore:
	return SaveSlots.new(FOLDER).store(1)


func _open_app(arguments: DevArguments = null) -> App:
	var opened: App = load("res://src/ui/app.tscn").instantiate()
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
