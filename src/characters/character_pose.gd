extends RefCounted
## Bakes Quaternius UAL animations (CC0) into looping Animation resources for a
## VRoid body's skeleton. A port of tools/prototypes/cloth/retarget.gd, which
## poses a body like one frame of such an animation: here every frame of a loop
## is sampled the same way and kept as keys instead of set on a skeleton.
##
## The two skeletons differ in their bones' names, lengths and rest axes: each
## mapped bone takes the turn its Quaternius bone made from its own T pose, in
## the skeleton's space, on top of its own rest; the hips move as far as the
## Quaternius hips did, scaled to this body's hip height (a child moves less).
## Nothing here needs the scene tree: the source is read from its tracks.
##
## The UAL loops walk in place; ground_speed() measures how fast the feet that
## stand on the ground slide back, which is how fast the body must be moved for
## them not to slide.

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
## The pose every turn is measured from.
const T_POSE := "A_TPose"
const HIPS := "J_Bip_C_Hips"

## Each library read once: {names, parents, rests, anims}. Plain data, no nodes
## kept alive.
static var _sources := {}


## The same libraries as they ship in the game (tools/art/sync_people_art.sh).
const UAL_SHIPPED := {
	"ual1": "res://assets/animations/UAL1_Standard.glb",
	"ual2": "res://assets/animations/UAL2_Standard.glb",
}


## The library's file (a res:// path): its source when it is here, else the
## copy shipped with the game.
static func library_file(lib: String) -> String:
	var source: String = UAL.get(lib, "")
	if source.is_empty() or FileAccess.file_exists(source):
		return source
	return UAL_SHIPPED.get(lib, "")


## A Quaternius library's skeleton (bone names, parents, rests) and its
## animations, read once; {} if it cannot be read.
static func source(lib: String) -> Dictionary:
	if _sources.has(lib):
		return _sources[lib]
	if not UAL.has(lib):
		push_error("no animation library %s" % lib)
		return {}
	var path := library_file(lib)
	if not FileAccess.file_exists(path):
		push_error("animation library %s missing: %s" % [lib, path])
		return {}
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error("cannot load %s" % path)
		return {}
	var scene := doc.generate_scene(st)
	var ss := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ap := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var names := {}
	var parents := PackedInt32Array()
	var rests: Array[Transform3D] = []
	for i in ss.get_bone_count():
		names[String(ss.get_bone_name(i))] = i
		parents.append(ss.get_bone_parent(i))
		rests.append(ss.get_bone_rest(i))
	var anims := {}
	for a in ap.get_animation_list():
		anims[String(a)] = ap.get_animation(a)
	scene.free()
	var src := {"names": names, "parents": parents, "rests": rests, "anims": anims}
	_sources[lib] = src
	return src


## Every bone's pose in the source skeleton's space at second t of the
## animation, from its tracks (a bone without a track keeps its rest).
static func sampled(src: Dictionary, anim: Animation, t: float) -> Array[Transform3D]:
	var local: Array[Transform3D] = (src.rests as Array[Transform3D]).duplicate()
	var names: Dictionary = src.names
	for tr in anim.get_track_count():
		var i: int = names.get(String(anim.track_get_path(tr).get_concatenated_subnames()), -1)
		if i == -1:
			continue
		var x: Transform3D = local[i]
		match anim.track_get_type(tr):
			Animation.TYPE_ROTATION_3D:
				x.basis = Basis(anim.rotation_track_interpolate(tr, t)).scaled(x.basis.get_scale())
			Animation.TYPE_POSITION_3D:
				x.origin = anim.position_track_interpolate(tr, t)
			Animation.TYPE_SCALE_3D:
				x.basis = Basis(x.basis.get_rotation_quaternion()).scaled(anim.scale_track_interpolate(tr, t))
		local[i] = x
	var parents: PackedInt32Array = src.parents
	var glob: Array[Transform3D] = []
	for i in local.size():
		var par := parents[i]
		glob.append(local[i] if par == -1 else glob[par] * local[i])
	return glob


## The mapped bones of the body in parent-first order.
static func _order(bs: Skeleton3D, bones: Array) -> Array:
	var order := bones.filter(func(b: String) -> bool: return bs.find_bone(b) != -1)
	order.sort_custom(func(x: String, y: String) -> bool: return bs.find_bone(x) < bs.find_bone(y))
	return order


