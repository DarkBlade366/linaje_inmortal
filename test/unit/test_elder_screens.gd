extends GutTest
## Phase 7: power, authority and the dealings with the elders, on screen.

const FOLDER := "user://test_elder_screens/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Elder := FamilyMember.Elder
const Pact := FamilyMember.Pact

var app: App
var clock: FixedClock
var shell: GameShell
var screen: FamilyScreen
var lower: FamilyMember
var higher: FamilyMember
var great: FamilyMember


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = clock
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
	shell = app.shell
	screen = shell.family
	for member in app.game.state.family:
		member.traits = [Trait.PATIENT, Trait.GENEROUS]
		match member.elder:
			Elder.LOWER_UNCLE:
				lower = member
			Elder.HIGHER_UNCLE:
				higher = member
			Elder.GREAT_UNCLE:
				great = member


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _reach(stage: int) -> void:
	app.game.state.character.stage = stage
	shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()


func test_the_family_screen_tells_its_power_from_the_start() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_eq(screen.power_tag().text, "Poder de la familia: 353")
	assert_eq(screen.standing_text(), "", "no authority to tell before the elders open")


func test_each_sheet_tells_the_power_of_its_owner_but_not_the_childs() -> void:
	shell.show_member(great.id)
	# The power is drawn with the fist, no longer written as "marcas".
	assert_string_contains(screen.sheet_text(), "Poder: 130\n")
	assert_eq(screen.sheet_power().text, "130")
	assert_eq(screen.sheet_power().picture.texture, GameIcons.texture("power"))
	for member in app.game.state.family:
		if not member.cultivates:
			shell.show_member(member.id)
			assert_false(screen.sheet_text().contains("Poder:"))


func test_authority_stays_hidden_until_the_fifth_stage() -> void:
	_reach(4)
	shell.show_member(great.id)
	assert_eq(screen.elder_text(), "")
	assert_false(screen.standing_text().contains("Autoridad"))
	_reach(5)
	shell.show_member(great.id)
	assert_string_contains(screen.standing_text(), "Autoridad: 25 de 100\nLegitimidad 15 · Cultivo 10 · Logros 0 · Favores 0 · Trato 0")
	assert_string_contains(screen.elder_text(), "Exige 65 de autoridad. Tienes 25.")


func test_only_elders_have_the_dealing_section() -> void:
	_reach(5)
	shell.show_member(4)
	assert_eq(screen.elder_text(), "")
	shell.show_member(lower.id)
	assert_ne(screen.elder_text(), "")


func test_each_elder_shows_his_standing_and_his_own_ways() -> void:
	_reach(5)
	# Authority 30: ten short of the lower uncle, twenty of the higher one.
	app.game.state.dealing = 5.0
	shell.show_member(lower.id)
	assert_string_contains(screen.elder_text(), "Te obedece a medias")
	assert_string_contains(screen.elder_text(), "Demostración: cuando alcances su etapa")
	assert_false(screen.elder_text().contains("Pacto"))
	assert_false(screen.elder_text().contains("Meta compartida"))
	assert_false(screen.pact_button().visible)
	shell.show_member(higher.id)
	assert_string_contains(screen.elder_text(), "No acepta tus órdenes")
	assert_string_contains(screen.elder_text(), "Pacto: quiere encargarse de la vena")
	assert_true(screen.pact_button().visible)
	shell.show_member(great.id)
	assert_string_contains(screen.elder_text(), "Meta compartida: con el Salón reparado y tú en la etapa 7")
	assert_false(screen.elder_text().contains("Demostración"))
	assert_string_contains(screen.elder_text(), "Favor: si le curas una lesión")


func test_the_elder_texts_follow_the_numbers_of_the_rules() -> void:
	_reach(5)
	var rules := app.game.authority_rules()
	rules.demonstration = 12.0
	rules.pact = 7.0
	rules.shared_goal = 9.0
	rules.shared_goal_stage = 6
	rules.talks_per_step = 4
	rules.bond_step = 3.0
	rules.bond_max = 9.0
	shell.show_member(lower.id)
	assert_string_contains(screen.elder_text(), "exigirá 12 menos")
	shell.show_member(higher.id)
	assert_string_contains(screen.elder_text(), "exigirá 7 menos")
	assert_string_contains(screen.elder_text(), "Cada 4 exige 3 menos, hasta 9.")
	shell.show_member(great.id)
	assert_string_contains(screen.elder_text(), "tú en la etapa 6, exigirá 9 menos")


