extends GutTest
## The dresser: drawn people dressed on their body, painted in their colours,
## bound to the body's skeleton, able to walk and stand idle, and dressed cheaply
## once their pieces are read.
##
## The packed library and the Quaternius animations live under art_bases/, which
## is not in git: on a checkout without them every test is left pending (and
## says so).

const DRESSER := preload("res://src/characters/character_dresser.gd")
const POSE := preload("res://src/characters/character_pose.gd")
const D := preload("res://src/characters/character_draw.gd")
const LIB := "res://art_bases/generador/paquete_nuevo"
const GROWN := ["hombre", "mujer"]

var lib: String
var cur: Dictionary
var pal: Dictionary
## One dresser for the tests that do not count loads: each body's animations are
## baked once.
var dresser: CharacterDresser


func before_all() -> void:
	lib = ProjectSettings.globalize_path(LIB)
	cur = D.load_curation()
	pal = D.load_palette()
	if DirAccess.dir_exists_absolute(lib):
		dresser = DRESSER.new(lib)


func _no_art() -> bool:
	if not DirAccess.dir_exists_absolute(lib):
		pending("packed library %s missing (art_bases is not in git)" % lib)
		return true
	if not FileAccess.file_exists(POSE.library_file("ual1")):
		pending("animation library %s missing (art_bases is not in git)" % POSE.library_file("ual1"))
		return true
	return false


func _person(body: String, seed_: int, age := -1) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var p := D.draw(lib, cur, pal, r, age, body)
	assert_false(p.has("error"), str(p.get("error", "")))
	return p


## The dressed body, in the tree (freed after the test).
func _dressed(p: Dictionary, d: CharacterDresser = dresser) -> Node3D:
	var n := d.dress(p)
	assert_not_null(n, "dressed %s" % p.body)
	if n != null:
		add_child_autofree(n)
	return n


func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _piece_meshes(n: Node, piece: String) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: Node) -> bool: return m.get_meta("piece", "") == piece)


func _card(body: String, piece: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(lib.path_join(body).path_join(piece + ".json")))


func _own_mesh(n: Node, prefix: String) -> MeshInstance3D:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		if not m.has_meta("piece") and m.name.begins_with(prefix):
			return m
	return null


func test_every_body_dresses_a_drawn_person() -> void:
	if _no_art():
		return
	for body: String in D.BODIES:
		for seed_ in [1, 2]:
			var p := _person(body, seed_)
			var n := _dressed(p)
			if n == null:
				continue
			assert_eq(n.get_meta("missing"), [], "%s %s" % [body, p.pieces])
			assert_eq(n.get_meta("body"), body)
			for piece: String in p.pieces:
				assert_gt(_piece_meshes(n, piece).size(), 0, "%s wears %s" % [body, piece])
			assert_not_null(_own_mesh(n, "Body"), "%s keeps its skin" % body)


func test_worn_pieces_are_bound_to_the_bodys_skeleton() -> void:
	if _no_art():
		return
	for body: String in D.BODIES:
		var p := _person(body, 5)
		var n := _dressed(p)
		if n == null:
			continue
		var skel := _skel(n)
		var worn := n.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: Node) -> bool: return m.has_meta("piece"))
		assert_gt(worn.size(), 0)
		for mi: MeshInstance3D in worn:
			assert_eq(mi.get_node(mi.skeleton), skel, "%s %s on the body's skeleton" % [body, mi.name])
			assert_not_null(mi.skin)
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_name(b)
				assert_ne(skel.find_bone(bone), -1, "%s: bone %s of %s is in the body" % [body, bone, mi.name])


