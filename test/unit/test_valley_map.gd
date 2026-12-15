extends GutTest
## The valley as a 3D map: touching a building, its card, and the way to the
## places and to the valley's list. The game is started with --map3d pointing
## at a folder without models, so only the ground is built: these tests do
## not need the art, which is not in the repository.

const FOLDER := "user://test_valley_map/"
const NO_MODELS := "user://test_valley_map_no_models"

var app: App
var shell: GameShell
var valley: ValleyScreen


func before_each() -> void:
	_clear()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.family_dice = SeededDice.new(21)
	app.arguments = DevArguments.parse(PackedStringArray(["--map3d=" + NO_MODELS]))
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
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)


func _open_valley() -> void:
	app.game.state.character.stage = 3
	shell.advance(0.001)
	shell.build_map = true
	shell.show_map()


# --- the command line ------------------------------------------------------------

func test_map3d_reads_its_folder_or_the_default() -> void:
	assert_eq(DevArguments.parse(PackedStringArray()).map3d, "")
	assert_eq(DevArguments.parse(PackedStringArray(["--map3d"])).map3d, "default")
	assert_eq(DevArguments.parse(PackedStringArray(["--map3d=/a/b"])).map3d, "/a/b")
	assert_eq(DevArguments.parse(PackedStringArray(["--map-look=1.5,-20,0.8"])).map_look, PackedFloat64Array([1.5, -20.0, 0.8]))
	assert_eq(DevArguments.parse(PackedStringArray(["--map-look=1.5,-20,0.8,90"])).map_look, PackedFloat64Array([1.5, -20.0, 0.8, 90.0]), "a fourth number turns it")
	assert_eq(DevArguments.parse(PackedStringArray(["--map-look=1,2"])).map_look.size(), 0, "three or four numbers or nothing")
	assert_eq(DevArguments.parse(PackedStringArray(["--map-look=1,2,3,4,5"])).map_look.size(), 0, "three or four numbers or nothing")
	assert_eq(DevArguments.parse(PackedStringArray(["--map-person=3"])).map_person, 3)
	assert_eq(DevArguments.parse(PackedStringArray()).map_person, -1, "no card")
	assert_true(DevArguments.parse(PackedStringArray(["--map-menu"])).map_menu)
	assert_false(DevArguments.parse(PackedStringArray()).map_menu)


func test_without_map3d_the_map_reads_the_models_on_this_machine() -> void:
	remove_child(app)
	app.free()
	_clear()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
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
	assert_eq(app.shell.valley_models, ValleyMap.models_dir(), "art_bases/ when here, else the ground alone")


# --- opening the map ------------------------------------------------------------

func test_the_valley_opens_on_the_map_built_once() -> void:
	assert_not_null(shell.map)
	assert_null(shell.map.world, "nothing is built before the map is shown")
	_open_valley()
	assert_true(shell.map.visible)
	assert_not_null(shell.map.world)
	assert_eq(shell.map.world.get_node("Buildings").get_child_count(), 0, "no models in that folder")
	assert_gt(shell.map.world.missing.size(), 0, "and what is missing is noted")
	var built := shell.map.world
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.show_map()
	assert_same(shell.map.world, built, "shown again, it is not built again")


func test_a_building_changing_level_puts_the_buildings_up_again() -> void:
	_open_valley()
	var built := shell.map.world
	var buildings := built.get_node("Buildings")
	app.game.state.vein_level += 1
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.show_map()
	assert_same(shell.map.world, built, "the ground is not built again")
	assert_false(is_instance_valid(buildings), "only the buildings are")
	assert_not_null(built.get_node("Buildings"))


func test_the_list_and_the_map_take_turns() -> void:
	_open_valley()
	shell.map.list_asked.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_VALLEY)
	assert_false(shell.map.visible)
	assert_true(shell.valley.visible)
	shell.back_button.pressed.emit()
	assert_true(shell.map.visible)


# --- touching ---------------------------------------------------------------------

func test_a_ray_down_onto_a_building_finds_it() -> void:
	for s in ValleyLayout.sites():
		var c := s.rect().get_center()
		var from := Vector3(c.x, 60.0, c.y + 30.0)
		var at := Vector3(c.x, s.rise + ValleyMap.TOUCH_HEIGHT, c.y)
		assert_eq(ValleyMap.site_hit(from, (at - from).normalized()), s.name, s.name)


