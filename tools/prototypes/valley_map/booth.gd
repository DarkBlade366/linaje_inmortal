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
		await process_frame
	quit()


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
	ground.material_override = mat
	return ground
