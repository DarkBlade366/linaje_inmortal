extends GutTest
## The wide sleeves rigged to hang (sleeve_rig.py): their strands hung from the forearm, on a body standing,
## saluting and meditating, with the springs the viewer gives them (wardrobe.gd build_springs). The pieces
## are copied out of the pack and rigged by skirt_rig.py and sleeve_rig.py themselves, as the pack chain does.
## Run: godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tools/prototypes/cloth/tests_gd -gexit

const R := preload("res://tools/prototypes/cloth/retarget.gd")
const WARDROBE := preload("res://tools/prototypes/cloth/wardrobe.gd")
## the pieces as packed before the rigs ran (art_bases/generador/sin_rig/LEEME.txt): the real pack has them rigged
const PACK := "res://art_bases/generador/sin_rig"
## the bodies, from the real pack
const BODIES := "res://art_bases/generador/paquete_nuevo"
const SKIRT_RIG := "res://tools/prototypes/cloth/skirt_rig.py"
const SLEEVE_RIG := "res://tools/prototypes/cloth/sleeve_rig.py"
## body: its wide sleeves (h351327 is also a skirt that skirt_rig.py rigs first)
const WIDE := {"hombre": ["h851100__N00_007_01_Tops_01", "h303920__N00_007_01_Tops_01"],
	"mujer": ["h435323__N00_007_03_Tops_01", "h351327__F00_008_01_Tops_01"]}
const CHAINS := 3
const BONES := 2

var _dir := ""
var _made: Array[Node] = []


func before_all() -> void:
	_dir = OS.get_cache_dir().path_join("sleeve_rig_test_%d" % OS.get_process_id())
	for body in WIDE:
		DirAccess.make_dir_recursive_absolute(_dir.path_join(body))
		for p in WIDE[body]:
			for e in [".glb", ".json"]:
				DirAccess.copy_absolute(ProjectSettings.globalize_path(PACK.path_join(body).path_join(p + e)), _dir.path_join(body).path_join(p + e))
	for rig in [SKIRT_RIG, SLEEVE_RIG]:
		var out := []
		var code := OS.execute("python3", [ProjectSettings.globalize_path(rig), _dir, "hombre", "mujer"], out, true)
		assert_eq(code, 0, "%s runs: %s" % [rig, str(out)])


func after_all() -> void:
	for body in WIDE:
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


## Where the bones were when the skeleton last updated, its modifiers (the springs) applied.
var _seen := {}


func _at(bs: Skeleton3D, bone: String) -> Vector3:
	return (_seen[bone] as Transform3D).origin if _seen.has(bone) else bs.get_bone_global_pose(bs.find_bone(bone)).origin


func _look(bs: Skeleton3D) -> void:
	_seen = {}
	for i in bs.get_bone_count(): _seen[bs.get_bone_name(i)] = bs.get_bone_global_pose(i)


func _run(bs: Skeleton3D, card: Dictionary, frames: int) -> SpringBoneSimulator3D:
	var sim := WARDROBE.build_springs(bs, [card], 1.0)
	await get_tree().physics_frame
	sim.reset()
	for f in frames: await get_tree().physics_frame
	var look := _look.bind(bs)
	bs.skeleton_updated.connect(look)
	await bs.skeleton_updated
	bs.skeleton_updated.disconnect(look)
	return sim


## Every strand's [root, end] bone names, both ways (the bag's and the cuff's front).
func _strands(side: String) -> Array:
	var out := []
	for way in ["", "Front"]:
		for k in range(1, CHAINS + 1):
			out.append(["J_Sec_%s_SleeveBag%s%d_1" % [side, way, k], "J_Sec_%s_SleeveBag%s%d_%d_end" % [side, way, k, BONES]])
	return out