func test_a_ray_onto_open_ground_or_up_finds_nothing() -> void:
	var from := Vector3(-2, 60, 31)
	assert_eq(ValleyMap.site_hit(from, (Vector3(-2, 0, 1) - from).normalized()), "", "the bridge has no card")
	assert_eq(ValleyMap.site_hit(Vector3(0, 10, 0), Vector3(0, 1, 0)), "")
	assert_eq(ValleyMap.site_hit(Vector3(0, 10, 0), Vector3(1, 0, 0)), "")


func test_touching_the_screen_over_a_building_shows_its_card() -> void:
	_open_valley()
	var map := shell.map
	var hall := ValleyLayout.site("hall")
	map.camera.focus = hall.centre
	map.camera.zoom = 0.5
	map.camera.place()
	var point := map.camera.unproject_position(Vector3(hall.centre.x, hall.rise + ValleyMap.TOUCH_HEIGHT, hall.centre.y))
	map.camera.tapped.emit(point)
	assert_true(map.card_visible())
	assert_eq(map.card_title(), "Salón de las Lámparas")
	assert_eq(map.card_button().caption, "Entrar")
	map.camera.tapped.emit(map.camera.unproject_position(Vector3(-2, 0, -28)))
	assert_false(map.card_visible(), "touching open ground closes it")


func test_each_card_leads_to_its_place() -> void:
	_open_valley()
	var map := shell.map
	for site: String in ["hall", "storehouse", "house", "meditation"]:
		shell.show_map()
		map.show_card(site)
		watch_signals(map)
		map.card_button().pressed.emit()
		assert_signal_emitted_with_parameters(map, "place_asked", [ValleyMap.SITES[site][2]])
		assert_false(map.card_visible())


func test_the_vein_and_fields_lead_to_sharing_out_the_work() -> void:
	_open_valley()
	var map := shell.map
	for site: String in ["vein", "fields"]:
		shell.show_map()
		map.show_card(site)
		assert_eq(map.card_button().caption, "Repartir trabajos")
		map.card_button().pressed.emit()
		assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY, site)


func test_the_hall_card_takes_the_player_to_the_hall_when_it_is_open() -> void:
	_open_valley()
	shell.map.show_card("hall")
	shell.map.card_button().pressed.emit()
	var want := GameShell.PLACE_HALL if shell.nav.is_open(GameShell.PLACE_HALL) else GameShell.PLACE_MAP
	assert_eq(shell.nav.current(), want, "a closed place stays closed")


func test_the_card_tells_the_state_and_use_of_each_building() -> void:
	var game := app.game
	game.state.hall_repaired = false
	game.state.vein_level = 2
	assert_eq(ValleyMap.level_line("hall", game), "En mal estado")
	assert_eq(ValleyMap.level_line("vein", game), "Nivel 2 de %d" % game.building_max_level(BuildingRules.Building.VEIN))
	assert_eq(ValleyMap.level_line("storehouse", game), "")
	assert_string_contains(ValleyMap.card_text("vein", game), "Puestos para cuidar la vena")
	assert_string_contains(ValleyMap.card_text("meditation", game), "qi")
	game.state.hall_repaired = true
	assert_eq(ValleyMap.level_line("hall", game), "Reparado")
	assert_ne(ValleyMap.levels_key(game.state), ValleyMap.levels_key(GameState.new()))


func test_the_storehouse_card_shows_what_is_kept() -> void:
	app.game.state.stones = 42
	app.game.state.debt = 0
	var text := ValleyMap.card_text("storehouse", app.game)
	assert_string_contains(text, "Piedras espirituales: 42")
	assert_string_contains(text, "Hierbas:")
	assert_false(text.contains("Deuda"), "no debt, no line")
	app.game.state.debt = 60
	assert_string_contains(ValleyMap.card_text("storehouse", app.game), "Deuda con los Shen: 60 piedras")


func test_the_home_card_counts_the_family() -> void:
	var n := app.game.state.family.size() + 1
	assert_eq(ValleyMap.card_text("house", app.game), "Aquí vive la familia: %d personas." % n)


