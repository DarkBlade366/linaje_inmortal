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
			# the bust is the body's own: letting it swing pushes it through the cloth over it
			if "Bust" in String(s.root): continue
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
	# the body the swinging cloth and hair cannot pass through, sized for the man and scaled to each body's
	# height (a child's is smaller). The trunk is wide and flat: two capsules side by side, not one round
	# one, which stood out in front of the chest and held the front locks of hair in the air
	var k := _skel_height() / MAN_HEIGHT
	var limbs := [["J_Bip_C_Hips", 0.10, 0.30, 0.05], ["J_Bip_C_Hips", 0.10, 0.30, -0.05],
		["J_Bip_C_Chest", 0.085, 0.32, 0.05], ["J_Bip_C_Chest", 0.085, 0.32, -0.05], ["J_Bip_C_Head", 0.10, 0.22, 0.0],
		["J_Bip_L_UpperLeg", 0.08, 0.42, 0.0], ["J_Bip_R_UpperLeg", 0.08, 0.42, 0.0],
		["J_Bip_L_LowerLeg", 0.06, 0.42, 0.0], ["J_Bip_R_LowerLeg", 0.06, 0.42, 0.0],
		["J_Bip_L_UpperArm", 0.05, 0.28, 0.0], ["J_Bip_R_UpperArm", 0.05, 0.28, 0.0],
		["J_Bip_L_LowerArm", 0.045, 0.26, 0.0], ["J_Bip_R_LowerArm", 0.045, 0.26, 0.0]]
	for l in limbs:
		if body_skel.find_bone(l[0]) == -1: continue
		var cap := SpringBoneCollisionCapsule3D.new(); sim.add_child(cap)
		var r: float = l[1] * k; var h: float = l[2] * k
		cap.set_bone_name(l[0]); cap.set_radius(r); cap.set_height(h)
		cap.set_position_offset(Vector3(l[3] * k, h / 2.0 - r, 0))


## the height of the man's head bone, which the collision capsules are sized for
const MAN_HEIGHT := 1.553


func _skel_height() -> float:
	var i := body_skel.find_bone("J_Bip_C_Head")
	# the skeleton's place built from its parents' own transforms: the body is not in the tree yet when
	# its springs are set up, and global_transform out of the tree is an error that returns nothing
	var t := Transform3D()
	var n: Node = body_skel
	while n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return (t * body_skel.get_bone_global_rest(i)).origin.y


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
		_hide_covered_skin(skin_mi, si, metas)
		var paints := metas.filter(func(x): return x.has("paint"))
		var clothed := metas.any(func(x): return x.kind in ["tops", "onepiece"])
		if paints.is_empty() and not clothed: continue
		var m2 := mat.duplicate() as BaseMaterial3D
		for slot in ["albedo_texture", "emission_texture"]:
			var t := m2.get(slot) as Texture2D
			if t == null: continue
			var img := t.get_image(); img.decompress(); img.convert(Image.FORMAT_RGBA8)
			if clothed: _skin_over_band(img)
			for pm in paints:
				var ov := Image.load_from_file(String(pm.dir).path_join(pm.paint)); ov.convert(Image.FORMAT_RGBA8)
				if ov.get_size() != img.get_size(): ov.resize(img.get_width(), img.get_height())
				img.blend_rect(ov, Rect2i(Vector2i.ZERO, ov.get_size()), Vector2i.ZERO)
			m2.set(slot, ImageTexture.create_from_image(img))
		skin_mi.set_surface_override_material(si, m2)


## The woman's base body has a dark band painted over the chest; under clothes it would show through
## any gap: it becomes plain skin, the colour of the skin around it.
func _skin_over_band(img: Image) -> void:
	var w := img.get_width(); var h := img.get_height()
	var skin_col := img.get_pixel(w / 2, h / 2)
	var lum := func(c: Color) -> float: return (c.r + c.g + c.b) / 3.0
	# the skin colour: the brightest of a few texels around the middle of the trunk's layout
	for p in [Vector2i(w / 4, h / 2), Vector2i(w / 2, h / 3), Vector2i(3 * w / 4, h / 2)]:
		var c := img.get_pixelv(p)
		if lum.call(c) > lum.call(skin_col): skin_col = c
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and lum.call(c) < 0.3: img.set_pixel(x, y, Color(skin_col, c.a))


