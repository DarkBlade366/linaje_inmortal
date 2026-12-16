class_name CharacterDresser
extends RefCounted
## Dresses the people CharacterDraw draws, for the game: a base body in the
## pieces the person wears, painted in the person's colours, standing with its
## arms down, its swinging bones (sleeves, skirt flaps, hair) set up, and able
## to walk and stand idle.
##
## A port of the packed path of tools/prototypes/cloth/wardrobe.gd (which stays
## the source of truth for the rules), made reusable: no SceneTree, everything
## that can be shared read once and kept (each .glb, texture and card, and the
## baked animations of each body).
##
##   var dresser := CharacterDresser.new("/abs/path/art_bases/generador/paquete_nuevo")
##   var node := dresser.dress(person)       # not in the tree yet
##   parent.add_child(node)
##   CharacterDresser.play(node, "walk")     # or "idle"
##   node.position += forward * CharacterDresser.walk_speed(node) * delta
##
## The body faces +Z. The animations walk in place: whoever moves the node
## moves it at walk_speed() (m/s) along +Z of the node for the feet not to
## slide. Pieces that cannot be found are left off and listed in the node's
## meta "missing" (and in a warning); the rest is dressed.
##
## The library's layout: bodies/<body>.glb + .json, <body>/<piece>.glb + .json,
## faces/*.png, textures/*.webp (tools/prototypes/cloth/pack_library.py).

const DYE := preload("res://src/characters/dye.gdshader")
const DYE_SHEER := preload("res://src/characters/dye_sheer.gdshader")
const TINT := preload("res://src/characters/tint.gdshader")
const POSE := preload("res://src/characters/character_pose.gd")

## the skin colour the base bodies are painted in; a character's skin is drawn as a share of it
const BASE_SKIN := Color8(250, 224, 204)
## The animations each dressed body can play: name -> [library, source animation].
## Every motion a body can play: [library, animation] from Quaternius's
## (CC0), or ["pose", name] for a still pose made here (CharacterPose.POSES).
const MOTIONS := {
	"walk": ["ual1", "Walk_Formal_Loop"], "idle": ["ual1", "Idle_Loop"],
	"carry": ["ual2", "Walk_Carry_Loop"], "talk": ["ual1", "Idle_Talking_Loop"],
	"crouch": ["ual1", "Crouch_Idle_Loop"], "kneel": ["ual1", "Fixing_Kneeling"],
	"harvest": ["ual2", "Farm_Harvest"], "water": ["ual2", "Farm_Watering"], "plant": ["ual2", "Farm_PlantSeed"],
	"arms": ["ual2", "Idle_FoldArms_Loop"], "meditate": ["pose", "meditate"],
}
const ANIM_FPS := 30.0
## The AnimationPlayer's name under the dressed node.
const PLAYER := "Motion"
## How many frames after it enters the tree the swinging starts over from the body's pose: the body
## takes its first animated pose then, and cloth left where the rest pose had it got caught.
const RESTART_FRAMES := 3

## the height of the man's head bone, which the collision capsules are sized for
const MAN_HEIGHT := 1.553
## The trunk's capsules: [bone, radius, height, sideways shift], upright from the bone (the trunk's
## bones point up). Sized for the man.
const TRUNK_CAPSULES := [["J_Bip_C_Hips", 0.10, 0.30, 0.05], ["J_Bip_C_Hips", 0.10, 0.30, -0.05],
	["J_Bip_C_Chest", 0.085, 0.32, 0.05], ["J_Bip_C_Chest", 0.085, 0.32, -0.05], ["J_Bip_C_Head", 0.10, 0.22, 0.0]]
## The limbs' capsules: [bone, the joint it reaches, radius for the man]; each runs from its joint to
## the next, as long as the body's own limb.
const LIMB_CAPSULES := [["J_Bip_L_UpperLeg", "J_Bip_L_LowerLeg", 0.08], ["J_Bip_R_UpperLeg", "J_Bip_R_LowerLeg", 0.08],
	["J_Bip_L_LowerLeg", "J_Bip_L_Foot", 0.06], ["J_Bip_R_LowerLeg", "J_Bip_R_Foot", 0.06],
	["J_Bip_L_UpperArm", "J_Bip_L_LowerArm", 0.05], ["J_Bip_R_UpperArm", "J_Bip_R_LowerArm", 0.05],
	["J_Bip_L_LowerArm", "J_Bip_L_Hand", 0.045], ["J_Bip_R_LowerArm", "J_Bip_R_Hand", 0.045]]

