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
		assert_string_contains(shell.family.row_text(member.id), "Zhao %s" % member.character.name)
		assert_string_contains(shell.family.row_text(member.id), "%d años" % member.age)


func test_the_title_is_the_kind_of_force_and_its_name() -> void:
	assert_eq(Words.force_kind(app.game.state), "Familia", "only the family exists yet")
	assert_eq(Words.force_title(app.game.state), "Familia Zhao")
	app.game.state.family_name = ""
	assert_eq(Words.force_title(app.game.state), "Familia", "no trailing space without a name")


func test_the_header_tells_the_power_of_the_family_with_the_fist() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var tag := shell.family.power_tag()
	assert_eq(tag.text, "Poder de la familia: %s" % Format.whole(app.game.family_power()))
	assert_eq(tag.picture.texture, GameIcons.texture("power"))
	assert_false(shell.family.standing_text().contains("marcas"))


func test_each_row_shows_the_relatives_power_but_not_the_childs() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	for member in family:
		var tag := shell.family.row_power(member.id)
		assert_eq(tag.visible, member.cultivates, "a child who does not cultivate has no power to show")
		if member.cultivates:
			assert_eq(tag.text, Format.whole(app.game.power_of(member.id)))
			assert_eq(tag.picture.texture, GameIcons.texture("power"))
		assert_false(shell.family.row_text(member.id).contains("marcas"))


