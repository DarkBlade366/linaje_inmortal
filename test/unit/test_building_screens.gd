extends GutTest
## Phase 5: the valley on screen (storehouse and buildings) and the Hall
## once it is repaired.

const FOLDER := "user://test_building_screens/"
const Building := BuildingRules.Building

var app: App
var clock: FixedClock
var shell: GameShell
var valley: ValleyScreen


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
	valley = shell.valley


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


func _reach(stage: int, stones: float = 5.0) -> void:
	app.game.state.character.stage = stage
	app.game.state.stones = stones
	shell.advance(0.001)
	shell.nav.choose(GameShell.PLACE_VALLEY)


# --- the place -----------------------------------------------------------------

func test_the_valley_is_closed_until_the_second_stage() -> void:
	assert_false(shell.nav.is_open(GameShell.PLACE_VALLEY))
	shell.nav.choose(GameShell.PLACE_VALLEY)
	assert_false(valley.visible)
	assert_eq(app.panel.body_text(), "Este lugar se abre en la etapa 2.")
	app.panel.press()
	_reach(2)
	assert_true(shell.nav.is_open(GameShell.PLACE_VALLEY))
	assert_true(valley.visible)
	assert_eq(shell.nav.current(), GameShell.PLACE_VALLEY)


func test_the_storehouse_lists_what_the_family_has() -> void:
	_reach(3)
	app.game.state.stones = 1234.9
	app.game.state.herbs = 7.2
	app.game.state.roots = 2
	shell.advance(0.001)
	assert_eq(_storehouse(), "Piedras espirituales: 1.234\nHierbas: 7\nRaíces de niebla: 2\nPíldoras de apoyo: 0\nDeuda con los Shen: 60 piedras")


func test_before_the_fourth_stage_there_is_no_buildings_tab() -> void:
	_reach(3, 500.0)
	assert_false(valley.page_button(ValleyScreen.Page.BUILDINGS).visible, "nothing can be improved yet: no tab")
	valley.show_page(ValleyScreen.Page.BUILDINGS)
	assert_eq(valley.page, ValleyScreen.Page.EVENTS, "it cannot be opened either")
	for building: int in Building.values():
		assert_false(valley.building_card(building).visible, Words.building(building))
		assert_false(valley.improve_button(building).visible, Words.building(building))
	assert_eq(valley.status_text(Building.VEIN), "Nivel 1 de 3")
	assert_eq(valley.status_text(Building.MEDITATION), "Sin construir")
	assert_eq(valley.status_text(Building.HALL), "En mal estado")


func test_a_building_at_its_top_leaves_the_tab_and_with_none_left_a_note_says_so() -> void:
	_reach(4, 5.0)
	app.game.state.hall_repaired = true
	app.game.state.vein_level = 3
	shell.advance(0.001)
	assert_false(valley.building_card(Building.HALL).visible, "repaired: nothing left to do")
	assert_false(valley.building_card(Building.VEIN).visible, "at its top")
	assert_true(valley.building_card(Building.FIELDS).visible)
	assert_false(valley.closed_note().visible)
	app.game.state.fields_level = 3
	app.game.state.meditation_level = 3
	shell.advance(0.001)
	for building: int in Building.values():
		assert_false(valley.building_card(building).visible, Words.building(building))
	assert_true(valley.closed_note().visible)
	assert_eq(valley.closed_note().text, "Todos los edificios están en lo más alto que se puede ahora.")


func test_at_the_fourth_stage_each_building_says_what_it_costs() -> void:
	_reach(4, 5.0)
	assert_true(valley.page_button(ValleyScreen.Page.BUILDINGS).visible)
	assert_false(valley.closed_note().visible)
	assert_eq(valley.improve_button(Building.VEIN).text, "Mejorar por 15 piedras")
	assert_eq(valley.improve_button(Building.FIELDS).text, "Mejorar por 10 piedras")
	assert_eq(valley.improve_button(Building.MEDITATION).text, "Construir por 10 piedras")
	assert_eq(valley.improve_button(Building.HALL).text, "Reparar por 20 piedras")
	for building: int in Building.values():
		assert_true(valley.improve_button(building).visible)
		assert_true(valley.improve_button(building).disabled, "five stones pay for nothing")


