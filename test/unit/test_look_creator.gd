extends GutTest
## "¿Quién eres?": the player's look made by hand before the names
## (LookCreatorScreen), and the new game that keeps it. The generator's pack
## is not in the repository: without it these tests are pending.

const FOLDER := "user://test_look_creator/"

var app: App
var creator: LookCreatorScreen


func before_each() -> void:
	_clear()
	app = load("res://src/ui/app.tscn").instantiate()
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.family_dice = SeededDice.new(21)
	add_child(app)


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)


func _ready_pack() -> bool:
	if CharacterMaker.pack_dir() == "":
		pending("the generator's package is not on this machine")
		return false
	return true


func _open_creator() -> void:
	app.title.main_button.pressed.emit()
	creator = app.creator
	assert_not_null(creator, "the look comes first")


# --- the flow ------------------------------------------------------------------

func test_a_new_game_begins_with_the_look_when_the_pack_is_here() -> void:
	if not _ready_pack():
		return
	_open_creator()
	assert_null(app.new_game, "the names come after")
	assert_eq(app.look_pack, CharacterMaker.pack_dir())


func test_without_the_pack_the_names_come_straight_away() -> void:
	remove_child(app)
	app.free()
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.family_dice = SeededDice.new(21)
	add_child(app)
	app.title.main_button.pressed.emit()
	assert_null(app.creator)
	assert_not_null(app.new_game)


func test_next_goes_to_the_names_and_back_keeps_the_look() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.pick_colour(creator.maker.colours("skin").keys()[3])
	var made := creator.maker.look.duplicate(true)
	creator.next_button.pressed.emit()
	assert_not_null(app.new_game, "the names")
	app.new_game.back_button.pressed.emit()
	assert_not_null(app.creator, "back to the look")
	assert_eq(app.creator.maker.look, made, "as it was left")


func test_back_from_the_look_goes_to_the_title() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.back_button.pressed.emit()
	assert_not_null(app.title)


func test_the_game_begins_with_the_look_made() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("body")
	if creator.maker.body() != "mujer":
		creator.step("body", 1)
	creator.show_part("hair")
	creator.pick_colour("jade")
	var made := creator.maker.look.duplicate(true)
	creator.next_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	assert_eq(app.game.state.character.look, made, "kept in the game")
	assert_eq(app.game.state.character.look.body, "mujer")


# --- the screen ----------------------------------------------------------------

func test_every_part_shows_and_the_bottom_only_under_a_top() -> void:
	if not _ready_pack():
		return
	_open_creator()
	var m := creator.maker
	creator.show_part("clothes")
	var robe: String = m.offered("clothes").filter(func(p: String) -> bool: return m.cur.pieces[p].slot == "robe")[0]
	while m.worn("clothes") != robe:
		creator.step("clothes", 1)
	assert_false(creator.part_buttons.has("bottom"), "nothing under a robe")
	creator.show_part("bottom")
	assert_eq(creator.part, "clothes", "a part with nothing to choose is not shown")
	while m.cur.pieces[m.worn("clothes")].slot != "top":
		creator.step("clothes", 1)
	assert_true(creator.part_buttons.has("bottom"), "a top brings its bottom")
	creator.show_part("bottom")
	assert_eq(creator.part, "bottom")
	for p: String in ["body", "face", "hair", "shoes", "accessory"]:
		creator.show_part(p)
		assert_eq(creator.part, p)
		assert_false(creator.choice_buttons.is_empty(), "%s has something to choose" % p)


func test_a_step_changes_the_piece_and_its_name() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("hair")
	var before := creator.maker.worn("hair")
	creator.step("hair", 1)
	var now := creator.maker.worn("hair")
	assert_ne(now, before)
	var chosen: Array = creator.choice_buttons["hair"].filter(func(b: Button) -> bool: return b.get_meta("chosen"))
	assert_eq(chosen.size(), 1, "one tile chosen on its page")
	assert_eq(chosen[0].get_meta("value"), now)
	creator.step("hair", -1)
	assert_eq(creator.maker.worn("hair"), before, "and back")


