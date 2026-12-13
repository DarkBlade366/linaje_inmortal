extends GutTest
## The skirts rigged to sit (skirt_rig.py): their chains hung from the knee, on a body standing, sitting and
## meditating, with the springs the viewer gives them (wardrobe.gd build_springs). The pieces are copied
## out of the pack and rigged by skirt_rig.py itself, as the pack chain does.
## Run: godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tools/prototypes/cloth/tests_gd -gexit

const R := preload("res://tools/prototypes/cloth/retarget.gd")
const WARDROBE := preload("res://tools/prototypes/cloth/wardrobe.gd")
## the pieces as packed before the rigs ran (art_bases/generador/sin_rig/LEEME.txt): the real pack has them rigged
const PACK := "res://art_bases/generador/sin_rig"
## the bodies, from the real pack
const BODIES := "res://art_bases/generador/paquete_nuevo"
const RIG := "res://tools/prototypes/cloth/skirt_rig.py"
const PIECES := ["h820373__F00_002_01_Tops_01", "h815870__N00_001_03_Bottoms_01", "h351327__F00_008_01_Tops_01"]
## a skirt skirt_rig.py leaves alone
const OTHER := "h139493__F00_002_01_Onepice_01"

var _dir := ""
var _made: Array[Node] = []


func before_all() -> void:
	_dir = OS.get_cache_dir().path_join("skirt_rig_test_%d" % OS.get_process_id())
	for body in ["mujer", "nina"]:
		DirAccess.make_dir_recursive_absolute(_dir.path_join(body))
		for p in PIECES + [OTHER]:
			for e in [".glb", ".json"]:
				DirAccess.copy_absolute(ProjectSettings.globalize_path(PACK.path_join(body).path_join(p + e)), _dir.path_join(body).path_join(p + e))
	var out := []
	var code := OS.execute("python3", [ProjectSettings.globalize_path(RIG), _dir, "mujer", "nina"], out, true)
	assert_eq(code, 0, "skirt_rig.py runs: %s" % str(out))


func after_all() -> void:
	for body in ["mujer", "nina"]:
		for f in DirAccess.get_files_at(_dir.path_join(body)): DirAccess.remove_absolute(_dir.path_join(body).path_join(f))
		DirAccess.remove_absolute(_dir.path_join(body))
	DirAccess.remove_absolute(_dir)


func after_each() -> void:
	for n in _made: n.queue_free()
	_made.clear()
	_seen = {}


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	assert_eq(doc.append_from_file(path, st), OK, "%s loads" % path)
	return doc.generate_scene(st) as Node3D


## A body dressed in a rigged piece's bones, in the tree; [skeleton, the piece's card].
func _dressed(body: String, piece: String) -> Array:
	var n := _load(ProjectSettings.globalize_path(BODIES.path_join("bodies/%s.glb" % body)))
	add_child(n); _made.append(n)
	var bs := R._skel(n)
	var p := _load(_dir.path_join(body).path_join(piece + ".glb")); _made.append(p)
	WARDROBE.add_bones(bs, R._skel(p))
	var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_dir.path_join(body).path_join(piece + ".json")))
	return [bs, card]


## Where the bones were when the skeleton last updated, its modifiers (the springs) applied: outside that
## moment the skeleton gives back the poses without them.
var _seen := {}


func _at(bs: Skeleton3D, bone: String) -> Vector3:
	return (_seen[bone] as Transform3D).origin if _seen.has(bone) else bs.get_bone_global_pose(bs.find_bone(bone)).origin


func _look(bs: Skeleton3D) -> void:
	_seen = {}
	for i in bs.get_bone_count(): _seen[bs.get_bone_name(i)] = bs.get_bone_global_pose(i)


func _settings(sim: SpringBoneSimulator3D) -> Dictionary:
	var by := {}
	for i in sim.get_setting_count(): by[sim.get_root_bone_name(i)] = i
	return by


func test_hang_from_hips_leaves_a_knee_chain_on_the_thigh() -> void:
	var d := _dressed("mujer", PIECES[1])
	var bs: Skeleton3D = d[0]
	for side in ["L", "R"]:
		var b := bs.find_bone("J_Sec_%s_KneeSkirt1" % side)
		var at := bs.get_bone_global_rest(b)
		WARDROBE.hang_from_hips(bs, b)
		assert_eq(bs.get_bone_name(bs.get_bone_parent(b)), "J_Bip_%s_UpperLeg" % side)
		assert_almost_eq(bs.get_bone_global_rest(b).origin, at.origin, Vector3.ONE * 1e-6)


