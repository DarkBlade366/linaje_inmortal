extends GutTest
## Phase 4: tasks, resources and healing on screen.

const HOUR := 3600.0
const FOLDER := "user://test_task_screens/"
const Task := FamilyMember.Task

var app: App
var clock: FixedClock
var shell: GameShell
var family: Array[FamilyMember]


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
	shell = app.shell
	family = app.game.state.family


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


func _open_tasks() -> void:
	app.game.state.character.stage = 3
	# These tests are about tasks: the elders are taken as already obeying.
	for member in family:
		member.elder = FamilyMember.Elder.NONE
	shell.advance(0.001)


func test_what_the_family_owns_is_always_written_at_the_top() -> void:
	assert_eq(shell.resource_amount("stones"), "5")
	assert_eq(shell.resource_amount("herbs"), "0")
	assert_eq(shell.resource_amount("roots"), "0")
	assert_eq(shell.resource_amount("pills"), "0")
	app.game.state.stones = 1234.9
	app.game.state.herbs = 7.2
	app.game.state.roots = 2
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_eq(shell.resource_amount("stones"), "1.234")
	assert_eq(shell.resource_amount("herbs"), "7")
	assert_eq(shell.resource_amount("roots"), "2")


func test_before_the_third_stage_the_sheet_says_when_tasks_open() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(family[3].id)
	assert_string_contains(shell.family.sheet_text(), "Cultiva. Avanza a su ritmo completo.")
	assert_string_contains(shell.family.sheet_text(), "Podrás repartir las tareas en la etapa 3.")
	for task in range(Task.size()):
		assert_false(shell.family.task_button(task).visible)
	shell.family.choose_task(Task.VEIN)
	assert_eq(family[3].task, Task.CULTIVATE, "nothing can be assigned yet")
	shell.family.open_member(family[0].id)
	assert_string_contains(shell.family.sheet_text(), "Cuida el Salón.")


func test_a_task_is_chosen_on_the_sheet() -> void:
	_open_tasks()
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var adult := family[3]
	shell.family.open_member(adult.id)
	assert_true(shell.family.task_button(Task.VEIN).visible)
	# Each task is a tile with its picture, its name and the places taken;
	# the one they do is ringed in gold.
	assert_eq(shell.family.task_words(Task.VEIN), "Cuidar la vena · 0 de 1")
	assert_false(shell.family.task_chosen(Task.VEIN))
	assert_eq(shell.family.task_words(Task.CULTIVATE), "Cultivar")
	assert_true(shell.family.task_chosen(Task.CULTIVATE))
	assert_true(shell.family.task_button(Task.CULTIVATE).disabled, "it is what they already do")
	shell.family.task_button(Task.VEIN).pressed.emit()
	assert_eq(adult.task, Task.VEIN)
	assert_eq(shell.family.task_words(Task.VEIN), "Cuidar la vena · 1 de 1")
	assert_true(shell.family.task_chosen(Task.VEIN))
	assert_false(shell.family.task_chosen(Task.CULTIVATE))
	assert_string_contains(shell.family.sheet_text(), "Cuida la vena. Da piedras espirituales. Mientras tanto cultiva a la mitad.")
	shell.family.close_member()
	# On the row the task is a small picture; what it means is read with it.
	assert_string_contains(shell.family.row_text(adult.id), "\nCuida la vena")
	assert_false(shell.family.row_text(family[4].id).contains("Cultiva"), "cultivating is not worth a note")


func test_a_full_task_and_one_they_cannot_do_are_not_offered() -> void:
	_open_tasks()
	app.game.assign_task(family[4].id, Task.VEIN)
	shell.family.open_member(family[3].id)
	assert_true(shell.family.task_button(Task.VEIN).disabled)
	assert_true(shell.family.task_button(Task.HALL).disabled, "the great-uncle has the only place")
	assert_true(shell.family.task_button(Task.TEACH).disabled, "stage 3 is too close to the young")
	assert_false(shell.family.task_button(Task.FIELDS).disabled)
	shell.family.task_button(Task.VEIN).pressed.emit()
	assert_eq(family[3].task, Task.CULTIVATE)


func test_the_child_is_offered_no_task() -> void:
	_open_tasks()
	shell.family.open_member(family[10].id)
	assert_string_contains(shell.family.sheet_text(), "Todavía no puede trabajar.")
	for task in range(Task.size()):
		assert_false(shell.family.task_button(task).visible)


