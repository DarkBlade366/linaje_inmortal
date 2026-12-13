extends GutTest
## The body the swinging cloth and hair collide with (wardrobe.gd add_capsules) and where a skirt's
## flaps hang from (wardrobe.gd hang_from_hips).
## Run: godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tools/prototypes/cloth/tests_gd -gexit

const R := preload("res://tools/prototypes/cloth/retarget.gd")
const WARDROBE := preload("res://tools/prototypes/cloth/wardrobe.gd")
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


func _capsules(bs: Skeleton3D, k: float) -> Dictionary:
	var sim := SpringBoneSimulator3D.new(); bs.add_child(sim)
	WARDROBE.add_capsules(sim, bs, k)
	var by := {}
	for c in sim.get_children():
		var cap := c as SpringBoneCollisionCapsule3D
		if not by.has(cap.get_bone_name()): by[cap.get_bone_name()] = []
		by[cap.get_bone_name()].append(cap)
	return by


## A capsule's two ends (the centres of its round caps), in the skeleton's space, with its bone posed.
func _ends(bs: Skeleton3D, cap: SpringBoneCollisionCapsule3D) -> Array:
	var t := bs.get_bone_global_pose(bs.find_bone(cap.get_bone_name()))
	t = t * Transform3D(Basis(cap.get_rotation_offset()), cap.get_position_offset())
	var half := cap.get_height() / 2.0 - cap.get_radius()
	return [t * Vector3(0, -half, 0), t * Vector3(0, half, 0)]


func _joint(bs: Skeleton3D, bone: String) -> Vector3:
	return bs.get_bone_global_pose(bs.find_bone(bone)).origin


func test_each_limb_capsule_runs_from_its_joint_to_the_next() -> void:
	for body in ["hombre", "mujer", "nina"]:
		var bs := _body(body)
		var caps := _capsules(bs, 1.0)
		for l in WARDROBE.LIMB_CAPSULES:
			assert_eq(caps[l[0]].size(), 1, "%s %s has one capsule" % [body, l[0]])
			var e: Array = _ends(bs, caps[l[0]][0])
			var a := _joint(bs, l[0]); var b := _joint(bs, l[1])
			# either end may be the bone's: the capsule is the same
			var near := minf(e[0].distance_to(a) + e[1].distance_to(b), e[0].distance_to(b) + e[1].distance_to(a))
			assert_almost_eq(near, 0.0, 1e-4, "%s %s spans %s to %s" % [body, l[0], l[0], l[1]])


func test_limb_capsules_are_sized_by_the_body_and_k() -> void:
	var bs := _body("mujer")
	var full := _capsules(bs, 1.0); var half := _capsules(bs, 0.5)
	for l in WARDROBE.LIMB_CAPSULES:
		var c1: SpringBoneCollisionCapsule3D = full[l[0]][0]; var c2: SpringBoneCollisionCapsule3D = half[l[0]][0]
		assert_almost_eq(c1.get_radius(), float(l[2]), 1e-6, "%s radius" % l[0])
		assert_almost_eq(c2.get_radius(), float(l[2]) * 0.5, 1e-6, "%s radius at half" % l[0])
		# the limb's own length, whatever k: the joints are the body's
		var len := _joint(bs, l[0]).distance_to(_joint(bs, l[1]))
		assert_almost_eq(c1.get_height() - 2.0 * c1.get_radius(), len, 1e-4, "%s length" % l[0])
		assert_almost_eq(c2.get_height() - 2.0 * c2.get_radius(), len, 1e-4, "%s length at half" % l[0])


func test_a_body_lacking_a_bone_gets_no_capsule_for_it() -> void:
	var bs := _body("nino")
	assert_eq(WARDROBE.limb_segment(bs, "J_Bip_L_UpperLeg", "No_Such_Bone"), Vector3.ZERO)
	assert_eq(WARDROBE.limb_segment(bs, "No_Such_Bone", "J_Bip_L_LowerLeg"), Vector3.ZERO)


func test_sitting_the_capsules_follow_the_legs_and_none_stands_over_the_knees() -> void:
	var bs := _body("mujer")
	assert_true(R.pose_body(bs, "ual1:Sitting_Idle_Loop@0.8", get_tree().root), "sitting")
	var caps := _capsules(bs, 1.0)
	var hips_y := _joint(bs, "J_Bip_C_Hips").y
	for side in ["L", "R"]:
		var shin: Array = _ends(bs, caps["J_Bip_%s_LowerLeg" % side][0])
		# the old capsule stood up from the knee to the chest and held the skirt up
		assert_lt(maxf(shin[0].y, shin[1].y), hips_y, "%s shin capsule below the hips" % side)
		var thigh: Array = _ends(bs, caps["J_Bip_%s_UpperLeg" % side][0])
		var d: Vector3 = (thigh[1] - thigh[0]).normalized()
		assert_lt(absf(d.y), 0.5, "%s thigh capsule lies about level" % side)


func test_arm_capsules_hang_down_the_arms() -> void:
	var bs := _body("mujer")
	# the arms as the photographs have them, down at the sides
	assert_true(R.pose_body(bs, "ual1:Idle_Loop@1", get_tree().root), "standing")
	var caps := _capsules(bs, 1.0)
	for side in ["L", "R"]:
		var e: Array = _ends(bs, caps["J_Bip_%s_UpperArm" % side][0])
		var shoulder := _joint(bs, "J_Bip_%s_UpperArm" % side)
		# the old one stood out sideways from the shoulder, under the long hair
		assert_lt(minf(e[0].y, e[1].y), shoulder.y - 0.15, "%s upper arm capsule reaches down" % side)


