extends GutTest
## Phase 3, step 5: the family, the sheet of each relative and the Hall.

const HOUR := 3600.0
const FOLDER := "user://test_family_screens/"

var app: App
var clock: FixedClock
var shell: GameShell
var family: Array[FamilyMember]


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
	family = app.game.state.family
	# The Hall opens at stage 2: these tests visit it already open.
	app.game.state.progress_peak = 2
	shell.advance(0.001)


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


# --- the list ----------------------------------------------------------------

func test_the_family_lists_the_eleven_relatives_with_the_surname() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_eq(shell.family.row_count(), 11)
	assert_eq(shell.family._title.text, "Familia Zhao")
	assert_string_contains(shell.family._subtitle.text, "Zhao Mei")
	for member in family:
		assert_string_contains(shell.family.row(member.id).text, "Zhao %s" % member.character.name)
		assert_string_contains(shell.family.row(member.id).text, "%d años" % member.age)


func test_each_row_tells_where_the_relative_stands() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_string_contains(shell.family.row_text(family[0].id), "Condensación de Qi · Etapa 2")
	assert_string_contains(shell.family.row_text(family[1].id), "Temple del Cuerpo · Etapa 7: Vísceras")
	assert_string_contains(shell.family.row_text(family[10].id), "Aún no ha empezado a cultivar")
	assert_false(shell.family._row_bar[family[0].id].visible, "nothing to fill in a realm without content")
	assert_false(shell.family._row_bar[family[10].id].visible)
	assert_true(shell.family._row_bar[family[1].id].visible)
	assert_almost_eq(shell.family._row_bar[family[1].id].value, family[1].character.qi, 0.01)


func test_the_list_follows_the_relatives_as_time_passes() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var youth := family[7]
	youth.character.qi = 99.0
	shell.advance(HOUR / 2.0)
	assert_eq(youth.character.stage, 2)
	assert_string_contains(shell.family.row_text(youth.id), "Etapa 2: Carne")
	assert_almost_eq(shell.family._row_bar[youth.id].value, youth.character.qi, 0.01)


func test_time_passes_for_the_player_whichever_place_is_shown() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	shell.advance(HOUR / 2.0)
	assert_almost_eq(app.game.state.character.qi, 50.0, 0.001)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.advance(HOUR / 2.0)
	assert_eq(app.game.state.character.stage, 2)
	assert_eq(app.panel.title_text(), "Etapa 2: Carne", "the new stage is announced over any place")


func test_the_pulse_stops_when_the_player_goes_elsewhere() -> void:
	shell.cultivation.tap_point(0)
	assert_true(shell.cultivation.runner.is_running())
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_false(shell.cultivation.runner.is_running())
	shell.advance(30.0)
	assert_eq(app.game.state.circulation.impulse, 0.0, "no point went by unseen and counted as a miss")


func test_a_row_tells_an_injury_a_bottleneck_and_the_peak() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var adult := family[4]
	adult.character.injury_seconds_left = 2.0 * HOUR
	adult.character.pace = 0.85
	var other := family[5]
	other.character.pace = 1.2
	var uncle := family[2]
	uncle.character.stage = 9
	uncle.character.qi = 100000.0
	shell.advance(0.001)
	assert_string_contains(shell.family.row_text(adult.id), "Lesión: 2 h")
	assert_string_contains(shell.family.row_text(adult.id), "Pasa por un cuello de botella")
	assert_string_contains(shell.family.row_text(other.id), "Tuvo una iluminación")
	assert_string_contains(shell.family.row_text(uncle.id), "Pide los materiales para romper el reino")
	uncle.character.injury_seconds_left = HOUR
	shell.advance(0.001)
	assert_string_contains(shell.family.row_text(uncle.id), "En la cima del reino: pedirá la ruptura cuando se cure")
	assert_false(shell.family._row_note[family[6].id].visible and family[6].character.pace >= 0.9 and family[6].character.pace <= 1.15)


# --- the sheet ---------------------------------------------------------------

