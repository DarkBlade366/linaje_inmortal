extends RefCounted
## Poses a VRoid body: like one frame of a Quaternius animation (UAL1/UAL2, CC0), or in one of the
## poses made here that the libraries lack (sitting cross-legged to meditate, the fist in the palm).
##   pose_body(skel, "ual1:Sitting_Idle_Loop@0.5", world)   a frame, at that second
##   pose_body(skel, "meditate", world)                      a pose made here
## The two skeletons differ in their bones' names, lengths and rest axes: each mapped bone takes the
## turn its Quaternius bone made from its own T pose, in world space, on top of its own rest; the hips
## move as far as the Quaternius hips did, scaled to this body's hip height (a child moves less).

const MAP := {
	"pelvis": "J_Bip_C_Hips", "spine_01": "J_Bip_C_Spine", "spine_02": "J_Bip_C_Chest", "spine_03": "J_Bip_C_UpperChest",
	"neck_01": "J_Bip_C_Neck", "Head": "J_Bip_C_Head",
	"clavicle_l": "J_Bip_L_Shoulder", "upperarm_l": "J_Bip_L_UpperArm", "lowerarm_l": "J_Bip_L_LowerArm", "hand_l": "J_Bip_L_Hand",
	"clavicle_r": "J_Bip_R_Shoulder", "upperarm_r": "J_Bip_R_UpperArm", "lowerarm_r": "J_Bip_R_LowerArm", "hand_r": "J_Bip_R_Hand",
	"thigh_l": "J_Bip_L_UpperLeg", "calf_l": "J_Bip_L_LowerLeg", "foot_l": "J_Bip_L_Foot", "ball_l": "J_Bip_L_ToeBase",
	"thigh_r": "J_Bip_R_UpperLeg", "calf_r": "J_Bip_R_LowerLeg", "foot_r": "J_Bip_R_Foot", "ball_r": "J_Bip_R_ToeBase",
	"thumb_01_l": "J_Bip_L_Thumb1", "thumb_02_l": "J_Bip_L_Thumb2", "thumb_03_l": "J_Bip_L_Thumb3",
	"index_01_l": "J_Bip_L_Index1", "index_02_l": "J_Bip_L_Index2", "index_03_l": "J_Bip_L_Index3",
	"middle_01_l": "J_Bip_L_Middle1", "middle_02_l": "J_Bip_L_Middle2", "middle_03_l": "J_Bip_L_Middle3",
	"ring_01_l": "J_Bip_L_Ring1", "ring_02_l": "J_Bip_L_Ring2", "ring_03_l": "J_Bip_L_Ring3",
	"pinky_01_l": "J_Bip_L_Little1", "pinky_02_l": "J_Bip_L_Little2", "pinky_03_l": "J_Bip_L_Little3",
	"thumb_01_r": "J_Bip_R_Thumb1", "thumb_02_r": "J_Bip_R_Thumb2", "thumb_03_r": "J_Bip_R_Thumb3",
	"index_01_r": "J_Bip_R_Index1", "index_02_r": "J_Bip_R_Index2", "index_03_r": "J_Bip_R_Index3",
	"middle_01_r": "J_Bip_R_Middle1", "middle_02_r": "J_Bip_R_Middle2", "middle_03_r": "J_Bip_R_Middle3",
	"ring_01_r": "J_Bip_R_Ring1", "ring_02_r": "J_Bip_R_Ring2", "ring_03_r": "J_Bip_R_Ring3",
	"pinky_01_r": "J_Bip_R_Little1", "pinky_02_r": "J_Bip_R_Little2", "pinky_03_r": "J_Bip_R_Little3",
}

const UAL := {
	"ual1": "res://art_bases/quaternius/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb",
	"ual2": "res://art_bases/quaternius/ual2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb",
}