# the iris is painted so its lit lower half (texels lighter than this, sRGB) is the eye colour itself:
# its upper half lies in the lid's shadow and its pupil is dark
const IRIS_LIT := 0.25
const BROW_DARKER := 0.25
## how much lighter or darker than the skin a painted beard has to be to read on it
const BEARD_CONTRAST := 0.22
## how much darker the wrinkles are drawn on the darkest skin, on top of their shade of the skin; none
## on skins as light as WRINKLE_LIGHT or lighter, growing evenly down to WRINKLE_DARK (luminance, 0-1)
const WRINKLE_DARKER := 0.35
const WRINKLE_LIGHT := 0.75
const WRINKLE_DARK := 0.33

static var _light_cache := {}
## One dresser for each pack, shared by every screen that shows people, so the
## bodies, pieces and pictures are read once.
static var _shared := {}

var pack: String
## How many texture files were read, and how many .glb (bodies and pieces).
var texture_loads := 0
var scene_loads := 0
## Where bodies already baked are kept between runs (empty: none kept). A
## body is baked again when its file, the animations' file or the code that
## bakes them changes (body_key).
var cache_dir := "user://cache/bodies"
## How many bodies were read baked from the cache.
var cache_hits := 0

var _textures := {}
## body -> {scene: PackedScene, card: Dictionary, anims: AnimationLibrary, speed: float}
var _bodies := {}
## "<body>/<piece>" -> {bones: [[name, parent name, rest]], meshes: [{...}], meta: Dictionary} or {}
## when the piece is not in the library
var _pieces := {}
## "<body>|<pieces hiding skin>" -> the body's mesh without the hidden skin triangles
var _hidden_meshes := {}
# Pictures decoded ahead on other threads (prefetch), by path in the pack,
# waiting to become textures; and the task decoding them.
var _decoded := {}
var _prefetch_task := -1
var _prefetch_rels := PackedStringArray()
var _prefetch_images: Array = []


func _init(pack_dir: String) -> void:
	pack = pack_dir


## The dresser every screen shares for this pack.
static func shared(pack_dir: String) -> CharacterDresser:
	if not _shared.has(pack_dir):
		_shared[pack_dir] = CharacterDresser.new(pack_dir)
	return _shared[pack_dir]


## The body of the person dressed, painted and set to stand with its arms down, its swinging bones
## set up and an AnimationPlayer (PLAYER) holding "walk" and "idle". Not in the tree: the caller adds
## it. Null if the body itself is not in the library.
func dress(person: Dictionary) -> Node3D:
	var b := _body(String(person.body))
	if b.is_empty():
		return null
	var body := (b.scene as PackedScene).instantiate() as Node3D
	var skel := _skel(body)
	var metas: Array = []
	var missing: Array[String] = []
	for p in person.pieces:
		var piece := _piece(String(person.body), String(p))
		if piece.is_empty():
			missing.append(String(p))
			continue
		var meta: Dictionary = piece.meta.duplicate()
		meta.nodes = _wear(skel, piece, String(p))
		metas.append(meta)
	if not missing.is_empty():
		push_warning("%s: pieces not in %s: %s" % [person.body, pack, ", ".join(missing)])
	_wear_face(body, metas)
	_arms_down(skel)
	var sim := build_springs(skel, metas, _skel_height(body, skel) / MAN_HEIGHT)
	_paint_packed(body, metas, person, b.card.get("band_cover"))
	var settle := _Settle.new()
	settle.name = "Settle"
	settle.sim = sim
	body.add_child(settle)
	var ap := AnimationPlayer.new()
	ap.name = PLAYER
	body.add_child(ap)
	ap.add_animation_library(&"", b.anims)
	body.set_meta("body", person.body)
	body.set_meta("walk_speed", b.speed)
	body.set_meta("missing", missing)
	_keep_materials(body)
	return body


## The materials set on the body's meshes, held by the body itself, so they outlive the meshes when
## the body is freed (its children go first). Freed before the mesh drawing them, a material set on a
## mesh read from a .glb made the headless renderer report a null material on every free.
func _keep_materials(body: Node3D) -> void:
	var held: Array[Material] = []
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for si in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(si)
			if mat != null:
				held.append(mat)
	body.set_meta("materials", held)


## Plays one of MOTIONS ("walk", "idle") on a dressed body, looping, at its own speed.
static func play(node: Node, motion: String) -> void:
	var ap := node.get_node_or_null(PLAYER) as AnimationPlayer
	if ap == null or not ap.has_animation(motion):
		push_error("cannot play %s on %s" % [motion, node.name])
		return
	ap.play(motion)


## How fast a dressed body walking moves over the ground, m/s.
static func walk_speed(node: Node) -> float:
	return float(node.get_meta("walk_speed", 0.0))