func test_touching_a_row_opens_the_sheet_and_back_returns() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var uncle := family[1]
	shell.family.row(uncle.id).pressed.emit()
	assert_eq(shell.family.shown_member(), uncle.id)
	assert_false(shell.family._list.visible)
	var sheet := shell.family.sheet_text()
	assert_string_contains(sheet, "Zhao %s" % uncle.character.name)
	assert_string_contains(sheet, "%s · %d años" % [Words.role(uncle), uncle.age])
	assert_string_contains(sheet, "Etapa 7: Vísceras")
	assert_string_contains(sheet, "Raíz espiritual: %s" % Words.talent(uncle.character.talent))
	assert_string_contains(sheet, "Fundamento: 50")
	assert_string_contains(sheet, "Lealtad: %d" % roundi(uncle.loyalty))
	for one in uncle.traits:
		assert_string_contains(sheet, Words.trait_name(uncle, one))
		assert_string_contains(sheet, Words.trait_meaning(one))
	shell.family.back_button().pressed.emit()
	assert_eq(shell.family.shown_member(), FamilyScreen.SHEET_NONE)
	assert_true(shell.family._list.visible)
	assert_eq(shell.family.sheet_text(), "")


func test_the_sheet_never_writes_the_flame_nor_the_fortune() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var lamp_words := RegEx.create_from_string("\\b(tenue|firme|viva)\\b")
	for member in family:
		member.character.flame = 1.2345
		member.fortune = 7
		member.comprehension = 7
		shell.family.open_member(member.id)
		var sheet := shell.family.sheet_text().to_lower()
		assert_false(sheet.contains("1,23") or sheet.contains("1.23"), "member %d" % member.id)
		assert_false(sheet.contains("fortuna") or sheet.contains("comprensión"), "member %d" % member.id)
		assert_false(sheet.contains("por hora"), "the speed would give the flame away")
		# As whole words: "aviva" in the meaning of a trait is not a lamp.
		assert_null(lamp_words.search(sheet), "member %d" % member.id)


func test_the_childs_root_is_not_revealed() -> void:
	shell.family.open_member(family[10].id)
	var sheet := shell.family.sheet_text()
	assert_string_contains(sheet, "Raíz espiritual: sin revelar")
	assert_string_contains(sheet, "Aún no ha empezado a cultivar")
	assert_false(sheet.contains("Clara") or sheet.contains("Pura"))
	assert_false(sheet.contains("Fundamento"))


func test_the_great_uncle_no_longer_advances() -> void:
	shell.family.open_member(family[0].id)
	assert_string_contains(shell.family.sheet_text(), "Ya no avanza.")
	assert_false(shell.family._sheet_bar.visible)


func test_the_open_sheet_follows_the_relative() -> void:
	var adult := family[3]
	adult.character.qi = 0.0
	adult.character.pace = 1.0
	adult.character.flame = 1.0
	adult.character.talent = Character.Talent.COMMON
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(adult.id)
	shell.advance(HOUR / 2.0)
	# The real tables: a relative gathers 60 an hour where the player gathers 100.
	assert_string_contains(shell.family.sheet_text(), "30 / 230 de qi")
	assert_almost_eq(shell.family._sheet_bar.value, adult.character.qi, 0.01)


func test_a_sheet_of_nobody_is_not_opened() -> void:
	shell.family.open_member(99)
	assert_eq(shell.family.shown_member(), FamilyScreen.SHEET_NONE)
	assert_true(shell.family._list.visible)


func test_going_back_to_the_family_shows_the_list_again() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(family[2].id)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_eq(shell.family.shown_member(), FamilyScreen.SHEET_NONE)


func test_women_and_men_are_named_as_such() -> void:
	var aunt := FamilyMember.new()
	aunt.role = FamilyMember.Role.UNCLE
	aunt.sex = FamilyMember.Sex.FEMALE
	assert_eq(Words.role(aunt), "Tía")
	assert_eq(Words.trait_name(aunt, FamilyMember.Trait.PROUD), "Orgullosa")
	aunt.sex = FamilyMember.Sex.MALE
	aunt.role = FamilyMember.Role.GREAT_UNCLE
	assert_eq(Words.role(aunt), "Tío abuelo")
	assert_eq(Words.trait_name(aunt, FamilyMember.Trait.PROUD), "Orgulloso")
	assert_eq(Words.TRAITS.size(), FamilyMember.Trait.size())
	assert_eq(Words.TRAIT_MEANINGS.size(), FamilyMember.Trait.size())
	assert_eq(Words.ROLES.size(), FamilyMember.Role.size())
	assert_eq(Words.years(1), "1 año")


