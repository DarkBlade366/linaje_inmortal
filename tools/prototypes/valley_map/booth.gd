extends SceneTree
## Photo booth for one valley piece at a time: loads each .glb given, stands
## it on painted grass under the valley's light and photographs it from the
## map's angle (as the phone shows it) and from around.
## Run:  godot --path . -s tools/prototypes/valley_map/booth.gd -- <out_dir> <a.glb> [<b.glb> ...]

const LOOK := preload("res://tools/prototypes/valley_map/look.gd")
const GRASS := "res://art_bases/map/tex_grass.jpeg"
const MAP_PITCH := 50.0
## name, size, yaw (0 = in front), pitch, distance, height looked at,
## optional point looked at (Blender plan x, y). One list per piece, picked by
## the start of the .glb's name.
const MANNEQUIN := "res://art_bases/quaternius/ual1/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
const SHOTS := {
	"hall": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 34.0, 2.0],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 20.0, 3.0],
		["2_tres_cuartos", Vector2i(1280, 960), -38.0, 22.0, 30.0, 3.6],
		["3_frente", Vector2i(1280, 960), 0.0, 5.0, 25.0, 3.8],
		["4_lado", Vector2i(1280, 960), 90.0, 16.0, 28.0, 3.6],
		["5_detras", Vector2i(1280, 960), 145.0, 30.0, 30.0, 3.0],
		["6_esquina", Vector2i(1280, 960), -40.0, 12.0, 9.0, 5.4, Vector2(-4.5, -4.5)],
		["7_puerta", Vector2i(1280, 960), -12.0, 8.0, 8.0, 2.6, Vector2(0, -3.5)],
	],
	"store": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 30.0, 1.5],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 18.0, 2.0],
		["2_tres_cuartos", Vector2i(1280, 960), -38.0, 22.0, 17.0, 2.2],
		["3_frente", Vector2i(1280, 960), 0.0, 5.0, 15.0, 2.2],
		["4_lado", Vector2i(1280, 960), 90.0, 14.0, 16.0, 2.2],
		["5_detras", Vector2i(1280, 960), 145.0, 26.0, 18.0, 2.0],
		["6_puerta", Vector2i(1280, 960), -15.0, 10.0, 6.0, 1.8, Vector2(0, -2.4)],
		["7_cosas", Vector2i(1280, 960), -40.0, 30.0, 8.0, 0.6, Vector2(0, -3.0)],
	],
	"vein": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 32.0, 1.5],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 20.0, 2.0],
		["2_tres_cuartos", Vector2i(1280, 960), -35.0, 20.0, 19.0, 2.0],
		["3_frente", Vector2i(1280, 960), 0.0, 6.0, 17.0, 2.2],
		["4_lado", Vector2i(1280, 960), 80.0, 14.0, 18.0, 2.0],
		["5_detras", Vector2i(1280, 960), 150.0, 30.0, 22.0, 2.0],
		["6_boca", Vector2i(1280, 960), -15.0, 10.0, 7.0, 1.4, Vector2(-0.8, -0.6)],
		["7_cosas", Vector2i(1280, 960), -40.0, 30.0, 9.0, 0.6, Vector2(1.2, -2.6)],
	],
	"fields": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 34.0, 1.5],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 22.0, 1.5],
		["2_tres_cuartos", Vector2i(1280, 960), -35.0, 30.0, 20.0, 1.2, Vector2(0.0, 0.8)],
		["3_frente", Vector2i(1280, 960), 0.0, 12.0, 18.0, 1.4, Vector2(0.0, 0.8)],
		["4_lado", Vector2i(1280, 960), 80.0, 18.0, 19.0, 1.4, Vector2(0.0, 1.5)],
		["5_detras", Vector2i(1280, 960), 160.0, 32.0, 21.0, 1.6, Vector2(0.0, 1.5)],
		["6_bancal", Vector2i(1280, 960), -20.0, 28.0, 7.0, 0.9, Vector2(-0.6, -1.3)],
		["7_cosas", Vector2i(1280, 960), -40.0, 25.0, 8.0, 1.6, Vector2(4.2, 1.6)],
		["8_manantial", Vector2i(1280, 960), -10.0, 22.0, 9.0, 1.8, Vector2(-0.8, 5.6)],
	],
	"meditation": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 30.0, 1.0, Vector2(0.0, 1.0)],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 19.0, 1.0, Vector2(0.0, 1.0)],
		["2_tres_cuartos", Vector2i(1280, 960), -35.0, 30.0, 18.0, 1.2, Vector2(0.0, 1.2)],
		["3_frente", Vector2i(1280, 960), 0.0, 10.0, 16.0, 1.4, Vector2(0.0, 1.2)],
		["4_lado", Vector2i(1280, 960), 80.0, 16.0, 17.0, 1.4, Vector2(0.0, 1.5)],
		["5_detras", Vector2i(1280, 960), 160.0, 30.0, 18.0, 1.4, Vector2(0.0, 1.5)],
		["6_plaza", Vector2i(1280, 960), -20.0, 32.0, 7.5, 0.6, Vector2(0.0, -0.2)],
		["7_pabellon", Vector2i(1280, 960), -15.0, 14.0, 8.5, 1.8, Vector2(0.0, 5.8)],
	],
	"bridge": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 24.0, 0.5],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 15.0, 0.5],
		["2_tres_cuartos", Vector2i(1280, 960), -35.0, 26.0, 12.0, 0.4],
		["3_frente", Vector2i(1280, 960), 0.0, 6.0, 11.0, 0.3],
		["4_lado", Vector2i(1280, 960), 80.0, 12.0, 11.0, 0.5],
		["5_rio", Vector2i(1280, 960), -10.0, 8.0, 7.0, 0.0, Vector2(0.0, -2.5)],
		["6_tablero", Vector2i(1280, 960), -60.0, 30.0, 6.0, 1.2],
	],
	"trees": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 40.0, 2.0],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 28.0, 2.5],
		["2_tres_cuartos", Vector2i(1280, 960), -30.0, 20.0, 34.0, 3.0],
		["3_frente", Vector2i(1280, 960), 0.0, 5.0, 32.0, 3.5],
		["4_pino_alto", Vector2i(1280, 960), -15.0, 10.0, 15.0, 4.2, Vector2(-10.0, 6.0)],
		["5_pino_joven", Vector2i(1280, 960), 15.0, 10.0, 9.0, 2.2, Vector2(0.0, 6.0)],
		["6_bambu", Vector2i(1280, 960), 15.0, 10.0, 13.0, 3.4, Vector2(10.0, 6.0)],
		["7_arbol_ancho", Vector2i(1280, 960), -10.0, 10.0, 14.0, 3.6, Vector2(-5.0, -6.0)],
		["8_ciruelo", Vector2i(1280, 960), 10.0, 10.0, 9.0, 2.2, Vector2(4.0, -6.0)],
		["9_arbusto", Vector2i(1280, 960), -10.0, 14.0, 5.5, 0.8, Vector2(12.0, -6.0)],
	],
	"props": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 24.0, 0.5],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 16.0, 0.8],
		["2_tres_cuartos", Vector2i(1280, 960), -30.0, 22.0, 17.0, 1.0],
		["3_frente", Vector2i(1280, 960), 0.0, 6.0, 16.0, 1.0],
		["4_rocas", Vector2i(1280, 960), -15.0, 14.0, 5.5, 0.5, Vector2(-4.0, 3.0)],
		["5_faroles", Vector2i(1280, 960), 10.0, 8.0, 6.0, 1.3, Vector2(3.1, 3.0)],
		["6_farol_rojo", Vector2i(1280, 960), -10.0, 8.0, 5.0, 1.4, Vector2(-5.5, -3.0)],
		["7_cerca", Vector2i(1280, 960), -15.0, 12.0, 5.0, 0.7, Vector2(-1.2, -3.0)],
		["8_altar", Vector2i(1280, 960), -20.0, 12.0, 4.5, 0.8, Vector2(3.6, -3.0)],
	],
	"house": [
		["1_mapa_lejos", Vector2i(720, 1280), 0.0, MAP_PITCH, 48.0, 1.0],
		["1_mapa_cerca", Vector2i(720, 1280), 0.0, 35.0, 30.0, 2.0],
		["2_tres_cuartos", Vector2i(1280, 960), -38.0, 30.0, 40.0, 2.0],
		["3_frente", Vector2i(1280, 960), 0.0, 6.0, 34.0, 2.6],
		["4_lado", Vector2i(1280, 960), 90.0, 20.0, 38.0, 2.2],
		["5_detras", Vector2i(1280, 960), 145.0, 34.0, 40.0, 1.5],
		["6_patio", Vector2i(1280, 960), -20.0, 28.0, 16.0, 1.6, Vector2(0, -1.0)],
		["7_porton", Vector2i(1280, 960), -15.0, 8.0, 9.0, 1.8, Vector2(0, -10.0)],
		["8_casa", Vector2i(1280, 960), -10.0, 14.0, 13.0, 2.8, Vector2(0, 3.5)],
	],
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	LOOK.environment(world)
	world.add_child(_ground())
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 42.0
	cam.far = 300.0
	world.add_child(cam)
	if not OS.has_environment("NO_INK"):
		LOOK.outline(cam)
	for path in args.slice(1):
		var piece := _load_glb(path)
		if not OS.has_environment("NO_PAINT"):
			LOOK.paint(piece, path.get_base_dir() + "/textures")
		for hidden in OS.get_environment("HIDE").split(",", false):
			var node := piece.find_child(hidden, true, false)
			if node:
				node.queue_free()
		world.add_child(piece)
		var stem := path.get_file().get_basename()
		var people := _people(stem)
		for person in people:
			world.add_child(person)
		if not people.is_empty():
			await process_frame
			for person in people:
				_settle(person)
		var shots: Array = SHOTS["hall"]
		for key in SHOTS:
			if stem.begins_with(key):
				shots = SHOTS[key]
		for shot in shots:
			view.size = shot[1]
			var yaw := deg_to_rad(shot[2])
			var p := deg_to_rad(shot[3])
			var at: Vector2 = shot[6] if shot.size() > 6 else Vector2.ZERO
			var target := Vector3(at.x, shot[5], -at.y)
			var dir := Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p))
			cam.look_at_from_position(target + dir * float(shot[4]), target)
			for f in 6:
				await process_frame
			var file := "%s/%s_%s.png" % [out_dir, stem, shot[0]]
			view.get_texture().get_image().save_png(file)
			print("saved ", file)
		piece.queue_free()
		for person in people:
			person.queue_free()
		await process_frame
	quit()


