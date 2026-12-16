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


# Tells what waits now, as the director would on its next frame.
func _next() -> void:
	shell.advance(0.001)
	shell.guide._process(GuideDirector.SOON + 0.01)


func _touches(count: int) -> void:
	for i in count:
		shell.guide.touch()


# A finger dragged across the screen, as the spark catches it and hands it on.
func _drag_valley() -> void:
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = Vector2(360, 600)
	shell.guide._gui_input(press)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(260, 600)
	drag.relative = Vector2(-100, 0)
	shell.guide._gui_input(drag)
	var lift := InputEventScreenTouch.new()
	lift.pressed = false
	lift.position = Vector2(260, 600)
	shell.guide._gui_input(lift)


func test_the_opening_walks_through_everything_open_at_the_start() -> void:
	_close_panels()
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(shell.guide.telling(), "inicio.valle")
	_touches(1)
	_touches(3)
	assert_eq(shell.guide.line_index(), 1, "it waits for the valley to be moved")
	var focus := shell.map.camera.focus
	_drag_valley()
	assert_ne(shell.map.camera.focus, focus, "the finger moved the valley")
	assert_eq(shell.guide.line_index(), 2, "moved: it goes on")
	_touches(1)
	_next()
	assert_eq(shell.guide.telling(), "inicio.arriba")
	_touches(4)
	_next()
	assert_eq(shell.guide.telling(), "inicio.poder")
	shell.resources.power_chip.pressed.emit()
	assert_true(shell.path_sheet.visible, "the fist opens who weighs most")
	assert_eq(shell.guide.line_index(), 1)
	_touches(3)
	shell.advance(0.001)
	assert_eq(shell.guide.line_index(), 1, "it waits for the path to be closed")
	shell.path_sheet.close_button.pressed.emit()
	_next()
	assert_eq(shell.guide.telling(), "inicio.camino")
	_touches(1)
	assert_eq(shell.guide.asked_site(), "meditation")
	shell.map.show_card("meditation")
	_next()
	assert_eq(shell.guide.telling(), "mapa.edificio", "the card, once opened")
	_touches(2)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	_next()
	assert_eq(shell.guide.telling(), "cultivo.pantalla")
	_touches(2)
	(shell.cultivation.guide_part("speed") as Button).pressed.emit()
	assert_true(shell.cultivation.info.visible, "the speed's sheet")
	assert_eq(shell.guide.line_index(), 3)
	_touches(2)
	shell.advance(0.001)
	assert_eq(shell.guide.line_index(), 3, "it waits for the sheet to be closed")
	shell.cultivation.info.close_button.pressed.emit()
	_next()
	assert_eq(shell.guide.telling(), "cultivo.poder")
	assert_eq(shell.guide.line_index(), 0)
	shell.advance(0.001)
	assert_eq(shell.guide.line_index(), 0, "it waits for the power to be touched")
	shell.cultivation.power_tag().pressed.emit()
	assert_true(shell.cultivation.info.visible, "the sheet of power")
	assert_string_contains(shell.cultivation.info.text(), "Base: Temple del Cuerpo, etapa 1")
	assert_eq(shell.guide.line_index(), 1)
	shell.cultivation.info.close_button.pressed.emit()
	_next()
	assert_eq(shell.guide.telling(), "cultivo.guiado")
	shell.cultivation.tap_point(0)
	shell.cultivation.guide_happened.emit("circuit:lap")
	_touches(2)
	assert_eq(shell.guide.line_index(), 4)
	_touches(2)
	shell.cultivation.hold_centre(CultivationScreen.BREATH_SECONDS + 0.1)
	_next()
	assert_eq(shell.guide.telling(), "cultivo.detalles")
	(shell.cultivation.guide_part("details") as Button).pressed.emit()
	assert_true(shell.cultivation.info.visible, "the sheet of the i")
	_touches(2)
	shell.advance(0.001)
	assert_eq(shell.guide.line_index(), 3)
	shell.cultivation.info.close_button.pressed.emit()
	_next()
	assert_eq(shell.guide.telling(), "cultivo.camino")
	shell.cultivation.path_button.pressed.emit()
	assert_true(shell.path_sheet.visible, "the path opened")
	assert_eq(shell.guide.line_index(), 1)
	shell.path_sheet.close_button.pressed.emit()
	_next()
	assert_eq(shell.guide.telling(), "mapa.lugares")
	_touches(1)
	shell.back_button.pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP, "the way back, tried")
	assert_eq(shell.guide.line_index(), 2)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	_next()
	assert_eq(shell.guide.telling(), "familia.lista")
	_touches(1)
	shell.family.group_pick.choose("youths")
	assert_eq(shell.family.group, "youths")
	assert_eq(shell.guide.line_index(), 2)
	shell.show_member(app.game.state.family[0].id)
	_next()
	assert_eq(shell.guide.telling(), "familia.ficha", "the sheet, once one is opened")
	_touches(3)
	assert_eq(shell.guide.line_index(), 1, "it waits for a medallion")
	(shell.family.guide_part("medals") as PersonMedals).medal(PersonMedals.ROOT).pressed.emit()
	assert_eq(shell.guide.line_index(), 2)
	(shell.family.guide_part("tab_character") as Button).pressed.emit()
	assert_eq(shell.family.tab, FamilyScreen.Tab.CHARACTER)
	(shell.family.guide_part("tab_flame") as Button).pressed.emit()
	assert_eq(shell.family.tab, FamilyScreen.Tab.FLAME)
	_touches(1)
	_next()
	assert_eq(shell.guide.telling(), "familia.reconocer")
	_touches(4)
	assert_eq(shell.guide.line_index(), 2, "it waits for Reconocer")
	shell.family.recognize_button().pressed.emit()
	assert_eq(app.game.state.recognized_member, app.game.state.family[0].id, "recognised")
	_next()
	assert_eq(shell.guide.telling(), "avisos.primera")
	assert_true(shell.guide.leading())
	shell.message_button.pressed.emit()
	assert_true(shell.notice_board.visible)
	assert_eq(shell.guide.line_index(), 1, "it speaks over the notices")
	_touches(2)
	_next()
	assert_eq(shell.guide.telling(), "", "that is all")
	assert_false(shell.guide.leading())
	for id in shell.guide_book.lessons.opening():
		assert_true(shell.guide_book.was_heard(id), id)
	shell.notice_board.close()
	shell.nav.choose(GameShell.PLACE_MAP)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.guide._process(30.0)
	assert_eq(shell.guide.telling(), "", "nothing more on later visits")


