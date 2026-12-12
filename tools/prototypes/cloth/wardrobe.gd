extends SceneTree
## Dresses a base body in harvested pieces and photographs it standing still, from the front, at three
## quarters and from behind, after letting the swinging bones (sleeves, skirt flaps, sash ends, hair)
## settle under gravity.
##   godot --path . -s wardrobe.gd -- <out.png> <body.glb> <piece.glb> [piece.glb...]
## Each piece's .json (next to its .glb) says which bones swing and how.

var body_skel: Skeleton3D


func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(path, st)
	return doc.generate_scene(st) as Node3D


## The piece's mesh joins the body's skeleton, bound to its bones by name; the bones the body lacks
## (the piece's swinging bones) are added where the piece has them.
func _dress(piece: Node3D) -> Array:
	var made := []
	var ps := _skel(piece)
	for i in ps.get_bone_count():
		var nm := ps.get_bone_name(i)
		if body_skel.find_bone(nm) != -1: continue
		var j := body_skel.add_bone(nm)
		var par := ps.get_bone_parent(i)
		if par != -1: body_skel.set_bone_parent(j, body_skel.find_bone(ps.get_bone_name(par)))
		body_skel.set_bone_rest(j, ps.get_bone_rest(i)); body_skel.set_bone_pose(j, ps.get_bone_rest(i))
	for src in piece.find_children("*", "MeshInstance3D", true, false):
		var mi := src as MeshInstance3D
		var named := Skin.new()
		for b in mi.skin.get_bind_count():
			var nm := mi.skin.get_bind_name(b)
			if nm == &"": nm = ps.get_bone_name(mi.skin.get_bind_bone(b))
			named.add_named_bind(nm, mi.skin.get_bind_pose(b))
		var copy := mi.duplicate() as MeshInstance3D
		body_skel.add_child(copy); copy.skeleton = NodePath(".."); copy.skin = named
		made.append(copy)
	return made


## Every chain of swinging bones under one root: a chain runs down single children and a new one
## starts at every fork.
func _chains(root: int, out: Array) -> void:
	var start := root; var b := root
	while true:
		var kids := body_skel.get_bone_children(b)
		if kids.size() == 1: b = kids[0]; continue
		if b != start: out.append([start, b])
		for k in kids: _chains(k, out)
		return


func _springs(metas: Array) -> void:
	var sim := SpringBoneSimulator3D.new(); body_skel.add_child(sim)
	var settings := []
	for meta in metas:
		for s in meta.get("springs", []):
			var r := body_skel.find_bone(s.root)
			if r == -1: continue
			var ch := []; _chains(r, ch)
			for c in ch: settings.append([c, s])
	sim.set_setting_count(settings.size())
	for i in settings.size():
		var c: Array = settings[i][0]; var s: Dictionary = settings[i][1]
		sim.set_root_bone(i, c[0]); sim.set_end_bone(i, c[1])
		sim.set_extend_end_bone(i, true); sim.set_end_bone_length(i, 0.04)
		sim.set_stiffness(i, float(s.stiffness)); sim.set_drag(i, float(s.drag))
		sim.set_gravity(i, maxf(float(s.gravity), 0.05)); sim.set_radius(i, float(s.radius))
	# the body the swinging cloth and hair cannot pass through
	var limbs := [["J_Bip_C_Hips", 0.13, 0.30], ["J_Bip_C_Chest", 0.13, 0.32], ["J_Bip_C_Head", 0.10, 0.22],
		["J_Bip_L_UpperLeg", 0.08, 0.42], ["J_Bip_R_UpperLeg", 0.08, 0.42],
		["J_Bip_L_LowerLeg", 0.06, 0.42], ["J_Bip_R_LowerLeg", 0.06, 0.42],
		["J_Bip_L_UpperArm", 0.05, 0.28], ["J_Bip_R_UpperArm", 0.05, 0.28],
		["J_Bip_L_LowerArm", 0.045, 0.26], ["J_Bip_R_LowerArm", 0.045, 0.26]]
	for l in limbs:
		if body_skel.find_bone(l[0]) == -1: continue
		var cap := SpringBoneCollisionCapsule3D.new(); sim.add_child(cap)
		cap.set_bone_name(l[0]); cap.set_radius(l[1]); cap.set_height(l[2])
		cap.set_position_offset(Vector3(0, l[2] / 2.0 - l[1], 0))


