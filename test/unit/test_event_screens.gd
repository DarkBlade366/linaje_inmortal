extends GutTest
## Phase 8: the events of the valley, the bath and the elders' words, on screen.

const HOUR := 3600.0
const FOLDER := "user://test_event_screens/"
const Trait := FamilyMember.Trait
const Role := FamilyMember.Role

var app: App
var clock: FixedClock
var shell: GameShell
var valley: ValleyScreen
var dice: FixedDice
var state: GameState


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	app = _open()
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	_take(app)


func _take(opened: App) -> void:
	shell = opened.shell
	valley = shell.valley
	dice = FixedDice.new()
	opened.game.event_dice = dice
	state = opened.game.state
	# No event comes by itself: each test brings its own.
	state.event_seconds_left = 100000.0 * HOUR


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _open() -> App:
	var opened: App = load("res://src/ui/app.tscn").instantiate()
	opened.look_pack = ""  # straight to the names: the look-maker has its own tests
	opened.save_folder = FOLDER
	opened.clock = clock
	opened.dice = FixedDice.new([0.0, 0.0])
	opened.family_dice = SeededDice.new(21)
	opened.arguments = DevArguments.new()
	add_child(opened)
	return opened


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _reach(stage: int) -> void:
	state.character.stage = stage
	shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()
	shell.nav.choose(GameShell.PLACE_VALLEY)


func _force(kind: String, rolls: Array[float] = []) -> void:
	dice.rolls = rolls
	dice.rolls_made = 0
	assert_true(app.game.force_event(kind))
	shell.advance(0.001)


func test_with_nothing_waiting_the_valley_says_so() -> void:
	_reach(2)
	assert_eq(valley.event_buttons().size(), 0)
	assert_true(valley._no_events.visible)
	assert_eq(shell.nav.badge(GameShell.PLACE_VALLEY), 0)


func test_a_waiting_event_shows_on_the_bar_and_in_the_valley() -> void:
	_reach(2)
	_force("beast")
	_force("merchant")
	assert_eq(shell.nav.badge(GameShell.PLACE_VALLEY), 2)
	assert_eq(valley.event_buttons().size(), 2)
	assert_eq(valley.event_buttons()[0].words(), "Una bestia en los campos de un aldeano · Espera tu decisión ›")
	assert_eq(valley.event_buttons()[1].words(), "Un mercader de paso · Espera tu decisión ›")
	assert_eq(valley.event_buttons()[0].picture, "event_beast", "each event with its picture")
	assert_eq(valley.event_buttons()[1].picture, "event_merchant")
	assert_false(valley._no_events.visible)


func test_opening_an_event_shows_its_text_and_what_is_at_stake() -> void:
	_reach(2)
	state.herbs = 10.0
	_force("herb_thief")
	valley.event_buttons()[0].pressed.emit()
	assert_true(valley.is_event_open())
	assert_eq(valley.event_title_text(), "Un ladrón en el almacén")
	assert_string_contains(valley.event_body_text(), "Dice que su madre está enferma.")
	assert_eq(valley.option_buttons().size(), 2)
	assert_eq(valley.option_buttons()[0].title, "Dejar que se lleve las hierbas")
	assert_eq(valley.option_buttons()[0].says, "Pierdes 6 hierbas. La familia verá cómo tratas al débil.", "what is at stake, under the answer")
	assert_eq(valley.event_picture().texture, GameIcons.texture("event_thief"), "the event's picture, large")
	assert_eq(valley.result_text(), "")
	assert_false(valley.continue_button().visible)


func test_answering_shows_what_happened_and_then_goes_back() -> void:
	_reach(2)
	state.herbs = 10.0
	_force("herb_thief")
	valley.event_buttons()[0].pressed.emit()
	valley.option_buttons()[0].pressed.emit()
	assert_eq(state.herbs, 4.0)
	assert_string_contains(valley.result_text(), "El chico se va corriendo")
	assert_eq(valley.option_buttons().size(), 0, "nothing left to answer")
	assert_true(valley.continue_button().visible)
	valley.continue_button().pressed.emit()
	assert_false(valley.is_event_open())
	assert_eq(valley.event_buttons().size(), 0)
	shell.advance(0.001)
	assert_eq(shell.nav.badge(GameShell.PLACE_VALLEY), 0)
	assert_eq(shell.resource_amount("herbs"), "4")


func test_the_beast_lists_who_can_go_with_their_odds() -> void:
	_reach(2)
	_force("beast")
	valley.open_event(0)
	var sendable := 0
	for member in state.family:
		if member.cultivates and not member.character.is_injured():
			sendable += 1
	assert_eq(valley.option_buttons().size(), sendable + 1)
	var great := state.family[0]
	assert_eq(valley.option_buttons()[0].words(), "Enviar a %s · Sale bien el 90 %%." % great.character.name)
	assert_eq(valley.option_buttons()[-1].words(), "Negarse · No arriesgas a nadie.")