func test_a_row_is_one_touch_and_its_words_never_take_it() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var row := shell.family.row(family[1].id)
	for label in row.find_children("*", "Label", true, false):
		assert_eq((label as Label).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(row.text, "", "what it says is drawn inside it, not as its text")


func test_each_row_tells_where_the_relative_stands() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_string_contains(shell.family.row_text(family[0].id), "Condensación de Qi · Etapa 2")
	assert_string_contains(shell.family.row_text(family[1].id), "Temple del Cuerpo · Etapa 7: Vísceras")
	assert_string_contains(shell.family.row_text(family[10].id), "Aún no ha empezado a cultivar")
	assert_true(shell.family._row_bar[family[0].id].visible, "Qi Condensation has its stages: his bar fills too")
	assert_false(shell.family._row_bar[family[10].id].visible)
	assert_true(shell.family._row_bar[family[1].id].visible)
	var cost := shell.family._cultivation.stage_cost(family[1].character)
	assert_almost_eq(shell.family._row_bar[family[1].id].value, family[1].character.qi / cost, 0.0001, "the share of the stage")


func test_the_list_follows_the_relatives_as_time_passes() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var youth := family[7]
	youth.character.qi = 99.0
	shell.advance(HOUR / 2.0)
	assert_eq(youth.character.stage, 2)
	assert_string_contains(shell.family.row_text(youth.id), "Etapa 2: Carne")
	var cost := shell.family._cultivation.stage_cost(youth.character)
	assert_almost_eq(shell.family._row_bar[youth.id].value, youth.character.qi / cost, 0.0001)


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


func test_the_great_uncle_shows_the_qi_of_his_stage() -> void:
	shell.family.open_member(family[0].id)
	var cost := shell.family._cultivation.stage_cost(family[0].character)
	assert_gt(cost, 0)
	var sheet := shell.family.sheet_text()
	assert_string_contains(sheet, "%s / %s de qi" % [Format.whole(floorf(family[0].character.qi)), Format.whole(cost)])
	assert_false(sheet.contains("Ya no avanza."))
	assert_true(shell.family._sheet_bar.visible)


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
	# The bar is the golden stage bar: it shows the share of the stage done.
	assert_almost_eq(shell.family._sheet_bar.value, adult.character.qi / 230.0, 0.001)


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
		assert_string_contains(shell.family.row_text(member.id), member.character.name)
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


# --- the group picker, the search, the order and the filters ----------------

func _roles_count(roles: Array) -> int:
	return family.filter(func(m: FamilyMember) -> bool: return roles.has(m.role)).size()


func test_the_group_picker_offers_each_group_there_is_with_how_many() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	var pick := screen.group_pick
	assert_eq(pick.text, "Todos · %d  ▾" % family.size(), "everyone is shown at first")
	assert_eq(pick.icon, GameIcons.texture("family"))
	assert_eq(pick.row_words(FamilyScreen.GROUP_ALL), "Todos %d" % family.size())
	for each in FamilyScreen.GROUPS:
		var key := String(each["key"])
		if key == FamilyScreen.GROUP_ALL:
			continue
		var count := _roles_count(each["roles"])
		if count == 0:
			assert_null(pick.row(key), "no choice for an empty group: %s" % key)
		else:
			assert_eq(pick.row_words(key), "%s %d" % [each["name"], count], key)


func test_a_group_shows_only_its_people_and_the_pill_says_so() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen.group_pick.pressed.emit()
	assert_true(screen.group_pick.is_open(), "the touch drops the groups")
	screen.group_pick.row("elders").pressed.emit()
	assert_false(screen.group_pick.is_open(), "choosing folds them away")
	var elders := [FamilyMember.Role.GREAT_UNCLE, FamilyMember.Role.UNCLE]
	assert_eq(screen.group, "elders")
	assert_eq(screen.shown_rows().size(), _roles_count(elders))
	for id in screen.shown_rows():
		assert_true(elders.has(app.game.state.member(id).role))
	assert_eq(screen.group_pick.text, "Mayores · %d  ▾" % _roles_count(elders))
	screen.group_pick.choose(FamilyScreen.GROUP_ALL)
	assert_eq(screen.shown_rows().size(), family.size(), "everyone again")


func test_the_list_takes_the_whole_width() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	assert_null(screen.get_node_or_null("ListView/Rail"), "no side rail any more")
	var row: Control = screen.row(family[0].id)
	assert_lt(row.get_global_rect().position.x, 60.0, "the rows start near the left edge")


func test_the_search_finds_by_name_minding_neither_case_nor_accents() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	var one := family[3]
	screen._search_field.text_changed.emit(one.character.name.to_upper())
	assert_true(screen.shown_rows().has(one.id))
	for id in screen.shown_rows():
		assert_string_contains(FamilyScreen.fold("Zhao " + app.game.state.member(id).character.name), FamilyScreen.fold(one.character.name))
	assert_eq(FamilyScreen.fold("Zhao Lín Ñú"), "zhao lin nu")
	screen.set_search("")
	assert_eq(screen.shown_rows().size(), family.size())


func test_a_search_that_finds_nobody_says_so() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	assert_false(screen._nobody.visible)
	screen.set_search("qqqq")
	assert_eq(screen.shown_rows().size(), 0)
	assert_true(screen._nobody.visible)
	assert_eq(screen._nobody.text, "Nadie coincide.")


func test_the_order_by_power_puts_the_strongest_first_and_the_little_ones_last() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen._sort_button.pressed.emit()
	assert_eq(screen.sort, FamilyScreen.Sort.POWER)
	assert_eq(screen._sort_button.text, "Por poder")
	var ids := screen.shown_rows()
	var seen_child := false
	for i in range(ids.size() - 1):
		var a := app.game.state.member(ids[i])
		var b := app.game.state.member(ids[i + 1])
		if not a.cultivates:
			seen_child = true
		assert_false(seen_child and b.cultivates, "who does not cultivate goes last")
		if a.cultivates and b.cultivates:
			assert_true(app.game.power_of(a.id) >= app.game.power_of(b.id))
	for heading in screen._headings.values():
		assert_false(heading.visible, "no headings out of the family's order")


func test_the_order_by_name_and_back_to_the_family() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen.set_sort(FamilyScreen.Sort.NAME)
	var ids := screen.shown_rows()
	for i in range(ids.size() - 1):
		assert_true(FamilyScreen.fold(app.game.state.member(ids[i]).character.name) <= FamilyScreen.fold(app.game.state.member(ids[i + 1]).character.name))
	screen.next_sort()
	assert_eq(screen.sort, FamilyScreen.Sort.FAMILY, "the order goes round")
	var family_ids: Array[int] = []
	for member in family:
		family_ids.append(member.id)
	assert_eq(screen.shown_rows(), family_ids)
	assert_true(screen._headings[Words.role_group(family[0].role)].visible, "the groups' headings come back")


func test_the_filters_keep_the_injured_who_asks_or_who_works_and_let_go() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	var hurt := family[4]
	hurt.character.injury_seconds_left = HOUR
	var asking := family[2]
	asking.character.stage = 9
	asking.character.qi = 100000.0
	var worker := family[3]
	worker.task = FamilyMember.Task.FIELDS
	shell.advance(0.001)
	screen._filter_buttons[FamilyScreen.Filter.INJURED].pressed.emit()
	assert_eq(screen.shown_rows(), [hurt.id])
	assert_true(screen._filter_buttons[FamilyScreen.Filter.INJURED].button_pressed)
	screen._filter_buttons[FamilyScreen.Filter.ASKS].pressed.emit()
	assert_eq(screen.shown_rows(), [asking.id], "one filter at a time")
	assert_false(screen._filter_buttons[FamilyScreen.Filter.INJURED].button_pressed)
	screen.set_filter(FamilyScreen.Filter.WORKING)
	assert_true(screen.shown_rows().has(worker.id))
	for id in screen.shown_rows():
		assert_true(app.game.state.member(id).is_working())
	screen.set_filter(FamilyScreen.Filter.WORKING)
	assert_eq(screen.filter, FamilyScreen.Filter.NONE, "the same filter again lets go")
	assert_eq(screen.shown_rows().size(), family.size())
	hurt.character.injury_seconds_left = 0.0
	screen.set_filter(FamilyScreen.Filter.INJURED)
	assert_eq(screen.shown_rows().size(), 0, "healed, nobody is left")
	assert_true(screen._nobody.visible)


func test_a_row_draws_its_portrait_and_what_happens_as_pictures() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	for member in family:
		var face := screen.get_node("ListView").find_child("Row%d" % member.id, true, false).find_child("Face", true, false) as IconDisc
		assert_eq(face.picture, FamilyScreen.AVATARS[member.role], "member %d" % member.id)
	var adult := family[4]
	adult.character.injury_seconds_left = 2.0 * HOUR
	adult.task = FamilyMember.Task.FIELDS
	shell.advance(0.001)
	var pictures: Dictionary = screen._row_states[adult.id]
	assert_true(pictures["injury"].visible)
	assert_eq(pictures["injury"].tooltip_text, "Lesión: 2 h")
	assert_eq(screen._row_note[adult.id].text, "2 h", "the time beside the picture")
	assert_true(screen._row_task[adult.id].visible)
	assert_eq(screen._row_task[adult.id].texture, GameIcons.texture("task_fields"))
	assert_false(screen._row_task[family[5].id].visible, "cultivating needs no picture")


# --- the sheet: medallions, chips, actions and tabs --------------------------

func test_the_sheet_has_the_portrait_the_power_and_the_medallions() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	var uncle := family[1]
	screen.open_member(uncle.id)
	assert_eq(screen._sheet_avatar.picture, FamilyScreen.AVATARS[uncle.role])
	assert_eq(screen.sheet_power().text, Format.whole(app.game.power_of(uncle.id)))
	assert_eq(screen.medals().value_of(PersonMedals.LOYALTY), str(roundi(uncle.loyalty)))
	assert_eq(screen.medals().value_of(PersonMedals.FOUNDATION), "50")
	assert_eq(screen.medals().value_of(PersonMedals.LAMP), PersonMedals.UNKNOWN, "the Hall is still broken")
	var child := family[10]
	screen.open_member(child.id)
	assert_false(screen.sheet_power().visible, "a child has no power to show")
	assert_false(screen.medals().medal(PersonMedals.FOUNDATION).visible)


func test_touching_a_medallion_says_what_it_means_and_again_hides_it() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen.open_member(family[1].id)
	assert_eq(screen.hint_text(), "")
	screen.medals().medal(PersonMedals.ROOT).pressed.emit()
	assert_eq(screen.hint_text(), PersonMedals.MEANINGS[PersonMedals.ROOT])
	screen.medals().medal(PersonMedals.ROOT).pressed.emit()
	assert_eq(screen.hint_text(), "", "touched again, it goes")
	screen.medals().medal(PersonMedals.LAMP).pressed.emit()
	screen.open_member(family[2].id)
	assert_eq(screen.hint_text(), "", "another sheet starts clean")


func test_the_chips_tell_what_happens_in_few_words() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	var adult := family[4]
	adult.character.injury_seconds_left = 2.0 * HOUR
	adult.character.pace = 0.85
	screen.open_member(adult.id)
	assert_eq(screen.chip_text("injury"), "Lesión · 2 h")
	assert_eq(screen.chip_text("bottleneck"), "Cuello de botella")
	assert_eq(screen.chip_text("insight"), "")
	assert_true(screen.heal_button().visible, "and the way to heal it, as a round button")
	screen.open_member(family[10].id)
	assert_false(screen._chips.visible, "nothing to tell")


func test_the_tabs_show_one_page_at_a_time() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen.open_member(family[1].id)
	assert_eq(screen.tab, FamilyScreen.Tab.TASK)
	assert_true(screen.page(FamilyScreen.Tab.TASK).visible)
	assert_false(screen.page(FamilyScreen.Tab.CHARACTER).visible)
	screen.tab_button(FamilyScreen.Tab.CHARACTER).pressed.emit()
	assert_true(screen.page(FamilyScreen.Tab.CHARACTER).visible)
	assert_false(screen.page(FamilyScreen.Tab.TASK).visible)
	# Each trait with its picture.
	var pictures := screen.page(FamilyScreen.Tab.CHARACTER).find_children("*", "TextureRect", true, false)
	assert_eq(pictures.size(), family[1].traits.size())
	for i in range(family[1].traits.size()):
		assert_eq((pictures[i] as TextureRect).texture, GameIcons.texture(FamilyScreen.TRAIT_ICONS[family[1].traits[i]]))
	screen.tab_button(FamilyScreen.Tab.FLAME).pressed.emit()
	assert_true(screen.page(FamilyScreen.Tab.FLAME).visible)
	screen.open_member(family[2].id)
	assert_eq(screen.tab, FamilyScreen.Tab.TASK, "another sheet opens on its task")


func test_the_dealing_tab_is_not_there_before_the_elders_open() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	screen.open_member(family[0].id)
	assert_false(app.game.is_open(Unlocks.Feature.ELDERS))
	assert_false(screen.tab_button(FamilyScreen.Tab.DEALING).visible)
	screen.show_tab(FamilyScreen.Tab.DEALING)
	assert_eq(screen.tab, FamilyScreen.Tab.TASK, "no page to show: back to the task")
	assert_eq(screen.elder_text(), "")


# --- the way back -------------------------------------------------------------

func test_the_way_back_is_a_round_valley_disc_at_the_bottom_left() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var back := shell.back_button as IconDisc
	assert_not_null(back)
	assert_true(back.visible)
	assert_eq(back.picture, "valley")
	assert_eq(back.text, "", "no words")
	assert_eq(back.tooltip_text, "Volver al valle")
	assert_eq(back.anchor_left, 0.0)
	assert_eq(back.anchor_top, 1.0, "held to the bottom")
	assert_almost_eq(back.offset_bottom, -NavBar.MARGIN, 0.01)
	back.pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)
	assert_false(back.visible, "on the map the places' menu is there instead")


