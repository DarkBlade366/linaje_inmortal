extends GutTest
## retarget.gd: a VRoid body posed like a frame of a Quaternius animation, or in a pose made there
## (meditate, salute), for the viewer and the skin check.
## Run: godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tools/prototypes/cloth/tests_gd -gexit

const R := preload("res://tools/prototypes/cloth/retarget.gd")
const BODIES := "res://art_bases/generador/paquete_nuevo/bodies/%s.glb"

var _made: Array[Node] = []


func _body(name: String) -> Skeleton3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	assert_eq(doc.append_from_file(ProjectSettings.globalize_path(BODIES % name), st), OK, "body %s loads" % name)
	var n := doc.generate_scene(st) as Node3D
	add_child(n); _made.append(n)
	return R._skel(n)


func after_each() -> void:
	for n in _made: n.queue_free()
	_made.clear()


func _source() -> Array:
	var src: Node3D = R._source("ual1", self)
	return [R._skel(src), src.find_children("*", "AnimationPlayer", true, false)[0]]


func _all_poses(bs: Skeleton3D) -> Array:
	var out := []
	for i in bs.get_bone_count(): out.append(bs.get_bone_pose(i))
	return out


## Where a bone points now, in the skeleton's space: to the child its rest direction is taken to.
func _dir_now(bs: Skeleton3D, bone: String) -> Vector3:
	var i := bs.find_bone(bone)
	var rest_dir: Vector3 = R._rest_dir(bs, i)
	var g := bs.get_bone_global_pose(i)
	return (g.basis * (bs.get_bone_global_rest(i).basis.inverse() * rest_dir)).normalized()


func test_the_tracks_read_as_the_animation_plays() -> void:
	var s: Array = _source(); var ss: Skeleton3D = s[0]; var ap: AnimationPlayer = s[1]
	for spec in [["Sitting_Idle_Loop", 0.8], ["Idle_Loop", 1.7], ["Sitting_Enter", 0.6]]:
		var read: Array = R.sampled(ss, ap.get_animation(spec[0]), spec[1])
		# paused at that second: playing on while the test waits, a quick move (sitting down) moved on
		ap.play(spec[0]); ap.seek(spec[1], true); ap.pause()
		await wait_physics_frames(2)
		for b in ["pelvis", "thigh_l", "calf_r", "upperarm_l", "hand_r", "Head"]:
			var played := ss.get_bone_global_pose(ss.find_bone(b))
			var mine: Transform3D = read[ss.find_bone(b)]
			assert_almost_eq(mine.origin, played.origin, Vector3.ONE * 1e-3, "%s %s place" % [spec[0], b])
			assert_almost_eq(Quaternion(mine.basis.orthonormalized()).angle_to(Quaternion(played.basis.orthonormalized())), 0.0, 0.01,
				"%s %s turn" % [spec[0], b])
	ap.stop()


func test_the_t_pose_leaves_the_body_at_rest() -> void:
	var bs := _body("hombre")
	assert_true(R.pose_body(bs, "ual1:A_TPose", self))
	for b in ["J_Bip_C_Hips", "J_Bip_L_UpperLeg", "J_Bip_R_LowerArm", "J_Bip_C_Head", "J_Bip_L_Index2"]:
		var i := bs.find_bone(b)
		assert_almost_eq(Quaternion(bs.get_bone_pose(i).basis.orthonormalized()).angle_to(bs.get_bone_rest(i).basis.get_rotation_quaternion()),
			0.0, 0.01, "%s keeps its rest" % b)
	var h := bs.find_bone("J_Bip_C_Hips")
	assert_almost_eq(bs.get_bone_pose_position(h), bs.get_bone_rest(h).origin, Vector3.ONE * 1e-3, "the hips stay")


func test_sitting_drops_the_hips_by_the_same_share_on_a_man_and_a_girl() -> void:
	var s: Array = _source(); var ss: Skeleton3D = s[0]; var ap: AnimationPlayer = s[1]
	var ref: Array = R.sampled(ss, ap.get_animation("A_TPose"), 0.0)
	var now: Array = R.sampled(ss, ap.get_animation("Sitting_Idle_Loop"), 0.8)
	var p := ss.find_bone("pelvis")
	var share := (now[p] as Transform3D).origin.y / (ref[p] as Transform3D).origin.y
	assert_lt(share, 0.8, "the source sits: its hips go down")
	for body in ["hombre", "nina"]:
		var bs := _body(body)
		assert_true(R.pose_body(bs, "ual1:Sitting_Idle_Loop@0.8", self))
		var h := bs.find_bone("J_Bip_C_Hips")
		var stand := bs.get_bone_global_rest(h).origin.y
		assert_almost_eq(bs.get_bone_global_pose(h).origin.y / stand, share, 0.01, "%s sits as low, for its size" % body)