func test_the_knee_chains_meet_only_the_floor_and_the_rest_as_before() -> void:
	for piece in PIECES:
		var d := _dressed("mujer", piece)
		var bs: Skeleton3D = d[0]
		var sim := WARDROBE.build_springs(bs, [d[1]], 1.0)
		var by := _settings(sim)
		for side in ["L", "R"]:
			var i: int = by["J_Sec_%s_KneeSkirt1" % side]
			assert_false(sim.are_all_child_collisions_enabled(i), "%s %s: not the body's capsules" % [piece, side])
			assert_eq(sim.get_collision_count(i), 1)
			assert_eq(sim.get_collision_path(i, 0), NodePath("Floor"))
			assert_eq(sim.get_end_bone_name(i), "J_Sec_%s_KneeSkirt2_end" % side, "the whole chain")
			assert_gt(sim.get_gravity(i), 5.0 * sim.get_stiffness(i), "it falls")
		for root in by:
			if "Knee" in root: continue
			var i: int = by[root]
			assert_true(sim.are_all_child_collisions_enabled(i), "%s keeps the body's capsules" % root)
			assert_eq(sim.get_exclude_collision_count(i), 1)
			assert_eq(sim.get_exclude_collision_path(i, 0), NodePath("Floor"), "%s does not meet the floor" % root)
	# a skirt not rigged: no chain from the knee, every chain as before
	var o := _dressed("mujer", OTHER)
	var so := WARDROBE.build_springs(o[0], [o[1]], 1.0)
	assert_gt(so.get_setting_count(), 0)
	for i in so.get_setting_count():
		assert_false("Knee" in String(so.get_root_bone_name(i)))
		assert_true(so.are_all_child_collisions_enabled(i))


func _run(bs: Skeleton3D, card: Dictionary, k: float, frames: int) -> SpringBoneSimulator3D:
	var sim := WARDROBE.build_springs(bs, [card], k)
	await get_tree().physics_frame
	sim.reset()
	# the skeleton's modifiers run on physics frames: headless, process frames run far faster than them
	for f in frames: await get_tree().physics_frame
	var look := _look.bind(bs)
	bs.skeleton_updated.connect(look)
	await bs.skeleton_updated
	bs.skeleton_updated.disconnect(look)
	return sim


func test_standing_the_knee_chains_stay_where_they_rest() -> void:
	for body in ["mujer", "nina"]:
		for piece in PIECES:
			var d := _dressed(body, piece)
			var bs: Skeleton3D = d[0]
			await _run(bs, d[1], 1.0, 60)
			for side in ["L", "R"]:
				for b in ["J_Sec_%s_KneeSkirt1", "J_Sec_%s_KneeSkirt2", "J_Sec_%s_KneeSkirt2_end"]:
					var i := bs.find_bone(b % side)
					assert_almost_eq(_at(bs, b % side), bs.get_bone_global_rest(i).origin, Vector3.ONE * 2e-3,
						"%s %s %s at rest" % [body, piece, b % side])
				# turned as at rest: the cloth on it is where it was
				var top := bs.find_bone("J_Sec_%s_KneeSkirt1" % side)
				var q := (_seen[bs.get_bone_name(top)] as Transform3D).basis.get_rotation_quaternion()
				assert_almost_eq(q.angle_to(bs.get_bone_global_rest(top).basis.get_rotation_quaternion()), 0.0, 0.02)
			after_each()


func test_sitting_the_skirt_falls_from_the_knee() -> void:
	for body in ["mujer", "nina"]:
		for piece in PIECES:
			var d := _dressed(body, piece)
			var bs: Skeleton3D = d[0]
			assert_true(R.pose_body(bs, "ual1:Sitting_Idle_Loop@0.8", get_tree().root), "sitting")
			await _run(bs, d[1], 1.0, 60)
			for side in ["L", "R"]:
				var knee := _at(bs, "J_Bip_%s_LowerLeg" % side); var hip := _at(bs, "J_Bip_%s_UpperLeg" % side)
				var head := _at(bs, "J_Sec_%s_KneeSkirt1" % side); var end := _at(bs, "J_Sec_%s_KneeSkirt2_end" % side)
				var down := (end - head).normalized()
				# straight down, not out past the knee along the thigh
				assert_gt(down.dot(Vector3.DOWN), 0.95, "%s %s %s hangs down (%s)" % [body, piece, side, down])
				# from the knee, which the thigh took forward
				var thigh := hip.distance_to(knee)
				assert_lt(head.distance_to(knee), 0.5 * thigh, "%s %s %s starts at the knee" % [body, piece, side])
				assert_gt(head.z - hip.z, 0.7 * thigh, "%s %s %s out in front with the knee" % [body, piece, side])
			after_each()


func test_meditating_the_skirt_lies_over_the_floor() -> void:
	for piece in PIECES:
		var d := _dressed("mujer", piece)
		var bs: Skeleton3D = d[0]
		assert_true(R.pose_body(bs, "meditate", get_tree().root), "meditating")
		await _run(bs, d[1], 1.0, 90)
		for side in ["L", "R"]:
			for b in ["J_Sec_%s_KneeSkirt2", "J_Sec_%s_KneeSkirt2_end"]:
				# the floor is the skeleton's y = 0; a joint may sink into it by its radius at most
				assert_gt(_at(bs, b % side).y, -0.03, "%s %s over the floor" % [piece, b % side])
			# not standing up off the knee as the hem did when it followed the shin
			assert_lt(_at(bs, "J_Sec_%s_KneeSkirt2_end" % side).y, _at(bs, "J_Sec_%s_KneeSkirt1" % side).y + 0.02, "%s %s not up" % [piece, side])
		after_each()