func test_only_what_the_stones_pay_for_can_be_pressed() -> void:
	_reach(4, 12.0)
	assert_true(valley.improve_button(Building.VEIN).disabled)
	assert_false(valley.improve_button(Building.FIELDS).disabled)
	assert_false(valley.improve_button(Building.MEDITATION).disabled)
	assert_true(valley.improve_button(Building.HALL).disabled)


func test_pressing_pays_and_the_building_is_there_at_once() -> void:
	_reach(4, 12.0)
	valley.improve_button(Building.FIELDS).pressed.emit()
	assert_eq(app.game.state.fields_level, 2)
	assert_eq(valley.status_text(Building.FIELDS), "Nivel 2 de 3")
	assert_eq(valley.improve_button(Building.FIELDS).text, "Mejorar por 30 piedras")
	assert_eq(_storehouse().get_slice("\n", 0), "Piedras espirituales: 2")
	assert_true(valley.improve_button(Building.MEDITATION).disabled, "the stones are gone")
	assert_string_contains(valley.gives_text(Building.FIELDS), "Puestos para trabajar los campos: 2.")
	shell.advance(0.001)
	assert_eq(shell.resource_amount("stones"), "2")


func test_a_disabled_button_spends_nothing_even_if_pressed() -> void:
	_reach(4, 5.0)
	valley.improve(Building.VEIN)
	assert_eq(app.game.state.vein_level, 1)
	assert_eq(app.game.state.stones, 5.0)


func test_a_finished_building_has_no_button() -> void:
	_reach(4, 1000.0)
	for _level in range(2):
		valley.improve_button(Building.VEIN).pressed.emit()
	assert_eq(valley.status_text(Building.VEIN), "Nivel 3 de 3")
	assert_false(valley.improve_button(Building.VEIN).visible)
	valley.improve_button(Building.HALL).pressed.emit()
	assert_eq(valley.status_text(Building.HALL), "Reparado")
	assert_false(valley.improve_button(Building.HALL).visible)
	assert_eq(valley.gives_text(Building.HALL), "Se distingue cómo arde la lámpara de cada uno.")


func test_the_meditation_hall_says_what_it_gives_now_and_next() -> void:
	_reach(4, 1000.0)
	assert_eq(valley.gives_text(Building.MEDITATION), "Construida, todos reúnen qi un 10 % más rápido.")
	valley.improve_button(Building.MEDITATION).pressed.emit()
	assert_eq(valley.status_text(Building.MEDITATION), "Nivel 1 de 3")
	assert_eq(valley.improve_button(Building.MEDITATION).text, "Mejorar por 25 piedras")
	assert_eq(valley.gives_text(Building.MEDITATION), "Todos reúnen qi un 10 % más rápido. Con el siguiente nivel, un 20 %.")
	valley.improve_button(Building.MEDITATION).pressed.emit()
	valley.improve_button(Building.MEDITATION).pressed.emit()
	assert_eq(valley.gives_text(Building.MEDITATION), "Todos reúnen qi un 30 % más rápido.")


func test_the_valley_keeps_up_while_time_passes() -> void:
	_reach(4, 9.9)
	assert_true(valley.improve_button(Building.FIELDS).disabled)
	app.game.state.stones = 10.0
	shell.advance(0.001)
	assert_false(valley.improve_button(Building.FIELDS).disabled)


# --- the Hall repaired -----------------------------------------------------------

func test_a_repaired_hall_shows_how_every_lamp_burns() -> void:
	var family := app.game.state.family
	family[0].character.flame = 0.7
	family[1].character.flame = 1.0
	family[2].character.flame = 1.3
	_reach(4, 20.0)
	shell.nav.choose(GameShell.PLACE_HALL)
	for member in family:
		assert_false(shell.hall.cell(member.id).clear)
		assert_eq(shell.hall.cell(member.id).burning, HallScreen.UNCLEAR_BURNING)
	assert_string_contains(shell.hall.note_text(), "mal estado")
	shell.nav.choose(GameShell.PLACE_VALLEY)
	valley.improve_button(Building.HALL).pressed.emit()
	shell.nav.choose(GameShell.PLACE_HALL)
	for member in family:
		assert_true(shell.hall.cell(member.id).clear)
	assert_eq(shell.hall.cell(family[0].id).burning, HallScreen.BURNING[FamilyRules.Lamp.DIM])
	assert_eq(shell.hall.cell(family[1].id).burning, HallScreen.BURNING[FamilyRules.Lamp.STEADY])
	assert_eq(shell.hall.cell(family[2].id).burning, HallScreen.BURNING[FamilyRules.Lamp.BRIGHT])
	assert_string_contains(shell.hall.note_text(), "El Salón está reparado")