func test_dyed_surfaces_take_the_persons_colours() -> void:
	if _no_art():
		return
	var checked := 0
	for body: String in D.BODIES:
		var p := _person(body, 8)
		var n := _dressed(p)
		if n == null:
			continue
		for piece: String in p.pieces:
			var cols: Array = p.colours[piece]
			for mi: MeshInstance3D in _piece_meshes(n, piece):
				for si in mi.mesh.get_surface_count():
					var sm := mi.get_surface_override_material(si) as ShaderMaterial
					if sm == null or sm.shader != DRESSER.DYE:
						continue
					assert_false(cols.is_empty(), "%s dyed but drawn without colours" % piece)
					if cols.is_empty():
						continue
					var want := Color8(int(cols[0][0]), int(cols[0][1]), int(cols[0][2]))
					assert_eq(sm.get_shader_parameter("colour_1"), want, "%s %s colour_1" % [body, piece])
					assert_not_null(sm.get_shader_parameter("dye_map"))
					checked += 1
		# the hair (first piece) is always dyed
		var hair_dyed := false
		for mi: MeshInstance3D in _piece_meshes(n, p.pieces[0]):
			for si in mi.mesh.get_surface_count():
				var sm := mi.get_surface_override_material(si) as ShaderMaterial
				hair_dyed = hair_dyed or (sm != null and sm.shader == DRESSER.DYE)
		assert_true(hair_dyed, "%s's hair %s dyed" % [body, p.pieces[0]])
	assert_gt(checked, 4, "dyed surfaces checked")


func test_skin_eyes_and_expression_painted() -> void:
	if _no_art():
		return
	var p := _person("mujer", 3)
	var n := _dressed(p)
	if n == null:
		return
	var skin := Color8(int(p.skin[0]), int(p.skin[1]), int(p.skin[2]))
	var want := Color(skin.r / DRESSER.BASE_SKIN.r, skin.g / DRESSER.BASE_SKIN.g, skin.b / DRESSER.BASE_SKIN.b)
	var body_mi := _own_mesh(n, "Body")
	var face_mi := _own_mesh(n, "Face")
	var skins := 0
	for mi: MeshInstance3D in [body_mi, face_mi]:
		for si in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(si)
			if base != null and "_SKIN" in base.resource_name:
				var m := mi.get_surface_override_material(si) as BaseMaterial3D
				assert_not_null(m, "%s skin tinted" % mi.name)
				if m != null:
					assert_almost_eq(m.albedo_color.r, want.r, 0.001)
					assert_almost_eq(m.albedo_color.b, want.b, 0.001)
				skins += 1
	assert_eq(skins, 2, "the body's and the face's skin")
	var iris := 0
	for si in face_mi.mesh.get_surface_count():
		var base := face_mi.mesh.surface_get_material(si)
		if base != null and "EyeIris" in base.resource_name:
			var sm := face_mi.get_surface_override_material(si) as ShaderMaterial
			assert_not_null(sm)
			if sm != null:
				assert_eq(sm.shader, DRESSER.TINT)
				assert_eq(sm.get_shader_parameter("colour"), Color8(int(p.eyes[0]), int(p.eyes[1]), int(p.eyes[2])))
			iris += 1
	assert_eq(iris, 1)
	var e := face_mi.find_blend_shape_by_name(p.expression)
	assert_ne(e, -1, "the face has %s" % p.expression)
	assert_eq(face_mi.get_blend_shape_value(e), 1.0)


func test_age_paints_wrinkles_and_a_beard_on_the_face() -> void:
	if _no_art():
		return
	var p := _person("hombre", 4, 2)
	p["beard"] = "full"
	var n := _dressed(p)
	if n == null:
		return
	var face_mi := _own_mesh(n, "Face")
	var layers: Array[BaseMaterial3D] = []
	for si in face_mi.mesh.get_surface_count():
		var base := face_mi.mesh.surface_get_material(si)
		if base != null and "Face_00_SKIN" in base.resource_name:
			var m := face_mi.get_surface_override_material(si) as BaseMaterial3D
			while m != null and m.next_pass != null:
				m = m.next_pass as BaseMaterial3D
				layers.append(m)
	assert_eq(layers.size(), 2, "wrinkles and beard over the face's skin")
	if layers.size() == 2:
		var skin := Color8(int(p.skin[0]), int(p.skin[1]), int(p.skin[2]))
		var hair: Array = p.colours[p.pieces[0]][0]
		assert_eq(layers[1].albedo_color, DRESSER.beard_colour(Color8(int(hair[0]), int(hair[1]), int(hair[2])), skin))
		assert_eq(layers[0].transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)