## Each bone (parent-first) given its turn in skeleton space from its rest: its
## pose rotation, that turn on top of its rest, in its parent's frame as the
## parent is posed. Returns bone index -> Quaternion (retarget.gd _apply,
## without setting them).
static func local_rotations(bs: Skeleton3D, turns: Dictionary) -> Dictionary:
	var glob := {}
	var out := {}
	for name: String in _order(bs, turns.keys()):
		var ti := bs.find_bone(name)
		var g: Basis = ((turns[name] as Basis) * bs.get_bone_global_rest(ti).basis).orthonormalized()
		var cur := bs.get_bone_parent(ti)
		var chain: Array[int] = []
		while cur != -1 and not glob.has(cur):
			chain.push_front(cur)
			cur = bs.get_bone_parent(cur)
		var pg: Basis = glob[cur] if cur != -1 else Basis()
		for c in chain:
			pg = pg * bs.get_bone_rest(c).basis
		glob[ti] = g
		out[ti] = (pg.inverse() * g).orthonormalized().get_rotation_quaternion()
	return out


## The hips' pose position when the source hips moved by shift from their T
## pose, the source hips standing of_height high (scaled to this body's hips).
static func hips_position(bs: Skeleton3D, shift: Vector3, of_height: float) -> Vector3:
	var h := bs.find_bone(HIPS)
	var own := bs.get_bone_global_rest(h).origin.y
	return bs.get_bone_rest(h).origin + shift * (own / of_height)


## Still poses made here, for what the libraries have none of: for each, the
## way each bone points (from its joint to its child's, in the skeleton's
## space: +y up, +z the body's front, +x its left) and how high the hips
## are, as a share of their standing height.
const POSES := {
	# Sitting cross-legged on the ground, back straight, hands on the knees.
	"meditate": {
		"hips": 0.21,
		"dirs": {
			"J_Bip_L_UpperLeg": Vector3(0.62, -0.12, 0.78), "J_Bip_R_UpperLeg": Vector3(-0.62, -0.12, 0.78),
			"J_Bip_L_LowerLeg": Vector3(-0.86, -0.02, -0.5), "J_Bip_R_LowerLeg": Vector3(0.86, 0.06, -0.5),
			"J_Bip_L_Foot": Vector3(-0.7, 0.1, 0.7), "J_Bip_R_Foot": Vector3(0.7, 0.1, 0.7),
			"J_Bip_L_UpperArm": Vector3(0.28, -0.88, 0.38), "J_Bip_R_UpperArm": Vector3(-0.28, -0.88, 0.38),
			"J_Bip_L_LowerArm": Vector3(0.22, -0.45, 0.86), "J_Bip_R_LowerArm": Vector3(-0.22, -0.45, 0.86),
			"J_Bip_L_Hand": Vector3(0.1, -0.5, 0.86), "J_Bip_R_Hand": Vector3(-0.1, -0.5, 0.86),
		},
	},
}
## The bone each posed bone points to.
const POSE_CHILD := {
	"UpperLeg": "LowerLeg", "LowerLeg": "Foot", "Foot": "ToeBase",
	"UpperArm": "LowerArm", "LowerArm": "Hand", "Hand": "Middle1",
}


## A still pose of POSES as a one-second loop for the body skeleton bs, or
## null if there is no such pose. Bones it does not name keep their rest.
static func still(bs: Skeleton3D, skel_path: String, pose: String) -> Animation:
	if not POSES.has(pose):
		push_error("no pose %s" % pose)
		return null
	var dirs: Dictionary = POSES[pose].dirs
	var turns := {}
	for bone: String in dirs:
		var bi := bs.find_bone(bone)
		var part := bone.get_slice("_", 3)
		var child := bs.find_bone(bone.replace(part, POSE_CHILD.get(part, "")))
		if bi == -1 or child == -1:
			continue
		var rest_dir := (bs.get_bone_global_rest(child).origin - bs.get_bone_global_rest(bi).origin).normalized()
		turns[bone] = Basis(Quaternion(rest_dir, (dirs[bone] as Vector3).normalized()))
	var rots := local_rotations(bs, turns)
	var out := Animation.new()
	out.length = 1.0
	out.loop_mode = Animation.LOOP_LINEAR
	for bi: int in rots:
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("%s:%s" % [skel_path, bs.get_bone_name(bi)]))
		out.rotation_track_insert_key(tr, 0.0, rots[bi])
		out.rotation_track_insert_key(tr, 1.0, rots[bi])
	var h := bs.find_bone(HIPS)
	var own := bs.get_bone_global_rest(h).origin.y
	var hips_tr := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hips_tr, NodePath("%s:%s" % [skel_path, HIPS]))
	var at := hips_position(bs, Vector3(0, (float(POSES[pose].hips) - 1.0) * own, 0), own)
	out.position_track_insert_key(hips_tr, 0.0, at)
	out.position_track_insert_key(hips_tr, 1.0, at)
	return out