func test_the_sheet_tells_the_lamp_only_once_the_hall_is_repaired() -> void:
	var member := app.game.state.family[2]
	member.character.flame = 1.3
	_reach(4, 20.0)
	shell.show_member(member.id)
	assert_string_contains(shell.family.sheet_text(), "no se distingue cuánto")
	assert_false(shell.family.sheet_text().contains("arde viva"))
	app.game.improve(Building.HALL)
	shell.family.refresh()
	assert_string_contains(shell.family.sheet_text(), "Su lámpara arde viva en el Salón.")
	assert_false(shell.family.sheet_text().contains("1,3"), "never the number")


# What the storehouse says now: it is read as the player would see it on
# opening its place.
func _storehouse() -> String:
	shell.storage.refresh()
	return shell.storage.store_text()


# --- the Hall in pictures ---------------------------------------------------------

func test_the_run_down_hall_hides_the_family_lamps_in_smoke_and_says_so() -> void:
	var family := app.game.state.family
	_reach(4, 20.0)
	shell.nav.choose(GameShell.PLACE_HALL)
	var hall := shell.hall
	assert_false(hall.cell(HallScreen.PLAYER).smoke.visible, "your own lamp is always clear")
	for member in family:
		assert_true(hall.cell(member.id).smoke.visible, member.character.name)
	assert_true(hall.legend_tells_smoke())
	shell.nav.choose(GameShell.PLACE_VALLEY)
	valley.improve_button(Building.HALL).pressed.emit()
	shell.nav.choose(GameShell.PLACE_HALL)
	for member in family:
		assert_false(hall.cell(member.id).smoke.visible, member.character.name)
	assert_false(hall.legend_tells_smoke(), "once repaired there is no smoke to explain")


func test_the_hall_puts_your_lamp_first_and_the_family_in_their_groups() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	var hall := shell.hall
	assert_eq(hall.cell(HallScreen.PLAYER).custom_minimum_size, Vector2(HallScreen.OWN_WIDTH, HallScreen.OWN_HEIGHT), "your lamp, larger")
	assert_eq(hall.cell(app.game.state.family[0].id).custom_minimum_size.y, float(LampCell.HEIGHT))
	var expected := PackedStringArray()
	for each: Dictionary in FamilyScreen.GROUPS:
		var roles: Array = each["roles"]
		if not roles.is_empty() and app.game.state.family.any(func(m: FamilyMember) -> bool: return roles.has(m.role)):
			expected.append(each["name"])
	assert_eq(hall.group_names(), expected)
	assert_gt(expected.size(), 1)
	for member in app.game.state.family:
		var lamp := hall.cell(member.id)
		assert_eq(lamp.face_disc.picture, FamilyScreen.AVATARS[member.role], "the bust of the group until the face is taken")
		assert_eq(lamp.face_disc.mouse_filter, Control.MOUSE_FILTER_IGNORE, "a touch goes to the lamp")


# --- the storehouse in pictures -----------------------------------------------------

func test_touching_a_thing_of_the_storehouse_says_what_it_is_for() -> void:
	shell.nav.choose(GameShell.PLACE_STORAGE)
	var storage := shell.storage
	assert_eq(storage.about_text(), "", "nothing chosen at first")
	storage.tile("roots").pressed.emit()
	assert_eq(storage.chosen, "roots")
	assert_eq(storage.about_text(), StorageScreen.THINGS[2][2])
	storage.tile("stones").pressed.emit()
	assert_eq(storage.about_text(), StorageScreen.THINGS[0][2], "another thing takes its place")
	storage.tile("stones").pressed.emit()
	assert_eq(storage.about_text(), "", "the same again hides it")
	storage.choose("nothing")
	assert_eq(storage.about_text(), "", "an unknown thing shows nothing")


func test_the_debt_card_shows_how_much_is_paid() -> void:
	app.game.state.debt = 45.0
	app.game.state.debt_paid = 15.0
	shell.nav.choose(GameShell.PLACE_STORAGE)
	var storage := shell.storage
	storage.refresh()
	assert_eq(storage.debt_amount().text, "45 piedras")
	assert_almost_eq(storage.debt_share(), 0.25, 0.0001)
	assert_eq(storage.store_text().get_slice("\n", 4), "Deuda con los Shen: 45 piedras")


