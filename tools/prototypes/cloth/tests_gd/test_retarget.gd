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


## The turn a bone took from its rest, in the skeleton's space.
func _turn(bs: Skeleton3D, bone: String) -> Basis:
	var i := bs.find_bone(bone)
	return (bs.get_bone_global_pose(i).basis * bs.get_bone_global_rest(i).basis.inverse()).orthonormalized()


## The palm's middle: halfway from the wrist to the middle finger's knuckle.
func _palm(bs: Skeleton3D, side: String) -> Vector3:
	return (bs.get_bone_global_pose(bs.find_bone("J_Bip_%s_Hand" % side)).origin + bs.get_bone_global_pose(bs.find_bone("J_Bip_%s_Middle1" % side)).origin) / 2.0


## The bones the salute's lay_palm aims again on each body (the left arm reaching the fist).
const _REAIMED := ["J_Bip_L_UpperArm", "J_Bip_L_LowerArm"]


func test_salute_points_each_listed_bone_where_it_says() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		assert_true(R.pose_body(bs, "salute", self), body)
		var dirs: Dictionary = R.MADE.salute.dirs
		for b in dirs:
			var off := _dir_now(bs, b).angle_to((dirs[b] as Vector3).normalized())
			if b in _REAIMED:
				# aimed again to reach the fist, but only a little: the listed direction is still the pose
				assert_lt(off, deg_to_rad(4.0), "%s %s near its listed direction (%.1f degrees)" % [body, b, rad_to_deg(off)])
			else:
				assert_almost_eq(off, 0.0, deg_to_rad(1.0), "%s %s" % [body, b])


func test_a_roll_twists_the_bone_about_its_own_axis_by_its_degrees() -> void:
	var bs := _body("mujer")
	for pose in ["meditate", "salute"]:
		for i in bs.get_bone_count(): bs.set_bone_pose(i, bs.get_bone_rest(i))
		assert_true(R.pose_body(bs, pose, self))
		var spec: Dictionary = R.MADE[pose]
		assert_false(spec.get("roll", {}).is_empty(), "%s rolls some bone" % pose)
		for b in spec.roll:
			# a bone the salute aims again on each body (lay_palm) rolls about where it points now
			var to := _dir_now(bs, b) if pose == "salute" and b in _REAIMED else (spec.dirs[b] as Vector3).normalized()
			var arc := Basis(Quaternion(R._rest_dir(bs, bs.find_bone(b)), to))
			# what the bone turned beyond the shortest turn: a twist about where it points, by roll degrees
			var extra := (_turn(bs, b) * arc.inverse()).get_rotation_quaternion()
			var side := to.cross(Vector3.UP if absf(to.y) < 0.9 else Vector3.RIGHT).normalized()
			var turned := extra * side
			assert_almost_eq(turned.dot(to), 0.0, 1e-3, "%s %s: about its own axis" % [pose, b])
			var want := wrapf(float(spec.roll[b]), -180.0, 180.0)
			var got := rad_to_deg(side.signed_angle_to(turned, to))
			if absf(want) > 179.5: assert_almost_eq(absf(got), 180.0, 0.5, "%s %s by half a turn" % [pose, b])
			else: assert_almost_eq(got, want, 0.5, "%s %s by %s degrees" % [pose, b, want])


func test_a_bend_turns_the_bone_from_its_parent_about_its_axis() -> void:
	var bs := _body("nino")
	assert_true(R.pose_body(bs, "salute", self))
	var bend: Dictionary = R.MADE.salute.bend
	for b in bend:
		var parent := String(bs.get_bone_name(bs.get_bone_parent(bs.find_bone(b))))
		var own := (_turn(bs, parent).inverse() * _turn(bs, b)).get_rotation_quaternion()
		var want := Quaternion((bend[b][0] as Vector3).normalized(), deg_to_rad(bend[b][1]))
		assert_almost_eq(own.angle_to(want), 0.0, deg_to_rad(0.5), "%s bends %s degrees from %s" % [b, bend[b][1], parent])