func test_a_building_is_raised_from_its_card() -> void:
	_open_valley()
	var map := shell.map
	var game := app.game
	game.state.character.stage = 9
	shell.advance(0.001)
	var vein := BuildingRules.Building.VEIN
	var level := game.building_level(vein)
	game.state.stones = game.building_cost(vein) + 1
	map.show_card("vein")
	assert_true(map.improve_button().visible)
	assert_false(map.improve_button().disabled)
	assert_eq(map.card_why(), "")
	map.improve_button().pressed.emit()
	assert_eq(game.building_level(vein), level + 1, "raised")
	assert_almost_eq(game.state.stones, 1.0, 0.001, "paid for")
	assert_true(map.card_visible(), "the card stays, saying the new level")
	assert_string_contains(map.card_line_text(), "Nivel %d" % (level + 1))


func test_improving_shows_only_when_it_can_be_done_now() -> void:
	_open_valley()
	var map := shell.map
	var game := app.game
	# Closed: before the stage that opens the buildings, no bubble and no word of it.
	game.state.character.stage = 1
	shell.advance(0.001)
	map.show_card("vein")
	assert_false(map.improve_button().visible)
	assert_eq(map.card_why(), "")
	# Open but short of stones.
	game.state.character.stage = 9
	shell.advance(0.001)
	game.state.stones = 0
	map.show_card("vein")
	assert_true(map.improve_button().disabled)
	assert_string_contains(map.card_why(), "Faltan piedras")
	# At its highest level the button is not there at all.
	game.state.vein_level = game.building_max_level(BuildingRules.Building.VEIN)
	map.show_card("vein")
	assert_false(map.improve_button().visible)
	# The storehouse and the home are not raised.
	map.show_card("storehouse")
	assert_false(map.improve_button().visible)



func test_the_bubble_names_what_it_does_and_hides_while_closed() -> void:
	_open_valley()
	var map := shell.map
	var game := app.game
	game.state.character.stage = 3
	shell.advance(0.001)
	for site in ["vein", "fields", "meditation", "hall", "storehouse", "house"]:
		map.show_card(site)
		assert_false(map.improve_button().visible, "closed at stage 3: %s" % site)
	game.state.character.stage = 9
	shell.advance(0.001)
	game.state.stones = 1000
	map.show_card("meditation")
	assert_eq(map.improve_button().caption, "Construir", "not built yet")
	map.show_card("hall")
	assert_eq(map.improve_button().caption, "Reparar")
	map.show_card("fields")
	assert_eq(map.improve_button().caption, "Mejorar")
	assert_false(map.improve_button().disabled)

# --- the force on the map ----------------------------------------------------------

func _relative(task: FamilyMember.Task, cultivates := true) -> FamilyMember:
	var m := FamilyMember.new()
	m.task = task
	m.cultivates = cultivates
	return m


func test_each_task_sends_a_relative_to_its_place() -> void:
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.CULTIVATE)), "", "only cultivating: free to do as they please")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.VEIN)), "vein")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.FIELDS)), "fields")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.MOUNTAINS)), "gate", "out by the gate")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.GUARD)), "guard")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.TEACH)), "house")
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.HALL)), "hall")
	for work: String in ["vein", "fields", "gate", "guard", "house", "hall"]:
		assert_true(ValleyWalkers.JOBS.has(work), "%s is a job the walkers know" % work)


func test_the_injured_rest_at_home_and_who_does_not_cultivate_is_free() -> void:
	assert_eq(ValleyMap.work_of(_relative(FamilyMember.Task.VEIN, false)), "", "a child not cultivating yet plays")
	var hurt := _relative(FamilyMember.Task.FIELDS)
	hurt.character.injury_seconds_left = 30.0
	assert_eq(ValleyMap.work_of(hurt), "house", "the injured rest at home")


func test_the_force_is_the_player_and_each_relative_with_a_look() -> void:
	var game := app.game
	assert_true(game.state.family.size() > 0, "a new game has a family")
	for m in game.state.family:
		m.character.look = {}
	game.state.character.look = {}
	assert_eq(ValleyMap.force(game).size(), 0, "nobody without a look walks")
	game.state.character.look = {"body": "hombre"}
	var first: FamilyMember = game.state.family[0]
	first.character.look = {"body": "mujer"}
	first.task = FamilyMember.Task.FIELDS
	var force := ValleyMap.force(game)
	assert_eq(force.size(), 2)
	assert_eq(force[0].id, ForceLooks.PLAYER)
	assert_eq(force[0].work, "", "the player does as they please")
	assert_true(force[0].player, "and meditates more")
	assert_eq(force[1].id, first.id)
	assert_eq(force[1].work, ValleyMap.work_of(first))