func test_going_back_closes_a_sheet_then_the_place_and_stops_at_the_map() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(family[1].id)
	assert_true(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY, "first the sheet closes")
	assert_eq(shell.family.shown_member(), FamilyScreen.SHEET_NONE)
	assert_true(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)
	assert_false(shell.go_back(), "nothing behind the map")
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)


func test_going_back_leaves_a_sheet_over_everything_to_its_own_buttons() -> void:
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.open_path(PathSheet.Tab.REALMS)
	assert_false(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)
	shell.path_sheet.close()
	app.panel.notice("Algo", "Texto", "Cerrar")
	assert_false(shell.go_back(), "a window open")
	app.panel.press()
	assert_true(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)


func test_escape_and_the_phones_back_go_back() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	shell._unhandled_input(escape)
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)


func test_going_back_leaves_the_sound_window_to_close_itself() -> void:
	shell.nav.choose(GameShell.PLACE_FAMILY)
	app.open_sound()
	assert_true(app.sound_panel.is_open())
	assert_false(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY, "the place stays under the window")
	app.sound_panel.close()
	assert_true(shell.go_back())
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP)


func test_a_row_and_the_sheet_show_the_persons_own_face_once_photographed() -> void:
	var member: FamilyMember = family[0]
	member.character.look = {"body": "hombre", "pieces": ["prueba"]}
	shell.faces.cache_dir = "user://prueba_faces_familia/"
	shell.nav.choose(GameShell.PLACE_FAMILY)
	var screen := shell.family
	assert_null(screen.row_face(member.id).face, "no photo yet: the group's bust")
	DirAccess.make_dir_recursive_absolute(shell.faces.cache_dir)
	var picture := Image.create(FacePhotos.SIDE, FacePhotos.SIDE, false, Image.FORMAT_RGBA8)
	picture.fill(Color.ORANGE)
	var path := shell.faces.cache_dir + FacePhotos.key_of(member.character.look) + ".png"
	picture.save_png(path)
	screen.refresh()
	assert_not_null(screen.row_face(member.id).face, "the photo replaces the bust")
	screen.open_member(member.id)
	assert_not_null(screen._sheet_avatar.face, "and on the sheet")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(shell.faces.cache_dir)


