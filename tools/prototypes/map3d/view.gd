extends SceneTree
## Shows a .glb from Blender under a map camera with a cel (toon) look and
## saves a few frames as PNG.
## Run:  godot --path . -s tools/prototypes/map3d/view.gd -- <model.glb> <out_dir>

const SIZE := Vector2i(1280, 720)
const TOON := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 glow : source_color = vec4(0.0);
void fragment() {
	ALBEDO = base_color.rgb;
	EMISSION = glow.rgb * glow.a;
}
"""
const OUTLINE := """
shader_type spatial;
render_mode cull_front, unshaded;
uniform float width = 0.035;
void vertex() { VERTEX += NORMAL * width; }
void fragment() { ALBEDO = vec3(0.08, 0.06, 0.05); }
"""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var model_path: String = args[0]
	var out_dir: String = args[1]
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	_add_environment(world)
	var model := _load(model_path)
	_toon(model)
	world.add_child(model)
	var cam := Camera3D.new()
	cam.fov = 35.0
	world.add_child(cam)
	for k in 4:
		var angle := deg_to_rad(-30.0 + k * 20.0)
		cam.look_at_from_position(Vector3(sin(angle) * 22.0, 13.0, cos(angle) * 22.0), Vector3(0, 2.2, 0))
		for f in 4:
			await process_frame
		var img := view.get_texture().get_image()
		img.save_png("%s/house_%d.png" % [out_dir, k])
	quit()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	assert(err == OK, "cannot read %s" % path)
	return doc.generate_scene(state) as Node3D


func _toon(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			var mat := ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = TOON
			mat.shader = sh
			if src:
				mat.set_shader_parameter("base_color", src.albedo_color)
				if src.emission_enabled:
					var e := src.emission
					mat.set_shader_parameter("glow", Color(e.r, e.g, e.b, src.emission_energy_multiplier))
			var line := ShaderMaterial.new()
			var lsh := Shader.new()
			lsh.code = OUTLINE
			line.shader = lsh
			mat.next_pass = line
			mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_toon(child)


func _add_environment(world: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.80, 0.82)
	env.fog_density = 0.008
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.52, 0.34)
	ground.material_override = gm
	world.add_child(ground)