## The trunk skin a garment covers (harvest.py lists it) goes, so where the garment was cut for another
## shape (a robe cut flat over a bust) no skin pokes through it.
func _hide_covered_skin(mi: MeshInstance3D, si: int, metas: Array) -> void:
	var hide := {}
	for meta in metas:
		for p in meta.get("hide_skin", []): hide[_key(Vector3(p[0], p[1], p[2]))] = true
	if hide.is_empty(): return
	var arr := mi.mesh.surface_get_arrays(si)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]; var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var n := int(hide.has(_key(pos[idx[t]]))) + int(hide.has(_key(pos[idx[t + 1]]))) + int(hide.has(_key(pos[idx[t + 2]])))
		if n >= 1: continue
		kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if OS.has_environment("DEBUG_HIDE"):
		var m := 0
		for v in pos: if hide.has(_key(v)): m += 1
		print("hide: ", hide.size(), " listed, ", m, " of ", pos.size(), " matched; first ", pos[0], " listed ", hide.keys()[0])
	if kept.size() == idx.size(): return
	arr[Mesh.ARRAY_INDEX] = kept
	var overrides := []
	for k in mi.mesh.get_surface_count(): overrides.append(mi.get_surface_override_material(k))
	var mesh := ArrayMesh.new()
	for k in mi.mesh.get_surface_count():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr if k == si else mi.mesh.surface_get_arrays(k))
		mesh.surface_set_material(k, mi.mesh.surface_get_material(k))
	mi.mesh = mesh
	for k in overrides.size(): mi.set_surface_override_material(k, overrides[k])


func _key(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))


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
var _last_metas: Array = []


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
	_last_metas = metas
	# a packed library paints the skin in _paint_packed, from precomputed layers
	if not OS.has_environment("PACK"): _wear_on_skin(body, metas)
	_wear_face(body, metas)
	_arms_down()
	if OS.has_environment("HIDE_BODY"):  # debugging: only the pieces show
		for m in body.find_children("*", "MeshInstance3D", true, false):
			var own := true
			for meta in metas: if meta.nodes.has(m): own = false
			if own: (m as MeshInstance3D).visible = false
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


const DYE := preload("res://tools/prototypes/cloth/dye.gdshader")
const RETARGET := preload("res://tools/prototypes/cloth/retarget.gd")
const TINT := preload("res://tools/prototypes/cloth/tint.gdshader")
const DYE_SHEER := preload("res://tools/prototypes/cloth/dye_sheer.gdshader")
## the skin colour the base bodies are painted in; a character's skin is drawn as a share of it
const BASE_SKIN := Color8(250, 224, 204)


func _rgb(a: Array) -> Color:
	return Color8(int(a[0]), int(a[1]), int(a[2]))


## Paints each worn piece from its dye maps in the character's colours, and its skin and eyes.
func _paint(body: Node3D, metas: Array, person: Dictionary, lib: String) -> void:
	var colours: Dictionary = person.colours
	for meta in metas:
		var dp := lib.path_join(person.body).path_join("dye").path_join(String(meta.piece) + "__dye.json")
		if not FileAccess.file_exists(dp) or not colours.has(meta.piece): continue
		var dye: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dp))
		var cols: Array = colours[meta.piece]
		for n in meta.nodes:
			var mi := n as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				if mat == null: continue
				var image := ""
				for mname in dye.materials:
					if String(mname) in mat.resource_name: image = dye.materials[mname]
				if image == "" or not dye.images.has(image) or dye.images[image].get("keep", false): continue
				var sm := ShaderMaterial.new(); sm.shader = DYE
				var img := Image.load_from_file(dp.get_base_dir().path_join(dye.images[image].dye))
				img.generate_mipmaps()
				sm.set_shader_parameter("dye_map", ImageTexture.create_from_image(img))
				for k in 3:
					sm.set_shader_parameter("colour_%d" % (k + 1), _rgb(cols[min(k, cols.size() - 1)]))
				mi.set_surface_override_material(si, sm)
	# skin: the body's and the face's skin take the character's tone; the eyes their colour
	var skin := _rgb(person.skin)
	# the skin texture's tone times this is the character's: above 1 for a skin paler than the texture's
	# (capped at 1, the porcelain skin came out the very same as the clear one)
	var mult := Color(skin.r / BASE_SKIN.r, skin.g / BASE_SKIN.g, skin.b / BASE_SKIN.b)
	var worn := []
	for meta in metas: worn.append_array(meta.nodes)
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if worn.has(mi): continue
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si) as BaseMaterial3D
			if mat == null: continue
			if "_SKIN" in mat.resource_name:
				var m2 := mat.duplicate() as BaseMaterial3D; m2.albedo_color = mult
				if m2.emission_enabled: m2.emission = m2.emission * mult
				mi.set_surface_override_material(si, m2)
			elif _tint_face(mi, si, mat, person): pass
		if mi.name.begins_with("Face") and mi.visible:
			var e := mi.find_blend_shape_by_name(person.expression)
			if e != -1: mi.set_blend_shape_value(e, 1.0)