func test_the_steps_go_round_their_ends() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("hair")
	var offered := creator.maker.offered("hair")
	var first := creator.maker.worn("hair")
	for i in offered.size():
		creator.step("hair", 1)
	assert_eq(creator.maker.worn("hair"), first, "round once, back where it began")


func test_a_swatch_paints_and_shows_chosen() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("hair")
	assert_true(creator.swatches.has("caoba"))
	creator.swatches["caoba"].pressed.emit()
	assert_eq(creator.maker.colour_of("hair"), "caoba")
	assert_string_contains(creator.colour_label.text, "caoba")
	var box: StyleBoxFlat = creator.swatches["caoba"].get_theme_stylebox("normal")
	assert_eq(box.border_color, Style.CREAM, "the chosen one is ringed")


func test_the_face_has_a_beard_only_for_a_man() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("body")
	for i in 2:
		creator.show_part("face")
		var man := creator.maker.body() == "hombre"
		assert_eq(creator.choice_buttons.has("beard"), man, "a beard list for a man only")
		assert_true(creator.choice_buttons.has("expression"))
		assert_true(creator.swatches.has(creator.maker.colour_of("eyes")), "the eyes' colours")
		creator.show_part("body")
		creator.step("body", 1)


func test_random_keeps_the_body() -> void:
	if not _ready_pack():
		return
	_open_creator()
	var body := creator.maker.body()
	var before := creator.maker.look.duplicate(true)
	creator.random_button.pressed.emit()
	assert_eq(creator.maker.body(), body)
	assert_ne(creator.maker.look, before, "a new look")


func test_the_figure_is_dressed_with_every_piece_and_changes_with_the_look() -> void:
	if not _ready_pack():
		return
	_open_creator()
	await wait_frames(2)
	var first := creator.figure
	assert_not_null(first, "the figure stands there")
	assert_eq((first.get_meta("missing") as Array).size(), 0)
	creator.show_part("hair")
	creator.step("hair", 1)
	for i in 3:
		await get_tree().process_frame
	assert_ne(creator.figure, first, "dressed anew")
	assert_true(is_instance_valid(creator.figure) and creator.figure.is_inside_tree())


func test_dragging_the_stage_turns_the_figure() -> void:
	if not _ready_pack():
		return
	_open_creator()
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(100, 0)
	creator._on_stage_input(drag)
	assert_almost_eq(creator._turn, 100 * LookCreatorScreen.TURN_PER_PIXEL, 0.001)


func test_it_rises_out_of_the_dark() -> void:
	if not _ready_pack():
		return
	_open_creator()
	assert_not_null(creator.curtain, "dark at first")
	assert_almost_eq(creator.curtain.color.a, 1.0, 0.05)
	await wait_seconds(LookCreatorScreen.RISE_SECONDS + 0.2)
	assert_null(creator.curtain, "risen")


func test_touching_a_choice_wears_it() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("shoes")
	var buttons: Array = creator.choice_buttons["shoes"]
	var other: Button = buttons.filter(func(b: Button) -> bool: return not b.get_meta("chosen"))[0]
	other.pressed.emit()
	assert_eq(creator.maker.worn("shoes"), other.get_meta("value"))


func test_a_long_list_comes_in_pages() -> void:
	if not _ready_pack():
		return
	_open_creator()
	if creator.maker.body() != "mujer":
		creator.choose("body", "mujer")
	creator.show_part("hair")
	var count := creator.maker.offered("hair").size()
	assert_gt(count, LookCreatorScreen.PAGE, "more hairstyles than a page")
	assert_eq(creator.page_count("hair"), ceili(float(count) / LookCreatorScreen.PAGE))
	var chosen_page: int = creator.pages["hair"]
	assert_eq(creator.maker.offered("hair").find(creator.maker.worn("hair")) / LookCreatorScreen.PAGE, chosen_page,
		"it opens on the page of what is worn")
	assert_lte(creator.choice_buttons["hair"].size(), LookCreatorScreen.PAGE)
	creator.turn_page("hair", 1)
	assert_eq(creator.pages["hair"], (chosen_page + 1) % creator.page_count("hair"))
	assert_string_contains(creator.page_labels["hair"].text, "/ %d" % creator.page_count("hair"))
	for i in creator.page_count("hair") - 1:
		creator.turn_page("hair", 1)
	assert_eq(creator.pages["hair"], chosen_page, "round all the pages, back where it began")