func test_beard_colour_stands_off_the_skin() -> void:
	var dark := Color8(60, 40, 30)
	var black := Color8(10, 10, 10)
	# black hair on dark skin: lightened until it reads
	var c := DRESSER.beard_colour(black, dark)
	assert_gt(absf(c.get_luminance() - dark.get_luminance()), DRESSER.BEARD_CONTRAST - 0.01)
	# black hair on pale skin: the hair's own colour
	assert_eq(DRESSER.beard_colour(black, Color8(250, 224, 204)), black)
	# wrinkles darkened on dark skin only
	assert_eq(DRESSER.wrinkle_darker(Color8(250, 230, 220)), 0.0)
	assert_almost_eq(DRESSER.wrinkle_darker(dark), DRESSER.WRINKLE_DARKER, 0.001)


func test_own_shoes_hidden_only_when_shoes_worn() -> void:
	if _no_art():
		return
	for body: String in D.BODIES:
		var p := _person(body, 6)
		var shoes := (p.pieces as Array).filter(
			func(x: String) -> bool: return _card(body, x).get("kind", "") == "shoes")
		assert_eq(shoes.size(), 1, "%s drawn with shoes" % body)
		var n := _dressed(p)
		var bare := p.duplicate(true)
		for s: String in shoes:
			(bare.pieces as Array).erase(s)
		var nb := _dressed(bare)
		if n == null or nb == null:
			continue
		var found := 0
		for pair: Array in [[n, true], [nb, false]]:
			var mi := _own_mesh(pair[0], "Body")
			for si in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(si)
				if base == null or not "Shoes" in base.resource_name:
					continue
				found += 1
				var o := mi.get_surface_override_material(si) as BaseMaterial3D
				if pair[1]:
					assert_not_null(o, "%s's own shoes hidden" % body)
					if o != null:
						assert_eq(o.albedo_color.a, 0.0)
						assert_eq(o.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
				else:
					assert_null(o, "%s barefoot keeps its own shoes" % body)
		assert_eq(found, 2, "%s has its own shoes surface" % body)


func test_skin_under_clothes_is_hidden() -> void:
	if _no_art():
		return
	var p := _person("mujer", 9)
	var hides := (p.pieces as Array).filter(
		func(x: String) -> bool: return not (_card("mujer", x).get("hide_tris", []) as Array).is_empty())
	assert_gt(hides.size(), 0, "something drawn hides skin: %s" % [p.pieces])
	var n := _dressed(p)
	var only_hair := p.duplicate(true)
	only_hair.pieces = [p.pieces[0]]
	var nh := _dressed(only_hair)
	if n == null or nh == null:
		return
	var tris := func(node: Node) -> int:
		var mi := _own_mesh(node, "Body")
		for si in mi.mesh.get_surface_count():
			if "Body_00_SKIN" in mi.mesh.surface_get_material(si).resource_name:
				return mi.mesh.surface_get_array_index_len(si) / 3
		return -1
	var hidden := {}
	for x: String in hides:
		for t in _card("mujer", x).hide_tris:
			hidden[int(t)] = true
	assert_eq(tris.call(nh) - tris.call(n), hidden.size(), "the listed triangles go, and no others")
	# the clothes painted on the skin are layers over it
	var mi := _own_mesh(n, "Body")
	for si in mi.mesh.get_surface_count():
		if "Body_00_SKIN" in mi.mesh.surface_get_material(si).resource_name:
			var m := mi.get_surface_override_material(si) as BaseMaterial3D
			assert_not_null(m.next_pass, "skin paint layered")


func test_missing_piece_is_reported_and_the_rest_dressed() -> void:
	if _no_art():
		return
	var p := _person("hombre", 7)
	var worn: Array = p.pieces.duplicate()
	p.pieces.append("no_such_piece")
	var n := _dressed(p)
	if n == null:
		return
	assert_eq(n.get_meta("missing"), ["no_such_piece"])
	assert_push_warning("no_such_piece")
	for piece: String in worn:
		assert_gt(_piece_meshes(n, piece).size(), 0, "still wears %s" % piece)


func test_walk_and_idle_loop() -> void:
	if _no_art():
		return
	var n := _dressed(_person("mujer", 1))
	if n == null:
		return
	var ap := n.get_node(DRESSER.PLAYER) as AnimationPlayer
	for m: String in ["walk", "idle"]:
		assert_true(ap.has_animation(m), "has %s" % m)
		if not ap.has_animation(m):
			continue
		var a := ap.get_animation(m)
		assert_eq(a.loop_mode, Animation.LOOP_LINEAR, "%s loops" % m)
		assert_gt(a.length, 0.5, "%s lasts" % m)
		assert_gt(a.get_track_count(), 20, "%s moves the bones" % m)
		# it ends where it starts: no jump when it loops
		for tr in a.get_track_count():
			if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				var q0 := a.rotation_track_interpolate(tr, 0.0)
				var q1 := a.rotation_track_interpolate(tr, a.length)
				assert_lt(q0.angle_to(q1), 0.05, "%s %s loops smoothly" % [m, a.track_get_path(tr)])
	DRESSER.play(n, "walk")
	assert_eq(ap.current_animation, "walk")
	DRESSER.play(n, "idle")
	assert_eq(ap.current_animation, "idle")


func test_walking_moves_the_legs() -> void:
	if _no_art():
		return
	var n := _dressed(_person("hombre", 2))
	if n == null:
		return
	var skel := _skel(n)
	var ap := n.get_node(DRESSER.PLAYER) as AnimationPlayer
	DRESSER.play(n, "walk")
	var len := ap.get_animation("walk").length
	var legs := ["J_Bip_L_UpperLeg", "J_Bip_R_UpperLeg", "J_Bip_L_LowerLeg"]
	var poses := []
	for t: float in [0.0, len * 0.25, len * 0.5, len * 0.75]:
		ap.seek(t, true)
		var at := {}
		for b: String in legs:
			at[b] = skel.get_bone_pose_rotation(skel.find_bone(b))
		poses.append(at)
	for b: String in legs:
		var most := 0.0
		for i in poses.size():
			for j in poses.size():
				most = maxf(most, (poses[i][b] as Quaternion).angle_to(poses[j][b]))
		assert_gt(rad_to_deg(most), 10.0, "%s swings while walking" % b)
	# the thighs swing in turn: at half a loop the left is where the right was
	var l0: Quaternion = poses[0]["J_Bip_L_UpperLeg"]
	var l2: Quaternion = poses[2]["J_Bip_L_UpperLeg"]
	assert_gt(rad_to_deg(l0.angle_to(l2)), 10.0, "the left thigh forward then back")


func test_walk_speed_is_plausible() -> void:
	if _no_art():
		return
	for body: String in D.BODIES:
		var v := dresser.body_walk_speed(body)
		if body in GROWN:
			assert_between(v, 0.6, 1.8, "%s walks at %.2f m/s" % [body, v])
		else:
			assert_between(v, 0.3, 1.5, "%s walks at %.2f m/s" % [body, v])
	var n := _dressed(_person("mujer", 1))
	if n != null:
		assert_eq(DRESSER.walk_speed(n), dresser.body_walk_speed("mujer"))
	# a child's legs are shorter: it covers less ground with the same steps
	assert_lt(dresser.body_walk_speed("nino"), dresser.body_walk_speed("hombre"))


func test_shared_things_are_read_once() -> void:
	if _no_art():
		return
	var d := DRESSER.new(lib)
	var a := _person("mujer", 11)
	var b := _person("mujer", 12)
	var na := _dressed(a, d)
	var after_a := d.texture_loads
	var scenes_a := d.scene_loads
	assert_eq(after_a, d.texture_count(), "each texture file read once")
	assert_eq(scenes_a, 1 + a.pieces.size(), "the body and each piece read once")
	var na2 := _dressed(a, d)
	assert_eq(d.texture_loads, after_a, "dressing the same person again reads no texture")
	assert_eq(d.scene_loads, scenes_a, "nor any model")
	var nb := _dressed(b, d)
	assert_eq(d.texture_loads, d.texture_count(), "two people: still each texture read once")
	if na == null or na2 == null or nb == null:
		return
	# the very same texture object on both dressings of a piece
	var hair: String = a.pieces[0]
	var t1: Texture2D = null
	var t2: Texture2D = null
	for pair: Array in [[na, 1], [na2, 2]]:
		for mi: MeshInstance3D in _piece_meshes(pair[0], hair):
			var sm := mi.get_surface_override_material(0) as ShaderMaterial
			if sm != null:
				if pair[1] == 1:
					t1 = sm.get_shader_parameter("dye_map")
				else:
					t2 = sm.get_shader_parameter("dye_map")
	assert_not_null(t1)
	assert_true(is_same(t1, t2), "one texture shared")
	# the animations are baked once per body and shared
	var la := (na.get_node(DRESSER.PLAYER) as AnimationPlayer).get_animation("walk")
	var lb := (nb.get_node(DRESSER.PLAYER) as AnimationPlayer).get_animation("walk")
	assert_true(is_same(la, lb), "one walk for every woman")


func test_unknown_body_gives_nothing() -> void:
	if _no_art():
		return
	var p := _person("mujer", 1)
	p.body = "dragon"
	assert_null(dresser.dress(p))
	assert_push_error("dragon")


func test_the_pictures_a_look_needs_are_known_ahead() -> void:
	if _no_art():
		return
	var d := DRESSER.new(lib)
	var looks := [_person("hombre", 3, 2), _person("mujer", 4), _person("nina", 5)]
	var rels := d.textures_for(looks)
	assert_gt(rels.size(), 0)
	for rel in rels:
		assert_true(FileAccess.file_exists(lib.path_join(rel)), rel)
	assert_true(rels.has("faces/wrinkles_2.png"), "the old man's wrinkles")
	for look: Dictionary in looks:
		_dressed(look, d)
	# every picture dressing them read is one known ahead
	assert_eq(d.texture_count(), rels.size(), "known ahead: exactly what dressing reads")


func test_pictures_decoded_ahead_dress_the_same() -> void:
	if _no_art():
		return
	var looks := [_person("mujer", 21), _person("nino", 22)]
	var ahead := DRESSER.new(lib)
	ahead.prefetch(looks)
	var frames := 0
	while ahead.prefetching() and frames < 600:
		await get_tree().process_frame
		frames += 1
	assert_false(ahead.prefetching(), "decoded within 600 frames")
	var plain := DRESSER.new(lib)
	for look: Dictionary in looks:
		var a := _dressed(look, ahead)
		var b := _dressed(look, plain)
		var ta := (a.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return m.has_meta("piece"))[0] as MeshInstance3D).get_surface_override_material(0)
		var tb := (b.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return m.has_meta("piece"))[0] as MeshInstance3D).get_surface_override_material(0)
		if ta is ShaderMaterial and tb is ShaderMaterial:
			var ia := ((ta as ShaderMaterial).get_shader_parameter("dye_map") as Texture2D).get_image()
			var ib := ((tb as ShaderMaterial).get_shader_parameter("dye_map") as Texture2D).get_image()
			assert_eq(ia.get_size(), ib.get_size())
			assert_eq(ia.get_data(), ib.get_data(), "the same picture, mipmaps and all")
	assert_eq(ahead.texture_count(), plain.texture_count())


