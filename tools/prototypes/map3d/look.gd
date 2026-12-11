extends SceneTree
## Map test: the hall plus several people doing things, one walking a loop
## around it. Saves frames as PNG for a GIF.
## Run: godot --path . -s tools/prototypes/map3d/walk.gd -- <house.glb> <person.glb> <out_dir>

const SIZE := Vector2i(960, 600)
const FRAMES := 96
const FPS := 12.0
const TOON := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 glow : source_color = vec4(0.0);
void fragment() {
	ALBEDO = base_color.rgb * texture(tex, UV).rgb;
	EMISSION = glow.rgb * glow.a;
}
"""
const OUTLINE := """
shader_type spatial;
render_mode cull_front, unshaded;
uniform float width = 0.02;
void vertex() { VERTEX += NORMAL * width; }
void fragment() { ALBEDO = vec3(0.08, 0.06, 0.05); }
"""



func _init() -> void:
	var args := OS.get_cmdline_user_args()
	# args: <person.glb> <anim> <out.png> [height_of_camera]
	var view := SubViewport.new()
	view.size = Vector2i(1200, 600)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	_environment(world)
	for k in 4:
		var p := _person(args[0], args[1])
		p.position = Vector3(-2.4 + k * 1.6, 0, 0)
		p.rotation_degrees.y = [0.0, 45.0, 90.0, 180.0][k]
		world.add_child(p)
		var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.seek(0.4, true)
	var cam := Camera3D.new()
	cam.fov = 30.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.6, 9.5), Vector3(0, 0.95, 0))
	if args.size() > 3:
		cam.fov = 20.0
		cam.look_at_from_position(Vector3(-1.6, 1.62, 1.6), Vector3(-2.4, 1.55, 0))
	for f in 4:
		await process_frame
	view.get_texture().get_image().save_png(args[2])
	quit()


func _person(path: String, anim: String) -> Node3D:
	var p := _toon(_load(path), 0.012)
	var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	ap.play(anim)
	ap.pause()
	return p


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	assert(err == OK, "cannot read %s" % path)
	return doc.generate_scene(state) as Node3D


func _toon(node: Node, width: float) -> Node:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src and src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				src.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				continue
			var mat := ShaderMaterial.new()
			mat.shader = Shader.new()
			mat.shader.code = TOON
			if src:
				mat.set_shader_parameter("base_color", src.albedo_color)
				if src.albedo_texture:
					mat.set_shader_parameter("tex", src.albedo_texture)
				if src.emission_enabled:
					var e := src.emission
					mat.set_shader_parameter("glow", Color(e.r, e.g, e.b, src.emission_energy_multiplier))
			var line := ShaderMaterial.new()
			line.shader = Shader.new()
			line.shader.code = OUTLINE
			line.set_shader_parameter("width", width)
			mat.next_pass = line
			mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_toon(child, width)
	return node


func _environment(world: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.80, 0.82)
	env.fog_density = 0.008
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