# --- the sheet of power -----------------------------------------------------------

func _cultivating_adult() -> FamilyMember:
	for member in family:
		if member.role == FamilyMember.Role.ADULT and member.cultivates:
			return member
	return null


func test_touching_the_power_of_a_relative_opens_how_it_is_made() -> void:
	var adult := _cultivating_adult()
	shell.nav.choose(GameShell.PLACE_FAMILY)
	shell.family.open_member(adult.id)
	shell.family.sheet_power().pressed.emit()
	assert_true(shell.family.power_info.visible)
	var text := shell.family.power_info.text()
	assert_string_contains(text, "Base: Temple del Cuerpo, etapa %d" % adult.character.stage)
	assert_false(text.contains("Cuerpo:"), "the body is not shown before the baths")
	assert_false(text.contains("Saberes"), "nor the lores before the tasks")
	assert_string_contains(text, "Poder: %d" % app.game.power_of(adult.id))
	assert_true(shell.go_back(), "going back closes the sheet of power first")
	assert_false(shell.family.power_info.visible)
	assert_eq(shell.family.shown_member(), adult.id, "and leaves the relative open")


func test_once_open_the_sheet_shows_the_body_the_lores_and_the_ceiling() -> void:
	app.game.state.progress_peak = 6
	var adult := _cultivating_adult()
	var rules := PowerRules.load_from_file("res://data/power.json")
	rules.add_temper(adult.character, 3.0)
	rules.add_lore(adult.character, "fields", 24.0)
	adult.character.injury_seconds_left = 3600.0
	shell.family.open_member(adult.id)
	shell.family.open_power()
	var text := shell.family.power_info.text()
	assert_string_contains(text, "Cuerpo: Cuero II · + 4 %")
	assert_string_contains(text, "Faltan 3 puntos para Cuero III")
	assert_string_contains(text, "Saberes: 2 niveles · + 1 %")
	assert_string_contains(text, "Hierbas: Conocedor")
	assert_string_contains(text, "Techo del reino · + 20 %")
	assert_string_contains(text, "Con lesión · × 0,70")
	assert_string_contains(text, "Equivale a")
	shell.family.close_member()
	assert_false(shell.family.power_info.visible, "closing the relative closes their power too")