## What a piece paints on the skin (a bodice, a necklace) is laid over the body's skin texture, and
## the body's own plain shoes go when the piece is a pair of shoes.
func _wear_on_skin(body: Node3D, metas: Array) -> void:
	var worn := []
	for meta in metas: worn.append_array(meta.nodes)
	var skin_mi: MeshInstance3D = null
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).name.begins_with("Body") and not worn.has(m): skin_mi = m
	if skin_mi == null: return
	var dir := ""
	for meta in metas: if meta.has("dir"): dir = meta.dir
	for si in skin_mi.mesh.get_surface_count():
		var mat := skin_mi.get_active_material(si) as BaseMaterial3D
		if mat == null: continue
		if "Shoes" in mat.resource_name:
			if metas.any(func(x): return x.kind == "shoes"):
				var hide := StandardMaterial3D.new(); hide.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hide.albedo_color = Color(0, 0, 0, 0); skin_mi.set_surface_override_material(si, hide)
			continue
		if not "Body_00_SKIN" in mat.resource_name: continue
		var paints := metas.filter(func(x): return x.has("paint"))
		if paints.is_empty(): continue
		var m2 := mat.duplicate() as BaseMaterial3D
		for slot in ["albedo_texture", "emission_texture"]:
			var t := m2.get(slot) as Texture2D
			if t == null: continue
			var img := t.get_image(); img.decompress(); img.convert(Image.FORMAT_RGBA8)
			for pm in paints:
				var ov := Image.load_from_file(String(pm.dir).path_join(pm.paint)); ov.convert(Image.FORMAT_RGBA8)
				if ov.get_size() != img.get_size(): ov.resize(img.get_width(), img.get_height())
				img.blend_rect(ov, Rect2i(Vector2i.ZERO, ov.get_size()), Vector2i.ZERO)
			m2.set(slot, ImageTexture.create_from_image(img))
		skin_mi.set_surface_override_material(si, m2)


## A worn face takes the place of the body's own, painted with the body's own face skin so face and
## neck stay the same colour; EXPR=<shape> sets an expression on whichever face shows.
func _wear_face(body: Node3D, metas: Array) -> void:
	var worn := []
	for meta in metas: worn.append_array(meta.nodes)
	var own: MeshInstance3D = null
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).name.begins_with("Face") and not worn.has(m): own = m
	var shown := own
	for meta in metas:
		if meta.kind != "face" or own == null: continue
		own.visible = false
		var skin_mat: Material = null
		for si in own.mesh.get_surface_count():
			var mt := own.get_active_material(si)
			if mt and "Face_00_SKIN" in mt.resource_name: skin_mat = mt
		for n in meta.nodes:
			var mi := n as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var mt := mi.get_active_material(si)
				if mt and "Face_00_SKIN" in mt.resource_name and skin_mat: mi.set_surface_override_material(si, skin_mat)
			shown = mi
	if shown and OS.has_environment("EXPR"):
		for e in OS.get_environment("EXPR").split(","):
			var i := shown.find_blend_shape_by_name(e)
			if i != -1: shown.set_blend_shape_value(i, 1.0)


