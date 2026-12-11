extends GutTest
## Provisional map: the 3D figure and the 2D portrait of each person are drawn
## from the same look, and the map shows the player and every relative.

const FOLDER := "user://test_family_map/"

var app: App
var map: FamilyMap


func before_each() -> void:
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
	map = app.open_map()


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)


# --- the figure ---------------------------------------------------------------

func test_a_figure_wears_exactly_the_3d_pair_of_each_piece_of_its_look() -> void:
	for seed_value in [1, 2, 3, 40, 41]:
		var look := CharacterLook.draw("young_man", seed_value)
		var figure := CharacterFigure.new(look)
		var worn := {}
		for piece in figure.worn():
			worn[piece] = true
		var wanted := {}
		for piece in look.pieces_3d():
			wanted[piece] = true
		assert_eq(worn.keys().size(), wanted.keys().size(), "seed %d" % seed_value)
		for piece: String in wanted:
			assert_true(worn.has(piece), "seed %d wears %s" % [seed_value, piece])
		figure.free()


func test_every_worn_mesh_is_moved_by_the_body_skeleton() -> void:
	var figure := CharacterFigure.new(CharacterLook.draw("young_man", 5))
	add_child(figure)
	var count := 0
	for child in figure.skeleton.get_children():
		if child is MeshInstance3D and child.has_meta("piece"):
			count += 1
			assert_eq((child as MeshInstance3D).get_node(child.skeleton), figure.skeleton, child.name)
	assert_gt(count, 2)
	figure.free()


func test_a_figure_has_the_animations_the_map_uses() -> void:
	var figure := CharacterFigure.new(CharacterLook.draw("young_man", 9))
	for anim in ["Walk", "Idle", "Idle_Talking", "Sword_Regular_Combo", "Farm_Watering", "Idle_FoldArms"]:
		assert_true(figure.animation_player.has_animation(anim), anim)
	figure.free()


func test_each_cloth_zone_is_painted_with_the_middle_tone_of_the_look() -> void:
	var look := CharacterLook.draw("young_man", 12)
	var figure := CharacterFigure.new(look)
	var seen := 0
	for child in figure.skeleton.get_children():
		var mi := child as MeshInstance3D
		if mi == null or not mi.has_meta("piece"):
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			var zone := src.resource_name.get_slice(".", 0)
			if look.colors.has(zone):
				var painted := CharacterFigure.painted(mi, s) as StandardMaterial3D
				assert_eq(painted.albedo_color, look.colors[zone][1], "%s %s" % [mi.name, zone])
				assert_eq(painted.diffuse_mode, BaseMaterial3D.DIFFUSE_TOON)
				seen += 1
	assert_gt(seen, 2)
	figure.free()


# --- the portrait ---------------------------------------------------------------

func test_the_portrait_stacks_the_mannequin_and_each_2d_layer_of_the_look() -> void:
	var look := CharacterLook.draw("young_man", 3)
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	var wanted := PackedStringArray(["base"])
	wanted.append_array(PackedStringArray(look.layers_2d()))
	assert_eq(portrait.layer_names(), wanted)
	portrait.free()


func test_grey_layers_are_painted_with_their_zone_and_colour_layers_are_kept() -> void:
	var look := CharacterLook.draw("young_man", 4)
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	for rect in portrait._layers.get_children():
		var name := String(rect.name)
		if name == "base" or name.begins_with("face_"):
			assert_null(rect.material, name)
		else:
			var mat := rect.material as ShaderMaterial
			assert_not_null(mat, name)
			assert_eq(mat.get_shader_parameter("mid"), look.colors[look.zone_of_layer(name)][1], name)
	portrait.free()


# --- the map ----------------------------------------------------------------------

func test_the_map_shows_the_player_and_every_relative() -> void:
	assert_eq(map.people.size(), app.game.state.family.size() + 1)
	assert_eq(map.people[0]["id"], FamilyMap.PLAYER_ID)
	assert_eq(map.people[0]["name"], "Zhao Mei")


func test_the_same_person_always_looks_the_same() -> void:
	var first := []
	for who in map.people:
		first.append((who["look"] as CharacterLook).key())
	map.queue_free()
	var again := app.open_map()
	for i in again.people.size():
		assert_eq((again.people[i]["look"] as CharacterLook).key(), first[i])


func test_touching_a_person_opens_their_portrait_with_their_look() -> void:
	await wait_process_frames(2)
	var who: Dictionary = map.people[3]
	var figure: Node3D = who["figure"]
	var point := map.camera.unproject_position(figure.global_position + Vector3(0, 0.9, 0)) / map._scale()
	assert_eq(map.person_at(point), who)
	map.open_card(who)
	var portrait := map.card.find_children("*", "CharacterPortrait", true, false)[0] as CharacterPortrait
	assert_eq(portrait.look, who["look"])


func test_touching_empty_ground_opens_nothing() -> void:
	await wait_process_frames(2)
	assert_true(map.person_at(Vector2(-500, -500)).is_empty())


func test_closing_the_card_goes_back_to_the_map_and_closing_the_map_removes_it() -> void:
	map.open_card(map.people[0])
	map.close_card()
	assert_null(map.card)
	map.closed.emit()
	await wait_process_frames(1)
	assert_false(is_instance_valid(map))


func test_no_two_people_stand_on_the_same_spot() -> void:
	var taken := {}
	for who in map.people:
		if who["activity"] == "walk":
			continue
		var at: Vector3 = (who["figure"] as Node3D).position
		assert_false(taken.has(at), "%s at %s" % [who["name"], at])
		taken[at] = true