func test_while_it_leads_a_touch_on_the_map_opens_only_the_building_it_asks_for() -> void:
	_close_panels()
	assert_eq(shell.map.lead_site.call(), "", "before it leads, the map is free")
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(shell.map.lead_site.call(), "-", "while it reads, no building nor person answers")
	shell.guide.tell("inicio.camino")
	shell.guide.touch()
	assert_eq(shell.map.lead_site.call(), "meditation")


func test_a_lesson_of_the_opening_waits_for_its_place_and_frees_the_game_meanwhile() -> void:
	_close_panels()
	for id: String in ["inicio.valle", "inicio.arriba", "inicio.poder", "inicio.camino", "mapa.edificio",
			"cultivo.pantalla", "cultivo.guiado", "cultivo.detalles", "cultivo.camino", "mapa.lugares"]:
		shell.guide_book.done(id)
	assert_true(shell.guide_book.waiting().has("familia.lista"))
	shell.guide._process(30.0)
	assert_eq(shell.guide.telling(), "", "on the map, the list's lesson waits (a game closed halfway)")
	assert_false(shell.guide.leading(), "and the game is free meanwhile")
	shell.nav.choose(GameShell.PLACE_FAMILY)
	_next()
	assert_eq(shell.guide.telling(), "familia.lista")


func test_entering_cultivo_answers_the_spark_that_asked_for_it() -> void:
	_close_panels()
	shell.guide.tell("mapa.edificio")
	_touches(2)
	assert_eq(shell.guide.line_index(), 2)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_eq(shell.guide.telling(), "", "it asked to go there, and the player went")
	assert_true(shell.guide_book.was_heard("mapa.edificio"))


func test_what_opens_brings_its_lesson() -> void:
	_close_panels()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	assert_true(shell.guide_book.waiting().has("abre.salon"), "the tour of stage 2: the Hall, Sucesos and the storehouse")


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
	for id in shell.guide_book.lessons.opening():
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


func test_rising_a_stage_brings_only_what_it_opens() -> void:
	_hear_start()
	app.game.state.character.qi = 1_000_000.0
	shell.advance(0.001)
	assert_gt(app.game.state.character.stage, 1)
	for id in shell.guide_book.waiting():
		var told := shell.guide_book.lessons.lesson(id)
		assert_true(told.when.begins_with("open:") or told.priority == 2 or told.when == "story_moment",
				id + ": what opens, what asks for a decision or the story")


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


