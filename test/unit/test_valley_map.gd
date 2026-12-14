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
	assert_eq(DevArguments.parse(PackedStringArray(["--map-look=1,2"])).map_look.size(), 0, "three numbers or nothing")


func test_without_map3d_the_map_has_no_models() -> void:
	remove_child(app)
	app.free()
	_clear()
	app = load("res://src/ui/app.tscn").instantiate()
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
	assert_eq(app.shell.valley_models, "", "the map shows the ground alone")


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


func test_a_building_changing_level_builds_the_valley_again() -> void:
	_open_valley()
	var built := shell.map.world
	app.game.state.vein_level += 1
	shell.nav.choose(GameShell.PLACE_CULTIVATION)
	shell.show_map()
	assert_not_same(shell.map.world, built)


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
	assert_eq(map.card_button().text, "Entrar")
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


func test_the_vein_and_fields_lead_to_the_list() -> void:
	_open_valley()
	var map := shell.map
	for site: String in ["vein", "fields"]:
		shell.show_map()
		map.show_card(site)
		assert_eq(map.card_button().text, "Mejorar")
		map.card_button().pressed.emit()
		assert_false(map.visible, "%s shows the list" % site)


func test_the_hall_card_takes_the_player_to_the_hall_when_it_is_open() -> void:
	_open_valley()
	shell.map.show_card("hall")
	shell.map.card_button().pressed.emit()
	var want := GameShell.PLACE_HALL if shell.nav.is_open(GameShell.PLACE_HALL) else GameShell.PLACE_MAP
	assert_eq(shell.nav.current(), want, "a closed place stays closed")


func test_the_card_tells_the_state_of_the_building() -> void:
	var s := GameState.new()
	s.hall_repaired = false
	s.vein_level = 2
	assert_eq(ValleyMap.level_line("hall", s), "En mal estado")
	assert_eq(ValleyMap.level_line("vein", s), "Nivel 2")
	assert_eq(ValleyMap.level_line("storehouse", s), "")
	s.hall_repaired = true
	assert_eq(ValleyMap.level_line("hall", s), "Reparado")
	assert_ne(ValleyMap.levels_key(s), ValleyMap.levels_key(GameState.new()))
