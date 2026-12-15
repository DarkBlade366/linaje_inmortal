extends GutTest
## Phase 9 on screen: preparing the breakthrough, the relatives who ask for
## theirs, and the progress report.

const FOLDER := "user://test_request_screens/"
const HOUR := 3600.0
const DAY := 86400.0
const Trait := FamilyMember.Trait
const Role := FamilyMember.Role
const Elder := FamilyMember.Elder

var app: App
var clock: FixedClock
var dice: FixedDice
var kin_dice: FixedDice
var shell: GameShell
var screen: FamilyScreen
var cultivation: CultivationScreen
var state: GameState
var adult: FamilyMember
var higher: FamilyMember
var child: FamilyMember
var great: FamilyMember


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	# The two rolls of the names suggested on the way in.
	dice = FixedDice.new([0.0, 0.0])
	kin_dice = FixedDice.new()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = clock
	app.dice = dice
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
	app.game.kin_dice = kin_dice
	shell = app.shell
	screen = shell.family
	cultivation = shell.cultivation
	state = app.game.state
	adult = null
	for member in state.family:
		member.traits = [Trait.SERENE, Trait.GENEROUS]
		member.character.flame = 1.0
		if member.role == Role.ADULT and adult == null:
			adult = member
		if member.role == Role.CHILD:
			child = member
		if member.elder == Elder.HIGHER_UNCLE:
			higher = member
		if member.elder == Elder.GREAT_UNCLE:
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
	state.character.stage = stage
	shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()


# The rolls the player's dice will give from now on.
func _plan(rolls: Array[float]) -> void:
	dice.rolls = rolls
	dice.rolls_made = 0


func _peak(character: Character) -> void:
	character.stage = 9
	character.qi = 2600.0
	character.injury_seconds_left = 0.0


func _stock(stones: float, roots: int, pills: int = 0) -> void:
	state.stones = stones
	state.roots = roots
	state.support_pills = pills
	shell.advance(0.001)


func _open_sheet(member: FamilyMember) -> void:
	shell.show_member(member.id)
	shell.advance(0.001)


# --- preparing the player's breakthrough --------------------------------------------

func test_the_preparation_shows_from_the_eighth_stage() -> void:
	_reach(7)
	assert_eq(cultivation.prep_text(), "")
	_reach(8)
	_stock(12.9, 1)
	assert_string_contains(cultivation.prep_text(), "La ruptura pide 20 piedras y 3 raíces de niebla. Hay 12 y 1.")
	assert_string_contains(cultivation.prep_text(), "durante un baño medicinal le suma 5 %")
	assert_false(cultivation._pill_row.visible, "there are no pills to choose")


func test_a_bath_in_progress_is_told_as_preparation() -> void:
	_reach(8)
	state.bath_seconds_left = HOUR
	state.bath_bonus = 0.5
	shell.advance(0.001)
	assert_string_contains(cultivation.prep_text(), "El baño en curso le suma 5 %.")


func test_pills_are_set_aside_one_by_one_and_never_more_than_there_are() -> void:
	_reach(8)
	_stock(0.0, 0, 2)
	assert_true(cultivation._pill_row.visible)
	assert_string_contains(cultivation._pill_label.text, "0 de 2")
	assert_true(cultivation.pill_buttons()[0].disabled, "nothing to take away")
	cultivation.pill_buttons()[1].pressed.emit()
	assert_eq(cultivation.pills_chosen, 1)
	assert_string_contains(cultivation._pill_label.text, "1 de 2 (+ 10 % cada una)")
	cultivation.pill_buttons()[1].pressed.emit()
	cultivation.change_pills(1)
	assert_eq(cultivation.pills_chosen, 2)
	assert_true(cultivation.pill_buttons()[1].disabled)
	cultivation.pill_buttons()[0].pressed.emit()
	assert_eq(cultivation.pills_chosen, 1)
	state.support_pills = 0
	shell.advance(0.001)
	assert_eq(cultivation.pills_chosen, 0, "pills that are gone are not set aside")
	assert_false(cultivation._pill_row.visible)


func test_the_panel_adds_up_the_preparation_and_tells_the_cost() -> void:
	_reach(9)
	_peak(state.character)
	_stock(100.0, 9, 1)
	state.bath_seconds_left = HOUR
	cultivation.change_pills(1)
	cultivation.open_breakthrough()
	var body := app.panel.body_text()
	assert_string_contains(body, "Probabilidad de éxito: 66 %")
	assert_string_contains(body, "Preparación (baño medicinal y 1 píldora): + 15 %")
	assert_string_contains(body, "Cuesta 20 piedras y 3 raíces de niebla.")
	assert_string_contains(body, "Si fallas, se pierden las piedras y 1 raíz de niebla")
	assert_false(body.contains("forzada"))