func test_meditate_points_each_limb_where_it_says_and_sits_on_the_floor() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		assert_true(R.pose_body(bs, "meditate", self), body)
		var dirs: Dictionary = R.MADE.meditate.dirs
		for b in dirs:
			assert_almost_eq(_dir_now(bs, b).angle_to((dirs[b] as Vector3).normalized()), 0.0, deg_to_rad(1.0), "%s %s" % [body, b])
		var h := bs.find_bone("J_Bip_C_Hips")
		assert_almost_eq(bs.get_bone_global_pose(h).origin.y, R.MADE.meditate.hips_seat * bs.get_bone_global_rest(h).origin.y, 1e-3,
			"%s hips on the floor" % body)
		# both feet lie on the floor's side of the hips, crossed: the left foot right of the middle
		var lf := bs.get_bone_global_pose(bs.find_bone("J_Bip_L_Foot")).origin
		var rf := bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Foot")).origin
		assert_lt(lf.x, rf.x + 0.2, "%s the shins cross" % body)
		assert_lt(lf.y, bs.get_bone_global_pose(h).origin.y, "%s left foot below the hips" % body)


func test_a_bone_not_listed_moves_with_its_parent() -> void:
	var bs := _body("mujer")
	assert_true(R.pose_body(bs, "meditate", self))
	for b in ["J_Bip_L_Hand", "J_Bip_R_Foot", "J_Bip_C_Spine", "J_Bip_C_Head"]:
		var i := bs.find_bone(b)
		assert_almost_eq(Quaternion(bs.get_bone_pose(i).basis.orthonormalized()).angle_to(bs.get_bone_rest(i).basis.get_rotation_quaternion()),
			0.0, 0.01, "%s keeps its own bend" % b)


func test_salute_brings_the_hands_together_before_the_chest() -> void:
	for body in ["hombre", "nina"]:
		var bs := _body(body)
		assert_true(R.pose_body(bs, "salute", self))
		var lh := bs.get_bone_global_pose(bs.find_bone("J_Bip_L_Hand")).origin
		var rh := bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Hand")).origin
		var chest := bs.get_bone_global_pose(bs.find_bone("J_Bip_C_UpperChest")).origin
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_lt(lh.distance_to(rh), 0.12 * k, "%s hands together" % body)
		assert_gt((lh + rh).z / 2.0, chest.z + 0.05 * k, "%s in front of the chest" % body)
		assert_almost_eq((lh + rh).y / 2.0, chest.y, 0.15 * k, "%s at the chest's height" % body)


func test_a_pose_it_cannot_set_leaves_the_body_as_it_was() -> void:
	var bs := _body("hombre")
	var before := _all_poses(bs)
	for bad in ["kneel", "ual1:No_Such_Anim", "ual9:Idle_Loop", "Idle_Loop"]:
		assert_false(R.pose_body(bs, bad, self), bad)
		assert_eq(_all_poses(bs), before, "%s changes nothing" % bad)
	assert_push_error_count(4, "each refusal says why")


func test_a_time_past_the_end_takes_the_last_frame() -> void:
	var s: Array = _source(); var ss: Skeleton3D = s[0]; var ap: AnimationPlayer = s[1]
	var a := ap.get_animation("Sitting_Enter")
	var a_body := _body("hombre"); var b_body := _body("hombre")
	assert_true(R.pose_body(a_body, "ual1:Sitting_Enter@99", self))
	assert_true(R.pose_body(b_body, "ual1:Sitting_Enter@%f" % a.length, self))
	assert_eq(_all_poses(a_body), _all_poses(b_body))
	assert_true(R.pose_body(a_body, "ual1:Sitting_Enter@-3", self))
	assert_true(R.pose_body(b_body, "ual1:Sitting_Enter@0", self))
	assert_eq(_all_poses(a_body), _all_poses(b_body))