func test_dressing_while_still_decoding_waits_for_it() -> void:
	if _no_art():
		return
	var look := _person("hombre", 31)
	var d := DRESSER.new(lib)
	d.prefetch([look])
	assert_not_null(_dressed(look, d), "dressed at once, the decoding waited for")
	assert_false(d.prefetching())


func test_a_baked_body_is_kept_and_read_back_the_same() -> void:
	if _no_art():
		return
	var dir := "user://test_body_cache/"
	if DirAccess.dir_exists_absolute(dir):
		TestFolders.clear(dir)
	var first := DRESSER.new(lib)
	first.cache_dir = dir
	var look := _person("nina", 41)
	var a := _dressed(look, first)
	assert_eq(first.cache_hits, 0, "baked the first time")
	assert_eq(DirAccess.get_files_at(dir).size(), 2, "its scene and its animations kept")
	var second := DRESSER.new(lib)
	second.cache_dir = dir
	var b := _dressed(look, second)
	assert_eq(second.cache_hits, 1, "read back the second time")
	assert_almost_eq(DRESSER.walk_speed(b), DRESSER.walk_speed(a), 0.0001, "the same pace")
	var wa := (a.get_node(DRESSER.PLAYER) as AnimationPlayer).get_animation("walk")
	var wb := (b.get_node(DRESSER.PLAYER) as AnimationPlayer).get_animation("walk")
	assert_eq(wb.get_track_count(), wa.get_track_count())
	assert_almost_eq(wb.length, wa.length, 0.0001)
	for t in wa.get_track_count():
		assert_eq(wb.track_get_path(t), wa.track_get_path(t))
		assert_eq(wb.track_get_key_count(t), wa.track_get_key_count(t))
	assert_eq(_skel(b).get_bone_count(), _skel(a).get_bone_count())
	assert_eq(b.find_children("*", "MeshInstance3D", true, false).size(), a.find_children("*", "MeshInstance3D", true, false).size())
	TestFolders.clear(dir)
	DirAccess.remove_absolute(dir)