# the iris is painted so its lit lower half (texels lighter than this, sRGB) is the eye colour itself:
# its upper half lies in the lid's shadow and its pupil is dark
const IRIS_LIT := 0.25
const BROW_DARKER := 0.25
static var _light_cache := {}


## The iris in the eye colour, the eyebrows in the hair's: both unshaded, as VRoid draws the face
## (KHR_materials_unlit). Returns false for any other material.
func _tint_face(mi: MeshInstance3D, si: int, mat: BaseMaterial3D, person: Dictionary) -> bool:
	if mat.albedo_texture == null: return false
	var colour: Color
	var above := 0.0
	if "EyeIris" in mat.resource_name:
		colour = _rgb(person.eyes); above = IRIS_LIT
	elif "FaceBrow" in mat.resource_name:
		# a little darker than the hair: in its very colour, fair and white brows vanished on pale skin
		colour = _rgb(person.colours[person.pieces[0]][0]).darkened(BROW_DARKER)
	else:
		return false
	var sm := ShaderMaterial.new(); sm.shader = TINT
	sm.set_shader_parameter("tex", mat.albedo_texture)
	sm.set_shader_parameter("colour", colour)
	sm.set_shader_parameter("mean_light", mean_light(mat.albedo_texture, above))
	mi.set_surface_override_material(si, sm)
	return true


## The mean linear lightness of a texture's opaque texels (those lighter than above, in sRGB), which
## tint.gdshader paints exactly in its colour. Measured once per texture.
static func mean_light(tex: Texture2D, above := 0.0) -> float:
	var key := "%s:%s" % [tex.get_rid().get_id(), above]
	if _light_cache.has(key): return _light_cache[key]
	var img := tex.get_image()
	if img.is_compressed(): img.decompress()
	var total := 0.0
	var count := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a <= 0.5 or c.get_luminance() <= above: continue
			var l := c.srgb_to_linear()
			total += 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
			count += 1
	var mean := total / count if count > 0 else 0.5
	_light_cache[key] = mean
	return mean


## --- Packed library (pack_library.py): what the game will ship --------------------------------

var _textures := {}
var dress_usec: Array = []
var paint_usec: Array = []
var skip_usec: Array = []
var load_count := 0


## One texture per file for every character that uses it.
func _texture(pack: String, rel: String) -> Texture2D:
	if not _textures.has(rel):
		load_count += 1
		var img := Image.load_from_file(pack.path_join(rel))
		img.generate_mipmaps()
		_textures[rel] = ImageTexture.create_from_image(img)
	return _textures[rel]


## A layer drawn over a material, on the same surface: the same shading, its own picture.
func _layer(base: BaseMaterial3D, tex: Texture2D, priority: int) -> BaseMaterial3D:
	var m := base.duplicate() as BaseMaterial3D
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = priority
	m.next_pass = null
	return m