func test_the_strands_meet_the_body_and_the_floor() -> void:
	for body in WIDE:
		for piece in WIDE[body]:
			var d := _dressed(body, piece)
			var sim := WARDROBE.build_springs(d[0], [d[1]], 1.0)
			var by := {}
			for i in sim.get_setting_count(): by[sim.get_root_bone_name(i)] = i
			for side in ["L", "R"]:
				for s in _strands(side):
					assert_true(by.has(s[0]), "%s %s: %s swings" % [body, piece, s[0]])
					var i: int = by[s[0]]
					assert_eq(sim.get_end_bone_name(i), s[1], "the whole strand")
					assert_true(sim.are_all_child_collisions_enabled(i), "%s meets the body's capsules" % s[0])
					assert_eq(sim.get_exclude_collision_count(i), 0, "%s meets the floor too" % s[0])
					assert_gt(sim.get_gravity(i), 5.0 * sim.get_stiffness(i), "it falls")
			# the strands hang from the forearm, not moved to the hips as a skirt's flaps are
			for side in ["L", "R"]:
				var b: int = d[0].find_bone("J_Sec_%s_SleeveBag1_1" % side)
				assert_eq(d[0].get_bone_name(d[0].get_bone_parent(b)), "J_Bip_%s_LowerArm" % side)
			after_each()


func test_saluting_the_bag_hangs_below_the_forearm() -> void:
	for body in WIDE:
		for piece in WIDE[body]:
			var d := _dressed(body, piece)
			var bs: Skeleton3D = d[0]
			assert_true(R.pose_body(bs, "salute", get_tree().root), "saluting")
			await _run(bs, d[1], 90)
			var head := _at(bs, "J_Bip_C_Head")
			for side in ["L", "R"]:
				var wrist := _at(bs, "J_Bip_%s_Hand" % side); var elbow := _at(bs, "J_Bip_%s_LowerArm" % side)
				# the forearm level before the chest, as the pose has it
				assert_lt(absf(wrist.y - elbow.y), 0.5 * wrist.distance_to(elbow), "%s %s: forearm level" % [body, side])
				for s in _strands(side):
					var root := _at(bs, s[0]); var end := _at(bs, s[1])
					# nowhere near the mouth, where the bag and the cuff stood up to
					assert_lt(end.y, head.y - 0.1, "%s %s %s well below the head" % [body, piece, s[0]])
					if "Front" in String(s[0]):
						# the cuff's front half, short, may lie over the forearm (its capsule holds it), not up
						assert_lt(end.y, root.y + 0.02, "%s %s %s not up (%s -> %s)" % [body, piece, s[0], root, end])
					else:
						# the bag down from the forearm: lower than its root and than the wrist
						assert_lt(end.y, root.y, "%s %s %s hangs from its root (%s -> %s)" % [body, piece, s[0], root, end])
						assert_lt(end.y, wrist.y, "%s %s %s below the wrist" % [body, piece, s[0]])
			after_each()


func test_meditating_the_bag_lies_over_the_floor() -> void:
	for body in WIDE:
		for piece in WIDE[body]:
			var d := _dressed(body, piece)
			var bs: Skeleton3D = d[0]
			assert_true(R.pose_body(bs, "meditate", get_tree().root), "meditating")
			await _run(bs, d[1], 90)
			for side in ["L", "R"]:
				for s in _strands(side):
					# the floor is the skeleton's y = 0; a joint may sink into it by its radius at most
					assert_gt(_at(bs, s[1]).y, -0.03, "%s %s %s over the floor" % [body, piece, s[1]])
					assert_lt(_at(bs, s[1]).y, _at(bs, s[0]).y + 0.02, "%s %s %s not up" % [body, piece, s[1]])
			after_each()


func test_standing_the_bag_hangs_down_by_the_hand() -> void:
	for body in WIDE:
		for piece in WIDE[body]:
			var d := _dressed(body, piece)
			var bs: Skeleton3D = d[0]
			# the viewer's standing pose: the arms down by the sides
			for side in ["L", "R"]:
				var i := bs.find_bone("J_Bip_%s_UpperArm" % side)
				bs.set_bone_pose_rotation(i, bs.get_bone_rest(i).basis.get_rotation_quaternion()
					* Quaternion(Vector3(0, 0, 1), deg_to_rad(-70 if side == "L" else 70)))
			await _run(bs, d[1], 90)
			for side in ["L", "R"]:
				var elbow := _at(bs, "J_Bip_%s_LowerArm" % side)
				for s in _strands(side):
					var root := _at(bs, s[0]); var end := _at(bs, s[1])
					assert_lt(end.y, root.y, "%s %s %s hangs" % [body, piece, s[0]])
					# the bag down by the forearm (the cuff's front half may lie on the arm near the elbow)
					if not "Front" in String(s[0]): assert_lt(end.y, elbow.y, "%s %s %s below the elbow" % [body, piece, s[0]])
			after_each()