func test_a_part_brings_the_camera_near_and_the_magnifier_goes_whole() -> void:
	if not _ready_pack():
		return
	_open_creator()
	await wait_frames(2)
	creator.show_part("body")
	assert_false(creator.has_zone(), "the body is seen whole")
	assert_false(creator.zoom_button.visible)
	var whole: Array = creator.view()
	creator.show_part("face")
	assert_true(creator.zoom_button.visible)
	var near: Array = creator.view()
	assert_lt(near[0].z, whole[0].z * 0.6, "much nearer")
	assert_gt(near[1].y, whole[1].y, "on the face, above the middle")
	for p: String in ["clothes", "shoes", "accessory"]:
		creator.show_part(p)
		assert_false(creator.has_zone(), "%s is seen whole" % p)
		assert_false(creator.zoom_button.visible)
		assert_eq(creator.view(), whole)
	creator.show_part("hair")
	assert_lt(creator.view()[0].z, whole[0].z * 0.6, "the hair near too")
	creator.zoom_button.pressed.emit()
	assert_false(creator.zoomed)
	assert_eq(creator.view(), whole, "the whole figure again")
	creator.zoom_button.pressed.emit()
	assert_true(creator.zoomed, "and near again")


func test_another_part_goes_near_again() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("face")
	creator.toggle_zoom()
	creator.show_part("hair")
	assert_true(creator.zoomed, "each part opens near")


func test_the_figure_turns_all_the_way_and_faces_again() -> void:
	if not _ready_pack():
		return
	_open_creator()
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(PI / LookCreatorScreen.TURN_PER_PIXEL, 0)
	creator._on_stage_input(drag)
	await wait_frames(2)
	assert_almost_eq(creator._pivot.rotation.y, PI, 0.01, "its back, and it stays there")
	await wait_seconds(0.5)
	assert_almost_eq(creator._pivot.rotation.y, PI, 0.01, "no sway brings it back")
	var touch := InputEventScreenTouch.new()
	touch.double_tap = true
	touch.pressed = true
	creator._on_stage_input(touch)
	await wait_seconds(LookCreatorScreen.FACE_SECONDS + 0.2)
	assert_almost_eq(fposmod(creator._turn, TAU), 0.0, 0.01, "facing the player")


func test_random_and_next_are_where_they_belong() -> void:
	if not _ready_pack():
		return
	_open_creator()
	await wait_frames(3)
	var stage := creator.stage_box.get_global_rect()
	var random := creator.random_button.get_global_rect()
	var next := creator.next_button.get_global_rect()
	assert_gte(random.position.y, stage.end.y - 1.0, "Al azar under the figure")
	assert_lt(random.get_center().x, stage.end.x, "on the figure's side")
	assert_gt(next.get_center().x, creator.size.x * 0.7, "Siguiente at the right")
	assert_gt(next.position.y, random.position.y, "at the bottom")
	assert_lt(stage.end.x, creator.size.x * 0.55, "the figure on the left")
	assert_gt(stage.size.y, creator.size.y * 0.6, "and tall")