func test_without_preparation_the_panel_does_not_mention_it() -> void:
	_reach(9)
	_peak(state.character)
	_stock(100.0, 9)
	cultivation.open_breakthrough()
	assert_false(app.panel.body_text().contains("Preparación"))
	assert_string_contains(app.panel.body_text(), "Probabilidad de éxito: 51 %")


func test_two_pills_warn_that_the_breakthrough_is_forced() -> void:
	_reach(9)
	_peak(state.character)
	_stock(100.0, 9, 2)
	cultivation.change_pills(2)
	cultivation.open_breakthrough()
	assert_string_contains(app.panel.body_text(), "Preparación (2 píldoras): + 20 %")
	assert_string_contains(app.panel.body_text(), "Con 2 píldoras o más la ruptura es forzada: deja un fundamento débil y nunca forja la raíz.")


func test_without_the_materials_the_attempt_cannot_be_confirmed() -> void:
	_plan([])
	_reach(9)
	_peak(state.character)
	_stock(19.0, 9)
	cultivation.open_breakthrough()
	assert_string_contains(app.panel.body_text(), "No hay piedras suficientes.")
	app.panel.press()
	assert_true(app.panel.is_open(), "the main button is disabled")
	app.panel.press(false)
	_stock(20.0, 2)
	cultivation.open_breakthrough()
	assert_string_contains(app.panel.body_text(), "No hay raíces de niebla suficientes.")
	app.panel.press()
	assert_true(app.panel.is_open())
	assert_eq(dice.rolls_made, 0)
	assert_eq(state.stones, 20.0)


func test_an_attempt_spends_the_pills_set_aside_and_says_what_it_cost() -> void:
	_reach(9)
	_peak(state.character)
	_stock(50.0, 5, 2)
	cultivation.change_pills(1)
	_plan([0.99])
	cultivation.open_breakthrough()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Ruptura fallida")
	assert_string_contains(app.panel.body_text(), "Se gastaron 20 piedras y 1 raíz de niebla.")
	assert_eq(state.support_pills, 1)
	assert_eq(cultivation.pills_chosen, 0, "the next attempt starts with none set aside")
	app.panel.press()
	shell.advance(0.001)
	assert_eq(shell.resource_amount("stones"), "30")
	assert_eq(shell.resource_amount("roots"), "4")


func test_a_success_says_what_it_cost_and_a_forced_one_says_so() -> void:
	_reach(9)
	_peak(state.character)
	_stock(50.0, 5, 2)
	cultivation.change_pills(2)
	_plan([0.0])
	cultivation.open_breakthrough()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Ruptura lograda")
	assert_string_contains(app.panel.body_text(), "Fue una ruptura forzada: tu nuevo reino nace con un fundamento débil.")
	assert_string_contains(app.panel.body_text(), "Se gastaron 20 piedras y 3 raíces de niebla.")
	app.panel.press()
	shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()
	shell.advance(0.001)
	# Qi Condensation has its stages now: what its own breakthrough asks for
	# shows from the start, as the preparation is already open.
	assert_string_contains(cultivation.prep_text(), "La ruptura pide 100 piedras y 5 raíces de niebla.")


# --- a relative asks ---------------------------------------------------------------

func test_nobody_asks_at_first() -> void:
	_open_sheet(adult)
	assert_eq(screen.request_text(), "")
	assert_eq(shell.nav.badge(GameShell.PLACE_FAMILY), 0)


func test_a_relative_at_the_peak_asks_on_the_bar_the_row_and_the_sheet() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	assert_eq(shell.nav.badge(GameShell.PLACE_FAMILY), 1)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_string_contains(screen.row_text(adult.id), "Pide los materiales para romper el reino")
	_open_sheet(adult)
	assert_string_contains(screen.request_text(), "20 piedras y 3 raíces de niebla")
	assert_string_contains(screen.request_text(), "Cada día entero de espera le pesa en la llama.")
	assert_false(screen.request_text().contains("favor"), "only the elders keep count of favors")
	assert_false(screen.grant_button().disabled)
	assert_eq(screen.request_note(), "")