## The walk speed of a body type (m/s), baking its animations if not yet done; 0 if unknown.
func body_walk_speed(body: String) -> float:
	var b := _body(body)
	return 0.0 if b.is_empty() else float(b.speed)


## Reads a body, its card and bakes its animations ahead of the first dress() (the first one of
## each body is slow otherwise). Returns false if the body is not in the library.
func warm(body: String) -> bool:
	return not _body(body).is_empty()


## How many textures are kept.
func texture_count() -> int:
	return _textures.size()


func _skel(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error("cannot load %s" % path)
		return null
	scene_loads += 1
	return doc.generate_scene(st) as Node3D


func _json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v == null:
		push_error("bad json %s" % path)
	return v


## A body read once: its scene, its card, its animations baked and its walk speed.
func _body(body: String) -> Dictionary:
	if _bodies.has(body):
		return _bodies[body]
	var path := pack.path_join("bodies/%s.glb" % body)
	if not FileAccess.file_exists(path):
		push_error("body %s not in %s" % [body, pack])
		return {}
	var card: Variant = _json(path.get_basename() + ".json")
	var kept := _cached_body(body, path)
	if not kept.is_empty():
		kept.card = card if card is Dictionary else {}
		_bodies[body] = kept
		return kept
	var node := _load_glb(path)
	if node == null:
		return {}
	var scene := PackedScene.new()
	scene.pack(node)
	var skel := _skel(node)
	var skel_path := String(node.get_path_to(skel))
	var lib := AnimationLibrary.new()
	var speed := 0.0
	for m: String in MOTIONS:
		var anim: Animation
		if MOTIONS[m][0] == "pose":
			anim = POSE.still(skel, skel_path, MOTIONS[m][1])
		else:
			anim = POSE.bake(skel, skel_path, MOTIONS[m][0], MOTIONS[m][1], ANIM_FPS)
		if anim == null:
			continue
		lib.add_animation(m, anim)
		if m == "walk":
			speed = POSE.ground_speed(skel, anim, skel_path, ANIM_FPS)
	node.free()
	var b := {"scene": scene, "card": card if card is Dictionary else {}, "anims": lib, "speed": speed}
	_bodies[body] = b
	_keep_body(body, path, b)
	return b


## What a baked body depends on: its file, the animations' file and the code
## baking it. Any change gives another key, so a body baked by older code or
## from an older file is never read.
func body_key(path: String) -> String:
	# Each file by its size and when it last changed: reading the big ones
	# whole to fingerprint them would cost about what baking does.
	var files := PackedStringArray([path])
	for m: String in MOTIONS:
		if MOTIONS[m][0] != "pose" and not files.has(POSE.library_file(MOTIONS[m][0])):
			files.append(POSE.library_file(MOTIONS[m][0]))
	var pose_code: Script = POSE
	files.append(pose_code.resource_path)
	files.append((get_script() as Script).resource_path)
	var parts := PackedStringArray([str(ANIM_FPS)])
	for f in files:
		parts.append("%s:%d:%d" % [f, FileAccess.get_size(f) if FileAccess.file_exists(f) else -1, FileAccess.get_modified_time(f)])
	return "|".join(parts).md5_text()


func _cache_paths(body: String, path: String) -> PackedStringArray:
	var key := body_key(path)
	return PackedStringArray([cache_dir.path_join("%s_%s.scn" % [body, key]), cache_dir.path_join("%s_%s.res" % [body, key])])


# The body as baked on an earlier run, or {}.
func _cached_body(body: String, path: String) -> Dictionary:
	if cache_dir.is_empty():
		return {}
	var files := _cache_paths(body, path)
	if not FileAccess.file_exists(files[0]) or not FileAccess.file_exists(files[1]):
		return {}
	var scene := ResourceLoader.load(files[0], "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var lib := ResourceLoader.load(files[1], "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	if scene == null or lib == null:
		return {}
	scene_loads += 1
	cache_hits += 1
	return {"scene": scene, "anims": lib, "speed": float(lib.get_meta("walk_speed", 0.0))}


# Keeps a baked body for the next runs, in place of any older one of it.
func _keep_body(body: String, path: String, b: Dictionary) -> void:
	if cache_dir.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(cache_dir)
	for old in DirAccess.get_files_at(cache_dir):
		if old.begins_with(body + "_"):
			DirAccess.remove_absolute(cache_dir.path_join(old))
	var files := _cache_paths(body, path)
	var lib: AnimationLibrary = b.anims
	lib.set_meta("walk_speed", b.speed)
	if ResourceSaver.save(b.scene, files[0], ResourceSaver.FLAG_COMPRESS) != OK \
			or ResourceSaver.save(lib, files[1], ResourceSaver.FLAG_COMPRESS) != OK:
		push_warning("could not keep the baked body %s in %s" % [body, cache_dir])


## A piece read once: the bones it brings, its meshes bound to bones by name, its card. {} when the
## piece is not in the library.
func _piece(body: String, piece: String) -> Dictionary:
	var key := body.path_join(piece)
	if _pieces.has(key):
		return _pieces[key]
	var path := pack.path_join(key + ".glb")
	var out := {}
	if FileAccess.file_exists(path):
		var node := _load_glb(path)
		if node != null:
			var ps := _skel(node)
			var bones := []
			for i in ps.get_bone_count():
				var par := ps.get_bone_parent(i)
				bones.append([ps.get_bone_name(i), ps.get_bone_name(par) if par != -1 else &"", ps.get_bone_rest(i)])
			var meshes := []
			for src in node.find_children("*", "MeshInstance3D", true, false):
				var mi := src as MeshInstance3D
				var named := Skin.new()
				for bi in mi.skin.get_bind_count():
					var nm := mi.skin.get_bind_name(bi)
					if nm == &"":
						nm = ps.get_bone_name(mi.skin.get_bind_bone(bi))
					named.add_named_bind(nm, mi.skin.get_bind_pose(bi))
				var overrides := []
				for si in mi.get_surface_override_material_count():
					overrides.append(mi.get_surface_override_material(si))
				meshes.append({"name": mi.name, "mesh": mi.mesh, "skin": named, "transform": mi.transform,
					"overrides": overrides})
			var card: Variant = _json(path.get_basename() + ".json")
			var meta: Dictionary = card if card is Dictionary else {}
			if meta.is_empty():
				push_warning("piece %s has no card: dressed, but not painted" % key)
			# the hidden skin triangles as a set, once
			var hide := {}
			for t in meta.get("hide_tris", []):
				hide[int(t)] = true
			meta.hide_set = hide
			meta.erase("hide_tris")
			meta.dir = path.get_base_dir()
			node.free()
			out = {"bones": bones, "meshes": meshes, "meta": meta}
	_pieces[key] = out
	return out


## The piece's meshes join the body's skeleton, bound to its bones by name; the bones the body lacks
## (the piece's swinging bones) are added where the piece has them.
func _wear(skel: Skeleton3D, piece: Dictionary, name: String) -> Array:
	for bone: Array in piece.bones:
		if skel.find_bone(bone[0]) != -1:
			continue
		var j := skel.add_bone(bone[0])
		if bone[1] != &"":
			skel.set_bone_parent(j, skel.find_bone(bone[1]))
		skel.set_bone_rest(j, bone[2])
		skel.set_bone_pose(j, bone[2])
	var made := []
	for m: Dictionary in piece.meshes:
		var mi := MeshInstance3D.new()
		mi.name = m.name
		mi.mesh = m.mesh
		mi.transform = m.transform
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = m.skin
		for si in (m.overrides as Array).size():
			mi.set_surface_override_material(si, m.overrides[si])
		mi.set_meta("piece", name)
		made.append(mi)
	return made


## Every chain of swinging bones under one root: a chain runs down single children and a new one
## starts at every fork.
static func chains(bs: Skeleton3D, root: int, out: Array) -> void:
	var start := root
	var b := root
	while true:
		var kids := bs.get_bone_children(b)
		if kids.size() == 1:
			b = kids[0]
			continue
		if b != start:
			out.append([start, b])
		for k in kids:
			chains(bs, k, out)
		return


## The swinging bones of the garments (metas: their cards) on the body's skeleton bs, under a simulator
## made for them; k: the body's height over the man's, for the body's capsules.
static func build_springs(bs: Skeleton3D, metas: Array, k: float) -> SpringBoneSimulator3D:
	var sim := SpringBoneSimulator3D.new()
	sim.name = "Springs"
	bs.add_child(sim)
	var settings := []
	for meta: Dictionary in metas:
		for s: Dictionary in meta.get("springs", []):
			# the bust is the body's own: letting it swing pushes it through the cloth over it
			if "Bust" in String(s.root):
				continue
			var r := bs.find_bone(s.root)
			if r == -1:
				continue
			hang_from_hips(bs, r)
			var ch := []
			chains(bs, r, ch)
			for c in ch:
				settings.append([c, s])
	sim.set_setting_count(settings.size())
	# a skirt's part hung from the knee meets only the floor; everything else meets the body and the
	# floor: a robe's flaps hang from the hips and, sitting, would go through the ground
	var ground := SpringBoneCollisionPlane3D.new()
	ground.name = "Floor"
	sim.add_child(ground)
	for i in settings.size():
		var c: Array = settings[i][0]
		var s: Dictionary = settings[i][1]
		if "Knee" in String(s.root):
			sim.set_enable_all_child_collisions(i, false)
			sim.set_collision_count(i, 1)
			sim.set_collision_path(i, 0, NodePath("Floor"))
		sim.set_root_bone(i, c[0])
		sim.set_end_bone(i, c[1])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_length(i, 0.04)
		sim.set_stiffness(i, float(s.stiffness))
		sim.set_drag(i, float(s.drag))
		sim.set_gravity(i, maxf(float(s.gravity), 0.05))
		sim.set_radius(i, float(s.radius))
	add_capsules(sim, bs, k)
	return sim


## The body's capsules under the simulator, their sizes times k (a body's height over the man's).
static func add_capsules(sim: SpringBoneSimulator3D, bs: Skeleton3D, k: float) -> void:
	for l: Array in TRUNK_CAPSULES:
		if bs.find_bone(l[0]) == -1:
			continue
		var cap := SpringBoneCollisionCapsule3D.new()
		sim.add_child(cap)
		var r: float = l[1] * k
		var h: float = l[2] * k
		cap.set_bone_name(l[0])
		cap.set_radius(r)
		cap.set_height(h)
		cap.set_position_offset(Vector3(l[3] * k, h / 2.0 - r, 0))
	for l: Array in LIMB_CAPSULES:
		var seg := limb_segment(bs, l[0], l[1])
		if seg == Vector3.ZERO:
			continue
		var cap := SpringBoneCollisionCapsule3D.new()
		sim.add_child(cap)
		var r: float = l[2] * k
		cap.set_bone_name(l[0])
		cap.set_radius(r)
		cap.set_height(seg.length() + 2.0 * r)
		cap.set_position_offset(seg / 2.0)
		cap.set_rotation_offset(Quaternion(Vector3.UP, seg.normalized()))


## A skirt's back and side flaps, which come hung from the thighs, hang from the hips instead (they
## stay where they were at rest); the front flaps and the parts hung from the knee keep their bones.
static func hang_from_hips(bs: Skeleton3D, bone: int) -> void:
	var hips := bs.find_bone("J_Bip_C_Hips")
	if hips == -1 or "Front" in String(bs.get_bone_name(bone)) or "Knee" in String(bs.get_bone_name(bone)):
		return
	# the skirt's own bone nearest the body: a flap may start under a bone that does not swing
	var top := bone
	while bs.get_bone_parent(top) != -1 and not String(bs.get_bone_name(bs.get_bone_parent(top))).begins_with("J_Bip_"):
		top = bs.get_bone_parent(top)
	var p := bs.get_bone_parent(top)
	if p == -1 or not String(bs.get_bone_name(p)).ends_with("UpperLeg"):
		return
	var at := bs.get_bone_global_rest(top)
	var local := bs.get_bone_global_rest(hips).affine_inverse() * at
	bs.set_bone_parent(top, hips)
	bs.set_bone_rest(top, local)
	bs.set_bone_pose(top, local)


## From a bone to the joint it reaches, in the bone's own space at rest (zero if the body lacks either).
static func limb_segment(bs: Skeleton3D, bone: String, joint: String) -> Vector3:
	var b := bs.find_bone(bone)
	var j := bs.find_bone(joint)
	if b == -1 or j == -1:
		return Vector3.ZERO
	var rb := bs.get_bone_global_rest(b)
	return rb.basis.inverse() * (bs.get_bone_global_rest(j).origin - rb.origin)


## The head bone's height, built from the nodes' own transforms (the body is not in the tree).
func _skel_height(body: Node3D, skel: Skeleton3D) -> float:
	var t := Transform3D()
	var n: Node = skel
	while n is Node3D:
		t = (n as Node3D).transform * t
		if n == body:
			break
		n = n.get_parent()
	return (t * skel.get_bone_global_rest(skel.find_bone("J_Bip_C_Head"))).origin.y


## A worn face takes the place of the body's own, painted with the body's own face skin so face and
## neck stay the same colour.
func _wear_face(body: Node3D, metas: Array) -> void:
	var worn := []
	for meta: Dictionary in metas:
		worn.append_array(meta.nodes)
	var own: MeshInstance3D = null
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).name.begins_with("Face") and not worn.has(m):
			own = m
	for meta: Dictionary in metas:
		if meta.get("kind", "") != "face" or own == null:
			continue
		own.visible = false
		var skin_mat: Material = null
		for si in own.mesh.get_surface_count():
			var mt := own.get_active_material(si)
			if mt and "Face_00_SKIN" in mt.resource_name:
				skin_mat = mt
		for n: MeshInstance3D in meta.nodes:
			for si in n.mesh.get_surface_count():
				var mt := n.get_active_material(si)
				if mt and "Face_00_SKIN" in mt.resource_name and skin_mat:
					n.set_surface_override_material(si, skin_mat)


## Standing with the arms down along the body, not out in the T pose.
func _arms_down(skel: Skeleton3D) -> void:
	for side: String in ["L", "R"]:
		var i := skel.find_bone("J_Bip_%s_UpperArm" % side)
		skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion()
			* Quaternion(Vector3(0, 0, 1), deg_to_rad(-70 if side == "L" else 70)))
		var e := skel.find_bone("J_Bip_%s_LowerArm" % side)
		skel.set_bone_pose_rotation(e, skel.get_bone_rest(e).basis.get_rotation_quaternion()
			* Quaternion(Vector3(0, 1, 0), deg_to_rad(12 if side == "L" else -12)))