func _arms_down() -> void:
	for side in ["L", "R"]:
		var i := body_skel.find_bone("J_Bip_%s_UpperArm" % side)
		body_skel.set_bone_pose_rotation(i, body_skel.get_bone_rest(i).basis.get_rotation_quaternion()
			* Quaternion(Vector3(0, 0, 1), deg_to_rad(-70 if side == "L" else 70)))
		var e := body_skel.find_bone("J_Bip_%s_LowerArm" % side)
		body_skel.set_bone_pose_rotation(e, body_skel.get_bone_rest(e).basis.get_rotation_quaternion()
			* Quaternion(Vector3(0, 1, 0), deg_to_rad(12 if side == "L" else -12)))


var world: Node3D
var view: SubViewport


## A body dressed in the given pieces, standing with its arms down and its swinging bones set up.
func _outfit(body_path: String, pieces: Array) -> Node3D:
	var body := _load(body_path); world.add_child(body); body_skel = _skel(body)
	var metas := []
	for p in pieces:
		var nodes := _dress(_load(p))
		var jp := (p as String).get_basename() + ".json"
		if FileAccess.file_exists(jp):
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(jp))
			meta.dir = (p as String).get_base_dir(); meta.nodes = nodes; metas.append(meta)
	_wear_on_skin(body, metas)
	_wear_face(body, metas)
	_arms_down()
	if not OS.has_environment("NO_SPRINGS"): _springs(metas)
	return body


## Points the camera at the whole body, the head (SHOT=head) or the feet (SHOT=feet), wherever this
## body has them: a child's head is lower than a man's.
func _frame(cam: Camera3D, shot: String) -> void:
	var y := func(bone: String) -> float:
		return (body_skel.global_transform * body_skel.get_bone_global_rest(body_skel.find_bone(bone))).origin.y
	var head: float = y.call("J_Bip_C_Head")
	match shot:
		"head": cam.size = 0.55; view.size = Vector2i(500, 600); cam.look_at_from_position(Vector3(0, head + 0.05, 6), Vector3(0, head + 0.05, 0))
		"feet": cam.size = 0.5; view.size = Vector2i(500, 400); cam.look_at_from_position(Vector3(0, 0.12, 6), Vector3(0, 0.12, 0))
		_: cam.size = head * 1.25; view.size = Vector2i(500, 900); cam.look_at_from_position(Vector3(0, head * 0.6, 6), Vector3(0, head * 0.6, 0))


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	view = SubViewport.new(); view.size = Vector2i(500, 900); view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(view)
	world = Node3D.new(); view.add_child(world)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.80, 0.83, 0.86); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1); e.ambient_light_energy = 0.6; env.environment = e; world.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 160, 0); world.add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.95
	world.add_child(cam); cam.look_at_from_position(Vector3(0, 0.82, 6), Vector3(0, 0.82, 0))
	# SHEET=1: <out dir> <body> <piece>...: each piece alone on the body, from the front, one picture each
	if OS.has_environment("SHEET"):
		for p in a.slice(2):
			var b := _outfit(a[1], [p])
			_frame(cam, OS.get_environment("SHOT"))
			for f in 40: await process_frame
			view.get_texture().get_image().save_png(out.path_join((p as String).get_file().get_basename() + ".png"))
			b.queue_free(); await process_frame
		quit(); return
	var body := _outfit(a[1], a.slice(2))
	if OS.has_environment("SHOT"):  # one picture from the front, framed as asked
		_frame(cam, OS.get_environment("SHOT"))
		for f in 40: await process_frame
		view.get_texture().get_image().save_png(out); quit(); return
	# three copies would need three skeletons; turning the one body and photographing it three times
	# is the same picture
	var shots: Array[Image] = []
	for yaw in [0.0, 40.0, 180.0]:
		body.rotation_degrees.y = yaw
		for f in 90: await process_frame
		shots.append(view.get_texture().get_image())
	var sheet := Image.create(1500, 900, false, shots[0].get_format())
	for k in 3: sheet.blit_rect(shots[k], Rect2i(0, 0, 500, 900), Vector2i(500 * k, 0))
	sheet.save_png(out)
	quit()