## The source animation `anim` of library `lib` baked for the body skeleton bs,
## looping, sampled fps times a second. skel_path: the skeleton's path from the
## AnimationPlayer's root node. Null if the library or animation is missing.
static func bake(bs: Skeleton3D, skel_path: String, lib: String, anim: String, fps := 30.0) -> Animation:
	var src := source(lib)
	if src.is_empty():
		return null
	var anims: Dictionary = src.anims
	if not anims.has(anim) or not anims.has(T_POSE):
		push_error("no animation %s (or %s) in %s" % [anim, T_POSE, lib])
		return null
	var a: Animation = anims[anim]
	var names: Dictionary = src.names
	var ref := sampled(src, anims[T_POSE], 0.0)
	var pelvis: int = names["pelvis"]
	var out := Animation.new()
	out.length = a.length
	out.loop_mode = Animation.LOOP_LINEAR
	var tracks := {}
	for b: String in MAP:
		var bi := bs.find_bone(MAP[b])
		if bi == -1 or not names.has(b):
			continue
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("%s:%s" % [skel_path, MAP[b]]))
		tracks[bi] = tr
	var hips_tr := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hips_tr, NodePath("%s:%s" % [skel_path, HIPS]))
	var frames := maxi(1, roundi(a.length * fps))
	for f in frames + 1:
		var t := minf(a.length, f / fps)
		var now := sampled(src, a, t)
		var turns := {}
		for b: String in MAP:
			if names.has(b):
				turns[MAP[b]] = now[names[b]].basis * ref[names[b]].basis.inverse()
		var rots := local_rotations(bs, turns)
		for bi: int in tracks:
			out.rotation_track_insert_key(tracks[bi], t, rots[bi])
		out.position_track_insert_key(hips_tr, t,
			hips_position(bs, now[pelvis].origin - ref[pelvis].origin, ref[pelvis].origin.y))
	return out


## How fast a body playing the baked walk `anim` moves over the ground, in m/s
## (positive forward, +Z): at each moment the lower ankle stands on the ground
## and slides back as fast as the body must go forward. The median over the
## loop of that foot's backward speed, from the bones' positions worked out from
## the baked keys (the body's own leg lengths).
static func ground_speed(bs: Skeleton3D, anim: Animation, skel_path: String, fps := 30.0) -> float:
	var feet := [bs.find_bone("J_Bip_L_Foot"), bs.find_bone("J_Bip_R_Foot")]
	if feet.has(-1):
		return 0.0
	var steps := maxi(2, roundi(anim.length * fps))
	var dt := anim.length / steps
	var at: Array = []  # per moment: [left ankle, right ankle]
	for f in steps + 1:
		var glob := posed_globals(bs, anim, skel_path, f * dt)
		at.append([glob[feet[0]].origin, glob[feet[1]].origin])
	var speeds: Array[float] = []
	for f in steps:
		var lower := 0 if at[f][0].y <= at[f][1].y else 1
		var vz: float = ((at[f + 1][lower] as Vector3).z - (at[f][lower] as Vector3).z) / dt
		speeds.append(-vz)
	speeds.sort()
	return speeds[speeds.size() / 2]


## Every bone's place in the skeleton's space at second t of a baked animation
## (a bone without a track at its rest).
static func posed_globals(bs: Skeleton3D, anim: Animation, skel_path: String, t: float) -> Array[Transform3D]:
	var local: Array[Transform3D] = []
	for i in bs.get_bone_count():
		local.append(bs.get_bone_rest(i))
	for tr in anim.get_track_count():
		var path := anim.track_get_path(tr)
		if String(path.get_concatenated_names()) != skel_path:
			continue
		var i := bs.find_bone(path.get_concatenated_subnames())
		if i == -1:
			continue
		var x := local[i]
		match anim.track_get_type(tr):
			Animation.TYPE_ROTATION_3D:
				x.basis = Basis(anim.rotation_track_interpolate(tr, t))
			Animation.TYPE_POSITION_3D:
				x.origin = anim.position_track_interpolate(tr, t)
		local[i] = x
	var glob: Array[Transform3D] = []
	for i in local.size():
		var par := bs.get_bone_parent(i)
		glob.append(local[i] if par == -1 else glob[par] * local[i])
	return glob
