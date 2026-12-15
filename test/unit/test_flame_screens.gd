extends GutTest
## Phase 6: the history of a relative's flame and the recognition, on screen.

const HOUR := 3600.0
const FOLDER := "user://test_flame_screens/"
const Cause := Flames.Cause
const Trait := FamilyMember.Trait

var app: App
var clock: FixedClock
var shell: GameShell
var member: FamilyMember
var flames: Flames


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
	member = app.game.state.member(4)
	member.traits = [Trait.PATIENT, Trait.LOYAL]
	flames = Flames.new(FlameRules.load_from_file("res://data/flame.json"))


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


func test_a_sheet_without_history_says_so() -> void:
	shell.show_member(member.id)
	assert_eq(shell.family.history_text(), "Todavía no ha pasado nada que la cambie.")


func test_the_history_tells_the_direction_and_the_cause_latest_first() -> void:
	flames.change(member, 0.02, Cause.STAGE_UP, "d1")
	flames.change(member, -0.01, Cause.INJURY, "d1")
	shell.show_member(member.id)
	assert_eq(shell.family.history_text(), "Su llama se debilitó: se lesionó.\nSu llama creció: subió de etapa.")


func test_the_history_never_shows_a_number() -> void:
	for cause: int in Cause.values():
		flames.change(member, 0.01 if cause % 2 == 0 else -0.01, cause, "d%d" % cause)
	shell.show_member(member.id)
	var digits := RegEx.new()
	digits.compile("[0-9]")
	assert_null(digits.search(shell.family.history_text()), shell.family.history_text())


func test_every_cause_has_its_own_words() -> void:
	var seen: Dictionary[String, bool] = {}
	for cause: int in Cause.values():
		var note := FlameNote.new()
		note.cause = cause
		var line := Words.flame_note(member, note)
		assert_false(seen.has(line), line)
		seen[line] = true
	assert_eq(Words.FLAME_CAUSES.size(), Cause.size())
	assert_eq(Words.RECOGNITION_REFUSALS.size(), Flames.Refusal.size())


func test_the_sheet_shows_only_the_latest_six() -> void:
	for day in range(9):
		flames.change(member, 0.01, Cause.CONSTANCY, "d%d" % day)
	flames.change(member, -0.01, Cause.ENVY, "d9")
	shell.show_member(member.id)
	var lines := shell.family.history_text().split("\n")
	assert_eq(lines.size(), FamilyScreen.HISTORY_SHOWN)
	assert_eq(lines[0], "Su llama se debilitó: otro de su generación subió de etapa.")


func test_recognising_from_the_sheet_writes_it_in_the_history() -> void:
	member.sex = FamilyMember.Sex.FEMALE
	member.loyalty = 50.0
	var flame := member.character.flame
	shell.show_member(member.id)
	assert_false(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "")
	shell.family.recognize_button().pressed.emit()
	assert_almost_eq(member.character.flame, flame + 0.02, 0.000001)
	assert_eq(member.loyalty, 52.0)
	assert_eq(shell.family.history_text(), "Su llama creció: la reconociste ante la familia.")
	assert_string_contains(shell.family.sheet_text(), "Lealtad: 52")
	assert_true(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "Hoy ya reconociste a alguien.")


func test_a_man_is_recognised_with_his_own_word() -> void:
	member.sex = FamilyMember.Sex.MALE
	shell.show_member(member.id)
	shell.family.recognize_button().pressed.emit()
	assert_eq(shell.family.history_text(), "Su llama creció: lo reconociste ante la familia.")


func test_after_one_recognition_nobody_else_can_be_recognised_that_day() -> void:
	shell.show_member(member.id)
	shell.family.recognize_button().pressed.emit()
	shell.show_member(5)
	assert_true(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "Hoy ya reconociste a alguien.")
	shell.family.recognize_shown()
	assert_eq(app.game.state.member(5).history.size(), 0, "calling it anyway does nothing")


func test_the_sheet_says_when_a_flame_cannot_grow_more_today() -> void:
	member.flame_day = clock.today()
	member.flame_up_today = 0.05
	shell.show_member(member.id)
	assert_true(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "Su llama ya creció hoy todo lo que podía. Prueba otro día.")


func test_the_next_day_the_same_relative_has_to_wait_and_another_does_not() -> void:
	clock.date = "2026-12-05"
	shell.show_member(member.id)
	shell.family.recognize_button().pressed.emit()
	clock.date = "2026-12-06"
	shell.advance(0.001)
	assert_true(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "No se reconoce a la misma persona dos días seguidos.")
	shell.show_member(5)
	assert_false(shell.family.recognize_button().disabled)
	assert_eq(shell.family.recognize_note(), "")


func test_coming_back_tells_that_flames_changed_but_not_by_how_much() -> void:
	for relative in app.game.state.family:
		relative.character.realm_order = 2
		relative.character.stage = 1
		# Nobody envious or generous: only the one who rises changes.
		relative.traits = [Trait.PATIENT, Trait.LOYAL]
	member.character.realm_order = 1
	member.character.stage = 1
	member.character.qi = 99.0
	app.game.save_now()
	remove_child(app)
	app.free()
	clock.pass_seconds(600.0)
	app = _open()
	assert_eq(app.panel.title_text(), "Mientras no estabas")
	assert_string_contains(app.panel.body_text(), "Llamas de tu familia: 1 creció. El porqué está en la ficha de cada uno.")
	assert_false(app.panel.body_text().contains("0,0"))


func test_the_sheet_says_what_recognising_does() -> void:
	shell.show_member(app.game.state.family[0].id)
	assert_eq(shell.family.recognize_rule(), "Reconocer: una vez al día, y nunca a la misma persona dos días seguidos. Aviva su llama y le da +%d de lealtad." % app.game.recognition_loyalty())