func _add(bs: Skeleton3D, name: String, parent: String, at: Vector3) -> int:
	var i := bs.add_bone(name); var p := bs.find_bone(parent)
	bs.set_bone_parent(i, p)
	var rest := bs.get_bone_global_rest(p).affine_inverse() * Transform3D(Basis(), at)
	bs.set_bone_rest(i, rest); bs.set_bone_pose(i, rest)
	return i


func _parent_name(bs: Skeleton3D, bone: String) -> String:
	return bs.get_bone_name(bs.get_bone_parent(bs.find_bone(bone)))


func test_back_and_side_flaps_hang_from_the_hips_front_flaps_from_the_thighs() -> void:
	var bs := _body("mujer")
	var hip := _joint(bs, "J_Bip_L_UpperLeg")
	var back := _add(bs, "J_Sec_L_SkirtBack_01", "J_Bip_L_UpperLeg", hip + Vector3(0.02, 0.0, -0.1))
	_add(bs, "J_Sec_L_SkirtBack_end_01", "J_Sec_L_SkirtBack_01", hip + Vector3(0.05, -0.6, -0.2))
	var side := _add(bs, "J_Sec_L_SkirtSide_01", "J_Bip_L_UpperLeg", hip + Vector3(0.1, 0.0, 0.0))
	var front := _add(bs, "J_Sec_L_SkirtFront_01", "J_Bip_L_UpperLeg", hip + Vector3(0.02, 0.0, 0.1))
	# a flap that starts under a bone that does not swing: that bone is the one moved
	var top := _add(bs, "J_Sec_R_SkirtBack0", "J_Bip_R_UpperLeg", _joint(bs, "J_Bip_R_UpperLeg") + Vector3(0, 0, -0.1))
	var flap := _add(bs, "J_Sec_R_SkirtBack1", "J_Sec_R_SkirtBack0", _joint(bs, "J_Bip_R_UpperLeg") + Vector3(0, -0.1, -0.12))
	# not a thigh's: a robe's flap on the shin and a lock of hair stay where they hang
	var coat := _add(bs, "J_Sec_L_CoatSkirtBack", "J_Bip_L_LowerLeg", _joint(bs, "J_Bip_L_LowerLeg") + Vector3(0, 0, -0.1))
	var hair := _add(bs, "J_Sec_Hair1_01", "J_Bip_C_Head", _joint(bs, "J_Bip_C_Head") + Vector3(0, 0.05, -0.1))
	var before := {}
	for b in [back, side, front, top, flap, coat, hair]: before[b] = bs.get_bone_global_rest(b)
	for b in [back, side, front, flap, coat, hair]: WARDROBE.hang_from_hips(bs, b)
	assert_eq(_parent_name(bs, "J_Sec_L_SkirtBack_01"), "J_Bip_C_Hips")
	assert_eq(_parent_name(bs, "J_Sec_L_SkirtSide_01"), "J_Bip_C_Hips")
	assert_eq(_parent_name(bs, "J_Sec_L_SkirtFront_01"), "J_Bip_L_UpperLeg", "the front lies on the thigh")
	assert_eq(_parent_name(bs, "J_Sec_R_SkirtBack0"), "J_Bip_C_Hips")
	assert_eq(_parent_name(bs, "J_Sec_R_SkirtBack1"), "J_Sec_R_SkirtBack0")
	assert_eq(_parent_name(bs, "J_Sec_L_CoatSkirtBack"), "J_Bip_L_LowerLeg")
	assert_eq(_parent_name(bs, "J_Sec_Hair1_01"), "J_Bip_C_Head")
	assert_eq(_parent_name(bs, "J_Sec_L_SkirtBack_end_01"), "J_Sec_L_SkirtBack_01", "the flap's own bones stay with it")
	# nothing moved at rest: the mesh bound to these bones looks the same standing
	for b in before:
		var now := bs.get_bone_global_rest(b)
		assert_almost_eq(now.origin, (before[b] as Transform3D).origin, Vector3.ONE * 1e-5, "%s stays at rest" % bs.get_bone_name(b))
		assert_almost_eq(bs.get_bone_global_pose(b).origin, now.origin, Vector3.ONE * 1e-5, "%s posed at its rest" % bs.get_bone_name(b))
	# twice is once
	WARDROBE.hang_from_hips(bs, back)
	assert_eq(_parent_name(bs, "J_Sec_L_SkirtBack_01"), "J_Bip_C_Hips")
	assert_almost_eq(bs.get_bone_global_rest(back).origin, (before[back] as Transform3D).origin, Vector3.ONE * 1e-5)


func test_a_thigh_raised_to_sit_takes_the_front_flap_not_the_back() -> void:
	var bs := _body("mujer")
	var hip := _joint(bs, "J_Bip_L_UpperLeg")
	var back := _add(bs, "J_Sec_L_SkirtBack_01", "J_Bip_L_UpperLeg", hip + Vector3(0.02, 0.0, -0.1))
	var front := _add(bs, "J_Sec_L_SkirtFront_01", "J_Bip_L_UpperLeg", hip + Vector3(0.02, 0.0, 0.1))
	WARDROBE.hang_from_hips(bs, back); WARDROBE.hang_from_hips(bs, front)
	var back_at := bs.get_bone_global_pose(back).origin; var front_at := bs.get_bone_global_pose(front).origin
	var leg := bs.find_bone("J_Bip_L_UpperLeg")
	bs.set_bone_pose_rotation(leg, Quaternion(Vector3.RIGHT, -PI / 2.0) * bs.get_bone_rest(leg).basis.get_rotation_quaternion())
	assert_almost_eq(bs.get_bone_global_pose(back).origin, back_at, Vector3.ONE * 1e-5, "the back flap stays at the hips")
	assert_gt(bs.get_bone_global_pose(front).origin.distance_to(front_at), 0.05, "the front flap turns with the thigh")