## Scale check: PEOPLE names a JSON file of {"piece": prefix, "at": [x, y, z]
## in Blender metres, "yaw": degrees, "pose": "stand" or "lotus"}; a 1.83 m
## mannequin is put at each spot of the piece being shot.
func _people(stem: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var list_path := OS.get_environment("PEOPLE")
	if list_path.is_empty():
		return out
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(list_path))
	for entry: Dictionary in list:
		if not stem.begins_with(String(entry["piece"])):
			continue
		var at: Array = entry["at"]
		var man := _load_glb(ProjectSettings.globalize_path(MANNEQUIN))
		var ap: AnimationPlayer = man.find_children("*", "AnimationPlayer", true, false)[0]
		var sk: Skeleton3D = man.find_children("*", "Skeleton3D", true, false)[0]
		var lotus := String(entry.get("pose", "stand")) == "lotus"
		man.set_meta("lotus", lotus)
		man.set_meta("seat", float(at[2]))
		ap.play("Sitting_Idle_Loop" if lotus else "Idle_Loop")
		man.rotation.y = deg_to_rad(float(entry.get("yaw", 0.0)))
		man.position = Vector3(float(at[0]), float(at[2]), -float(at[1]))
		out.append(man)
	return out


## Freezes the mannequin's pose once it is in the tree; a lotus one gets
## its legs crossed and its hips set about 0.16 m above the seat.
func _settle(man: Node3D) -> void:
	var ap: AnimationPlayer = man.find_children("*", "AnimationPlayer", true, false)[0]
	var sk: Skeleton3D = man.find_children("*", "Skeleton3D", true, false)[0]
	ap.seek(0.5, true)
	ap.active = false
	if not man.get_meta("lotus"):
		return
	_cross_legs(sk)
	var hip := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("pelvis"))).origin
	man.global_position.y += float(man.get_meta("seat")) + 0.16 - hip.y


