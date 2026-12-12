extends SceneTree
## Cloth test: dresses a VRoid body in a garment with cloth bones, simulates them with
## SpringBoneSimulator3D and leg/arm capsules, hides the skin the garment covers, and checks
## every frame of every animation that no covered skin comes out through the garment.
## Args: <body.glb> <garment.glb> <ual1.glb> <ual2.glb> <out_dir> <#color> <lib:anim>...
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

const TINT := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled, depth_draw_always;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color;
void fragment() {
	vec4 c = texture(tex, UV);
	float l = mix(0.72, c.r, c.a);
	ALBEDO = tint.rgb * clamp(0.35 + 0.85 * l, 0.0, 1.15);
	ALPHA = tint.a;
}
"""
const REACH := 0.45   # how far out from the skin a loose garment may hang and still hold it inside
const LIMB_SHARE := 0.8  # the share of a limb's skin that its capsule holds inside
const MASK_NEAR := 0.03   # under a sleeve, the upper arm skin this close to the cloth at rest is hidden
const TIGHT := 0.06   # the skin is hidden only where the garment sits this close to it
var bs: Skeleton3D
var body_mi: MeshInstance3D
var garments: Array[MeshInstance3D] = []
var covered: PackedInt32Array
var vbone: PackedInt32Array
var shape := ConcavePolygonShape3D.new()
var world: Node3D


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK: push_error("cannot load " + path)
	return doc.generate_scene(st) as Node3D


func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


## Adds the garment's own bones (cloth chains) to the body skeleton and puts the garment on it.
func _dress(garment: Node3D, color: Color) -> void:
	var ds := _skel(garment)
	for i in ds.get_bone_count():
		var nm := ds.get_bone_name(i)
		if bs.find_bone(nm) != -1: continue
		var j := bs.add_bone(nm)
		bs.set_bone_parent(j, bs.find_bone(ds.get_bone_name(ds.get_bone_parent(i))))
		bs.set_bone_rest(j, ds.get_bone_rest(i)); bs.set_bone_pose(j, ds.get_bone_rest(i))
	var src := garment.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var named := Skin.new()
	for b in src.skin.get_bind_count():
		var nm := src.skin.get_bind_name(b)
		if nm == &"": nm = ds.get_bone_name(src.skin.get_bind_bone(b))
		named.add_named_bind(nm, src.skin.get_bind_pose(b))
	var garment_mi := src.duplicate() as MeshInstance3D
	bs.add_child(garment_mi); garment_mi.skeleton = NodePath(".."); garment_mi.skin = named
	garments.append(garment_mi)
	# a garment made in VRoid keeps its own materials (its anime shading and textures)
	if OS.has_environment("KEEP_MATS"):
		# RETEX="a.png,b.png" and RETINT="#hex,#hex": each surface repainted with a plain cloth and dyed
		if OS.has_environment("RETEX"):
			var texs := OS.get_environment("RETEX").split(","); var tints := OS.get_environment("RETINT").split(",")
			for si in mini(texs.size(), garment_mi.mesh.get_surface_count()):
				var mt := (garment_mi.get_active_material(si) as BaseMaterial3D).duplicate() as BaseMaterial3D
				var tx := ImageTexture.create_from_image(Image.load_from_file(texs[si]))
				mt.albedo_texture = tx; mt.albedo_color = Color(tints[mini(si, tints.size() - 1)])
				if mt.emission_enabled: mt.emission_texture = null; mt.emission_enabled = false
				print("surface ", si, " shading ", mt.shading_mode, " transparency ", mt.transparency)
				garment_mi.set_surface_override_material(si, mt)
		return
	var sm := ShaderMaterial.new(); var sh := Shader.new(); sh.code = TINT; sm.shader = sh
	sm.set_shader_parameter("tex", (src.get_active_material(0) as BaseMaterial3D).albedo_texture)
	sm.set_shader_parameter("tint", color)
	garment_mi.material_override = sm


## The cloth: the skirt's chains sewn into a ring, pushed off the legs and the hips.
func _cloth() -> void:
	if OS.has_environment("NO_CLOTH"): return
	if bs.find_bone("x_SwingL_Upper") != -1:
		var sw = load("res://tools/prototypes/cloth/swing_bones.gd").new()
		for side in ["L", "R"]:
			sw.pairs.append(["x_Swing%s_Upper" % side, "J_Bip_%s_UpperArm" % side, "J_Bip_%s_LowerArm" % side])
			sw.pairs.append(["x_Swing%s_Lower" % side, "J_Bip_%s_LowerArm" % side, "J_Bip_%s_Hand" % side])
		bs.add_child(sw); sw.setup()
	var cc = load("res://tools/prototypes/cloth/cloth_chains.gd").new()
	# every capsule is as thick as the body's own limb there (measured on its skin), so the
	# same garment fits any body: a man, a woman, a child
	var limbs := [
		["J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg", 0.1], ["J_Bip_R_UpperLeg", "J_Bip_R_LowerLeg", 0.1],
		["J_Bip_L_LowerLeg", "J_Bip_L_Foot", 0.0], ["J_Bip_R_LowerLeg", "J_Bip_R_Foot", 0.0],
		# the foot from the heel (behind the ankle) to the toes
		["J_Bip_L_Foot", "J_Bip_L_ToeBase", -0.35], ["J_Bip_R_Foot", "J_Bip_R_ToeBase", -0.35],
		# and on past the ball of the foot to the tip of the shoe
		["J_Bip_L_ToeBase", "J_Bip_L_Foot", -0.6], ["J_Bip_R_ToeBase", "J_Bip_R_Foot", -0.6],
		["J_Bip_C_Hips", "J_Bip_C_Spine", 0.0],
		["J_Bip_L_Hand", "J_Bip_L_Middle1", 0.0], ["J_Bip_R_Hand", "J_Bip_R_Middle1", 0.0],
		# the arms, for when the hands reach down past the hips
		["J_Bip_L_UpperArm", "J_Bip_L_LowerArm", 0.0], ["J_Bip_R_UpperArm", "J_Bip_R_LowerArm", 0.0],
		["J_Bip_L_LowerArm", "J_Bip_L_Hand", 0.0], ["J_Bip_R_LowerArm", "J_Bip_R_Hand", 0.0],
	]
	cc.capsules = []
	for l in limbs: cc.capsules.append([l[0], l[1], _limb_radius(l[0], l[1]), l[2]])
	print("capsules ", cc.capsules.map(func(c): return "%s %.3f" % [c[0].trim_prefix("J_Bip_"), c[2]]))
	# the cloth between two chains is flat, so the skirt keeps a margin a round knee cannot poke through
	cc.point_radius = float(OS.get_environment("SKIRT_GAP")) if OS.has_environment("SKIRT_GAP") else 0.03
	cc.max_dist = float(OS.get_environment("SKIRT_MAX")) if OS.has_environment("SKIRT_MAX") else 0.12
	bs.add_child(cc); cc.setup()
	# the hanging part of each wide sleeve: chains along the arm, pushed off the arms, the body
	# and the legs, never sewn into a ring
	var body := [
		["J_Bip_L_UpperArm", "J_Bip_L_LowerArm", 0.0], ["J_Bip_R_UpperArm", "J_Bip_R_LowerArm", 0.0],
		["J_Bip_L_LowerArm", "J_Bip_L_Hand", 0.0], ["J_Bip_R_LowerArm", "J_Bip_R_Hand", 0.0],
		["J_Bip_C_Hips", "J_Bip_C_Spine", 0.0], ["J_Bip_C_Spine", "J_Bip_C_Chest", 0.0],
		["J_Bip_C_Chest", "J_Bip_C_UpperChest", 0.0], ["J_Bip_C_UpperChest", "J_Bip_C_Neck", 0.0],
		["J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg", 0.1], ["J_Bip_R_UpperLeg", "J_Bip_R_LowerLeg", 0.1],
	]
	for side in ["L", "R"]:
		if bs.find_bone("x_Sleeve%s_00_0" % side) == -1: continue
		var sl = load("res://tools/prototypes/cloth/cloth_chains.gd").new()
		sl.prefix = "x_Sleeve%s_" % side; sl.closed = true; sl.carry_legs = false
		sl.second_anchor = "x_Swing%s_Lower" % side; sl.bend_keep = 0.25; sl.gravity = 6.0; sl.point_radius = 0.02
		sl.capsules = []
		for l in body: sl.capsules.append([l[0], l[1], _limb_radius(l[0], l[1]), l[2]])
		sl.max_dist = float(OS.get_environment("SLEEVE_MAX")) if OS.has_environment("SLEEVE_MAX") else 0.14
		sl.under = cc
		sl.ring_hold = float(OS.get_environment("SLEEVE_HOLD")) if OS.has_environment("SLEEVE_HOLD") else 0.4
		bs.add_child(sl); sl.setup()


## How thick a limb is: most of the skin that its bone moves lies within this of the bone.
func _limb_radius(from: String, to: String) -> float:
	var a := bs.global_transform * bs.get_bone_global_rest(bs.find_bone(from)).origin
	var b := bs.global_transform * bs.get_bone_global_rest(bs.find_bone(to)).origin
	var vs: PackedVector3Array = (body_mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bi := bs.find_bone(from); var ds := PackedFloat32Array()
	for i in vs.size():
		if vbone[i] != bi: continue
		var v := body_mi.global_transform * vs[i]
		ds.append(v.distance_to(Geometry3D.get_closest_point_to_segment(v, a, b)))
	ds.sort()
	return ds[int(ds.size() * LIMB_SHARE)] if ds.size() else 0.05


## Skinned vertex positions and normals of a mesh instance, in world space.
func _posed(mi: MeshInstance3D) -> Array:
	var m := mi.bake_mesh_from_current_skeleton_pose()
	var arr := m.surface_get_arrays(0)
	var xf := mi.global_transform
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in vs.size():
		vs[i] = xf * vs[i]; ns[i] = (xf.basis * ns[i]).normalized()
	return [vs, ns, m]


## The garment's triangles in world space; with fitted_only, only those of the part that is
## fitted to the body (moved by the body's own bones, not by cloth chains).
func _garment_faces(fitted_only := false) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for garment_mi in garments: faces.append_array(_one_garment_faces(garment_mi, fitted_only))
	return faces


func _one_garment_faces(garment_mi: MeshInstance3D, fitted_only: bool) -> PackedVector3Array:
	var m := garment_mi.bake_mesh_from_current_skeleton_pose()
	var faces := PackedVector3Array()
	var xf := garment_mi.global_transform
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var free := {}
		if fitted_only:
			var src := garment_mi.mesh.surface_get_arrays(s)
			var bones: PackedInt32Array = src[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
			var per := ws.size() / vs.size()
			for v in vs.size():
				for k in per:
					if ws[v * per + k] > 0.0 and str(garment_mi.skin.get_bind_name(bones[v * per + k])).begins_with("x_"): free[v] = true
		for t in range(0, ix.size(), 3):
			if free.has(ix[t]) or free.has(ix[t + 1]) or free.has(ix[t + 2]): continue
			faces.append(xf * vs[ix[t]]); faces.append(xf * vs[ix[t + 1]]); faces.append(xf * vs[ix[t + 2]])
	return faces


## Which skin vertices of the body the garment covers: their outward ray meets it.
## A skin vertex is inside the garment when the garment stands both along its normal and
## straight out sideways from the body's axis: rays in both ways meet it. Returns the ones out.
func _ray_hits(vs: PackedVector3Array, ns: PackedVector3Array, idx: PackedInt32Array, reach := REACH, through_side := false) -> PackedInt32Array:
	var space := world.get_world_3d().direct_space_state
	var out := PackedInt32Array()
	var q := PhysicsRayQueryParameters3D.new(); q.hit_back_faces = true; q.hit_from_inside = true
	for i in idx:
		q.from = vs[i] + ns[i] * 0.002; q.to = vs[i] + ns[i] * reach
		if space.intersect_ray(q).is_empty():
			if not through_side or _cloth_below(space, q, vs[i]): out.append(i)
			continue
		# the second ray goes straight out from the vertex's own bone, so arms and legs count too
		var side := vs[i] - _bone_axis_point(vbone[i], vs[i])
		if side.length() < 0.01: continue
		side = side.normalized()
		q.from = vs[i] + side * 0.002; q.to = vs[i] + side * reach
		if space.intersect_ray(q).is_empty():
			if not through_side or _cloth_below(space, q, vs[i]): out.append(i)
	return out


## The skin vertices that went through the cloth: the cloth lies between them and the middle of
## their own limb (inside the body). Skin that only shows because a sleeve slid back or a hem
## lifted is not counted: that is the garment opening, not the body passing through it.
func _through(vs: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var space := world.get_world_3d().direct_space_state
	var out := PackedInt32Array()
	var q := PhysicsRayQueryParameters3D.new(); q.hit_back_faces = true; q.hit_from_inside = false
	for i in idx:
		var axis := _bone_axis_point(vbone[i], vs[i])
		var d := axis - vs[i]
		if d.length() < 0.01: continue
		q.from = vs[i] + d.normalized() * 0.003; q.to = axis
		if not space.intersect_ray(q).is_empty(): out.append(i)
	return out


## A leg that shows under the hem is fine; one with cloth still below it went out through the side.
func _cloth_below(space: PhysicsDirectSpaceState3D, q: PhysicsRayQueryParameters3D, v: Vector3) -> bool:
	q.from = v; q.to = v + Vector3.DOWN * 1.5
	return not space.intersect_ray(q).is_empty()


func _hide_covered() -> void:
	var p := _posed(body_mi)
	var vs: PackedVector3Array = p[0]; var ns: PackedVector3Array = p[1]
	var all := PackedInt32Array(); for i in vs.size(): all.append(i)
	var loose := {}; for i in _ray_hits(vs, ns, all): loose[i] = true
	# the skin is hidden only under the fitted part: under hanging cloth it may show when it moves
	shape.set_faces(_garment_faces(true))
	await physics_frame
	var free := _ray_hits(vs, ns, all, TIGHT)
	var is_free := {}; for i in free: is_free[i] = true
	# skin in a fold (the crotch, the back of a knee) may miss the rays: any skin that has a fitted
	# garment this close all around it is hidden as well
	var near := PhysicsShapeQueryParameters3D.new(); var ball := SphereShape3D.new(); ball.radius = 0.025
	near.shape = ball
	var sp := world.get_world_3d().direct_space_state
	for i in free:
		near.transform = Transform3D(Basis(), vs[i])
		if not sp.intersect_shape(near, 1).is_empty(): is_free.erase(i)
	shape.set_faces(_garment_faces())
	await physics_frame
	# body mask: the upper arm and the shoulder are always under the top of a sleeve that starts
	# there, so the skin that any garment lies this close to is hidden (a twisting arm would
	# otherwise poke its skin through the seam)
	ball.radius = MASK_NEAR
	for i in is_free.keys():
		var bn := bs.get_bone_name(vbone[i])
		if not ("UpperArm" in bn or "Shoulder" in bn): continue
		near.transform = Transform3D(Basis(), vs[i])
		if not sp.intersect_shape(near, 1).is_empty(): is_free.erase(i)
	free = PackedInt32Array(is_free.keys())
	# held inside: the garment closes all around it (not just a chin above a collar)
	covered = PackedInt32Array()
	var space := world.get_world_3d().direct_space_state
	# skin hidden under the fitted part cannot show, so only the visible skin is watched
	# every skin vertex that stays visible is watched, except the hands' (they rest on the cloth)
	for i in all:
		if not is_free.has(i): continue
		var bn := bs.get_bone_name(vbone[i])
		if "Hand" in bn or "Thumb" in bn or "Index" in bn or "Middle" in bn or "Ring" in bn or "Little" in bn: continue
		covered.append(i)
	var hidden := 0
	# rebuild the skin surface without the triangles whose three corners are covered
	var mesh := body_mi.mesh as ArrayMesh
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var mat := body_mi.get_active_material(s)
		if s == 0:
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]; var keep := PackedInt32Array()
			for t in range(0, ix.size(), 3):
				if is_free.has(ix[t]) or is_free.has(ix[t + 1]) or is_free.has(ix[t + 2]):
					keep.append(ix[t]); keep.append(ix[t + 1]); keep.append(ix[t + 2])
			arr[Mesh.ARRAY_INDEX] = keep
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var vs2: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if w.size() == vs2.size() * 8 else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		out.surface_set_material(s, mat)
	body_mi.mesh = out
	print("skin vertices hidden (tight): %d, held inside the garment: %d, of %d" % [all.size() - free.size(), covered.size(), vs.size()])


func _bake_anims(src: Node3D, names: Array, lib: AnimationLibrary, tgt: Node3D) -> void:
	var ss := _skel(src)
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.play("A_TPose"); ap.seek(0.0, true); ap.advance(0)
	var sref := {}; var trest := {}
	for b in MAP:
		sref[b] = ss.get_bone_global_pose(ss.find_bone(b)); trest[b] = bs.get_bone_global_rest(bs.find_bone(MAP[b]))
	var s_hip_h: float = (sref["pelvis"] as Transform3D).origin.y
	var t_hip_h: float = (trest["pelvis"] as Transform3D).origin.y
	var order: Array = MAP.keys()
	order.sort_custom(func(x, y): return bs.find_bone(MAP[x]) < bs.find_bone(MAP[y]))
	for name in names:
		var sa := ap.get_animation(name)
		# only the loops loop: a move (sitting down, a strike) ends on its last pose and blends on
		var anim := Animation.new(); anim.length = sa.length
		anim.loop_mode = Animation.LOOP_LINEAR if name.ends_with("_Loop") else Animation.LOOP_NONE
		var tracks := {}
		for b in order:
			var tr := anim.add_track(Animation.TYPE_ROTATION_3D); anim.track_set_path(tr, NodePath("%s:%s" % [tgt.get_path_to(bs), MAP[b]])); tracks[b] = tr
		var hp := anim.add_track(Animation.TYPE_POSITION_3D); anim.track_set_path(hp, NodePath("%s:J_Bip_C_Hips" % tgt.get_path_to(bs)))
		ap.play(name)
		for f in int(ceil(sa.length * 30.0)) + 1:
			var t := minf(f / 30.0, sa.length)
			ap.seek(t, true); ap.advance(0)
			var glob := {}
			for b in order:
				var ti := bs.find_bone(MAP[b])
				var d: Basis = ss.get_bone_global_pose(ss.find_bone(b)).basis * (sref[b] as Transform3D).basis.inverse()
				var g: Basis = (d * (trest[b] as Transform3D).basis).orthonormalized()
				var cur := bs.get_bone_parent(ti); var chain: Array[int] = []
				while cur != -1 and not glob.has(cur):
					chain.push_front(cur); cur = bs.get_bone_parent(cur)
				var pg: Basis = glob[cur] if cur != -1 else Basis()
				for c in chain: pg = pg * bs.get_bone_rest(c).basis
				glob[ti] = g
				anim.rotation_track_insert_key(tracks[b], t, (pg.inverse() * g).orthonormalized().get_rotation_quaternion())
			var sh: Vector3 = ss.get_bone_global_pose(ss.find_bone("pelvis")).origin - (sref["pelvis"] as Transform3D).origin
			anim.position_track_insert_key(hp, t, bs.get_bone_rest(bs.find_bone("J_Bip_C_Hips")).origin + sh * (t_hip_h / s_hip_h))
		lib.add_animation(name, anim)


const WATCHED := ["J_Bip_C_Hips", "J_Bip_C_Head", "J_Bip_L_Hand", "J_Bip_R_Hand", "J_Bip_L_Foot", "J_Bip_R_Foot"]

## Where the watched bones and every cloth point are now, in world space.
func _watched_points() -> Array:
	var bones := PackedVector3Array()
	for b in WATCHED: bones.append(bs.global_transform * bs.get_bone_global_pose(bs.find_bone(b)).origin)
	var cloth := PackedVector3Array()
	for cc in bs.find_children("*", "SkeletonModifier3D", false, false).filter(func(m): return m.has_method("chain_count")):
		for c in cc.chain_count(): for q in cc.points(c): cloth.append(bs.global_transform * q)
	return [bones, cloth]


## A jump is a frame whose change of speed is far above the move's usual one: the body's
## (from the animation) and the cloth's (from the simulation) are told apart.
func _jumps(track: Array) -> String:
	var out := []
	for kind in 2:
		var acc := PackedFloat32Array()
		for t in range(1, track.size() - 1):
			var a: PackedVector3Array = track[t - 1][kind]; var b: PackedVector3Array = track[t][kind]; var c: PackedVector3Array = track[t + 1][kind]
			var m := 0.0; var who := 0
			for i in b.size():
				var v := (c[i] - 2.0 * b[i] + a[i]).length()
				if v > m: m = v; who = i
			acc.append(m)
			if kind == 0 and OS.has_environment("JUMP_DEBUG") and m > 0.15: print("JUMP frame %d %s %.3f" % [t, WATCHED[who], m])
		var sorted := acc.duplicate(); sorted.sort()
		var med := sorted[sorted.size() / 2] if sorted.size() else 0.0
		var top := 0.0; var at := 0
		for t in acc.size(): if acc[t] > top: top = acc[t]; at = t + 1
		out.append("%s jump %.3f m/f2 at frame %d (usual %.3f, x%.1f)" % [["body", "cloth"][kind], top, at, med, top / maxf(med, 1e-4)])
	return ", ".join(out)


## True when rays from v in eight directions around its bone all meet the garment.
func _surrounded(space: PhysicsDirectSpaceState3D, v: Vector3, b: int) -> bool:
	var axis := v - _bone_axis_point(b, v)
	var kids := bs.get_bone_children(b)
	var along := Vector3.UP
	if not kids.is_empty():
		along = (bs.global_transform * bs.get_bone_global_pose(kids[0]).origin - bs.global_transform * bs.get_bone_global_pose(b).origin).normalized()
	var u := along.cross(Vector3.FORWARD if absf(along.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var w := along.cross(u)
	var q := PhysicsRayQueryParameters3D.new(); q.hit_back_faces = true; q.hit_from_inside = true
	for k in 8:
		var d := (u * cos(k * TAU / 8) + w * sin(k * TAU / 8))
		q.from = v + d * 0.002; q.to = v + d * REACH
		if space.intersect_ray(q).is_empty(): return false
	return true


## The closest point to v on the segment from a bone to its first child, as posed now.
func _bone_axis_point(b: int, v: Vector3) -> Vector3:
	var h := bs.global_transform * bs.get_bone_global_pose(b).origin
	# the body's own next bone (a garment hangs its cloth bones off the hips too)
	var kids := Array(bs.get_bone_children(b)).filter(func(k: int) -> bool: return bs.get_bone_name(k).begins_with("J_Bip"))
	if kids.is_empty(): return h
	var t := bs.global_transform * bs.get_bone_global_pose(kids[0]).origin
	var d := t - h
	if d.length_squared() < 1e-8: return h
	return h + d * clampf((v - h).dot(d) / d.length_squared(), 0.0, 1.0)


## For each skin vertex, the skeleton bone that weighs most on it.
func _vertex_bones(arr: Array) -> PackedInt32Array:
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nv := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(); var n := ws.size() / nv
	var out := PackedInt32Array(); out.resize(nv)
	for i in nv:
		var best := 0
		for k in n: if ws[i * n + k] > ws[i * n + best]: best = k
		var bi := body_mi.skin.get_bind_bone(bones[i * n + best])
		out[i] = bi if bi >= 0 else bs.find_bone(body_mi.skin.get_bind_name(bones[i * n + best]))
	return out


func _main_bone(arr: Array, i: int) -> String:
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]; var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := ws.size() / (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var best := 0
	for k in n: if ws[i * n + k] > ws[i * n + best]: best = k
	return bs.get_bone_name(body_mi.skin.get_bind_bone(bones[i * n + best])) if body_mi.skin.get_bind_bone(bones[i * n + best]) >= 0 else str(body_mi.skin.get_bind_name(bones[i * n + best]))


func _init() -> void:
	Engine.physics_ticks_per_second = 30
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var view := SubViewport.new(); view.size = Vector2i(720, 720); view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	world = Node3D.new(); view.add_child(world)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.72, 0.78, 0.84)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(1, 1, 1); e.ambient_light_energy = 0.6; env.environment = e; world.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); world.add_child(sun)
	var tgt := _load(a[0]); world.add_child(tgt)
	bs = _skel(tgt)
	body_mi = bs.find_children("Body*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	var cols := a[5].split(",")
	for gi in a[1].split(",").size():
		_dress(_load(a[1].split(",")[gi]), Color(cols[mini(gi, cols.size() - 1)]))
	var cam := Camera3D.new(); cam.fov = 30.0; world.add_child(cam)
	var cam_pos := Vector3(2.2, 1.3, 3.6)
	if OS.has_environment("CAM"):
		var cp := OS.get_environment("CAM").split(","); cam_pos = Vector3(float(cp[0]), float(cp[1]), float(cp[2]))
	cam.look_at_from_position(cam_pos, Vector3(0, 0.8, 0))
	# the garment as a collision trimesh, for the covered-skin rays
	var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); shape.backface_collision = true
	cs.shape = shape; sb.add_child(cs); world.add_child(sb)
	await process_frame
	shape.set_faces(_garment_faces())
	await physics_frame
	vbone = _vertex_bones((body_mi.mesh as ArrayMesh).surface_get_arrays(0))
	await _hide_covered()
	var lib := AnimationLibrary.new()
	var by_src := {}
	for spec in a.slice(6):
		var parts := spec.split(":"); by_src.get_or_add(parts[0], []).append(parts[1])
	for k in by_src:
		var src := _load(a[2] if k == "ual1" else a[3]); world.add_child(src); src.visible = false
		_bake_anims(src, by_src[k], lib, tgt)
	var tap := AnimationPlayer.new(); tgt.add_child(tap); tap.add_animation_library("", lib)
	_cloth()
	var body_arr := (body_mi.mesh as ArrayMesh).surface_get_arrays(0)
	var report := []
	var frame := 0
	var seq := 0
	var labels := FileAccess.open("%s/labels.txt" % a[4], FileAccess.WRITE)
	for spec in a.slice(6):
		var name := spec.split(":")[1]
		# as in the game: a short blend into the move, and a looping move runs once before it counts
		tap.play(name, 0.25)
		var anim_len := lib.get_animation(name).length
		var frames := int(ceil(anim_len * 30.0))
		var lead := 8 + (frames if name.ends_with("_Loop") and not OS.has_environment("ONE_LOOP") else 0)
		var worst := 0; var worst_f := 0; var where := {}
		var track := []   # per frame: the watched bones' and the cloth's points, for the jumps
		for f in frames + lead:
			await process_frame
			# the whole run, blends included, as one sequence (for a continuous GIF)
			if seq % 2 == 0:
				view.get_texture().get_image().save_png("%s/seq_%04d.png" % [a[4], seq / 2])
				labels.store_line("%04d %s" % [seq / 2, name])
			seq += 1
			if f < lead: continue
			f -= lead - 20
			shape.set_faces(_garment_faces())
			await physics_frame
			var p := _posed(body_mi)
			track.append(_watched_points())
			var bad := _through(p[0], covered)
			if bad.size() > worst: worst = bad.size(); worst_f = f - 20
			for i in bad: where[_main_bone(body_arr, i)] = where.get(_main_bone(body_arr, i), 0) + 1
			if OS.has_environment("DEBUG_FRAME") and name == OS.get_environment("DEBUG_ANIM") and f - 20 == int(OS.get_environment("DEBUG_FRAME")):
				tap.pause(); var im := ImmediateMesh.new(); var dm := MeshInstance3D.new(); dm.mesh = im
				var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = Color.RED; mt.point_size = 5.0; mt.use_point_size = true
				im.surface_begin(Mesh.PRIMITIVE_POINTS, mt)
				for i in bad: im.surface_add_vertex(p[0][i])
				im.surface_end(); world.add_child(dm)
				var cc = bs.find_children("*", "SkeletonModifier3D", false, false).filter(func(m): return m.has_method("chain_count"))[0]
				var lm := StandardMaterial3D.new(); lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; lm.no_depth_test = true; lm.albedo_color = Color.YELLOW
				im.surface_begin(Mesh.PRIMITIVE_LINES, lm)
				for c in cc.chain_count():
					var pts: PackedVector3Array = cc.points(c)
					for k in range(1, pts.size()): im.surface_add_vertex(bs.global_transform * pts[k - 1]); im.surface_add_vertex(bs.global_transform * pts[k])
				im.surface_end()
				var km := StandardMaterial3D.new(); km.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; km.no_depth_test = true; km.albedo_color = Color.GREEN
				im.surface_begin(Mesh.PRIMITIVE_LINES, km)
				for cap in cc._posed_capsules(bs):
					im.surface_add_vertex(bs.global_transform * cap[0]); im.surface_add_vertex(bs.global_transform * cap[1])
				im.surface_end()
				print("DEBUG hipsrot ", bs.get_bone_global_pose(bs.find_bone("J_Bip_C_Hips")).basis.get_euler() * 57.3, " spinerot ", bs.get_bone_global_pose(bs.find_bone("J_Bip_C_Spine")).basis.get_euler() * 57.3, " chestrot ", bs.get_bone_global_pose(bs.find_bone("J_Bip_C_Chest")).basis.get_euler() * 57.3, " hips ", bs.get_bone_global_pose(bs.find_bone("J_Bip_C_Hips")).origin, " knee ", bs.get_bone_global_pose(bs.find_bone("J_Bip_L_LowerLeg")).origin, "\nrest15 ", cc._rest[15], "\nw15 ", cc._w[15], "\ntg15 ", cc._targets[15], "\npts15 ", cc.points(15))
				if OS.has_environment("DEBUG_HIDE"): garments[0].visible = false
				for side in [[Vector3(0, 1.0, 4.2), "a"], [Vector3(4.2, 1.0, 0.3), "b"], [Vector3(0.3, 1.0, -3.8), "c"]]:
					cam.look_at_from_position(side[0], Vector3(0, 0.75, 0))
					await process_frame; await process_frame
					view.get_texture().get_image().save_png("%s/debug_%s.png" % [a[4], side[1]])
				quit(); return
			if (f - 20) % 2 == 0:
				view.get_texture().get_image().save_png("%s/%s_%03d.png" % [a[4], name, (f - 20) / 2])
			frame += 1
		report.append("%s: frames %d, worst %d skin vertices through the cloth (frame %d) %s" % [name, frames, worst, worst_f, where])
		report.append("%s: %s" % [name, _jumps(track)])
	labels.close()
	for r in report: print("REPORT ", r)
	quit()