## The poses made here, for what the libraries lack. Each bone points along a direction in world space
## (the body faces +Z, its left is +X, Y is up); a bone not listed turns with its parent. hips_seat: the
## hips' height over the floor, as a share of their standing height (0 to sit on the floor).
const MADE := {
	# sitting cross-legged on the floor, back straight, the hands resting on the knees
	"meditate": {"hips_seat": 0.17, "dirs": {
		"J_Bip_L_UpperLeg": Vector3(0.8, -0.16, 0.55), "J_Bip_R_UpperLeg": Vector3(-0.8, -0.16, 0.55),
		"J_Bip_L_LowerLeg": Vector3(-0.97, -0.04, 0.12), "J_Bip_R_LowerLeg": Vector3(0.97, -0.1, 0.12),
		"J_Bip_L_UpperArm": Vector3(0.25, -0.93, 0.25), "J_Bip_R_UpperArm": Vector3(-0.25, -0.93, 0.25),
		"J_Bip_L_LowerArm": Vector3(0.45, -0.55, 0.7), "J_Bip_R_LowerArm": Vector3(-0.45, -0.55, 0.7),
	}},
	# standing, the right fist held in the left palm before the chest
	"salute": {"hips_seat": 1.0, "dirs": {
		"J_Bip_L_UpperArm": Vector3(0.3, -0.86, 0.42), "J_Bip_R_UpperArm": Vector3(-0.3, -0.86, 0.42),
		"J_Bip_L_LowerArm": Vector3(-0.8, 0.25, 0.55), "J_Bip_R_LowerArm": Vector3(0.8, 0.25, 0.55),
		"J_Bip_L_Hand": Vector3(-0.55, 0.5, 0.67), "J_Bip_R_Hand": Vector3(0.75, 0.0, 0.66),
	}},
}

static var _sources := {}


static func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


## A Quaternius library, loaded once and kept hidden in the world (its skeleton poses only in the tree).
static func _source(lib: String, world: Node) -> Node3D:
	if _sources.has(lib) and is_instance_valid(_sources[lib]): return _sources[lib]
	if not UAL.has(lib): push_error("no animation library %s" % lib); return null
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(UAL[lib]), st) != OK: push_error("cannot load %s" % UAL[lib]); return null
	var src := doc.generate_scene(st) as Node3D
	src.visible = false; world.add_child(src)
	_sources[lib] = src
	return src


## The mapped bones of the body in parent-first order.
static func _order(bs: Skeleton3D, bones: Array) -> Array:
	var order := bones.filter(func(b): return bs.find_bone(b) != -1)
	order.sort_custom(func(x, y): return bs.find_bone(x) < bs.find_bone(y))
	return order


## Each bone (parent-first) given its turn in world space from its rest: its pose becomes that turn on
## top of its rest, in its parent's frame as the parent is now posed.
static func _apply(bs: Skeleton3D, turns: Dictionary) -> void:
	var glob := {}
	for name in _order(bs, turns.keys()):
		var ti := bs.find_bone(name)
		var g: Basis = ((turns[name] as Basis) * bs.get_bone_global_rest(ti).basis).orthonormalized()
		var cur := bs.get_bone_parent(ti); var chain: Array[int] = []
		while cur != -1 and not glob.has(cur):
			chain.push_front(cur); cur = bs.get_bone_parent(cur)
		var pg: Basis = glob[cur] if cur != -1 else Basis()
		for c in chain: pg = pg * bs.get_bone_rest(c).basis
		glob[ti] = g
		bs.set_bone_pose_rotation(ti, (pg.inverse() * g).orthonormalized().get_rotation_quaternion())


## The hips moved by `shift` (world space, of a body whose hips stand `of_height` high) from their rest.
static func _hips(bs: Skeleton3D, shift: Vector3, of_height: float) -> void:
	var h := bs.find_bone("J_Bip_C_Hips")
	var own := bs.get_bone_global_rest(h).origin.y
	bs.set_bone_pose_position(h, bs.get_bone_rest(h).origin + shift * (own / of_height))


## Where a bone points at rest, in world space: to its child (the first one on the limb).
static func _rest_dir(bs: Skeleton3D, bone: int) -> Vector3:
	var kids := bs.get_bone_children(bone)
	var tip: Vector3
	if kids.is_empty(): tip = bs.get_bone_global_rest(bone).basis.y
	else:
		var best := kids[0]
		for k in kids:  # the limb goes on through the child farthest away (not a twist or a swinging bone)
			if bs.get_bone_global_rest(k).origin.distance_to(bs.get_bone_global_rest(bone).origin) > bs.get_bone_global_rest(best).origin.distance_to(bs.get_bone_global_rest(bone).origin): best = k
		tip = bs.get_bone_global_rest(best).origin - bs.get_bone_global_rest(bone).origin
	return tip.normalized()