## Dresses and paints a packed body: hidden skin triangles, the band cover and the clothes painted on
## the skin as layers over it, each piece painted from its shared textures, the skin tinted.
func _paint_packed(body: Node3D, metas: Array, person: Dictionary, pack: String, band_cover) -> void:
	var colours: Dictionary = person.colours
	var worn := []
	for meta in metas: worn.append_array(meta.nodes)
	for meta in metas:
		var cols: Array = colours.get(meta.piece, [[200, 200, 200]])
		var paints: Dictionary = meta.get("paints", {})
		for n in meta.nodes:
			var mi := n as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				if mat == null: continue
				var paint: Dictionary = {}
				for mname in paints:
					if String(mname) in mat.resource_name: paint = paints[mname]
				if paint.is_empty(): continue
				var tex := _texture(pack, paint.texture)
				if paint.get("keep", false):
					var km := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					km.albedo_texture = tex
					mi.set_surface_override_material(si, km)
					continue
				var sm := ShaderMaterial.new(); sm.shader = DYE_SHEER if meta.get("sheer", false) else DYE
				sm.set_shader_parameter("dye_map", tex)
				for k in 3:
					sm.set_shader_parameter("colour_%d" % (k + 1), _rgb(cols[min(k, cols.size() - 1)]))
				mi.set_surface_override_material(si, sm)
	var skin := _rgb(person.skin)
	# the skin texture's tone times this is the character's: above 1 for a skin paler than the texture's
	# (capped at 1, the porcelain skin came out the very same as the clear one)
	var mult := Color(skin.r / BASE_SKIN.r, skin.g / BASE_SKIN.g, skin.b / BASE_SKIN.b)
	var clothed := metas.any(func(x): return x.kind in ["tops", "onepiece"])
	var wears_shoes := metas.any(func(x): return x.kind == "shoes")
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if worn.has(mi): continue
		var hide := {}
		# NO_HIDE=1: no skin hidden under the clothes, to compare with how it looked before that rule
		for meta in (metas if not OS.has_environment("NO_HIDE") else []):
			if int(meta.get("skin_surface", -1)) != -1 and mi.name.begins_with("Body"):
				for t in meta.get("hide_tris", []): hide[int(t)] = true
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si) as BaseMaterial3D
			if mat == null: continue
			if "Shoes" in mat.resource_name and wears_shoes:
				var gone := StandardMaterial3D.new(); gone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gone.albedo_color = Color(0, 0, 0, 0); mi.set_surface_override_material(si, gone)
				continue
			if "_SKIN" in mat.resource_name:
				var m2 := mat.duplicate() as BaseMaterial3D; m2.albedo_color = mult
				if m2.emission_enabled: m2.emission = m2.emission * mult
				if "Body_00_SKIN" in mat.resource_name:
					var layers := []
					if clothed and band_cover != null: layers.append(_texture(pack, band_cover))
					for meta in metas:
						if meta.has("skin_paint"): layers.append(_texture(pack, meta.skin_paint))
					var last: BaseMaterial3D = m2
					for k in layers.size():
						var l := _layer(m2, layers[k], k + 1)
						last.next_pass = l; last = l
				# age and beard, painted on the face (paint_age.py): wrinkles a shade of the skin, the
				# beard a mask in the hair's colour
				if "Face_00_SKIN" in mat.resource_name:
					var last: BaseMaterial3D = m2
					var age := int(person.get("age", 0))
					if age > 0:
						var l := _layer(m2, _texture(pack, "faces/wrinkles_%d.png" % age), 1)
						last.next_pass = l; last = l
					if person.has("beard"):
						var l := _layer(m2, _texture(pack, "faces/beard_%s.png" % person.beard), 2)
						l.albedo_color = beard_colour(_rgb(colours[person.pieces[0]][0]), skin)
						if l.emission_enabled: l.emission = l.albedo_color * 0.35
						last.next_pass = l; last = l
				mi.set_surface_override_material(si, m2)
			elif _tint_face(mi, si, mat, person): pass
		# POKE_TEST paints the skin flat even when nothing is hidden (NO_HIDE), to compare
		if not hide.is_empty() or (OS.has_environment("POKE_TEST") and mi.name.begins_with("Body")):
			var ts := Time.get_ticks_usec()
			_skip_triangles(mi, hide)
			skip_usec.append(Time.get_ticks_usec() - ts)
		if mi.name.begins_with("Face") and mi.visible:
			var e := mi.find_blend_shape_by_name(person.expression)
			if e != -1: mi.set_blend_shape_value(e, 1.0)