func test_each_answer_shows_its_picture() -> void:
	_reach(2)
	state.herbs = 10.0
	_force("herb_thief")
	valley.open_event(0)
	assert_eq(valley.option_buttons()[0].shown_picture(), GameIcons.texture("favour"), "forgiving")
	assert_eq(valley.option_buttons()[1].shown_picture(), GameIcons.texture("task_guard"), "throwing him out")


func test_sending_someone_shows_their_face_when_there_is_one() -> void:
	_reach(2)
	_force("beast")
	valley.open_event(0)
	assert_eq(valley.option_buttons()[0].shown_picture(), GameIcons.texture("duel"), "no faces in tests: the picture")
	var great := state.family[0]
	great.character.look = {"face": "test"}
	var faces := FacePhotos.new()
	add_child_autofree(faces)
	var photo := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	faces._photos[FacePhotos.key_of(great.character.look)] = photo
	valley.faces = faces
	valley.refresh()
	assert_eq(valley.option_buttons()[0].shown_picture(), photo, "the face, once photographed, on the open event")
	valley.close_event()
	valley.open_event(0)
	assert_eq(valley.option_buttons()[0].shown_picture(), photo, "the face of who would go")
	assert_eq(valley.option_buttons()[-1].shown_picture(), GameIcons.texture("seal_missing"), "refusing sends nobody")


func test_what_cannot_be_paid_is_switched_off() -> void:
	_reach(3)
	state.stones = 3.0
	_force("vein_crack")
	valley.open_event(0)
	assert_true(valley.option_buttons()[0].disabled)
	assert_false(valley.option_buttons()[1].disabled)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	valley.option_buttons()[0].gui_input.emit(click)
	assert_eq(shell.why_not.words(), "Faltan piedras: tienes 3 de 8.", "touched, it says why")


func test_the_merchant_stays_until_he_is_let_go() -> void:
	_reach(2)
	state.herbs = 40.0
	state.stones = 20.0
	_force("merchant")
	valley.open_event(0)
	valley.option_buttons()[0].pressed.emit()
	assert_eq(state.stones, 30.0)
	assert_string_contains(valley.result_text(), "paga sin regatear")
	assert_eq(valley.option_buttons().size(), 3, "still here")
	assert_true(valley.option_buttons()[0].disabled)
	assert_eq(app.game.event_options(0)[0].why, "Ya le vendiste hierbas.")
	valley.option_buttons()[1].pressed.emit()
	assert_eq(state.support_pills, 1)
	assert_string_contains(_storehouse(), "Píldoras de apoyo: 1")
	valley.option_buttons()[2].pressed.emit()
	assert_true(valley.continue_button().visible)
	assert_eq(state.events.size(), 0)


func test_going_elsewhere_and_back_closes_the_open_event_without_answering() -> void:
	_reach(2)
	_force("beast")
	valley.open_event(0)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.nav.choose(GameShell.PLACE_VALLEY)
	assert_false(valley.is_event_open())
	assert_eq(state.events.size(), 1)


func test_the_child_taken_to_the_stele_joins_the_youths_on_the_family_screen() -> void:
	_reach(4)
	var child: FamilyMember
	for member in state.family:
		if member.role == Role.CHILD:
			child = member
	_force("child_seven")
	valley.open_event(0)
	valley.option_buttons()[0].pressed.emit()
	shell.advance(0.001)
	assert_eq(shell.nav.current(), GameShell.PLACE_VALLEY, "the player stays where they were")
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_string_contains(shell.family.row_text(child.id), "Joven · ", "the role now starts its own line, capitalised")
	assert_string_contains(shell.family.row_text(child.id), "Etapa 1")


func test_a_relative_who_leaves_disappears_from_the_family_and_the_hall() -> void:
	_reach(4)
	var child: FamilyMember
	for member in state.family:
		if member.role == Role.CHILD:
			child = member
	_force("child_seven")
	valley.open_event(0)
	valley.option_buttons()[0].pressed.emit()
	valley.continue_button().pressed.emit()
	_force("shen_offer")
	valley.open_event(0)
	assert_string_contains(valley.event_body_text(), child.character.name)
	valley.option_buttons()[0].pressed.emit()
	shell.advance(0.001)
	assert_eq(shell.family.row_text(child.id), "")
	assert_null(shell.hall.cell(child.id))
	assert_eq(shell.hall.cell_count(), state.family.size() + 1)
	assert_string_contains(_storehouse(), "Deuda con los Shen: ")


func test_coming_back_tells_that_something_waits_in_the_valley() -> void:
	_reach(2)
	state.event_seconds_left = HOUR
	app.game.save_now()
	remove_child(app)
	app.free()
	clock.pass_seconds(3.0 * HOUR)
	app = _open()
	assert_string_contains(app.panel.body_text(), "Algo pide tu atención en el valle.")
	app.panel.press()
	_take(app)
	shell.advance(0.001)
	assert_eq(shell.nav.badge(GameShell.PLACE_VALLEY), 1)