static func _rgb(a: Array) -> Color:
	return Color8(int(a[0]), int(a[1]), int(a[2]))


## One texture per file for every character that uses it.
## The pictures dressing these looks will read (relative to the pack): the
## paints of their pieces, the skin painted under them, the band cover, the
## wrinkles and the beard.
func textures_for(looks: Array) -> PackedStringArray:
	var out := {}
	for look: Dictionary in looks:
		var body := String(look.get("body", ""))
		var body_card: Variant = _json(pack.path_join("bodies/%s.json" % body))
		if body_card is Dictionary and (body_card as Dictionary).get("band_cover") != null:
			out[String(body_card.band_cover)] = true
		for p in look.get("pieces", []):
			var card: Variant = _json(pack.path_join("%s/%s.json" % [body, p]))
			if not card is Dictionary:
				continue
			for paint: Dictionary in (card as Dictionary).get("paints", {}).values():
				if paint.has("texture"):
					out[String(paint.texture)] = true
			if (card as Dictionary).has("skin_paint"):
				out[String(card.skin_paint)] = true
		if int(look.get("age", 0)) > 0:
			out["faces/wrinkles_%d.png" % int(look.age)] = true
		if look.has("beard"):
			out["faces/beard_%s.png" % look.beard] = true
	return PackedStringArray(out.keys())


