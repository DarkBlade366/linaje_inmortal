extends GutTest
## Provisional map: the 3D figure and the 2D portrait of each person are drawn
## from the same look, and the map shows the player and every relative.

const FOLDER := "user://test_family_map/"

var app: App
var map: FamilyMap


func before_each() -> void:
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


func test_every_3d_hair_file_holds_only_hair() -> void:
	# The Quaternius hair files carry a 2 m helper sphere: it must not ship.
	for file in DirAccess.get_files_at("res://assets/characters/young_man/3d/"):
		if not (file.begins_with("hair_") and file.ends_with(".glb")):
			continue
		var inst := (load("res://assets/characters/young_man/3d/" + file) as PackedScene).instantiate()
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		assert_gt(meshes.size(), 0, file)
		for m in meshes:
			var mi := m as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				assert_not_null(mat, "%s: %s has no zone" % [file, mi.name])
				if mat:
					assert_true(mat.resource_name.begins_with("hair"), "%s: %s is %s" % [file, mi.name, mat.resource_name])
		inst.free()


func _points(meshes: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for m in meshes:
		var mi := m as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(mi.global_transform * v)
	return out


## The width (x) of what lies within `depth` of the top of a set of points,
## and the top itself.
func _crown(points: PackedVector3Array, depth: float) -> Vector2:
	var top := -INF
	for p in points:
		top = maxf(top, p.y)
	var lo := INF
	var hi := -INF
	for p in points:
		if p.y > top - depth:
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	return Vector2(hi - lo, top)


func test_every_3d_hair_covers_the_crown_of_the_skull() -> void:
	var hairs: Dictionary = CharacterLook.catalog()["bodies"]["young_man"]["hair"]
	for kind in ["short", "long", "bun", "cropped"]:
		var look := CharacterLook.draw("young_man", 5)
		for h in hairs:
			if hairs[h] == "hair_" + kind:
				look.hair = h
		var figure := CharacterFigure.new(look)
		add_child(figure)
		var hair := []
		var skin := []
		for child in figure.skeleton.get_children():
			if child is MeshInstance3D:
				if String(child.get_meta("piece", "")) == "hair_" + kind:
					hair.append(child)
				elif not child.has_meta("piece"):
					skin.append(child)
		var h := _crown(_points(hair), 0.06)
		var b := _crown(_points(skin), 0.06)
		assert_true(h.y > b.y, "%s: the hair is above the crown (%.3f over %.3f)" % [kind, h.y, b.y])
		assert_true(h.y - b.y < 0.06, "%s: the hair does not float (%.3f over %.3f)" % [kind, h.y, b.y])
		assert_true(h.x > b.x * 0.6, "%s: the hair is as wide as the crown (%.3f for %.3f)" % [kind, h.x, b.x])
		figure.free()


# --- the portrait ---------------------------------------------------------------

func test_the_portrait_stacks_the_mannequin_and_each_2d_layer_of_the_look() -> void:
	var look := CharacterLook.draw("young_man", 3)
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	var wanted := PackedStringArray(["base"])
	for layer in look.layers_2d():
		wanted.append(layer)
		if ResourceLoader.exists("res://assets/characters/young_man/2d/%s_skin.png" % layer):
			wanted.append(CharacterPortrait.skin_of(layer))
	assert_eq(portrait.layer_names(), wanted)
	portrait.free()


func test_a_piece_with_skin_of_its_own_shows_it_right_on_top_and_undyed() -> void:
	# A robe Gemini drew with the hands again: the hands must stay skin.
	var look := CharacterLook.draw("young_man", 4)
	look.robe = "scholar"
	look.top = ""
	look.bottom = ""
	assert_true(ResourceLoader.exists("res://assets/characters/young_man/2d/robe_scholar_skin.png"))
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	var names := portrait.layer_names()
	var at := names.find("robe_scholar")
	assert_eq(names[at + 1], "robe_scholar_skin")
	assert_null(portrait._layers.get_child(at + 1).material, "skin is never dyed")
	portrait.free()


func test_a_piece_without_skin_adds_no_skin_layer() -> void:
	var look := CharacterLook.draw("young_man", 4)
	var hair := "hair_" + look.hair
	assert_false(ResourceLoader.exists("res://assets/characters/young_man/2d/%s_skin.png" % hair), "hairs never carry skin")
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	assert_false(portrait.layer_names().has(CharacterPortrait.skin_of(hair)))
	portrait.free()


func test_grey_layers_are_painted_with_their_zone_and_colour_layers_are_kept() -> void:
	var look := CharacterLook.draw("young_man", 4)
	var portrait := CharacterPortrait.new(look)
	add_child(portrait)
	for rect in portrait._layers.get_children():
		var name := String(rect.name)
		if name == "base" or name.begins_with("face_") or name.ends_with("_skin"):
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


# --- nobody walks through anyone --------------------------------------------

func _pos(who: Dictionary) -> Vector3:
	var p := (who["figure"] as Node3D).position
	return Vector3(p.x, 0, p.z)


func _walkers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for who in map.people:
		if who["activity"] == "walk":
			out.append(who)
	return out


## The closest two people are, and who, right now.
func _closest() -> Array:
	var best := INF
	var pair := ""
	for i in map.people.size():
		for j in range(i + 1, map.people.size()):
			var d := _pos(map.people[i]).distance_to(_pos(map.people[j]))
			if d < best:
				best = d
				pair = "%s / %s" % [map.people[i]["name"], map.people[j]["name"]]
	return [best, pair]


func _inside_the_hall(who: Dictionary) -> bool:
	var p := _pos(who)
	for rect in map.footprints:
		if rect.grow(FamilyMap.BODY_RADIUS - 0.01).has_point(Vector2(p.x, p.z)):
			return true
	return false


func test_the_hall_keeps_its_base_and_steps_clear() -> void:
	assert_eq(map.footprints.size(), 2, "the base and the steps")


func test_the_spots_of_those_who_stay_are_apart_and_out_of_the_hall() -> void:
	for who in map.people:
		if who["activity"] != "walk":
			assert_false(_inside_the_hall(who), who["name"])
	var spots := FamilyMap.SPOTS
	for i in spots.size():
		for j in range(i + 1, spots.size()):
			assert_true(spots[i].distance_to(spots[j]) > 4.0 * FamilyMap.BODY_RADIUS, "spots %d and %d" % [i, j])


func test_over_three_minutes_nobody_walks_into_anyone_or_into_the_hall() -> void:
	var need := 2.0 * FamilyMap.BODY_RADIUS - 0.002
	var worst := INF
	var worst_pair := ""
	for n in int(180.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
		var c := _closest()
		if c[0] < worst:
			worst = c[0]
			worst_pair = c[1]
		for who in _walkers():
			assert_false(_inside_the_hall(who), "%s in the hall at step %d" % [who["name"], n])
	assert_true(worst >= need, "closest ever: %.3f m (%s), never under %.3f" % [worst, worst_pair, need])


func test_walkers_keep_walking_and_do_not_get_stuck() -> void:
	var walkers := _walkers()
	assert_gt(walkers.size(), 1, "this family has several walkers")
	var travelled := {}
	var last := {}
	for who in walkers:
		travelled[who["name"]] = 0.0
		last[who["name"]] = _pos(who)
	for n in int(120.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
		for who in walkers:
			travelled[who["name"]] += _pos(who).distance_to(last[who["name"]])
			last[who["name"]] = _pos(who)
	for who in walkers:
		# At least half their pace over two minutes, giving way included.
		assert_true(travelled[who["name"]] > 0.5 * FamilyMap.WALK_SPEED * 120.0, "%s walked %.1f m" % [who["name"], travelled[who["name"]]])


func test_walkers_face_where_they_go() -> void:
	for n in int(10.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
	var checked := 0
	for n in int(30.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
		for who in _walkers():
			var v: Vector3 = who["velocity"]
			if v.length() < 0.6:
				continue
			var off := rad_to_deg(FamilyMap.facing(who["figure"]).angle_to(v.normalized()))
			assert_true(off < 35.0, "%s faces %.0f° away from its way" % [who["name"], off])
			checked += 1
	assert_gt(checked, 100)


func test_a_walker_goes_around_someone_standing_on_its_way() -> void:
	var walker: Dictionary = _walkers()[0]
	var still: Dictionary = {}
	for who in map.people:
		if who["activity"] != "walk":
			still = who
			break
	# Put someone right on the walker's way, a few steps ahead.
	var step_on := float(walker["way"]) / (float(walker["radius"]) * FamilyMap.RING_X)
	var ahead := map._path(walker, float(walker["angle"]) + 2.0 * step_on)
	(still["figure"] as Node3D).position = ahead
	var start := map.ring_angle(walker)
	var closest := INF
	for n in int(20.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
		closest = minf(closest, _pos(walker).distance_to(ahead))
	assert_true(closest >= 2.0 * FamilyMap.BODY_RADIUS - 0.002, "it never walked into them (%.3f)" % closest)
	assert_true(map.ring_angle(walker) - start > 4.0 / (float(walker["radius"]) * FamilyMap.RING_X), "and it got past")
	assert_true(_pos(still).is_equal_approx(ahead), "the one standing was not pushed")


func test_two_walkers_meeting_head_on_both_give_way() -> void:
	var walkers := _walkers()
	var a: Dictionary = walkers[0]
	var b: Dictionary = walkers[1]
	# Same ring, a few steps apart, walking toward each other.
	b["radius"] = a["radius"]
	b["way"] = -float(a["way"])
	b["angle"] = float(a["angle"]) + float(a["way"]) * 3.0 / (float(a["radius"]) * FamilyMap.RING_X)
	(b["figure"] as Node3D).position = map._path(b, b["angle"])
	b["last"] = (b["figure"] as Node3D).position
	var a_start := map.ring_angle(a)
	var b_start := map.ring_angle(b)
	var worst := INF
	for n in int(8.0 / FamilyMap.STEP):
		map.step(FamilyMap.STEP)
		worst = minf(worst, _pos(a).distance_to(_pos(b)))
	assert_true(worst >= 2.0 * FamilyMap.BODY_RADIUS - 0.002, "closest %.3f" % worst)
	var past := 4.0 / (float(a["radius"]) * FamilyMap.RING_X)
	assert_true(map.ring_angle(a) - a_start > past, "a got past b")
	assert_true(map.ring_angle(b) - b_start > past, "b got past a")


func test_the_spots_of_those_who_stay_are_off_the_walking_rings() -> void:
	for spot in FamilyMap.SPOTS:
		var e := Vector2((spot.x - FamilyMap.YARD_CENTER.x) / FamilyMap.RING_X, (spot.z - FamilyMap.YARD_CENTER.z) / FamilyMap.RING_Z).length()
		for r in FamilyMap.RINGS:
			assert_true(absf(e - r) > 0.6, "spot %s is on the ring %.1f" % [spot, r])


# --- what the card says ---------------------------------------------------------

func _relative() -> Dictionary:
	for who in map.people:
		if who["member"] != null:
			return who
	return {}


func test_the_card_of_a_relative_says_who_they_are_where_they_stand_and_what_they_do() -> void:
	var who := _relative()
	var member: FamilyMember = who["member"]
	var lines := map.card_lines(who)
	assert_eq(lines[0], "%s · %s" % [Words.role(member), Words.years(member.age)])
	assert_eq(lines[1], Words.stage_line(member, app._table))
	assert_eq(lines[2], "Raíz espiritual: %s" % Words.talent(member.character.talent))
	assert_eq(lines[3], "Ahora: %s" % Words.task_doing(member.task).to_lower())


func test_a_hidden_root_stays_hidden_on_the_card() -> void:
	var who := _relative()
	(who["member"] as FamilyMember).talent_known = false
	assert_eq(map.card_lines(who)[2], "Raíz espiritual: sin revelar")


func test_the_card_of_the_player_says_head_of_the_family() -> void:
	var lines := map.card_lines(map.people[0])
	assert_eq(lines[0], "Cabeza de familia")
	assert_string_contains(lines[1], "Etapa %d" % app.game.state.character.stage)
	assert_eq(lines[2], "Raíz espiritual: %s" % Words.talent(app.game.state.character.talent))


func test_touching_someone_shows_their_name_and_facts_on_the_card() -> void:
	var who := _relative()
	map.open_card(who)
	assert_eq((map.card.find_child("Name", true, false) as Label).text, who["name"])
	assert_eq((map.card.find_child("Facts", true, false) as Label).text, "\n".join(map.card_lines(who)))
