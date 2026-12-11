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

var _walker: Node3D
var _t := 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	_environment(world)
	world.add_child(_toon(_load(args[0]), 0.035))
	var spots := [
		["Idle_Talking_Loop", Vector3(-5.5, 0, 6.5), 40.0],
		["Idle_FoldArms_Loop", Vector3(-4.3, 0, 7.4), 220.0],
		["Sword_Regular_Combo", Vector3(5.5, 0, 7.0), -60.0],
		["Farm_Watering", Vector3(8.5, 0, -1.0), -90.0],
		["Idle_Loop", Vector3(-1.2, 0.8, 4.6), 10.0],
	]
	var who := 0
	for s in spots:
		who += 1
		var p := _person(args[1] if who % 2 == 0 or args.size() < 4 else args[3], s[0])
		p.position = s[1]
		p.rotation_degrees.y = s[2]
		world.add_child(p)
	_walker = _person(args[3] if args.size() > 3 else args[1], "Walk_Loop")
	world.add_child(_walker)
	_place_walker()
	var cam := Camera3D.new()
	cam.fov = 32.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(10, 17, 24), Vector3(0, 1.5, 0))
	for f in FRAMES:
		_t = f / FPS
		_place_walker()
		for p in world.get_children():
			var ap := p.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap:
				ap.seek(fmod(_t, ap.current_animation_length), true)
		await process_frame
		await process_frame
		view.get_texture().get_image().save_png("%s/walk_%03d.png" % [args[2], f])
	quit()


## Walks a rounded loop around the hall, facing where it goes.
func _place_walker() -> void:
	var speed := 1.3 / 9.0  # 1.3 m/s on an ellipse about 9 m across
	var a := _t * speed * TAU / 4.0
	var pos := Vector3(cos(a) * 9.0, 0, sin(a) * 7.0)
	var ahead := Vector3(cos(a + 0.05) * 9.0, 0, sin(a + 0.05) * 7.0)
	_walker.position = pos
	_walker.look_at_from_position(pos, ahead, Vector3.UP, true)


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