## The turns of a pose made here: each listed bone the shortest turn from its rest direction to its own;
## a bone not listed keeps its parent's turn (it moves as one with it).
static func made_turns(bs: Skeleton3D, pose: String) -> Dictionary:
	var spec: Dictionary = MADE[pose]
	var turns := {}
	for i in bs.get_bone_count():
		var name := String(bs.get_bone_name(i))
		var par := bs.get_bone_parent(i)
		var inherited: Basis = turns.get(String(bs.get_bone_name(par)), Basis()) if par != -1 else Basis()
		if spec.dirs.has(name):
			turns[name] = Basis(Quaternion(_rest_dir(bs, i), (spec.dirs[name] as Vector3).normalized()))
		else:
			turns[name] = inherited
	return turns


## Poses the body as `pose` says (see the top). Returns false, leaving the body as it was, if the pose is
## not known or its library cannot be loaded.
static func pose_body(bs: Skeleton3D, pose: String, world: Node) -> bool:
	if MADE.has(pose):
		_apply(bs, made_turns(bs, pose))
		var h := bs.find_bone("J_Bip_C_Hips")
		var stand := bs.get_bone_global_rest(h).origin.y
		_hips(bs, Vector3(0, (MADE[pose].hips_seat - 1.0) * stand, 0), stand)
		return true
	var at := pose.split("@")
	var lib_anim := at[0].split(":")
	if lib_anim.size() != 2: push_error("pose %s: neither made here nor <lib>:<anim>[@<s>]" % pose); return false
	var src := _source(lib_anim[0], world)
	if src == null: return false
	var ss := _skel(src)
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	if not ap.has_animation(lib_anim[1]): push_error("no animation %s in %s" % [lib_anim[1], lib_anim[0]]); return false
	# read from the tracks, not from the playing skeleton: a skeleton takes its animated pose only
	# when it is next processed, and a pose asked for at once read the one before
	var ref := sampled(ss, ap.get_animation("A_TPose"), 0.0)
	var anim := ap.get_animation(lib_anim[1])
	var now := sampled(ss, anim, clampf(float(at[1]) if at.size() > 1 else 0.0, 0.0, anim.length))
	var turns := {}
	for b in MAP:
		var i := ss.find_bone(b)
		turns[MAP[b]] = (now[i] as Transform3D).basis * (ref[i] as Transform3D).basis.inverse()
	_apply(bs, turns)
	var pelvis := ss.find_bone("pelvis")
	_hips(bs, (now[pelvis] as Transform3D).origin - (ref[pelvis] as Transform3D).origin, (ref[pelvis] as Transform3D).origin.y)
	return true


## Every bone's pose in the skeleton's space at second t of the animation, from its tracks (a bone
## without a track keeps its rest).
static func sampled(ss: Skeleton3D, anim: Animation, t: float) -> Array:
	var local := []
	for i in ss.get_bone_count(): local.append(ss.get_bone_rest(i))
	for tr in anim.get_track_count():
		var i := ss.find_bone(anim.track_get_path(tr).get_concatenated_subnames())
		if i == -1: continue
		var x: Transform3D = local[i]
		match anim.track_get_type(tr):
			Animation.TYPE_ROTATION_3D:
				x.basis = Basis(anim.rotation_track_interpolate(tr, t)).scaled(x.basis.get_scale())
			Animation.TYPE_POSITION_3D:
				x.origin = anim.position_track_interpolate(tr, t)
			Animation.TYPE_SCALE_3D:
				x.basis = Basis(x.basis.get_rotation_quaternion()).scaled(anim.scale_track_interpolate(tr, t))
		local[i] = x
	var glob := []
	for i in ss.get_bone_count():
		var par := ss.get_bone_parent(i)
		glob.append(local[i] if par == -1 else (glob[par] as Transform3D) * (local[i] as Transform3D))
	return glob
