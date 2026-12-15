extends GutTest
## The guide spark inside the game: a new game begins with the first launch,
## the top bar's chips are found, a place's first visit is told there and
## only there, a later visit tells its second lesson, what opens brings its
## lesson, and --no-guide keeps it silent.

const FOLDER := "user://test_guide_in_game/"

var app: App
var shell: GameShell
var clock: FixedClock


func before_each() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
	clock = FixedClock.new()
	app = _open(DevArguments.new())
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	shell = app.shell


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
		DirAccess.remove_absolute(FOLDER)


func _open(arguments: DevArguments) -> App:
	var opened: App = load("res://src/ui/app.tscn").instantiate()
	opened.look_pack = ""
	opened.save_folder = FOLDER
	opened.clock = clock
	opened.dice = FixedDice.new([0.0, 0.0])
	opened.family_dice = SeededDice.new(21)
	opened.arguments = arguments
	add_child(opened)
	return opened


func _close_panels() -> void:
	while app.panel.is_open():
		app.panel.press()


func test_a_new_game_waits_for_the_panel_then_the_spark_greets() -> void:
	assert_true(app.panel.is_open(), "the panel of the first stage")
	shell.guide._process(5.0)
	assert_eq(shell.guide.telling(), "", "never over a panel")
	_close_panels()
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(shell.guide.telling(), "inicio.valle")


func test_the_chips_of_the_top_bar_are_found() -> void:
	for kind: String in ["stones", "herbs", "roots", "pills", "power"]:
		assert_true(shell.guide_target("bar:" + kind).has_area(), kind)
	assert_true(shell.guide_target("bar:notices").has_area())
	assert_true(shell.guide_target("nav:menu").has_area())
	assert_eq(shell.guide_target("nothing:here"), Rect2())


func test_a_first_visit_is_told_there_and_a_later_one_tells_more() -> void:
	_close_panels()
	shell.guide_book.done("inicio.valle")
	shell.guide_book.done("inicio.arriba")
	shell.guide_book.done("inicio.camino")
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_true(shell.guide_book.waiting().has("cultivo.pantalla"))
	shell.nav.choose(GameShell.PLACE_MAP)
	shell.guide._process(30.0)
	assert_eq(shell.guide.telling(), "", "the lesson of Cultivo waits for Cultivo")
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.guide._process(GuideDirector.SOON + 0.01)
	assert_eq(shell.guide.telling(), "cultivo.pantalla")
	shell.guide.skip()
	shell.guide.skip()
	shell.nav.choose(GameShell.PLACE_MAP)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_true(shell.guide_book.waiting().has("cultivo.detalles"), "the second visit")


func test_entering_cultivo_answers_the_spark_that_asked_for_it() -> void:
	_close_panels()
	shell.guide.tell("inicio.camino")
	shell.guide.touch()
	assert_eq(shell.guide.line_index(), 1)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_eq(shell.guide.telling(), "", "it asked to go there, and the player went")
	assert_true(shell.guide_book.was_heard("inicio.camino"))


func test_what_opens_brings_its_lesson() -> void:
	_close_panels()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	assert_true(shell.guide_book.waiting().has("abre.salon"))
	assert_true(shell.guide_book.waiting().has("abre.valle"))


func test_with_no_guide_it_stays_silent() -> void:
	remove_child(app)
	app.free()
	TestFolders.clear(FOLDER)
	var arguments := DevArguments.parse(["--no-guide"])
	app = _open(arguments)
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	_close_panels()
	assert_false(app.shell.guide.visible)
	assert_false(app.shell.guide.is_processing())


# --- part 3: the start and Cultivo ----------------------------------------------

func _hear_start() -> void:
	_close_panels()
	for id: String in ["inicio.valle", "inicio.arriba", "inicio.camino"]:
		shell.guide_book.done(id)


func test_the_parts_of_cultivo_are_found_only_there() -> void:
	_hear_start()
	assert_eq(shell.guide_target("cultivation:qi_bar"), Rect2(), "not on the map")
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	await get_tree().process_frame
	await get_tree().process_frame
	for part: String in ["qi_bar", "speed", "circuit", "impulse", "details", "path"]:
		assert_true(shell.guide_target("cultivation:" + part).has_area(), part)
	assert_eq(shell.guide_target("cultivation:nothing"), Rect2())