# --- the bath ---------------------------------------------------------------------

func test_the_bath_button_appears_at_the_sixth_stage() -> void:
	_reach(5)
	assert_false(shell.cultivation.bath_button().visible)
	_reach(6)
	assert_true(shell.cultivation.bath_button().visible)
	assert_eq(shell.cultivation.bath_button().text, "Tomar un baño medicinal: 10 hierbas")
	assert_true(shell.cultivation.bath_button().disabled, "no herbs")


func test_taking_a_bath_shows_how_long_is_left() -> void:
	_reach(6)
	state.herbs = 10.0
	shell.advance(0.001)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.cultivation.bath_button().pressed.emit()
	assert_eq(state.herbs, 0.0)
	assert_eq(shell.cultivation.bath_button().text, "Baño medicinal: queda 2 h (qi + 50 %)")
	assert_true(shell.cultivation.bath_button().disabled)
	shell.advance(HOUR)
	while app.panel.is_open():
		app.panel.press()
	assert_eq(shell.cultivation.bath_button().text, "Baño medicinal: queda 1 h (qi + 50 %)")


# --- what the elders say -------------------------------------------------------------

func test_every_elder_has_nine_things_to_say() -> void:
	var talks := TalkLines.load_from_file()
	assert_eq(talks.errors, PackedStringArray())
	for kind: int in [FamilyMember.Elder.LOWER_UNCLE, FamilyMember.Elder.HIGHER_UNCLE, FamilyMember.Elder.GREAT_UNCLE]:
		assert_eq(talks.count(kind), 9)
		var seen: Dictionary[String, bool] = {}
		for talk in range(1, 10):
			seen[talks.line(kind, talk)] = true
		assert_eq(seen.size(), 9, "each one different")
	assert_eq(talks.line(FamilyMember.Elder.NONE, 1), "")
	assert_eq(talks.line(FamilyMember.Elder.GREAT_UNCLE, 50), talks.line(FamilyMember.Elder.GREAT_UNCLE, 9))
	assert_string_contains(TalkLines.load_from_file("res://data/nothing.json").errors[0], "file not found")


func test_talking_to_an_elder_shows_what_they_say_each_day_something_new() -> void:
	_reach(5)
	var great := state.family[0]
	shell.show_member(great.id)
	shell.family.talk_button().pressed.emit()
	assert_eq(app.panel.title_text(), "Zhao %s" % great.character.name)
	assert_eq(app.panel.body_text(), shell.family.talks.line(FamilyMember.Elder.GREAT_UNCLE, 1))
	app.panel.press()
	shell.family.talk_shown()
	assert_false(app.panel.is_open(), "nothing more to say today")
	clock.date = "2026-12-06"
	shell.family.talk_shown()
	assert_eq(app.panel.body_text(), shell.family.talks.line(FamilyMember.Elder.GREAT_UNCLE, 2))


# What the storehouse says now: it is read as the player would see it on
# opening its place.
func _storehouse() -> String:
	shell.storage.refresh()
	return shell.storage.store_text()


func test_an_open_answer_lights_up_once_the_stones_are_there() -> void:
	_reach(2)
	state.stones = 0.0
	_force("merchant")
	valley.event_buttons()[0].pressed.emit()
	var buy := -1
	for place in range(valley.option_buttons().size()):
		if valley.option_buttons()[place].title.contains("píldora"):
			buy = place
	assert_ne(buy, -1, "the merchant sells a pill")
	if buy == -1:
		return
	assert_true(valley.option_buttons()[buy].disabled, "no stones to buy it")
	var why_before := valley._option_why(buy)
	assert_ne(why_before, "", "a dimmed answer says why")
	state.stones = 100.0
	shell.advance(0.001)
	assert_true(valley.is_event_open(), "still open")
	assert_false(valley.option_buttons()[buy].disabled, "the stones came: it can be bought")
	assert_eq(valley._option_why(buy), "")
	state.stones = 0.0
	shell.advance(0.001)
	assert_true(valley.option_buttons()[buy].disabled, "and dims again when they go")


func test_when_someone_joins_the_family_screen_keeps_its_open_sheet_and_its_ties() -> void:
	_reach(4)
	var elder: FamilyMember
	for member in state.family:
		if member.role == Role.UNCLE:
			elder = member
	_force("child_seven")
	shell.show_member(elder.id)
	var before := shell.family
	app.game.choose_event(0, 0)
	shell.advance(0.001)
	assert_ne(shell.family, before, "the family screen was built again for the new list")
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY, "the player stays where they were")
	assert_true(shell.family.visible)
	assert_eq(shell.family.shown_member(), elder.id, "the sheet opened stays open")
	assert_gt(shell.family.guide_happened.get_connections().size(), 0, "the guide still hears the family")
	assert_gt(shell.nav.get_index(), shell.family.get_index(), "the places' disc stays over it")
	assert_gt(shell.resources.get_index(), shell.family.get_index(), "and so does the top bar")