func test_the_favor_line_names_both_ways_to_earn_it() -> void:
	_reach(5)
	shell.show_member(great.id)
	assert_string_contains(screen.elder_text(), "Favor: si le curas una lesión con hierbas o le das los materiales de su ruptura, te lo deberá.")


func test_an_elder_who_refuses_has_his_other_tasks_switched_off() -> void:
	_reach(5)
	app.game.state.dealing = 5.0
	shell.show_member(higher.id)
	assert_true(screen.task_button(Task.FIELDS).disabled)
	assert_eq(screen.task_button(Task.FIELDS).tooltip_text, "No acepta tus órdenes: tu autoridad todavía no le basta.")
	shell.show_member(lower.id)
	assert_false(screen.task_button(Task.FIELDS).disabled, "halfway, he accepts")


func test_talking_counts_once_a_day_and_says_so() -> void:
	_reach(5)
	shell.show_member(great.id)
	assert_false(screen.talk_button().disabled)
	screen.talk_button().pressed.emit()
	assert_eq(great.talks, 1)
	assert_true(app.panel.is_open(), "what they said comes on a card")
	assert_true(app.panel.is_speech(), "in their voice")
	assert_eq(app.panel.picture_shown(), FamilyScreen.AVATARS[great.role], "with their bust while there is no face")
	assert_string_contains(app.panel.title_text(), great.character.name)
	app.panel.press()
	assert_string_contains(screen.elder_text(), "Vínculo: 1 conversaciones.")
	assert_true(screen.talk_button().disabled)
	assert_eq(screen.elder_note(), "Ya conversaron hoy.")
	clock.date = "2026-12-06"
	shell.advance(0.001)
	assert_false(screen.talk_button().disabled)


func test_the_pact_is_made_from_the_sheet() -> void:
	_reach(5)
	shell.show_member(higher.id)
	screen.pact_button().pressed.emit()
	assert_eq(higher.pact, Pact.KEPT)
	assert_eq(higher.task, Task.VEIN)
	assert_false(screen.pact_button().visible)
	assert_string_contains(screen.elder_text(), "Pacto en pie")
	assert_string_contains(screen.elder_text(), "Exige 40 de autoridad.")


func test_the_pact_button_says_when_the_vein_is_full() -> void:
	_reach(5)
	app.game.assign_task(4, Task.VEIN)
	shell.show_member(higher.id)
	assert_true(screen.pact_button().disabled)
	assert_eq(screen.elder_note(), "No queda un puesto libre en la vena.")


func test_moving_the_uncle_of_the_pact_asks_first() -> void:
	_reach(9)
	shell.show_member(higher.id)
	screen.pact_button().pressed.emit()
	screen.task_button(Task.FIELDS).pressed.emit()
	assert_eq(app.panel.title_text(), "Romper el pacto")
	assert_eq(higher.pact, Pact.KEPT, "nothing happens until the player answers")
	app.panel.press(false)
	assert_eq(higher.pact, Pact.KEPT)
	assert_eq(higher.task, Task.VEIN)
	screen.task_button(Task.FIELDS).pressed.emit()
	app.panel.press(true)
	assert_eq(higher.pact, Pact.BROKEN)
	assert_eq(higher.task, Task.FIELDS)
	assert_string_contains(screen.elder_text(), "Rompiste el pacto: exige 15 más.")


func test_reaching_an_uncle_and_healing_an_elder_show_on_the_sheet() -> void:
	_reach(8)
	shell.show_member(lower.id)
	assert_string_contains(screen.elder_text(), "Demostración: ya alcanzaste su etapa")
	assert_string_contains(screen.elder_text(), "Te obedece.")
	app.game.state.herbs = 5.0
	lower.character.injury_seconds_left = 3600.0
	screen.refresh()
	screen.heal_button().pressed.emit()
	assert_string_contains(screen.elder_text(), "Favor: te debe uno")
	assert_string_contains(screen.standing_text(), "Favores 5")