## Starts decoding these looks' pictures on other threads, all at once, so
## dressing them later only hands them to the screen. Decoding a picture is
## most of what dressing someone costs.
func prefetch(looks: Array) -> void:
	_finish_prefetch()
	var rels := PackedStringArray()
	for rel in textures_for(looks):
		if not _textures.has(rel) and not _decoded.has(rel):
			rels.append(rel)
	if rels.is_empty():
		return
	_prefetch_rels = rels
	_prefetch_images = []
	_prefetch_images.resize(rels.size())
	var images := _prefetch_images
	var dir := pack
	_prefetch_task = WorkerThreadPool.add_group_task(func(i: int) -> void:
		# Only files and pictures here: nothing of the screen's, so safe.
		var path := dir.path_join(rels[i])
		if not FileAccess.file_exists(path):
			return
		var img := read_image(path)
		if img != null:
			img.generate_mipmaps()
		images[i] = img, rels.size(), -1, false, "decode the people's pictures")


## A picture of the pack read from its bytes, so it reads the same from the
## project and from an exported game (where the file is kept as it is), or
## null when it cannot be read.
static func read_image(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	var ext := path.get_extension().to_lower()
	var read := ERR_FILE_UNRECOGNIZED
	match ext:
		"webp":
			read = img.load_webp_from_buffer(bytes)
		"png":
			read = img.load_png_from_buffer(bytes)
		"jpg", "jpeg":
			read = img.load_jpg_from_buffer(bytes)
	return img if read == OK and not img.is_empty() else null


## Whether pictures are still being decoded ahead.
func prefetching() -> bool:
	if _prefetch_task != -1 and WorkerThreadPool.is_group_task_completed(_prefetch_task):
		_finish_prefetch()
	return _prefetch_task != -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _prefetch_task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_prefetch_task)