func test_the_report_says_how_the_power_moved() -> void:
	app.game.state.progress_peak = 7
	var adult := _cultivating_adult()
	adult.report_share = 1.0
	adult.report_change = {"from": 24, "to": 31, "why": ["stage", "body"]}
	shell.family.open_member(adult.id)
	assert_string_contains(shell.family.sheet_text(), "Poder 24 → 31: cambió de etapa y templó el cuerpo")


func test_the_power_change_in_words() -> void:
	assert_eq(Words.power_change({}), "")
	assert_eq(Words.power_change({"from": 5, "to": 5, "why": []}), "", "nothing moved, nothing said")
	assert_eq(Words.power_change({"from": 20, "to": 14, "why": ["injury"]}), "Poder 20 → 14: se lesionó")
	assert_eq(Words.power_change({"from": 20, "to": 23, "why": ["stage", "body", "lore"]}), "Poder 20 → 23: cambió de etapa, templó el cuerpo y aprendió saberes")
	assert_eq(Words.power_change({"from": 1000, "to": 1200, "why": []}), "Poder 1.000 → 1.200")


func test_a_request_says_it_asks_what_yours_does_only_within_your_realm() -> void:
	var adult := _cultivating_adult()
	var table := RealmTable.load_from_file("res://data/mortal_plane.json")
	adult.character.realm_order = 1
	adult.character.stage = 9
	adult.character.qi = table.realm(1).stage(9).qi_cost
	adult.character.injury_seconds_left = 0.0
	shell.family.open_member(adult.id)
	assert_string_contains(shell.family.request_text(), "los mismos que pide la tuya")
	adult.character.realm_order = 2
	adult.character.qi = table.realm(2).stage(9).qi_cost
	shell.family.refresh()
	assert_string_contains(shell.family.request_text(), "te pide los materiales de la ruptura")
	assert_false(shell.family.request_text().contains("los mismos"), "a relative of another realm asks for other things")