# --- the valley in pictures ---------------------------------------------------------

func test_every_event_has_a_painted_picture() -> void:
	var events: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))["events"]
	assert_eq(events.size(), ValleyScreen.EVENT_ICONS.size(), "one picture for each kind")
	for kind: String in events:
		var icon := ValleyScreen.event_icon(kind)
		assert_ne(icon, ValleyScreen.EVENT_ICON_ANY, kind)
		assert_true(GameIcons.has(icon), icon)
	assert_eq(ValleyScreen.event_icon("unknown"), ValleyScreen.EVENT_ICON_ANY, "a new kind still shows something")


func test_every_answer_has_a_painted_picture() -> void:
	var events: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))["events"]
	var answers := 0
	for kind: String in events:
		for key: String in (events[kind] as Dictionary)["options"]:
			answers += 1
			var icon := ValleyScreen.option_icon(kind, key)
			assert_ne(icon, ValleyScreen.OPTION_ICON_ANY, "%s/%s" % [kind, key])
			assert_true(GameIcons.has(icon), icon)
	assert_eq(answers, ValleyScreen.OPTION_ICONS.size(), "no picture left for an answer that is gone")
	assert_eq(ValleyScreen.option_icon("beast", "unknown"), ValleyScreen.OPTION_ICON_ANY, "a new answer still shows something")


func test_each_building_has_its_card_with_its_picture() -> void:
	_reach(4, 20.0)
	for building: int in Building.values():
		var card := valley.find_child("Building_%d" % building, true, false)
		assert_not_null(card)
		var pictures := card.find_children("*", "TextureRect", true, false)
		assert_eq((pictures[0] as TextureRect).texture, GameIcons.texture(ValleyScreen.BUILDING_ICONS[building]))
		assert_true(card.is_ancestor_of(valley.improve_button(building as Building)), "the improvement on its card")


func test_the_shen_tab_shows_only_with_something_to_say() -> void:
	_reach(2)
	var tab := valley.page_button(ValleyScreen.Page.SHEN)
	assert_true(tab.visible, "the debt from the start")
	valley.show_page(ValleyScreen.Page.SHEN)
	assert_true((valley.find_child("Shen", true, false) as Control).visible)
	app.game.state.debt = 0.0
	app.game.state.stream = ChapterRules.Stream.RESOLVED
	valley.refresh()
	assert_eq(valley.shen_text(), "")
	assert_false(tab.visible, "nothing owed, nothing to say")
	assert_eq(valley.page, ValleyScreen.Page.EVENTS, "back to the events")


func test_the_valley_is_in_three_tabs_and_shows_one_at_a_time() -> void:
	_reach(4, 20.0)
	assert_eq(valley.page, ValleyScreen.Page.EVENTS, "the events first")
	var events := valley.find_child("EventsPage", true, false) as Control
	var buildings := valley.find_child("BuildingsPage", true, false) as Control
	assert_true(events.visible)
	assert_false(buildings.visible)
	valley.page_button(ValleyScreen.Page.BUILDINGS).pressed.emit()
	assert_true(buildings.visible)
	assert_false(events.visible)
	assert_false((valley.find_child("Shen", true, false) as Control).visible)
	assert_eq(valley.page_button(ValleyScreen.Page.EVENTS).text, "Sucesos")
	assert_true(app.game.force_event("merchant"))
	shell.advance(0.001)
	assert_eq(valley.page_button(ValleyScreen.Page.EVENTS).text, "Sucesos · 1", "says how many wait")


func test_each_brightness_has_its_painted_lamp_matching_the_legend() -> void:
	for brightness in range(HallScreen.BURNING.size()):
		assert_eq(LampCell.lamp_icon(HallScreen.BURNING[brightness]), HallScreen.LEGEND_ICONS[brightness], "brightness %d" % brightness)
	assert_eq(LampCell.lamp_icon(HallScreen.UNCLEAR_BURNING), "lamp_dim", "an unclear lamp, under its smoke")
	var family := app.game.state.family
	family[2].character.flame = 1.3
	_reach(4, 20.0)
	valley.improve_button(Building.HALL).pressed.emit()
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.hall.cell(family[2].id).lamp_view.texture, GameIcons.texture("lamp_bright"), "the lamp follows how it burns")


# --- a dimmed button says why ------------------------------------------------------