func test_a_kept_body_of_another_key_is_not_read() -> void:
	if _no_art():
		return
	var dir := "user://test_body_cache2/"
	if DirAccess.dir_exists_absolute(dir):
		TestFolders.clear(dir)
	var first := DRESSER.new(lib)
	first.cache_dir = dir
	_dressed(_person("nino", 42), first)
	# rename what was kept as if baked from another file or older code
	for f in DirAccess.get_files_at(dir):
		DirAccess.rename_absolute(dir.path_join(f), dir.path_join(f.replace("nino_", "nino_old")))
	var second := DRESSER.new(lib)
	second.cache_dir = dir
	_dressed(_person("nino", 42), second)
	assert_eq(second.cache_hits, 0, "baked again")
	var kept := Array(DirAccess.get_files_at(dir))
	assert_eq(kept.size(), 2, "the old ones replaced")
	assert_false(kept.any(func(f: String) -> bool: return f.contains("old")))
	TestFolders.clear(dir)
	DirAccess.remove_absolute(dir)


func test_every_body_has_every_motion() -> void:
	if _no_art():
		return
	for body: String in ["hombre", "mujer", "nino", "nina"]:
		var n := _dressed(_person(body, 51))
		if n == null:
			continue
		var ap := n.get_node(DRESSER.PLAYER) as AnimationPlayer
		for m: String in DRESSER.MOTIONS:
			assert_true(ap.has_animation(m), "%s can %s" % [body, m])
			assert_eq(ap.get_animation(m).loop_mode, Animation.LOOP_LINEAR, "%s %s loops" % [body, m])