func test_after_the_opening_a_sheet_a_card_the_notices_or_a_dimmed_button_bring_nothing() -> void:
	_hear_start()
	shell.show_member(app.game.state.family[0].id)
	shell.advance(0.001)
	shell.family.close_member()
	shell.map.show_card("storehouse")
	shell.advance(0.001)
	shell.map.close_card()
	shell.open_notices()
	shell.advance(0.001)
	WhyNot.tell(shell, "Faltan piedras: tienes 1 de 5.")
	assert_eq(shell.guide_book.waiting(), [] as Array[String])
	assert_gt(shell.guide.get_index(), shell.notice_board.get_index(), "the spark would speak over the list")


func test_the_parts_of_the_notices_and_the_places_disc_are_found() -> void:
	_hear_start()
	assert_eq(shell.guide_target("nav:family"), Rect2(), "folded: Familia does not show")
	shell.nav.set_unfolded(true)
	await get_tree().process_frame
	assert_true(shell.guide_target("nav:family").has_area())


func test_an_event_brings_its_lesson() -> void:
	_hear_start()
	app.game.state.character.stage = 2
	shell.advance(0.001)
	_close_panels()
	app.game.event_dice = FixedDice.new()
	assert_true(app.game.force_event("merchant"))
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("suceso.primero"))


func test_a_repaired_hall_is_told() -> void:
	_hear_start()
	app.game.state.hall_repaired = true
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("salon.reparado"))


func test_the_stream_is_told_only_while_the_water_is_cut() -> void:
	_hear_start()
	app.game.state.stream = ChapterRules.Stream.RESOLVED
	shell.advance(0.001)
	assert_false(shell.guide_book.waiting().has("shen.arroyo"), "settled: nothing to explain")
	app.game.state.stream = ChapterRules.Stream.DIVERTED
	shell.advance(0.001)
	assert_true(shell.guide_book.waiting().has("shen.arroyo"))


# --- part 6: the menu -------------------------------------------------------------

func test_the_menu_offers_the_lessons_heard_and_the_switch() -> void:
	_hear_start()
	app.open_menu()
	assert_true(app.panel.press_text("Lo que dijo la chispa"))
	assert_true(app.panel.is_open())
	assert_eq(app.panel.title_text(), "Lo que dijo la chispa")
	var valley := 0
	for id in shell.guide_book.heard():
		if App.lesson_group(id) == "El valle":
			valley += 1
	assert_true(app.panel.press_text("El valle (%d)" % valley), "the whole opening heard: by groups")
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
	var family := 0
	for id in shell.guide_book.lessons.order:
		if App.lesson_group(id) == "La familia":
			family += 1
	assert_true(app.panel.press_text("La familia (%d)" % family))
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
	shell.guide.tell("mapa.edificio")
	_touches(2)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.guide._process(0.0)
	assert_true(shell.guide.leading(), "between its lessons it still leads")
	assert_true(app.corner_button.disabled)
	shell.guide._process(0.01)
	assert_eq(shell.guide.telling(), "cultivo.pantalla", "before the repaired hall")


# --- the opening is tried, not only heard -----------------------------------------

func test_while_it_asks_to_move_the_valley_a_tap_opens_nothing() -> void:
	_close_panels()
	shell.guide._process(GuideDirector.FIRST_WAIT + 0.1)
	_touches(1)
	await get_tree().process_frame
	assert_eq(shell.guide.line_index(), 1)
	assert_eq(shell.guide.asked_site(), "-", "no building answers")
	assert_true(shell.guide._has_point(Vector2(40, 30)), "the top bar is caught too")
	var at: Rect2 = shell.map.site_rect("meditation")
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = at.get_center() if at.has_area() else Vector2(360, 640)
	var lift := InputEventScreenTouch.new()
	lift.position = press.position
	shell.guide._gui_input(press)
	shell.guide._gui_input(lift)
	assert_false(shell.map.card_up(), "a tap handed to the map opens no card")
	assert_eq(shell.guide.line_index(), 1, "and a tap is not a move")