func test_each_choice_is_a_tile_with_its_picture_and_name() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.thumbs.renderer = func(_look: Dictionary, _frame: String) -> Image:
		return Image.create(8, 10, false, Image.FORMAT_RGBA8)
	creator.thumbs.cache_dir = "user://test_look_creator/thumbs"
	if creator.maker.body() != "mujer":
		creator.choose("body", "mujer")
	creator.choose("shoes", creator.maker.offered("shoes")[-1])
	creator.show_part("shoes")
	var tiles: Array = creator.choice_buttons["shoes"]
	var on_page: int = creator.maker.offered("shoes").size() - creator.pages["shoes"] * LookCreatorScreen.PAGE
	assert_eq(tiles.size(), mini(on_page, LookCreatorScreen.PAGE), "the last page holds what is left")
	var tile: Button = tiles[0]
	var name: Label = tile.find_children("*", "Label", true, false)[0]
	assert_eq(name.text, creator.maker.piece_name(tile.get_meta("value")))
	var picture: TextureRect = tile.find_children("*", "TextureRect", true, false)[0]
	for i in 30:
		await get_tree().process_frame
		if picture.texture != null:
			break
	assert_not_null(picture.texture, "its picture comes once made")
	assert_eq(picture.texture.get_size(), Vector2(8, 10))


func test_the_tiles_go_two_by_three() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.show_part("hair")
	var grid: GridContainer = creator.choice_buttons["hair"][0].get_parent()
	assert_eq(grid.columns, 2)
	assert_eq(LookCreatorScreen.PAGE, 6)


func test_no_ornament_is_a_tile_too() -> void:
	if not _ready_pack():
		return
	_open_creator()
	creator.choose("accessory", "")
	creator.show_part("accessory")
	var first: Button = creator.choice_buttons["accessory"][0]
	assert_eq(first.get_meta("value"), "")
	assert_true(first.get_meta("chosen"))
	assert_eq(first.tooltip_text, "Ninguno")


## Puts on the robe of most colours, the clothes shown.
func _many_coloured_robe() -> void:
	var lib := CharacterMaker.pack_dir()
	var body := creator.maker.body()
	var best := ""
	for p: String in creator.maker.offered("clothes"):
		if CharacterDraw.dyed(lib, body, p) and (best == "" or CharacterDraw.zones_of(lib, body, p).size() > CharacterDraw.zones_of(lib, body, best).size()):
			best = p
	creator.choose("clothes", best)
	creator.show_part("clothes")


func test_a_piece_of_several_colours_has_a_tab_for_each() -> void:
	if not _ready_pack():
		return
	_open_creator()
	_many_coloured_robe()
	var count := creator.maker.zone_count("clothes")
	assert_eq(creator.zone_buttons.size(), count)
	assert_eq(creator.zone_buttons[0].text, "Principal")
	creator.zone_buttons[1].pressed.emit()
	assert_eq(creator.zone, 1)
	assert_string_starts_with(creator.colour_label.text, "Secundario: ")
	creator.swatches["jade"].pressed.emit()
	assert_eq(creator.maker.zone_name("clothes", 1), "jade", "the swatch paints the zone shown")
	assert_eq(creator.zone, 1, "and the tab stays")
	creator.show_part("hair")
	assert_eq(creator.zone, 0, "another part starts at its main colour")
	assert_eq(creator.zone_buttons.size(), 0, "hair has one colour: no tabs")


func test_the_plus_opens_a_picker_that_paints_any_colour() -> void:
	if not _ready_pack():
		return
	_open_creator()
	_many_coloured_robe()
	assert_not_null(creator.own_button)
	assert_null(creator.picker)
	creator.own_button.pressed.emit()
	assert_true(creator.picking)
	assert_not_null(creator.picker)
	assert_false(creator.choice_buttons.has("clothes"), "the picker takes the place of the choices")
	var picker := creator.picker
	picker.color_changed.emit(Color8(10, 200, 30))
	assert_eq(creator.maker.zone_rgb("clothes", 0), [10, 200, 30])
	assert_eq(creator.colour_label.text, "Principal: propio")
	assert_eq(creator.picker, picker, "the picker is not rebuilt under the finger")
	for n: String in creator.swatches:
		var box: StyleBoxFlat = creator.swatches[n].get_theme_stylebox("normal")
		assert_ne(box.border_color, Style.CREAM, "%s no longer ringed" % n)
	creator.own_button.pressed.emit()
	assert_null(creator.picker, "closed again")
	assert_true(creator.choice_buttons.has("clothes"), "the choices are back")
	creator.show_part("body")
	assert_null(creator.own_button, "the skin takes no colour but its own")
