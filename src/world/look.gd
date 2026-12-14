extends RefCounted
## The valley's light and sky and its painted look, shared by the game, the map
## prototype and the photo booth.


static func environment(world: Node3D) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.45, 0.66, 0.86)
	sky_mat.sky_horizon_color = Color(0.86, 0.90, 0.92)
	sky_mat.ground_horizon_color = Color(0.86, 0.90, 0.92)
	sky_mat.ground_bottom_color = Color(0.55, 0.60, 0.55)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	# Half the shade light from the sky, half a warm daylight, so walls in
	# shade are not blue.
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.86, 0.82, 0.74)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.86, 0.90, 0.93)
	env.fog_density = 0.85
	env.fog_depth_begin = 110.0
	env.fog_depth_end = 230.0
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-48, -40, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	world.add_child(sun)


const PAINTED := "res://src/world/painted.gdshader"
const OUTLINE := "res://src/world/outline.gdshader"
static var _shaders := {}


static func _shader(path: String, two_sided := false) -> Shader:
	var key := "%s|%s" % [path, two_sided]
	if not _shaders.has(key):
		var code := FileAccess.get_file_as_string(path)
		if two_sided:
			code = code.replace("render_mode specular_disabled;", "render_mode specular_disabled, cull_disabled;")
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	return _shaders[key]


const TABLE := "res://tools/art/valley/materials.json"
static var _table := {}
static var _textures := {}
static var _noise: Texture2D


## Gives every mesh under `node` the painted shading. Materials are found
## by name in the shared table; their paintings are read from `tex_dir`.
## How weathered a _worn material is (an _old one is 1).
const WORN := 0.6


static func paint(node: Node, tex_dir: String) -> void:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	var done := {}
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		for i in inst.mesh.get_surface_count():
			var base := inst.mesh.surface_get_material(i)
			if base == null:
				continue
			var key := base.resource_name
			if not done.has(key):
				done[key] = _painted(key, tex_dir)
			inst.set_surface_override_material(i, done[key])


static func _painted(full_name: String, tex_dir: String) -> ShaderMaterial:
	var old := full_name.ends_with("_old")
	var worn := full_name.ends_with("_worn")
	var name := full_name.trim_suffix("_old").trim_suffix("_worn")
	var m: Dictionary = _table["materials"].get(name, {})
	assert(not m.is_empty(), "material %s is not in materials.json" % name)
	var mat := ShaderMaterial.new()
	mat.shader = _shader(PAINTED, m.get("two_sided", false))
	if m.has("texture"):
		var tex_name: String = m.get("old_texture", m["texture"]) if old else m["texture"]
		mat.set_shader_parameter("albedo_tex", _texture(tex_dir, tex_name))
		mat.set_shader_parameter("use_albedo_tex", true)
		var t: Dictionary = _table["textures"][m["texture"]]
		if t.has("normal") and m.get("normal", true):
			mat.set_shader_parameter("normal_tex", _texture(tex_dir, m["texture"] + "_n"))
			mat.set_shader_parameter("use_normal_tex", true)
		var tint: Array = m.get("tint", [1, 1, 1])
		mat.set_shader_parameter("albedo", Color(tint[0], tint[1], tint[2]).linear_to_srgb())
		mat.set_shader_parameter("glow", m.get("old_glow" if old else "glow", m.get("glow", 0.0)))
	else:
		var c: Array = m.get("old_colour", m["colour"]) if old else m["colour"]
		var colour := Color(c[0], c[1], c[2]).linear_to_srgb()
		mat.set_shader_parameter("albedo", colour)
		var energy: float = m.get("old_glow" if old else "glow", m.get("glow", 0.0))
		mat.set_shader_parameter("emission_color", colour)
		mat.set_shader_parameter("emission_energy", energy)
	mat.set_shader_parameter("saturation", m.get("saturation", 1.0))
	if (old or worn) and m.has("stain"):
		var st: Array = m["stain"]
		mat.set_shader_parameter("weather", 1.0 if old else WORN)
		mat.set_shader_parameter("stain", Color(st[0], st[1], st[2]).linear_to_srgb())
		mat.set_shader_parameter("weather_noise", _weather_noise())
	return mat


static func _texture(tex_dir: String, name: String) -> Texture2D:
	var path := "%s/%s.png" % [tex_dir, name]
	if not _textures.has(path):
		_textures[path] = texture(path)
		assert(_textures[path] != null, "missing texture %s" % path)
	return _textures[path]


## A texture from a path: as Godot imported it under res:// (compressed, with
## its mipmaps, read at once), else decoded from the file. Null if missing.
static func texture(path: String) -> Texture2D:
	if path.begins_with("res://"):
		return load(path) as Texture2D if ResourceLoader.exists(path) else null
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _weather_noise() -> Texture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.seed = 5
		fn.frequency = 0.012
		fn.fractal_octaves = 3
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.generate_mipmaps = true
		nt.noise = fn
		_noise = nt
	return _noise


## A screen-wide ink outline drawn for `camera`.
static func outline(camera: Camera3D) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = _shader(OUTLINE)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(mi)
	return mi