func test_working_fills_the_stores_on_screen() -> void:
	_open_tasks()
	app.game.assign_task(family[3].id, Task.VEIN)
	app.game.assign_task(family[4].id, Task.FIELDS)
	shell.advance(2.0 * HOUR)
	assert_eq(shell.resource_amount("stones"), "9")
	assert_eq(shell.resource_amount("herbs"), "4")
	assert_eq(shell.resource_amount("roots"), "0")


func test_an_injured_relative_can_be_healed_from_the_sheet() -> void:
	var adult := family[4]
	adult.character.injury_seconds_left = 3.0 * HOUR
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(adult.id)
	assert_true(shell.family.heal_button().visible)
	# A round button: a short caption, the whole sentence as its help.
	assert_eq(shell.family.heal_button().caption, "Curar\n5 hierbas")
	assert_eq(shell.family.heal_button().tooltip_text, "Curar su lesión con 5 hierbas")
	assert_true(shell.family.heal_button().disabled, "there are no herbs yet")
	app.game.state.herbs = 6.0
	shell.advance(0.001)
	assert_false(shell.family.heal_button().disabled)
	shell.family.heal_button().pressed.emit()
	assert_false(adult.character.is_injured())
	assert_false(shell.family.heal_button().visible)
	assert_eq(app.game.state.herbs, 1.0)
	shell.family.open_member(family[5].id)
	assert_false(shell.family.heal_button().visible, "nobody healthy is offered healing")


func test_a_relative_can_be_bathed_from_the_sheet_once_baths_open() -> void:
	var adult := family[4]
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(adult.id)
	assert_false(shell.family.bath_button().visible, "baths open at the sixth stage")
	app.game.state.character.stage = 6
	app.game.state.herbs = 10.0
	shell.advance(0.001)
	assert_true(shell.family.bath_button().visible)
	assert_eq(shell.family.bath_button().caption, "Baño\n10 hierbas")
	assert_eq(shell.family.bath_button().tooltip_text, "Darle un baño medicinal: 10 hierbas, qi + 50 % durante 2 h")
	shell.family.bath_button().pressed.emit()
	assert_eq(adult.bath_seconds_left, 2.0 * HOUR)
	assert_eq(app.game.state.herbs, 0.0)
	assert_true(shell.family.bath_button().disabled)
	assert_eq(shell.family.bath_button().caption, "En el baño\n2 h")
	assert_string_contains(shell.family.bath_button().tooltip_text, "En el baño medicinal: queda 2 h")


func test_who_does_not_cultivate_has_no_bath_button() -> void:
	app.game.state.character.stage = 6
	var still := family[4]
	still.cultivates = false
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(still.id)
	assert_false(shell.family.bath_button().visible)


func test_the_player_can_heal_on_the_cultivation_screen() -> void:
	var screen := shell.cultivation
	assert_false(screen._heal_button.visible)
	app.game.state.character.injury_seconds_left = HOUR
	shell.advance(0.001)
	assert_true(screen._heal_button.visible)
	assert_true(screen._heal_button.disabled)
	screen._heal_button.pressed.emit()
	assert_true(app.game.state.character.is_injured(), "without herbs nothing happens")
	app.game.state.herbs = 5.0
	shell.advance(0.001)
	screen._heal_button.pressed.emit()
	assert_false(app.game.state.character.is_injured())
	assert_false(screen._heal_button.visible)


func test_coming_back_tells_what_the_family_produced() -> void:
	_open_tasks()
	app.game.assign_task(family[3].id, Task.VEIN)
	app.game.assign_task(family[0].id, Task.CULTIVATE)
	app.game.assign_task(family[4].id, Task.HALL)
	app.game.save_now()
	remove_child(app)
	app.free()
	clock.pass_seconds(8.0 * HOUR)
	app = _open()
	assert_eq(app.panel.title_text(), "Mientras no estabas")
	var body := app.panel.body_text()
	assert_string_contains(body, "Tu familia produjo:")
	assert_string_contains(body, "Piedras: 16,00")
	assert_false(body.contains("Hierbas:"), "nobody was in the fields")
	assert_string_contains(body, "El cuidado del Salón subió la lealtad de todos: + 1")


func test_the_words_cover_every_task_and_refusal() -> void:
	assert_eq(Words.TASKS.size(), Task.size())
	assert_eq(Words.TASKS_DOING.size(), Task.size())
	assert_eq(Words.TASK_MEANINGS.size(), Task.size())
	assert_eq(Words.REFUSALS.size(), TaskRules.Refusal.size())