func test_meditating_sits_cross_legged_on_the_ground() -> void:
	if _no_art():
		return
	for body: String in ["hombre", "nina"]:
		var n := _dressed(_person(body, 52))
		if n == null:
			continue
		var skel := _skel(n)
		var standing_hips := skel.get_bone_global_pose(skel.find_bone("J_Bip_C_Hips")).origin.y
		var ap := n.get_node(DRESSER.PLAYER) as AnimationPlayer
		ap.play("meditate")
		ap.seek(0.5, true)
		var g := func(bone: String) -> Vector3: return skel.get_bone_global_pose(skel.find_bone(bone)).origin
		var hips: Vector3 = g.call("J_Bip_C_Hips")
		assert_lt(hips.y, standing_hips * 0.35, "%s sits low: %s of %s" % [body, hips.y, standing_hips])
		var lk: Vector3 = g.call("J_Bip_L_LowerLeg")
		var rk: Vector3 = g.call("J_Bip_R_LowerLeg")
		var la: Vector3 = g.call("J_Bip_L_Foot")
		var ra: Vector3 = g.call("J_Bip_R_Foot")
		var spread := absf(lk.x - rk.x)
		assert_gt(spread, standing_hips * 0.45, "%s knees out to the sides" % body)
		assert_lt(absf(la.x - ra.x), spread * 0.6, "%s ankles tucked in between them" % body)
		for p: Vector3 in [lk, rk, la, ra]:
			assert_gt(p.y, -0.03, "%s legs above the ground" % body)
			assert_lt(p.y, hips.y + 0.12, "%s legs no higher than the hips" % body)