func test_salute_makes_a_right_fist_held_in_the_open_left_palm() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		var rest_reach := {}
		for f in ["Index", "Middle", "Ring", "Little"]:
			rest_reach[f] = bs.get_bone_global_rest(bs.find_bone("J_Bip_L_%s3" % f)).origin.distance_to(bs.get_bone_global_rest(bs.find_bone("J_Bip_L_Hand")).origin)
		assert_true(R.pose_body(bs, "salute", self), body)
		var rp := _palm(bs, "R")
		var lw := bs.get_bone_global_pose(bs.find_bone("J_Bip_L_Hand")).origin
		for f in ["Index", "Middle", "Ring", "Little"]:
			var tip := bs.get_bone_global_pose(bs.find_bone("J_Bip_R_%s3" % f)).origin
			# straight, the last joint stands some 0.065 k from the palm's middle: curled, it comes back into it
			assert_lt(tip.distance_to(rp), 0.04 * k, "%s right %s curled into the palm" % [body, f])
			# the left hand stays open: each finger as far from its wrist as at rest
			var lt := bs.get_bone_global_pose(bs.find_bone("J_Bip_L_%s3" % f)).origin
			assert_almost_eq(lt.distance_to(lw), rest_reach[f], 1e-3, "%s left %s straight" % [body, f])
		assert_lt(bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Thumb3")).origin.distance_to(rp), 0.05 * k, "%s right thumb folded in" % body)
		# the left palm faces the fist and lies on it: the fist's middle a short way off the palm, on its side
		var fist := (bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Middle1")).origin + bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Middle2")).origin + rp) / 3.0
		var lp := _palm(bs, "L")
		var normal := _turn(bs, "J_Bip_L_Hand") * Vector3.DOWN  # the palm faces down at rest
		assert_gt((fist - lp).dot(normal), 0.0, "%s the fist is on the left palm's side" % body)
		assert_lt(fist.distance_to(lp), 0.045 * k, "%s the fist rests in the left palm" % body)
		# upright: the left fingers point up, the right thumb up too
		assert_gt((_turn(bs, "J_Bip_L_Middle1") * Vector3.RIGHT).y, 0.7, "%s left fingers up" % body)
		assert_gt((_turn(bs, "J_Bip_R_Hand") * Vector3.BACK).y, 0.7, "%s fist thumb side up" % body)