## Turns a chair-sitting pose into a cross-legged one: thighs out and
## forward, shins crossed in front.
func _cross_legs(sk: Skeleton3D) -> void:
	for side in [["l", 1.0], ["r", -1.0]]:
		var s: float = side[1]
		_aim(sk, "thigh_" + side[0], "calf_" + side[0], Vector3(s * 0.75, -0.12, 0.65))
		_aim(sk, "calf_" + side[0], "foot_" + side[0], Vector3(-s * 0.95, -0.05, 0.3))
		_aim(sk, "foot_" + side[0], "ball_" + side[0], Vector3(-s * 0.4, 0.0, 0.9))


func _aim(sk: Skeleton3D, bone: String, child: String, want: Vector3) -> void:
	var b := sk.find_bone(bone)
	var c := sk.find_bone(child)
	var gb := sk.get_bone_global_pose(b)
	var gc := sk.get_bone_global_pose(c)
	var have := (gc.origin - gb.origin).normalized()
	var turn := Quaternion(have, want.normalized())
	var new_basis := Basis(turn) * gb.basis
	var parent := sk.get_bone_parent(b)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
	sk.set_bone_pose_rotation(b, (pg.basis.inverse() * new_basis).get_rotation_quaternion())


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	assert(err == OK, "cannot read %s" % path)
	return doc.generate_scene(state) as Node3D


func _ground() -> MeshInstance3D:
	var img := Image.load_from_file(ProjectSettings.globalize_path(GRASS))
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.uv1_scale = Vector3(20, 20, 1)
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	# A piece that digs below ground level (a stream bed) asks for the grass
	# to be lowered under it.
	ground.position.y = OS.get_environment("GROUND_Z").to_float()
	ground.material_override = mat
	return ground