func test_the_guided_cultivation_waits_for_the_first_touch_and_a_lap() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.guide.tell("cultivo.guiado")
	shell.cultivation.tap_point(0)
	assert_eq(shell.guide.line_index(), 1, "the first touch starts the pulse and the spark goes on")
	shell.cultivation.guide_happened.emit("circuit:lap")
	assert_eq(shell.guide.line_index(), 2, "a lap done")


func test_rising_a_stage_brings_its_whisper() -> void:
	_hear_start()
	app.game.state.character.qi = 1_000_000.0
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("cultivo.etapa"))


func test_an_injury_brings_the_lesson_of_healing_once() -> void:
	_hear_start()
	app.game.state.family[0].character.injury_seconds_left = 3600.0
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("familia.curar"))
	shell.guide_book.done("familia.curar")
	shell.advance(0.001)
	assert_false(shell.guide_book.waiting().has("familia.curar"), "never again")


func test_a_building_of_the_map_is_found_on_screen() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_MAP)
	shell.map.camera.place()
	await get_tree().process_frame
	var hall := shell.map.site_rect("hall")
	assert_true(hall.has_area(), "the hall stands in view from the start")
	assert_true(Rect2(Vector2.ZERO, shell.map.size).encloses(hall))
	assert_eq(shell.map.site_rect("nowhere"), Rect2())
	shell.map.look_at_site("fields")
	assert_true(shell.map.camera.is_gliding())
	for frame in 120:
		shell.map.camera._process(0.05)
	assert_false(shell.map.camera.is_gliding(), "it gets there")
	assert_almost_eq(shell.map.camera.focus.distance_to(ValleyCamera.clamp_focus(ValleyLayout.site("fields").centre)), 0.0, 0.1)


# --- part 4: the places ---------------------------------------------------------

func test_the_places_give_what_their_lessons_point_at() -> void:
	_hear_start()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	shell.nav.choose(GameShell.PLACE_FAMILY)
	await get_tree().process_frame
	assert_true(shell.guide_target("family:list").has_area())
	assert_true(shell.guide_target("family:groups").has_area())
	shell.show_member(app.game.state.family[0].id)
	await get_tree().process_frame
	for part: String in ["medals", "tabs", "recognize"]:
		assert_true(shell.guide_target("sheet:" + part).has_area(), part)
	shell.nav.choose(GameShell.PLACE_HALL)
	await get_tree().process_frame
	assert_true(shell.guide_target("hall:mine").has_area())
	assert_true(shell.guide_target("hall:legend").has_area())
	shell.nav.choose(GameShell.PLACE_STORAGE)
	await get_tree().process_frame
	assert_true(shell.guide_target("storage:tiles").has_area())
	assert_true(shell.guide_target("storage:debt").has_area())
	shell.nav.choose(GameShell.PLACE_VALLEY)
	await get_tree().process_frame
	assert_true(shell.guide_target("valley:tabs").has_area())


func test_opening_a_sheet_tells_of_it_and_then_of_recognising() -> void:
	_hear_start()
	shell.show_member(app.game.state.family[0].id)
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("familia.ficha"))
	shell.guide._process(GuideDirector.SOON + 0.01)
	assert_eq(shell.guide.telling(), "familia.ficha", "told at once, over the sheet")
	shell.guide.skip()
	shell.guide._process(0.01)
	assert_eq(shell.guide.telling(), "familia.reconocer")


func test_a_lesson_of_the_sheet_waits_while_the_sheet_is_closed() -> void:
	_hear_start()
	shell.show_member(app.game.state.family[0].id)
	shell.advance(0.001)
	shell.family.close_member()
	shell.guide._process(30.0)
	assert_eq(shell.guide.telling(), "familia.lista", "the list's own lesson, now that the list shows")
	shell.guide.skip()
	shell.guide._process(30.0)
	assert_eq(shell.guide.telling(), "", "the sheet's waits for a sheet")
	assert_true(shell.guide_book.waiting().has("familia.ficha"))


func test_the_list_of_notices_has_its_lesson_over_it_and_nothing_else() -> void:
	_hear_start()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	app.game.event_dice = FixedDice.new()
	app.game.force_event("beast")
	shell.advance(0.001)
	for id: String in shell.guide_book.waiting():
		shell.guide_book.done(id)
	shell.guide_book.happen("enter:hall")
	shell.open_notices()
	shell.advance(0.001)
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(shell.guide.telling(), "avisos.primera")
	for frame in 3:
		await get_tree().process_frame
	assert_true(shell.guide_target("notices").has_area())
	assert_gt(shell.guide.get_index(), shell.notice_board.get_index(), "the spark speaks over the list")