func test_the_words_cover_every_standing_and_refusal() -> void:
	assert_eq(Words.STANDINGS.size(), Elders.Standing.size())
	assert_eq(Words.ELDER_REFUSALS.size(), Elders.Refusal.size())


func test_the_task_tab_says_why_an_elder_cannot_be_moved() -> void:
	_reach(5)
	app.game.state.dealing = 5.0
	shell.show_member(higher.id)
	var demand := roundi(app.game.elder_demand(higher.id))
	var have := roundi(app.game.authority().total())
	assert_eq(screen.task_note(), "No acepta tus órdenes: no puedes cambiarle de tarea hasta que tu autoridad llegue a %d (tienes %d). Mira la pestaña Trato." % [demand, have])
	shell.show_member(lower.id)
	assert_eq(screen.task_note(), "Toca una tarea para mandarle ahí.", "halfway, he takes tasks")


func test_the_task_tab_warns_of_the_pact_before_moving_him() -> void:
	_reach(9)
	shell.show_member(higher.id)
	screen.pact_button().pressed.emit()
	assert_eq(screen.task_note(), "Tiene el pacto de la vena: si le das otra tarea, el pacto se rompe para siempre y exigirá %d más." % roundi(app.game.authority_rules().pact_broken))


func test_the_dealing_buttons_say_what_they_give() -> void:
	_reach(5)
	var rules := app.game.authority_rules()
	shell.show_member(higher.id)
	var words := screen.deal_words()
	assert_eq(words[0], "Una vez al día. Cada %d conversaciones exige %d menos." % [rules.talks_per_step, roundi(rules.bond_step)])
	assert_eq(words[1], "Se queda en la vena y exige %d menos. Si luego le das otra tarea, se rompe para siempre y exigirá %d más." % [roundi(rules.pact), roundi(rules.pact_broken)])
	for button: Button in [screen.talk_button(), screen.pact_button()]:
		assert_true((button.find_child("Says", true, false) as Label).visible, "the line is shown, not only kept")
	shell.show_member(great.id)
	assert_eq(screen.deal_words()[1], "", "only the higher uncle is offered the pact")


func test_each_way_is_a_card_with_its_seal() -> void:
	_reach(5)
	shell.show_member(great.id)
	var seals := screen.page(FamilyScreen.Tab.DEALING).find_children("Seal", "TextureRect", true, false)
	assert_gt(seals.size(), 1)
	for seal: TextureRect in seals:
		assert_eq(seal.texture, GameIcons.texture("seal_missing"), "nothing won yet")
	screen.talk_button().pressed.emit()
	clock.date = "2026-12-06"
	shell.advance(0.001)
	screen.talk_button().pressed.emit()
	clock.date = "2026-12-07"
	shell.advance(0.001)
	screen.talk_button().pressed.emit()
	assert_gt(app.game.elder_bond(great.id), 0.0)
	var done := screen.page(FamilyScreen.Tab.DEALING).find_children("Seal", "TextureRect", true, false).filter(
		func(seal: TextureRect) -> bool: return seal.texture == GameIcons.texture("seal_done"))
	assert_eq(done.size(), 1, "three talks win the first step of the bond")


func test_before_dealing_opens_an_elder_who_refuses_does_not_point_at_a_missing_tab() -> void:
	_reach(3)
	assert_false(app.game.is_open(Unlocks.Feature.ELDERS), "dealing with the elders opens later")
	shell.show_member(higher.id)
	if app.game.task_refusal(higher.id, FamilyMember.Task.FIELDS) != TaskRules.Refusal.ELDER_REFUSES:
		fail_test("the higher elder should refuse orders before dealing opens")
		return
	assert_false(screen.task_note().contains("Trato"), screen.task_note())
	assert_string_starts_with(screen.task_note(), "No acepta tus órdenes")