func test_the_family_key_changes_when_someone_joins_or_leaves() -> void:
	var state := app.game.state
	var before := ValleyMap.family_key(state)
	var gone: FamilyMember = state.family.pop_back()
	assert_ne(ValleyMap.family_key(state), before)
	state.family.append(gone)
	assert_eq(ValleyMap.family_key(state), before)


func test_a_persons_card_says_who_they_are() -> void:
	var game := app.game
	assert_eq(ValleyMap.person_name(game, ForceLooks.PLAYER), "Zhao Mei")
	var player := ValleyMap.person_lines(game, shell._table, ForceLooks.PLAYER)
	assert_eq(player[0], "Cabeza de familia")
	assert_true(player[1].contains("Etapa"), player[1])
	assert_true(player[2].begins_with("Raíz espiritual: "))
	var m: FamilyMember = game.state.family[0]
	m.talent_known = false
	m.task = FamilyMember.Task.VEIN
	var lines := ValleyMap.person_lines(game, shell._table, m.id)
	assert_eq(ValleyMap.person_name(game, m.id), m.character.name)
	assert_true(lines[0].contains(Words.role(m)))
	assert_eq(lines[lines.size() - 2], "Raíz espiritual: sin revelar")
	assert_eq(lines[lines.size() - 1], "Ahora: " + Words.task_doing(FamilyMember.Task.VEIN).to_lower())
	assert_eq(ValleyMap.person_lines(game, shell._table, 9999).size(), 0, "nobody by that id")
	assert_eq(ValleyMap.person_name(game, 9999), "")


func test_a_persons_card_opens_closes_and_leads_to_their_sheet() -> void:
	_open_valley()
	var map := shell.map
	map.show_card("hall")
	var m: FamilyMember = app.game.state.family[0]
	map.show_person(m.id)
	assert_true(map.person_card_visible())
	assert_true(map.person_text().begins_with(m.character.name))
	map.show_card("hall")
	assert_false(map.person_card_visible(), "a building's card takes its place")
	map.show_person(m.id)
	map.person_sheet_button().pressed.emit()
	assert_false(map.person_card_visible())
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY, "a relative's sheet is in the family")


func test_the_players_card_leads_to_cultivation() -> void:
	_open_valley()
	shell.map.show_person(ForceLooks.PLAYER)
	shell.map.person_sheet_button().pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)


func test_touching_open_ground_closes_a_persons_card() -> void:
	_open_valley()
	var map := shell.map
	map.show_person(ForceLooks.PLAYER)
	map.camera.focus = Vector2(-2, -28)
	map.camera.place()
	map.camera.tapped.emit(map.camera.unproject_position(Vector3(-2, 0, -28)))
	assert_false(map.person_card_visible())


func test_a_buildings_card_covers_the_map_and_its_cross_closes_it() -> void:
	_open_valley()
	var map := shell.map
	map.show_card("storehouse")
	var card := map.get_node("BuildingCard") as ValleyCard
	assert_true(card.visible)
	assert_eq(card.anchor_right, 1.0, "over the whole map")
	assert_eq(card.anchor_bottom, 1.0)
	assert_null(map.card_model(), "no models in this folder: only its words")
	card.close_button.pressed.emit()
	assert_false(map.card_visible())
	assert_eq(map.shown, "", "nothing is left shown")


func test_the_cards_cross_stays_clear_of_the_buttons_on_top() -> void:
	_open_valley()
	var map := shell.map
	for card_name: String in ["PersonCard", "BuildingCard"]:
		if card_name == "PersonCard":
			map.show_person(ForceLooks.PLAYER)
		else:
			map.show_card("storehouse")
		await wait_frames(2)
		var cross := (map.get_node(card_name) as ValleyCard).close_button
		assert_true(cross.is_visible_in_tree(), card_name)
		assert_false(cross.get_global_rect().intersects(app.corner_button.get_global_rect()), card_name + " clear of the menu")
		assert_false(cross.get_global_rect().intersects(shell.message_button.get_global_rect()), card_name + " clear of the notices")
		assert_false(cross.get_global_rect().intersects(shell.resources.get_global_rect()), card_name + " under the bar")


