extends GutTest
## What ships in the game to draw its people (tools/art/sync_people_art.sh):
## the pack in assets/people, its curation and palette, and the animation
## libraries in assets/animations. An exported game has no art_bases/ nor
## tools/prototypes/, so these copies must be enough by themselves.

const POSE := preload("res://src/characters/character_pose.gd")


func test_the_shipped_pack_has_every_body() -> void:
	for body: String in CharacterDraw.BODIES:
		assert_true(DirAccess.dir_exists_absolute(CharacterMaker.PACK_SHIPPED.path_join(body)), body)
	assert_true(FileAccess.file_exists(CharacterDraw.CURATION_SHIPPED))
	assert_true(FileAccess.file_exists(CharacterDraw.PALETTE_SHIPPED))


func test_the_pack_is_read_as_a_project_path_so_a_phone_finds_it_too() -> void:
	assert_true(CharacterMaker.pack_dir().begins_with("res://"), CharacterMaker.pack_dir())
	assert_true(POSE.library_file("ual1").begins_with("res://"), POSE.library_file("ual1"))


func test_the_shipped_files_are_kept_as_they_are() -> void:
	# A .glb imported as a scene would leave no .glb in the exported game.
	for path: String in [CharacterMaker.PACK_SHIPPED.path_join("bodies/hombre.glb"), POSE.UAL_SHIPPED["ual1"], POSE.UAL_SHIPPED["ual2"]]:
		var settings := ConfigFile.new()
		assert_eq(settings.load(path + ".import"), OK, path)
		assert_eq(settings.get_value("remap", "importer", ""), "keep", path)


func test_everyone_can_be_drawn_and_dressed_from_the_shipped_copies_alone() -> void:
	var cur := CharacterDraw.load_curation(CharacterDraw.CURATION_SHIPPED)
	var pal := CharacterDraw.load_palette(CharacterDraw.PALETTE_SHIPPED)
	assert_false(cur.is_empty())
	assert_false(pal.is_empty())
	var dresser := CharacterDresser.new(CharacterMaker.PACK_SHIPPED)
	dresser.cache_dir = "user://test_shipped_art_cache/"
	for body: String in CharacterDraw.BODIES:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var person := CharacterDraw.draw(CharacterMaker.PACK_SHIPPED, cur, pal, rng, -1, body)
		assert_false(person.has("error"), "%s: %s" % [body, person.get("error", "")])
		var figure := dresser.dress(person)
		assert_not_null(figure, body)
		if figure != null:
			figure.free()


func test_the_shipped_animation_libraries_read() -> void:
	for lib: String in POSE.UAL_SHIPPED:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		assert_eq(doc.append_from_file(POSE.UAL_SHIPPED[lib], state), OK, lib)
		var names: Array[String] = []
		for animation in state.get_animations():
			names.append(animation.original_name)
		# Slimmed to what the game plays (tools/art/slim_people.py): every
		# motion of its library must still be there, and the rest pose.
		for motion: String in CharacterDresser.MOTIONS:
			if CharacterDresser.MOTIONS[motion][0] == lib:
				assert_has(names, CharacterDresser.MOTIONS[motion][1], "%s plays %s" % [lib, motion])
		assert_has(names, POSE.T_POSE, lib)


func after_all() -> void:
	if DirAccess.dir_exists_absolute("user://test_shipped_art_cache"):
		TestFolders.clear("user://test_shipped_art_cache/")
		DirAccess.remove_absolute("user://test_shipped_art_cache")