func test_a_dimmed_button_touched_brings_its_whisper() -> void:
	_hear_start()
	WhyNot.tell(shell, "Faltan piedras: tienes 1 de 5.")
	assert_true(shell.guide_book.waiting().has("porque.primero"))


func test_an_event_brings_its_lesson_and_the_merchant_his() -> void:
	_hear_start()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	app.game.event_dice = FixedDice.new()
	assert_true(app.game.force_event("merchant"))
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("suceso.primero"))
	assert_true(shell.guide_book.waiting().has("suceso.mercader"))


func test_a_repaired_hall_is_told() -> void:
	_hear_start()
	app.game.state.hall_repaired = true
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("salon.reparado"))


# --- part 6: the menu -------------------------------------------------------------

func test_the_menu_offers_the_lessons_heard_and_the_switch() -> void:
	_hear_start()
	app.open_menu()
	assert_true(app.panel.press_text("Lo que dijo la chispa"))
	assert_true(app.panel.is_open())
	assert_eq(app.panel.title_text(), "Lo que dijo la chispa")
	assert_true(app.panel.press_text("El primer paso"), "each heard by its title")
	assert_eq(shell.guide.telling(), "inicio.camino", "told again")
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP, "where it points: the map")


func test_a_lesson_heard_again_is_told_in_its_place() -> void:
	_hear_start()
	shell.guide_book.done("salon.primera")
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	shell.replay_lesson("salon.primera")
	assert_eq(shell.nav.current(), GameShell.PLACE_HALL)
	assert_eq(shell.guide.telling(), "salon.primera")


func test_a_new_game_has_nothing_heard_to_offer_yet() -> void:
	_close_panels()
	app.open_menu()
	assert_false(app.panel.press_text("Lo que dijo la chispa"))
	app.panel.press_text("Seguir jugando")


func test_switching_the_guide_off_keeps_only_decisions_and_is_kept() -> void:
	_hear_start()
	app.open_menu()
	assert_true(app.panel.press_text("Guía de la chispa: sí"))
	assert_false(shell.guide.enabled)
	assert_false(SoundSettings.load_from(FOLDER).guide, "kept with the device's settings")
	app.open_menu()
	assert_true(app.panel.press_text("Guía de la chispa: no"))
	assert_true(shell.guide.enabled)
	assert_true(SoundSettings.load_from(FOLDER).guide)


func test_many_lessons_heard_go_by_groups_that_fit_the_screen() -> void:
	_hear_start()
	for id in shell.guide_book.lessons.order:
		shell.guide_book.done(id)
	var counted := 0
	for group: String in App.LESSON_GROUPS:
		var size := 0
		for id in shell.guide_book.lessons.order:
			if App.lesson_group(id) == group:
				size += 1
		# Ten rows took 430 of 1200 pixels in the picture: sixteen and "Volver" fit.
		assert_lte(size, 16, "%s fits the screen" % group)
		counted += size
	assert_eq(counted, shell.guide_book.lessons.order.size(), "every lesson in one group")
	for id in shell.guide_book.lessons.order:
		var group := App.lesson_group(id)
		var known := false
		for start: String in App.LESSON_GROUPS[group]:
			known = known or id.begins_with(start)
		assert_true(known, "%s has a group of its own" % id)
	app.open_lessons()
	assert_eq(app.panel.body_text(), "Elige de qué parte del juego.")
	assert_true(app.panel.press_text("La familia (11)"))
	assert_true(app.panel.press_text("Reconocer"))
	assert_eq(shell.guide.telling(), "familia.reconocer")


# --- the opening leads ------------------------------------------------------------

func test_while_the_opening_leads_the_menu_and_going_back_wait() -> void:
	_close_panels()
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_true(shell.guide.leading())
	assert_true(app.corner_button.disabled, "the menu waits")
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_false(shell.go_back(), "no way back out of it")
	shell.guide.skip()
	assert_false(shell.guide.leading())
	assert_false(app.corner_button.disabled, "skipped: the menu answers again")
	assert_true(shell.go_back())


func test_the_opening_goes_on_into_cultivo_before_anything_else() -> void:
	_close_panels()
	shell.guide_book.done("inicio.valle")
	shell.guide_book.done("inicio.arriba")
	shell.guide_book.happen("hall_repaired")
	shell.guide.tell("inicio.camino")
	shell.guide.touch()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_true(shell.guide.leading(), "between its lessons it still leads")
	assert_true(app.corner_button.disabled)
	shell.guide._process(0.01)
	assert_eq(shell.guide.telling(), "cultivo.pantalla")