func test_a_persons_card_covers_the_map_and_its_cross_closes_it() -> void:
	_open_valley()
	var map := shell.map
	map.show_person(ForceLooks.PLAYER)
	var card := map.get_node("PersonCard") as ValleyCard
	assert_true(card.visible)
	assert_eq(card.title.text, ValleyMap.person_name(app.game, ForceLooks.PLAYER), "their name on top")
	assert_false(card.improve.visible, "nothing to improve on a person")
	card.close_button.pressed.emit()
	assert_false(map.person_card_visible())
	assert_eq(map.shown_person, -1)


func test_a_cards_actions_are_small_round_buttons_at_its_foot_right() -> void:
	_open_valley()
	var map := shell.map
	app.game.state.character.stage = 9
	shell.advance(0.001)
	map.show_card("vein")
	var card := map.get_node("BuildingCard") as ValleyCard
	assert_eq(map.card_button().caption, "Repartir trabajos")
	assert_eq(map.card_button().picture, "family")
	assert_eq(map.improve_button().picture, "up")
	assert_eq(map.improve_button().caption, "Mejorar", "no price on it")
	await wait_frames(3)
	var go := map.card_button().get_global_rect()
	var up := map.improve_button().get_global_rect()
	assert_lt(go.size.x, card.size.x * 0.25, "small, not across the card")
	assert_gt(go.position.x, card.size.x * 0.5, "on the right")
	assert_gt(go.position.y, card.size.y * 0.6, "at the foot")
	assert_lt(up.position.x, go.position.x, "improving first, then going in")
	map.show_card("storehouse")
	assert_eq(map.card_button().picture, "storage")
	await wait_frames(3)
	assert_gt(map.card_button().get_global_rect().position.x, card.size.x * 0.5,
		"alone, with nothing to say why, it still stands on the right")


func test_a_persons_button_leads_to_their_sheet_with_the_right_icon() -> void:
	_open_valley()
	var map := shell.map
	map.show_person(ForceLooks.PLAYER)
	assert_eq(map.person_sheet_button().caption, "Ver ficha")
	assert_eq(map.person_sheet_button().picture, "cultivation", "the player's sheet is their cultivation")
	map.show_person(app.game.state.family[0].id)
	assert_eq(map.person_sheet_button().picture, "family")


func test_a_persons_card_has_the_medallions_of_their_sheet() -> void:
	_open_valley()
	var map := shell.map
	var m: FamilyMember = app.game.state.family[1]
	map.show_person(m.id)
	var medals := map._person_card.medals
	assert_true(medals.visible)
	assert_eq(medals.value_of(PersonMedals.LOYALTY), str(roundi(m.loyalty)))
	assert_eq(medals.value_of(PersonMedals.ROOT), Words.talent(m.character.talent) if m.talent_known else PersonMedals.UNKNOWN)
	assert_false(map.person_text().contains("Raíz espiritual"), "the root is a medallion, not written twice")
	map.show_person(ForceLooks.PLAYER)
	assert_false(medals.medal(PersonMedals.LOYALTY).visible, "the player owes no loyalty")
	assert_eq(medals.value_of(PersonMedals.ROOT), Words.talent(app.game.state.character.talent))
	map.show_card("hall")
	assert_false(map._card.medals.visible, "a building has none")


func test_the_lamp_is_known_once_the_hall_is_repaired() -> void:
	var m: FamilyMember = app.game.state.family[1]
	app.game.state.hall_repaired = false
	assert_eq(app.game.lamp_of(m.id), -1)
	app.game.state.hall_repaired = true
	assert_eq(app.game.lamp_of(m.id), app.game._family_rules.lamp_of(m.character.flame))
	assert_eq(app.game.lamp_of(9999), -1, "nobody by that id")


func test_going_back_closes_a_card_on_the_map_before_anything_else() -> void:
	_open_valley()
	shell.map.show_card("meditation")
	assert_true(shell.map.card_up(), "a building's card is up")
	assert_true(shell.go_back(), "going back is taken by the card")
	assert_false(shell.map.card_up(), "the card closed")
	assert_eq(shell.nav.current(), GameShell.PLACE_MAP, "still on the map")
	assert_false(shell.go_back(), "with no card, the map is where going back ends")