func _touch(button: BaseButton) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	button.gui_input.emit(click)


func test_a_building_that_cannot_be_improved_says_why() -> void:
	_reach(4, 5.0)
	var button := valley.improve_button(Building.VEIN)
	assert_true(button.disabled)
	_touch(button)
	assert_eq(shell.why_not.words(), "Faltan piedras: tienes 5 de %s." % Format.whole(app.game.building_cost(Building.VEIN)))
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.why_not.words(), "", "it does not follow into another place")


func test_the_debt_buttons_say_how_many_stones_are_missing() -> void:
	_reach(4, 3.0)
	var parts := valley.debt_buttons()
	assert_true(parts[1].disabled)
	_touch(parts[1])
	assert_eq(shell.why_not.words(), "Faltan piedras: tienes 3 de %s." % Format.whole(app.game.state.debt))


# --- the Hall's filters, as in the family's list -------------------------------------

func test_the_hall_shows_one_group_from_its_drop_down() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	var hall := shell.hall
	var family := app.game.state.family
	assert_eq(hall.group_pick.row_words(FamilyScreen.GROUP_ALL), "Todos %d" % family.size())
	hall.group_pick.choose("adults")
	for member in family:
		assert_eq(hall.is_shown(member.id), member.role == FamilyMember.Role.ADULT, member.character.name)
	assert_eq(hall.group_names(), PackedStringArray(["Adultos"]))
	assert_true(hall.cell(HallScreen.PLAYER).visible, "your own lamp stays")
	hall.group_pick.choose(FamilyScreen.GROUP_ALL)
	for member in family:
		assert_true(hall.is_shown(member.id))


func test_the_hall_finds_a_lamp_by_name_without_minding_accents() -> void:
	shell.nav.choose(GameShell.PLACE_HALL)
	var hall := shell.hall
	var one := app.game.state.family[3]
	hall.set_search(one.character.name.to_upper())
	assert_true(hall.is_shown(one.id))
	for member in app.game.state.family:
		if not FamilyScreen.fold(member.character.name).contains(FamilyScreen.fold(one.character.name)):
			assert_false(hall.is_shown(member.id), member.character.name)
	hall.set_search("nadie se llama así")
	assert_true((hall.find_child("Nobody", true, false) as Label).visible, "says when nothing is left")
	hall.set_search("")
	assert_false((hall.find_child("Nobody", true, false) as Label).visible)


func test_the_brightness_pills_wait_for_the_hall_to_be_repaired() -> void:
	var family := app.game.state.family
	family[0].character.flame = 0.7
	family[1].character.flame = 1.3
	_reach(4, 20.0)
	shell.nav.choose(GameShell.PLACE_HALL)
	var hall := shell.hall
	var bright := hall.find_child("Bright%d" % FamilyRules.Lamp.BRIGHT, true, false) as Button
	assert_true(bright.disabled, "the smoke hides how they burn")
	hall.set_brightness(FamilyRules.Lamp.BRIGHT)
	assert_eq(hall.brightness, -1, "nothing to keep while it is run-down")
	_touch(bright)
	assert_eq(shell.why_not.words(), "El humo no deja distinguir cómo arden: repara el Salón en Sucesos, en la pestaña Edificios.")
	shell.nav.choose(GameShell.PLACE_VALLEY)
	valley.improve_button(Building.HALL).pressed.emit()
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_false(bright.disabled)
	bright.pressed.emit()
	for member in family:
		if hall.is_shown(member.id):
			assert_eq(LampCell.lamp_icon(hall.cell(member.id).burning), "lamp_bright", "only bright lamps stay: %s" % member.character.name)
	assert_true(hall.is_shown(family[1].id))
	assert_false(hall.is_shown(family[0].id))
	bright.pressed.emit()
	assert_eq(hall.brightness, -1, "the same pill again shows all")
	assert_true(hall.is_shown(family[0].id))


func test_before_the_buildings_open_the_smoke_does_not_send_you_to_repair_it() -> void:
	_reach(2)
	assert_false(app.game.is_open(Unlocks.Feature.BUILDINGS), "the buildings open later")
	shell.nav.choose(GameShell.PLACE_HALL)
	assert_eq(shell.hall.brightness_refusal(), "El humo no deja distinguir cómo arden: podrás reparar el Salón cuando se abran los edificios.")
	app.game.state.hall_repaired = true
	assert_eq(shell.hall.brightness_refusal(), "")