func test_the_sheet_never_tells_the_chance_of_a_relative() -> void:
	_peak(adult.character)
	adult.character.flame = 1.4
	_stock(50.0, 5)
	_open_sheet(adult)
	assert_false(screen.request_text().contains("%"), "the chance would give the flame away")
	screen.grant_button().pressed.emit()
	assert_false(app.panel.body_text().contains("%"))


func test_without_the_materials_the_button_is_off_and_says_why() -> void:
	_peak(adult.character)
	_stock(5.0, 5)
	_open_sheet(adult)
	assert_true(screen.grant_button().disabled)
	assert_eq(screen.request_note(), "No hay piedras suficientes.")
	screen.grant_shown()
	assert_false(app.panel.is_open())
	_stock(50.0, 0)
	assert_eq(screen.request_note(), "No hay raíces de niebla suficientes.")
	assert_eq(kin_dice.rolls_made, 0)


func test_giving_the_materials_asks_first_and_can_be_called_off() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	_open_sheet(adult)
	screen.grant_button().pressed.emit()
	assert_eq(app.panel.title_text(), "Darle los materiales")
	assert_string_contains(app.panel.body_text(), "no se puede deshacer")
	app.panel.press(false)
	assert_false(app.panel.is_open())
	assert_eq(state.stones, 50.0)
	assert_eq(adult.character.realm_order, 1)
	assert_eq(kin_dice.rolls_made, 0)


func test_a_relative_who_succeeds_is_told_and_stops_asking() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	_open_sheet(adult)
	kin_dice.rolls = [0.0]
	screen.grant_button().pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Ruptura lograda")
	assert_string_contains(app.panel.body_text(), "Zhao %s rompió el límite del reino" % adult.character.name)
	assert_string_contains(app.panel.body_text(), "Condensación de Qi")
	app.panel.press()
	shell.advance(0.001)
	assert_eq(screen.request_text(), "")
	assert_string_contains(screen.sheet_text(), "Condensación de Qi")
	# The power is drawn with the fist, no longer written as "marcas".
	assert_string_contains(screen.sheet_text(), "Poder: 100\n")
	assert_eq(screen.sheet_power().picture.texture, GameIcons.texture("power"))
	assert_eq(shell.nav.badge(GameShell.PLACE_FAMILY), 0)
	assert_eq(shell.resource_amount("stones"), "30")
	assert_eq(shell.resource_amount("roots"), "2")


func test_a_relative_who_fails_is_told_and_asks_again_when_healed() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	_open_sheet(adult)
	kin_dice.rolls = [0.99]
	screen.grant_button().pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Ruptura fallida")
	assert_string_contains(app.panel.body_text(), "Cuando se cure volverá a pedirlo.")
	app.panel.press()
	shell.advance(0.001)
	assert_eq(screen.request_text(), "")
	assert_string_contains(screen.sheet_text(), "En la cima del reino: pedirá la ruptura cuando se cure")
	assert_string_contains(screen.history_text(), "Su llama se debilitó: su ruptura falló.")
	assert_eq(shell.resource_amount("roots"), "4")
	adult.character.injury_seconds_left = 0.0
	shell.advance(0.001)
	assert_string_contains(screen.request_text(), "20 piedras")


func test_the_third_failure_in_a_row_says_a_stage_was_lost() -> void:
	_peak(adult.character)
	adult.character.injury_streak = 2
	_stock(50.0, 5)
	_open_sheet(adult)
	kin_dice.rolls = [0.99]
	screen.grant_button().pressed.emit()
	app.panel.press()
	assert_string_contains(app.panel.body_text(), "Era su tercera lesión seguida: bajó una etapa.")


func test_the_days_of_waiting_are_counted_on_the_sheet_and_in_the_history() -> void:
	_peak(adult.character)
	_open_sheet(adult)
	shell.advance(DAY)
	assert_string_contains(screen.request_text(), "Lleva 1 día esperando")
	assert_string_contains(screen.history_text(), "Su llama se debilitó: lleva otro día esperando los materiales de su ruptura.")
	shell.advance(DAY)
	assert_string_contains(screen.request_text(), "Lleva 2 días esperando")


func test_an_elder_who_already_owes_a_favor_is_not_promised_another() -> void:
	_reach(5)
	_peak(higher.character)
	_stock(50.0, 5)
	higher.favor_owed = true
	_open_sheet(higher)
	assert_false(screen.request_text().contains("Dárselos es un favor"))
	assert_string_contains(screen.request_text(), "cada día de espera exigirá 2 más")