func _finish_prefetch() -> void:
	if _prefetch_task == -1:
		return
	WorkerThreadPool.wait_for_group_task_completion(_prefetch_task)
	_prefetch_task = -1
	for i in _prefetch_rels.size():
		if _prefetch_images[i] != null:
			_decoded[_prefetch_rels[i]] = _prefetch_images[i]
	_prefetch_images = []
	_prefetch_rels = PackedStringArray()


func _texture(rel: String) -> Texture2D:
	if not _textures.has(rel):
		texture_loads += 1
		_finish_prefetch()
		if _decoded.has(rel):
			_textures[rel] = ImageTexture.create_from_image(_decoded[rel])
			_decoded.erase(rel)
			return _textures[rel]
		var img := read_image(pack.path_join(rel))
		if img == null:
			push_error("cannot read texture %s" % pack.path_join(rel))
			_textures[rel] = null
			return null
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


## Paints a packed body: hidden skin triangles, the band cover and the clothes painted on the skin as
## layers over it, each piece painted from its shared textures, the skin tinted, the face aged.
func _paint_packed(body: Node3D, metas: Array, person: Dictionary, band_cover: Variant) -> void:
	var colours: Dictionary = person.colours
	var worn := []
	for meta: Dictionary in metas:
		worn.append_array(meta.nodes)
	for meta: Dictionary in metas:
		var cols: Array = colours.get(meta.get("piece", ""), [])
		if cols.is_empty():
			cols = [[200, 200, 200]]
		var paints: Dictionary = meta.get("paints", {})
		for mi: MeshInstance3D in meta.nodes:
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				if mat == null:
					continue
				var paint: Dictionary = {}
				for mname: String in paints:
					if mname in mat.resource_name:
						paint = paints[mname]
				if paint.is_empty():
					continue
				var tex := _texture(paint.texture)
				if paint.get("keep", false):
					var km := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					km.albedo_texture = tex
					mi.set_surface_override_material(si, km)
					continue
				var sm := ShaderMaterial.new()
				sm.shader = DYE_SHEER if meta.get("sheer", false) else DYE
				sm.set_shader_parameter("dye_map", tex)
				for k in 3:
					sm.set_shader_parameter("colour_%d" % (k + 1), _rgb(cols[mini(k, cols.size() - 1)]))
				mi.set_surface_override_material(si, sm)
	var skin := _rgb(person.skin)
	# the skin texture's tone times this is the character's: above 1 for a skin paler than the texture's
	var mult := Color(skin.r / BASE_SKIN.r, skin.g / BASE_SKIN.g, skin.b / BASE_SKIN.b)
	var clothed := metas.any(func(x: Dictionary) -> bool: return x.get("kind", "") in ["tops", "onepiece"])
	var wears_shoes := metas.any(func(x: Dictionary) -> bool: return x.get("kind", "") == "shoes")
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if worn.has(mi):
			continue
		var hiding: Array = []
		if mi.name.begins_with("Body"):
			for meta: Dictionary in metas:
				if int(meta.get("skin_surface", -1)) != -1 and not (meta.hide_set as Dictionary).is_empty():
					hiding.append(meta)
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si) as BaseMaterial3D
			if mat == null:
				continue
			if "Shoes" in mat.resource_name and wears_shoes:
				var gone := StandardMaterial3D.new()
				gone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gone.albedo_color = Color(0, 0, 0, 0)
				mi.set_surface_override_material(si, gone)
				continue
			if "_SKIN" in mat.resource_name:
				var m2 := mat.duplicate() as BaseMaterial3D
				m2.albedo_color = mult
				if m2.emission_enabled:
					m2.emission = m2.emission * mult
				if "Body_00_SKIN" in mat.resource_name:
					var layers := []
					if clothed and band_cover != null:
						layers.append(_texture(String(band_cover)))
					for meta: Dictionary in metas:
						if meta.has("skin_paint"):
							layers.append(_texture(meta.skin_paint))
					var last: BaseMaterial3D = m2
					for k in layers.size():
						var l := _layer(m2, layers[k], k + 1)
						last.next_pass = l
						last = l
				# age and beard, painted on the face: wrinkles a shade of the skin, the beard a mask in the
				# hair's colour
				if "Face_00_SKIN" in mat.resource_name:
					var last: BaseMaterial3D = m2
					var age := int(person.get("age", 0))
					if age > 0:
						var l := _layer(m2, _texture("faces/wrinkles_%d.png" % age), 1)
						l.albedo_color = m2.albedo_color.darkened(wrinkle_darker(skin))
						last.next_pass = l
						last = l
					if person.has("beard"):
						var l := _layer(m2, _texture("faces/beard_%s.png" % person.beard), 2)
						l.albedo_color = beard_colour(_rgb(colours[person.pieces[0]][0]), skin)
						if l.emission_enabled:
							l.emission = l.albedo_color * 0.35
						last.next_pass = l
						last = l
				mi.set_surface_override_material(si, m2)
			else:
				_tint_face(mi, si, mat, person)
		if not hiding.is_empty():
			_skip_triangles(mi, String(person.body), hiding)
		if mi.name.begins_with("Face") and mi.visible:
			var e := mi.find_blend_shape_by_name(String(person.get("expression", "")))
			if e != -1:
				mi.set_blend_shape_value(e, 1.0)