# --- the Hall ----------------------------------------------------------------

func test_the_hall_has_a_lamp_for_everyone() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.hall.cell_count(), 12)
	assert_eq(shell.hall.cell(HallScreen.PLAYER).owner_name, "Mei (tú)")
	for member in family:
		assert_eq(shell.hall.cell(member.id).owner_name, member.character.name)


func test_only_the_players_lamp_can_be_told_in_the_run_down_hall() -> void:
	for member in family:
		member.character.flame = 1.3
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_true(shell.hall.cell(HallScreen.PLAYER).clear)
	for member in family:
		assert_false(shell.hall.cell(member.id).clear)
		assert_eq(shell.hall.cell(member.id).burning, HallScreen.UNCLEAR_BURNING, "a bright flame looks like any other")
	assert_string_contains(shell.hall.note_text(), "mal estado")


func test_the_players_lamp_shows_how_bright_the_flame_is() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	var expected := {0.5: "tenue", 0.89: "tenue", 0.9: "firme", 1.0: "firme", 1.19: "firme", 1.2: "viva", 2.0: "viva"}
	var drawn_before := -1.0
	for flame: float in expected:
		app.game.state.character.flame = flame
		shell.advance(0.001)
		assert_string_contains(shell.hall.note_text(), "Tu lámpara arde %s." % expected[flame], "flame %s" % str(flame))
		assert_gte(shell.hall.cell(HallScreen.PLAYER).burning, drawn_before)
		drawn_before = shell.hall.cell(HallScreen.PLAYER).burning
	assert_false(shell.hall.note_text().contains("2,0") or shell.hall.note_text().contains("2.0"), "never the number")


func test_touching_a_lamp_opens_the_sheet_of_its_owner() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	shell.hall.cell(family[5].id).pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY)
	assert_eq(shell.family.shown_member(), family[5].id)
	assert_false(shell.hall.visible)


func test_lamp_thresholds_and_moods_come_from_the_rules() -> void:
	var rules := FamilyRules.load_from_file("res://data/family.json")
	assert_eq(rules.lamp_of(0.89999), FamilyRules.Lamp.DIM)
	assert_eq(rules.lamp_of(0.9), FamilyRules.Lamp.STEADY)
	assert_eq(rules.lamp_of(1.2), FamilyRules.Lamp.BRIGHT)
	assert_eq(rules.mood_of(0.89), FamilyRules.Mood.BOTTLENECK)
	assert_eq(rules.mood_of(0.9), FamilyRules.Mood.NORMAL)
	assert_eq(rules.mood_of(1.15), FamilyRules.Mood.NORMAL)
	assert_eq(rules.mood_of(1.16), FamilyRules.Mood.INSIGHT)


func test_erasing_the_game_shows_the_new_family() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.cultivation.dev_erase()
	app.panel.press()
	await get_tree().process_frame
	var new_family := app.game.state.family
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_eq(shell.family.row_count(), 11)
	for member in new_family:
		assert_string_contains(shell.family.row(member.id).text, member.character.name)
		assert_eq(shell.hall.cell(member.id).owner_name, member.character.name)


# --- coming back -------------------------------------------------------------

func test_coming_back_tells_what_the_family_did() -> void:
	family[7].character.qi = 90.0
	app.game.save_now()
	remove_child(app)
	app.free()
	clock.pass_seconds(4.0 * HOUR)
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = clock
	app.dice = FixedDice.new()
	app.family_dice = SeededDice.new(5)
	app.arguments = DevArguments.new()
	add_child(app)
	assert_eq(app.panel.title_text(), "Mientras no estabas")
	assert_string_contains(app.panel.body_text(), "Etapas subidas por tu familia:")
	assert_eq(app.game.state.family.size(), 11)