func test_an_elder_who_asks_says_what_waiting_and_giving_mean() -> void:
	_reach(5)
	_peak(higher.character)
	_stock(50.0, 5)
	_open_sheet(higher)
	assert_string_contains(screen.request_text(), "Dárselos es un favor que te deberá.")
	assert_string_contains(screen.request_text(), "cada día de espera exigirá 2 más, hasta 6; y si lo logra, 10 más")
	higher.wait_demand = 4.0
	shell.advance(0.001)
	assert_string_contains(screen.elder_text(), "Espera: aguardó sus materiales sin obedecerte, y exige 4 más.")
	kin_dice.rolls = [0.0]
	screen.grant_button().pressed.emit()
	app.panel.press()
	app.panel.press()
	shell.advance(0.001)
	assert_string_contains(screen.elder_text(), "Rompió el reino sin obedecerte: exige 10 más.")
	assert_string_contains(screen.elder_text(), "Favor: te debe uno")
	assert_false(screen.elder_text().contains("Espera:"), "the wait ended when the materials were given")


func test_two_relatives_asking_are_both_counted_on_the_bar() -> void:
	_peak(adult.character)
	_peak(higher.character)
	shell.advance(0.001)
	assert_eq(shell.nav.badge(GameShell.PLACE_FAMILY), 2)
	higher.character.injury_seconds_left = HOUR
	shell.advance(0.001)
	assert_eq(shell.nav.badge(GameShell.PLACE_FAMILY), 1)


# --- the progress report ---------------------------------------------------------------

func test_the_report_is_not_shown_before_the_seventh_stage() -> void:
	_reach(6)
	adult.report_share = 1.3
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_false(screen.row_text(adult.id).contains("Avanza"))
	_open_sheet(adult)
	assert_false(screen.sheet_text().contains("Informe"))


func test_from_the_seventh_stage_each_row_and_sheet_carry_the_report() -> void:
	_reach(7)
	adult.report_share = 1.3
	higher.report_share = 0.9
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_string_contains(screen.row_text(adult.id), "Avanza mucho más de lo esperado.")
	assert_string_contains(screen.row_text(higher.id), "Avanza menos de lo esperado.")
	_open_sheet(adult)
	assert_string_contains(screen.sheet_text(), "Informe: Avanza mucho más de lo esperado.")


func test_before_a_whole_day_the_report_says_so() -> void:
	_reach(7)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_false(screen.row_text(adult.id).contains("Aún no hay"), "the list stays quiet until there is something to say")
	_open_sheet(adult)
	assert_string_contains(screen.sheet_text(), "Informe: Aún no hay un día entero de cultivo para comparar.")


func test_a_day_of_play_fills_the_report() -> void:
	_reach(7)
	adult.traits = [Trait.LAZY, Trait.SERENE]
	adult.character.stage = 9
	adult.character.qi = 0.0
	adult.character.pace = 1.0
	adult.character.talent = Character.Talent.TURBID
	adult.character.flame = 0.7
	_open_sheet(adult)
	shell.advance(DAY)
	while app.panel.is_open():
		app.panel.press()
	shell.advance(0.001)
	assert_string_contains(screen.sheet_text(), "Informe: Avanza mucho menos de lo esperado.")
	assert_false(screen.sheet_text().contains("0,7"), "never the flame itself")


func test_who_cannot_advance_has_no_report() -> void:
	_reach(7)
	_peak(adult.character)
	adult.report_share = 1.3
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(0.001)
	assert_false(screen.row_text(adult.id).contains("Avanza"), "at the peak")
	assert_false(screen.row_text(great.id).contains("Avanza"), "in a realm without content")
	assert_false(screen.row_text(child.id).contains("Avanza"), "not on the path")
	assert_false(screen.row_text(child.id).contains("Aún no hay"))


# --- development arguments ----------------------------------------------------------------

func test_the_new_arguments_are_read_from_their_text() -> void:
	var parsed := DevArguments.parse(PackedStringArray(["--asks=4", "--stones=60", "--roots=3", "--pills=2"]))
	assert_eq(parsed.asks, 4)
	assert_eq(parsed.stones, 60)
	assert_eq(parsed.roots, 3)
	assert_eq(parsed.pills, 2)
	var plain := DevArguments.parse(PackedStringArray())
	assert_eq(plain.asks, 0)
	assert_eq(plain.stones, -1, "untouched unless asked")
	assert_eq(plain.roots, -1)
	assert_eq(plain.pills, -1)