## The colour a beard is painted on the face in: the hair's, unless it is about as light as the skin,
## then pushed away from the skin's lightness so the beard still reads.
static func beard_colour(hair: Color, skin: Color) -> Color:
	var lh := hair.get_luminance()
	var ls := skin.get_luminance()
	if absf(lh - ls) >= BEARD_CONTRAST:
		return hair
	var target := ls - BEARD_CONTRAST
	if (lh > ls and ls < 0.5) or target < 0.04:
		target = ls + BEARD_CONTRAST
	if lh < 0.01:
		return Color(target, target, target)
	var k := target / lh
	return Color(clampf(hair.r * k, 0.0, 1.0), clampf(hair.g * k, 0.0, 1.0), clampf(hair.b * k, 0.0, 1.0))


## How much the wrinkle layer is darkened on this skin: the same share darker on any skin all but
## vanished on a dark one.
static func wrinkle_darker(skin: Color) -> float:
	var t := (WRINKLE_LIGHT - skin.get_luminance()) / (WRINKLE_LIGHT - WRINKLE_DARK)
	return WRINKLE_DARKER * clampf(t, 0.0, 1.0)


## The iris in the eye colour, the eyebrows in the hair's: both unshaded, as VRoid draws the face.
## Returns false for any other material.
func _tint_face(mi: MeshInstance3D, si: int, mat: BaseMaterial3D, person: Dictionary) -> bool:
	if mat.albedo_texture == null:
		return false
	var colour: Color
	var above := 0.0
	if "EyeIris" in mat.resource_name:
		colour = _rgb(person.eyes)
		above = IRIS_LIT
	elif "FaceBrow" in mat.resource_name:
		# a little darker than the hair: in its very colour, fair and white brows vanished on pale skin
		colour = _rgb(person.colours[person.pieces[0]][0]).darkened(BROW_DARKER)
	else:
		return false
	var sm := ShaderMaterial.new()
	sm.shader = TINT
	sm.set_shader_parameter("tex", mat.albedo_texture)
	sm.set_shader_parameter("colour", colour)
	sm.set_shader_parameter("mean_light", mean_light(mat.albedo_texture, above))
	mi.set_surface_override_material(si, sm)
	return true