func test_the_parts_the_opening_asks_for_are_found() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_MAP)
	await get_tree().process_frame
	assert_true(shell.guide_target("map").has_area(), "the whole valley")
	assert_eq(shell.guide_target("path:sheet"), Rect2(), "the path closed")
	shell.open_path(PathSheet.Tab.RANKING)
	await get_tree().process_frame
	for part: String in ["sheet", "close", "tabs"]:
		assert_true(shell.guide_target("path:" + part).has_area(), part)
	assert_gt(shell.guide.get_index(), shell.path_sheet.get_index(), "the spark speaks over the path")
	shell.path_sheet.close()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	await get_tree().process_frame
	assert_true(shell.guide_target("cultivation:centre").has_area())
	assert_eq(shell.guide_target("info:close"), Rect2(), "no sheet open")
	shell.cultivation.open_details()
	await get_tree().process_frame
	assert_true(shell.guide_target("info:close").has_area())
	assert_true(shell.guide_target("info:sheet").has_area())
	shell.nav.choose(GameShell.PLACE_MAP)
	assert_eq(shell.guide_target("info:close"), Rect2(), "a sheet left open in Cultivo is not on the map")
	shell.show_member(app.game.state.family[0].id)
	await get_tree().process_frame
	for part: String in ["tab_task", "tab_character", "tab_flame"]:
		assert_true(shell.guide_target("sheet:" + part).has_area(), part)
	assert_eq(shell.guide_target("sheet:tab_nothing"), Rect2())


func test_no_lesson_begins_over_a_sheet_of_cultivo() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	assert_true(shell._guide_may_speak())
	shell.cultivation.open_speed_breakdown()
	assert_false(shell._guide_may_speak(), "the speed's sheet is up")
	shell.nav.choose(GameShell.PLACE_MAP)
	assert_true(shell._guide_may_speak(), "left behind in Cultivo, it covers nothing")


func test_the_closing_lines_go_on_when_the_sheet_closes_and_never_hold_a_closed_one() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.guide.tell("cultivo.detalles")
	assert_false(shell.guide.leading(), "heard already: told again")
	(shell.cultivation.guide_part("details") as Button).pressed.emit()
	_touches(2)
	shell.advance(0.001)
	assert_eq(shell.guide.line_index(), 3, "the sheet still up")
	shell.cultivation.info.close()
	shell.advance(0.001)
	assert_eq(shell.guide.telling(), "", "closed: the lesson ends")
	shell.guide.tell("cultivo.camino")
	shell.guide._process(GuideDirector.ACTION_WAIT + 0.1)
	assert_eq(shell.guide.line_index(), 1, "the path was not opened: after a while it goes on")
	shell.advance(0.001)
	assert_eq(shell.guide.telling(), "", "and a path that is not open does not hold it")


func test_breathing_needs_the_finger_to_rest_a_moment() -> void:
	_hear_start()
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	var heard: Array[String] = []
	shell.cultivation.guide_happened.connect(func(what: String) -> void: heard.append(what))
	shell.cultivation.hold_centre(CultivationScreen.BREATH_SECONDS * 0.5)
	assert_false(heard.has("circuit:breathe"), "a brush is not a breath")
	shell.cultivation.hold_centre(CultivationScreen.BREATH_SECONDS * 0.6)
	assert_true(heard.has("circuit:breathe"))


func test_someone_who_cannot_be_recognised_today_does_not_hold_the_opening() -> void:
	_close_panels()
	var first := app.game.state.family[0].id
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.show_member(first)
	assert_eq(app.game.recognize(app.game.state.family[1].id), Flames.Refusal.NONE, "someone else, today")
	for id in shell.guide_book.lessons.opening():
		if id == "familia.reconocer":
			break
		shell.guide_book.done(id)
	shell.guide.tell("familia.reconocer")
	assert_true(shell.guide.leading())
	_touches(2)
	assert_eq(shell.guide.line_index(), 2)
	shell.advance(0.001)
	assert_eq(shell.guide.telling(), "", "Reconocer is dimmed today: the line does not wait for it")


func test_the_family_reports_what_the_opening_asks_for() -> void:
	_hear_start()
	var heard: Array[String] = []
	shell.family.guide_happened.connect(func(what: String) -> void: heard.append(what))
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.group_pick.choose("elders")
	shell.show_member(app.game.state.family[0].id)
	(shell.family.guide_part("medals") as PersonMedals).medal(PersonMedals.LOYALTY).pressed.emit()
	shell.family.show_tab(FamilyScreen.Tab.FLAME)
	shell.family.recognize_shown()
	assert_eq(heard, ["group", "medal", "tab:flame", "recognize"] as Array[String])
	shell.family.recognize_shown()
	assert_eq(heard.count("recognize"), 1, "refused the second time: not reported")
