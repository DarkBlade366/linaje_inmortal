class_name SwingBones
extends SkeletonModifier3D
## Helper bones that follow where a limb points but not how it rolls about itself, for loose
## garments: a wide sleeve hangs around the forearm and does not turn when the wrist turns.
## Each pair is [helper bone, limb bone, the limb's child that it points to]; the helper is posed
## at the limb's joint, turned from its rest only by the shortest swing to the limb's direction.
var pairs: Array = []
var _ids: Array = []


func setup() -> void:
	var sk := get_skeleton()
	_ids.clear()
	for p in pairs:
		_ids.append([sk.find_bone(p[0]), sk.find_bone(p[1]), sk.find_bone(p[2])])


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null: return
	for ids in _ids:
		var helper: int = ids[0]; var limb: int = ids[1]; var tip: int = ids[2]
		var rest := sk.get_bone_global_rest(limb)
		var rest_dir := (sk.get_bone_global_rest(tip).origin - rest.origin).normalized()
		var pose := sk.get_bone_global_pose(limb)
		var now_dir := (sk.get_bone_global_pose(tip).origin - pose.origin).normalized()
		var swing := Basis(Quaternion(rest_dir, now_dir)) if rest_dir.dot(now_dir) > -0.999 else Basis()
		sk.set_bone_global_pose(helper, Transform3D(swing * sk.get_bone_global_rest(helper).basis, pose.origin))