## The mean linear lightness of a texture's opaque texels (those lighter than above, in sRGB), which
## tint.gdshader paints exactly in its colour. Measured once per texture.
static func mean_light(tex: Texture2D, above := 0.0) -> float:
	var key := "%s:%s" % [tex.get_rid().get_id(), above]
	if _light_cache.has(key):
		return _light_cache[key]
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var total := 0.0
	var count := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a <= 0.5 or c.get_luminance() <= above:
				continue
			var l := c.srgb_to_linear()
			total += 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
			count += 1
	var mean := total / count if count > 0 else 0.5
	_light_cache[key] = mean
	return mean


## The body's skin surface without the triangles the worn garments hide (precompute_hide.gd numbered
## them). The mesh made is kept for every body of the same type hiding the same pieces' triangles.
func _skip_triangles(mi: MeshInstance3D, body: String, hiding: Array) -> void:
	var names := hiding.map(func(x: Dictionary) -> String: return String(x.get("piece", "")))
	names.sort()
	var key := "%s|%s" % [body, ",".join(names)]
	var overrides := []
	for k in mi.mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(k))
	if not _hidden_meshes.has(key):
		var hide := {}
		for meta: Dictionary in hiding:
			hide.merge(meta.hide_set)
		var mesh := ArrayMesh.new()
		for k in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(k)
			var mat := mi.mesh.surface_get_material(k)
			if mat and "Body_00_SKIN" in mat.resource_name:
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				var kept := PackedInt32Array()
				kept.resize(idx.size())
				var n := 0
				for t in idx.size() / 3:
					if hide.has(t):
						continue
					kept[n] = idx[3 * t]
					kept[n + 1] = idx[3 * t + 1]
					kept[n + 2] = idx[3 * t + 2]
					n += 3
				kept.resize(n)
				arr[Mesh.ARRAY_INDEX] = kept
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(k, mat)
		_hidden_meshes[key] = mesh
	mi.mesh = _hidden_meshes[key]
	for k in overrides.size():
		mi.set_surface_override_material(k, overrides[k])


## Starts the swinging over from the body's pose on its first frames in the tree, then goes.
class _Settle extends Node:
	var sim: SpringBoneSimulator3D
	var left := RESTART_FRAMES

	func _process(_delta: float) -> void:
		if left > 0 and is_instance_valid(sim):
			left -= 1
			sim.reset()
		else:
			queue_free()