## The lowest point of a skinned mesh as the skeleton poses it now.
func _skinned_low(mi: MeshInstance3D) -> float:
	var skel := mi.get_node(mi.skeleton) as Skeleton3D
	var mats := []
	for b in mi.skin.get_bind_count():
		var bi := mi.skin.get_bind_bone(b)
		if bi < 0:
			bi = skel.find_bone(mi.skin.get_bind_name(b))
		mats.append(skel.global_transform * skel.get_bone_global_pose(bi) * mi.skin.get_bind_pose(b))
	var low := INF
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		if bs.is_empty():
			continue
		var k := bs.size() / vs.size()
		for i in vs.size():
			var p := Vector3.ZERO
			for j in k:
				var w := ws[i * k + j]
				if w > 0.0:
					p += (mats[bs[i * k + j]] as Transform3D) * vs[i] * w
			low = minf(low, p.y)
	return low


func test_meditating_sits_on_the_ground_not_in_it() -> void:
	if _no_art():
		return
	for body: String in ["hombre", "mujer", "nino", "nina"]:
		for seed_ in [3, 11]:
			var n := _dressed(_person(body, seed_))
			if n == null:
				continue
			var ap := n.get_node(DRESSER.PLAYER) as AnimationPlayer
			ap.play("meditate")
			ap.seek(0.5, true)
			var own := _own_mesh(n, "Body")
			assert_not_null(own, "%s has its body" % body)
			if own == null:
				continue
			var low := _skinned_low(own)
			assert_gt(low, -0.015, "%s %d sinks no deeper than a blade of grass: %.3f" % [body, seed_, low])
			assert_lt(low, 0.03, "%s %d sits on the ground, not over it: %.3f" % [body, seed_, low])


func test_every_swinging_cloth_meets_the_floor() -> void:
	# A robe's flaps hang from the hips: sitting, they would go through the ground.
	if _no_art():
		return
	var swung := 0
	for body: String in ["hombre", "mujer", "nino", "nina"]:
		for seed_ in range(1, 9):
			var n := _dressed(_person(body, seed_))
			if n == null:
				continue
			var sim := n.find_child("Springs", true, false) as SpringBoneSimulator3D
			if sim == null:
				continue
			for i in sim.get_setting_count():
				swung += 1
				var meets := false
				if sim.are_all_child_collisions_enabled(i):
					meets = true
					for e in sim.get_exclude_collision_count(i):
						if String(sim.get_exclude_collision_path(i, e)) == "Floor":
							meets = false
				else:
					for c in sim.get_collision_count(i):
						if String(sim.get_collision_path(i, c)) == "Floor":
							meets = true
				assert_true(meets, "%s %d: chain %d meets the floor" % [body, seed_, i])
	assert_gt(swung, 0, "some drawn people wear swinging cloth")
