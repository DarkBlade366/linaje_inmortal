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