## The fist's middle: between the middle finger's first two joints and the palm's middle.
func _fist(bs: Skeleton3D) -> Vector3:
	return (bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Middle1")).origin + bs.get_bone_global_pose(bs.find_bone("J_Bip_R_Middle2")).origin + _palm(bs, "R")) / 3.0


func _p(bs: Skeleton3D, bone: String) -> Vector3:
	return bs.get_bone_global_pose(bs.find_bone(bone)).origin


func test_salute_lays_the_left_palm_on_the_fist_the_same_on_every_body() -> void:
	var at: Array = R.MADE.salute.lay_palm
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_true(R.pose_body(bs, "salute", self), body)
		var off := _palm(bs, "L") - _fist(bs)
		var turn := _turn(bs, "J_Bip_L_Hand")
		assert_almost_eq(off.dot(turn * Vector3.DOWN) / k, -float(at[0]), 1e-3, "%s the palm %s k off the fist" % [body, at[0]])
		assert_almost_eq(off.dot(turn * Vector3.RIGHT) / k, float(at[1]), 1e-3, "%s the palm's middle %s k above the fist's" % [body, at[1]])
		# the left arm stays whole: the bones keep their lengths and the hand its listed turn
		assert_almost_eq(_p(bs, "J_Bip_L_UpperArm").distance_to(_p(bs, "J_Bip_L_LowerArm")),
			bs.get_bone_global_rest(bs.find_bone("J_Bip_L_UpperArm")).origin.distance_to(bs.get_bone_global_rest(bs.find_bone("J_Bip_L_LowerArm")).origin), 1e-4, "%s upper arm length" % body)
		assert_almost_eq(_dir_now(bs, "J_Bip_L_Hand").angle_to((R.MADE.salute.dirs["J_Bip_L_Hand"] as Vector3).normalized()), 0.0, deg_to_rad(0.5), "%s left hand as listed" % body)


func test_salute_holds_the_hands_between_chest_and_chin_well_before_the_chest() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_true(R.pose_body(bs, "salute", self), body)
		var fist := _fist(bs); var lp := _palm(bs, "L")
		var chest := _p(bs, "J_Bip_C_UpperChest"); var chin := _p(bs, "J_Bip_C_Head")  # the head turns on the jaw's line
		for spot in [["fist", fist], ["left palm", lp]]:
			var share: float = ((spot[1] as Vector3).y - chest.y) / (chin.y - chest.y)
			assert_between(share, 0.1, 0.6, "%s %s between the chest and the chin (%.2f of the way)" % [body, spot[0], share])
		# the left fingertips under the mouth: the middle finger's tip (its last joint and as far again)
		# clearly below the jaw's line, where the head turns
		var m3 := _p(bs, "J_Bip_L_Middle3")
		var tip := m3 + (m3 - _p(bs, "J_Bip_L_Middle2"))
		assert_lt(tip.y, chin.y - 0.02 * k, "%s left fingertips %.3f k under the jaw" % [body, (chin.y - tip.y) / k])
		# a forearm's length or so before the chest, not against it nor at arm's length
		var fore := _p(bs, "J_Bip_R_LowerArm").distance_to(_p(bs, "J_Bip_R_Hand"))
		var out := fist.z - chest.z
		assert_between(out, 0.9 * fore, 1.4 * fore, "%s fist %.3f k before the chest, the forearm %.3f k" % [body, out / k, fore / k])
		# in the middle: the fist and the palm straddle the body's middle line, near it
		assert_lt(absf((fist.x + lp.x) / 2.0), 0.04 * k, "%s hands in the middle" % body)


func test_salute_rounds_the_arms_elbows_out_and_a_little_down() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_true(R.pose_body(bs, "salute", self), body)
		var hands := [_fist(bs), _palm(bs, "L")]
		for side in ["L", "R"]:
			var sgn := 1.0 if side == "L" else -1.0
			var elbow := _p(bs, "J_Bip_%s_LowerArm" % side); var shoulder := _p(bs, "J_Bip_%s_UpperArm" % side)
			var hand := _p(bs, "J_Bip_%s_Hand" % side)
			assert_gt(elbow.x * sgn, shoulder.x * sgn + 0.05 * k, "%s %s elbow out past the shoulder" % [body, side])
			for h in hands: assert_gt(elbow.x * sgn, (h as Vector3).x * sgn + 0.1 * k, "%s %s elbow wider than the hands" % [body, side])
			assert_between((elbow.y - hand.y) / k, -0.1, -0.01, "%s %s elbow a little below the wrist" % [body, side])
			# the forearm near level: rising toward the hands by under 25 degrees
			var fore := (hand - elbow).normalized()
			assert_lt(fore.y, sin(deg_to_rad(25.0)), "%s %s forearm near level" % [body, side])
			assert_gt(elbow.z, shoulder.z + 0.05 * k, "%s %s elbow forward of the shoulder: the arm rounds forward" % [body, side])
			# the forearm's underside at rest (where a sleeve hangs from) faces down, not forward nor up
			assert_lt((_turn(bs, "J_Bip_%s_LowerArm" % side) * Vector3.DOWN).y, -0.8, "%s %s sleeve side of the forearm down" % [body, side])
		# relaxed and straight: the shoulders, the spine, the neck and the head keep their rest
		for b in ["J_Bip_L_Shoulder", "J_Bip_R_Shoulder", "J_Bip_C_Spine", "J_Bip_C_Chest", "J_Bip_C_UpperChest", "J_Bip_C_Neck", "J_Bip_C_Head"]:
			var i := bs.find_bone(b)
			assert_almost_eq(Quaternion(bs.get_bone_pose(i).basis.orthonormalized()).angle_to(bs.get_bone_rest(i).basis.get_rotation_quaternion()),
				0.0, 0.01, "%s %s not raised nor bent" % [body, b])


## The skinned body's vertices in the skeleton's space as it is posed, each tagged with the bone that
## moves it most.
func _skinned(bs: Skeleton3D) -> Array:
	var out := []
	for mi in bs.get_parent().find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null or not (m.mesh is ArrayMesh): continue
		var mats: Array[Transform3D] = []; var names: Array[String] = []
		for b in m.skin.get_bind_count():
			var bi := m.skin.get_bind_bone(b)
			if bi == -1: bi = bs.find_bone(m.skin.get_bind_name(b))
			names.append(String(bs.get_bone_name(bi)))
			mats.append(bs.get_bone_global_pose(bi) * m.skin.get_bind_pose(b))
		for si in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bo = arr[Mesh.ARRAY_BONES]; var we = arr[Mesh.ARRAY_WEIGHTS]
			if bo == null or we == null: continue
			var per: int = bo.size() / vs.size()
			for vi in vs.size():
				var p := Vector3(); var top := ""; var topw := 0.0
				for j in per:
					var w: float = we[vi * per + j]
					if w <= 0.0: continue
					p += (mats[bo[vi * per + j]] * vs[vi]) * w
					if w > topw: topw = w; top = names[bo[vi * per + j]]
				out.append([p, top])
	return out


func test_salute_fist_touches_the_left_palm_and_no_finger_goes_through_it() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_true(R.pose_body(bs, "salute", self), body)
		var turn := _turn(bs, "J_Bip_L_Hand")
		var nrm := (turn * Vector3.DOWN).normalized(); var up := (turn * Vector3.RIGHT).normalized(); var across := nrm.cross(up)
		var lp := _palm(bs, "L")
		var palm := []; var fist := []
		for v in _skinned(bs):
			var top: String = v[1]
			if top == "J_Bip_L_Hand" or top in ["J_Bip_L_Index1", "J_Bip_L_Middle1", "J_Bip_L_Ring1", "J_Bip_L_Little1"]: palm.append(v[0] - lp)
			elif top == "J_Bip_R_Hand" or (top.begins_with("J_Bip_R_") and ["Index", "Middle", "Ring", "Little", "Thumb"].any(func(f): return top.contains(f))): fist.append(v[0] - lp)
		assert_gt(palm.size(), 100, "%s the left palm's skin found" % body)
		assert_gt(fist.size(), 300, "%s the fist's skin found" % body)
		# over each spot of the palm's footprint, its skin on the fist's side; the fist's skin must stay on
		# that side of it, and come close (it rests in the palm, not before it)
		var closest := INF; var through := 0
		for f in fist:
			var a: float = (f as Vector3).dot(up); var b: float = (f as Vector3).dot(across)
			var surf := -INF
			for q in palm:
				if absf((q as Vector3).dot(up) - a) < 0.008 * k and absf((q as Vector3).dot(across) - b) < 0.008 * k: surf = maxf(surf, (q as Vector3).dot(nrm))
			if surf == -INF: continue
			var gap: float = ((f as Vector3).dot(nrm) - surf) / k
			closest = minf(closest, gap)
			if gap < 0.0: through += 1
		assert_eq(through, 0, "%s no fist skin behind the left palm's skin" % body)
		assert_between(closest, 0.0, 0.006, "%s the fist touches the palm (closest %.4f k)" % [body, closest])
		# seen from the right side the fist stands before the left hand, not hidden behind it
		assert_lt(_fist(bs).x, lp.x - 0.01 * k, "%s the fist on the right of the left palm" % body)


func test_meditate_rests_each_hand_by_its_knee() -> void:
	for body in ["hombre", "mujer", "nino", "nina"]:
		var bs := _body(body)
		var k := bs.get_bone_global_rest(bs.find_bone("J_Bip_C_Head")).origin.y
		assert_true(R.pose_body(bs, "meditate", self), body)
		var hips := bs.get_bone_global_pose(bs.find_bone("J_Bip_C_Hips")).origin
		for side in ["L", "R"]:
			var hand := bs.get_bone_global_pose(bs.find_bone("J_Bip_%s_Hand" % side)).origin
			var elbow := bs.get_bone_global_pose(bs.find_bone("J_Bip_%s_LowerArm" % side)).origin
			var knee := bs.get_bone_global_pose(bs.find_bone("J_Bip_%s_LowerLeg" % side)).origin
			assert_lt(hand.y, elbow.y - 0.05 * k, "%s %s hand below its elbow" % [body, side])
			assert_gt(hand.z, hips.z + 0.08 * k, "%s %s hand forward, over the thigh" % [body, side])
			assert_lt(_palm(bs, side).distance_to(knee), 0.14 * k, "%s %s hand by its knee" % [body, side])
			assert_gt(hand.y, knee.y, "%s %s hand above the knee, resting on it" % [body, side])
			# a small roll (more spreads wide sleeves into stiff wings): the palm lies on the knee,
			# facing more down than to either side
			var palm := _turn(bs, "J_Bip_%s_Hand" % side) * Vector3.DOWN
			assert_lt(absf(palm.x), -palm.y, "%s %s palm more down than sideways" % [body, side])
			assert_lt(palm.y, -0.4, "%s %s palm still faces down" % [body, side])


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


func test_the_cached_library_outlives_the_node_it_was_first_asked_for() -> void:
	# start without a cached library, so the first pose below loads it
	if R._sources.has("ual1") and is_instance_valid(R._sources["ual1"]): (R._sources["ual1"] as Node).free()
	R._sources.erase("ual1")
	var first := Node.new(); add_child(first)
	var a := _body("hombre")
	assert_true(R.pose_body(a, "ual1:Idle_Loop@1", first))
	var lib: Node = R._sources["ual1"]
	first.queue_free()
	await wait_process_frames(2)
	assert_true(is_instance_valid(lib), "freeing the node it was asked for leaves the library")
	assert_true(lib.get_parent() == get_tree().root, "kept under the tree's root")
	var second := Node.new(); add_child(second); _made.append(second)
	var b := _body("hombre")
	assert_true(R.pose_body(b, "ual1:Idle_Loop@1", second), "the library is still there for the next one")
	assert_eq(R._sources["ual1"], lib, "the same one, not loaded again")
	assert_eq(_all_poses(b), _all_poses(a), "and it poses as before")
