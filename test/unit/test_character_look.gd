extends GutTest
## The look of a person: drawn by the dress rules, the same from the same seed,
## and every piece has its 2D layer and its 3D pair on disk.

const BODY := "young_man"


func _pieces() -> Dictionary:
	return CharacterLook.catalog()["bodies"][BODY]


func test_the_same_seed_gives_the_same_look() -> void:
	var a := CharacterLook.draw(BODY, 77)
	var b := CharacterLook.draw(BODY, 77)
	assert_eq(a.key(), b.key())
	assert_eq(a.skin, b.skin)


func test_different_seeds_give_many_different_looks() -> void:
	var keys := {}
	for i in 300:
		keys[CharacterLook.draw(BODY, i).key()] = true
	assert_gt(keys.size(), 290, "almost every seed gives its own look")


func test_a_look_wears_a_robe_or_a_top_and_a_bottom_never_both() -> void:
	for i in 500:
		var look := CharacterLook.draw(BODY, i)
		if look.robe != "":
			assert_eq(look.top, "", "seed %d" % i)
			assert_eq(look.bottom, "", "seed %d" % i)
		else:
			assert_ne(look.top, "", "seed %d" % i)
			assert_ne(look.bottom, "", "seed %d" % i)


func test_the_dress_rules_hold_over_many_draws() -> void:
	var cat := CharacterLook.catalog()
	var pieces := _pieces()
	for i in 2000:
		var look := CharacterLook.draw(BODY, i)
		var near: Array = cat["near"][look.dress_class]
		if look.robe != "":
			assert_eq(pieces["robe"][look.robe]["class"], look.dress_class, "seed %d robe" % i)
		else:
			var top_class: String = pieces["top"][look.top]["class"]
			var bottom_class: String = pieces["bottom"][look.bottom]["class"]
			assert_true(top_class in near, "seed %d top" % i)
			assert_true(bottom_class in near, "seed %d bottom" % i)
			assert_true(bottom_class in cat["near"][top_class], "seed %d bottom with top" % i)
		assert_true(look.dress_class in pieces["shoes"][look.shoes]["classes"], "seed %d shoes" % i)


func test_rags_never_go_with_fine_clothes() -> void:
	var pieces := _pieces()
	for i in 2000:
		var look := CharacterLook.draw(BODY, i)
		if look.robe != "":
			continue
		var classes := [pieces["top"][look.top]["class"], pieces["bottom"][look.bottom]["class"]]
		assert_false("rags" in classes and "fine" in classes, "seed %d: %s" % [i, classes])


func test_every_2d_piece_has_its_layer_on_disk() -> void:
	var pieces := _pieces()
	var dir := "res://assets/characters/%s/2d/" % BODY
	assert_true(FileAccess.file_exists(dir + "base.png"))
	for id: String in pieces["hair"]:
		assert_true(FileAccess.file_exists(dir + "hair_%s.png" % id), id)
	for id: String in pieces["face"]:
		assert_true(FileAccess.file_exists(dir + "face_%s.png" % id), id)
	for group in ["top", "bottom", "robe", "shoes"]:
		for id: String in pieces[group]:
			assert_true(FileAccess.file_exists(dir + "%s_%s.png" % [group, id]), "%s %s" % [group, id])


func test_every_2d_piece_has_its_3d_pair_on_disk() -> void:
	var pieces := _pieces()
	var dir := "res://assets/characters/%s/3d/" % BODY
	assert_true(FileAccess.file_exists(dir + "body.glb"))
	for id: String in pieces["hair"]:
		assert_true(FileAccess.file_exists(dir + pieces["hair"][id] + ".glb"), id)
	for group in ["top", "bottom", "robe", "shoes"]:
		for id: String in pieces[group]:
			assert_true(FileAccess.file_exists(dir + pieces[group][id]["3d"] + ".glb"), "%s %s" % [group, id])


func test_the_2d_layers_and_the_3d_pieces_describe_the_same_clothes() -> void:
	var pieces := _pieces()
	for i in 300:
		var look := CharacterLook.draw(BODY, i)
		var layers := look.layers_2d()
		var three := look.pieces_3d()
		assert_true(pieces["hair"][look.hair] in three, "seed %d hair" % i)
		assert_true(pieces["shoes"][look.shoes]["3d"] in three, "seed %d shoes" % i)
		if look.robe != "":
			assert_true("robe_" + look.robe in layers)
			assert_true(pieces["robe"][look.robe]["3d"] in three)
			assert_eq(three.size(), 3)
		else:
			assert_true(pieces["top"][look.top]["3d"] in three)
			assert_true(pieces["bottom"][look.bottom]["3d"] in three)
			assert_eq(three.size(), 4)


func test_each_zone_has_three_tones_from_dark_to_light() -> void:
	for i in 100:
		var look := CharacterLook.draw(BODY, i)
		for zone in ["hair"] + CharacterLook.ZONES:
			var tones: Array = look.colors[zone]
			assert_eq(tones.size(), 3, zone)
			assert_lt((tones[0] as Color).get_luminance(), (tones[2] as Color).get_luminance(), "seed %d %s" % [i, zone])


func test_the_ramp_keeps_the_middle_and_darkens_and_lightens_around_it() -> void:
	var mid := Color(0.4, 0.3, 0.6)
	var tones := CharacterLook.ramp_from_mid(mid)
	assert_eq(tones[1], mid)
	assert_lt(tones[0].get_luminance(), mid.get_luminance())
	assert_gt(tones[2].get_luminance(), mid.get_luminance())