## how much lighter or darker than the skin a painted beard has to be to read on it
const BEARD_CONTRAST := 0.22


## The colour a beard is painted on the face in: the hair's, unless it is about as light as the skin
## (black hair on dark skin, white hair on pale skin), then pushed away from the skin's lightness, darker,
## or lighter when the hair is lighter than a dark skin, so the beard still reads.
static func beard_colour(hair: Color, skin: Color) -> Color:
	var lh := hair.get_luminance(); var ls := skin.get_luminance()
	if absf(lh - ls) >= BEARD_CONTRAST: return hair
	var target := ls - BEARD_CONTRAST
	if (lh > ls and ls < 0.5) or target < 0.04: target = ls + BEARD_CONTRAST
	if lh < 0.01: return Color(target, target, target)
	var k := target / lh
	return Color(clampf(hair.r * k, 0.0, 1.0), clampf(hair.g * k, 0.0, 1.0), clampf(hair.b * k, 0.0, 1.0))


## POKE_TEST: the body's skin triangles that always show, from its card.
var _open_tris := {}


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c; return m


## The body's skin surface without the triangles a garment hides (precompute_hide.gd numbered them).
func _skip_triangles(mi: MeshInstance3D, hide: Dictionary) -> void:
	var overrides := []
	for k in mi.mesh.get_surface_count(): overrides.append(mi.get_surface_override_material(k))
	var mesh := ArrayMesh.new()
	# POKE_TEST: the skin that always shows (head, neck, hands) flat blue, the rest flat red, as a
	# surface of its own after the others, for poke_check.py
	var test_open: Array = []
	for k in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(k)
		var mat := mi.mesh.surface_get_material(k)
		if mat and "Body_00_SKIN" in mat.resource_name:
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array(); kept.resize(idx.size())
			var shown := PackedInt32Array()
			var n := 0
			for t in idx.size() / 3:
				if hide.has(t): continue
				if _open_tris.has(t):
					shown.append_array([idx[3 * t], idx[3 * t + 1], idx[3 * t + 2]]); continue
				kept[n] = idx[3 * t]; kept[n + 1] = idx[3 * t + 1]; kept[n + 2] = idx[3 * t + 2]; n += 3
			kept.resize(n)
			arr[Mesh.ARRAY_INDEX] = kept
			if not shown.is_empty():
				var arr2 := arr.duplicate(); arr2[Mesh.ARRAY_INDEX] = shown; test_open = arr2
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(k, mat)
	if not test_open.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, test_open)
	mi.mesh = mesh
	for k in overrides.size(): mi.set_surface_override_material(k, overrides[k])
	if not test_open.is_empty():
		for k in mesh.get_surface_count() - 1:
			var m0 := mesh.surface_get_material(k)
			if m0 and "Body_00_SKIN" in m0.resource_name: mi.set_surface_override_material(k, _flat(Color(1, 0, 0)))
		mi.set_surface_override_material(mesh.get_surface_count() - 1, _flat(Color(0, 0, 1)))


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
	# PEOPLE=<people.json> <out.png> <library dir> <bodies dir>: every drawn character dressed, painted
	# and photographed from the front, side by side with its number
	if OS.has_environment("PEOPLE"):
		var people: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PEOPLE")))
		var lib: String = a[1]; var bodies: String = a[2]
		var files := {"hombre": "hombredesnudo", "mujer": "mujerdesnuda", "nino": "ninodesnudo", "nina": "ninadesnuda"}
		var cols := 5; var cw := 300; var ch := 560
		if OS.has_environment("CELL"): cw = 500; ch = 900
		# SHOT=head or SHOT=feet: a close-up of each person instead of the whole body, at its own size
		var shot_kind := OS.get_environment("SHOT") if OS.has_environment("SHOT") else ""
		if shot_kind == "head": cw = 500; ch = 600
		elif shot_kind == "feet": cw = 500; ch = 400
		var yaws := [0.0]
		if OS.has_environment("YAWS"): yaws = Array(OS.get_environment("YAWS").split(",")).map(func(x): return float(x))
		if yaws.size() > 1: cols = yaws.size()
		var rows := ceili(people.size() * yaws.size() / float(cols))
		var sheet: Image = null
		for k in people.size():
			var person: Dictionary = people[k]
			var paths := []
			var packed := OS.has_environment("PACK")
			var root: String = OS.get_environment("PACK") if packed else lib
			for p in person.pieces: paths.append(root.path_join(person.body).path_join(String(p) + ".glb"))
			var t0 := Time.get_ticks_usec()
			var b: Node3D
			if packed:
				b = _outfit(root.path_join("bodies/%s.glb" % person.body), paths)
				var card: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("bodies/%s.json" % person.body)))
				_open_tris = {}
				if OS.has_environment("POKE_TEST"):
					for t in card.get("open_tris", []): _open_tris[int(t)] = true
				var t1 := Time.get_ticks_usec()
				_paint_packed(b, _last_metas, person, root, card.band_cover)
				paint_usec.append(Time.get_ticks_usec() - t1)
			else:
				b = _outfit(bodies.path_join(files[person.body] + ".glb"), paths)
				_paint(b, _last_metas, person, lib)
			dress_usec.append(Time.get_ticks_usec() - t0)
			# "pose": a frame of a Quaternius animation ("ual1:Sitting_Idle_Loop@0.5") or a pose made in
			# retarget.gd ("meditate", "salute"); without it the body stands with its arms down
			if person.get("pose", "") != "":
				# the first body enters the tree before the scene runs, and its skeleton, set up on the first
				# frame, goes back to its rest: a pose set before then was lost
				await process_frame
				if not RETARGET.pose_body(body_skel, person.pose, world):
					push_error("person %d: pose %s not set" % [k, person.pose])
			# the same framing for all, so children stand smaller beside grown-ups
			view.size = Vector2i(500, 900); cam.size = 1.95
			cam.look_at_from_position(Vector3(0, 0.86, 6), Vector3(0, 0.86, 0))
			if shot_kind != "": _frame(cam, shot_kind)
			var cam_base := cam.transform; var sun_base := sun.transform
			# YAWS=0,90,180: each person turned and photographed once per angle, in that many columns
			for j in yaws.size():
				# the camera and the light go round the body, which stands still: turning the body set its hair
				# and cloth swinging, and a side view caught long hair still flying out
				var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(-yaws[j])), Vector3.ZERO)
				cam.transform = turn * cam_base; sun.transform = turn * sun_base
				# FRAMES=<n>: how long the swinging bones get to settle (only the first view needs it)
				var frames := int(OS.get_environment("FRAMES")) if OS.has_environment("FRAMES") else 60
				for f in frames if j == 0 else 4: await process_frame
				var shot := view.get_texture().get_image()
				shot.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
				if sheet == null: sheet = Image.create(cols * cw, rows * ch, false, shot.get_format())
				var cell := k * yaws.size() + j
				sheet.blit_rect(shot, Rect2i(0, 0, cw, ch), Vector2i((cell % cols) * cw, (cell / cols) * ch))
			sun.transform = sun_base
			b.queue_free(); await process_frame
		sheet.save_png(out)
		dress_usec.sort()
		print("DRESS ms median ", dress_usec[dress_usec.size() / 2] / 1000.0, " max ", dress_usec[-1] / 1000.0)
		if not paint_usec.is_empty():
			paint_usec.sort()
			print("PAINT ms median ", paint_usec[paint_usec.size() / 2] / 1000.0, " max ", paint_usec[-1] / 1000.0)
			# NO_HIDE skips no triangles, so there may be no timing to show
			if not skip_usec.is_empty():
				skip_usec.sort()
				print("SKIP ms median ", skip_usec[skip_usec.size() / 2] / 1000.0, " n ", skip_usec.size(), " textures loaded ", load_count)
		quit(); return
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
