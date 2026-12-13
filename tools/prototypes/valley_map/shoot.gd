extends SceneTree
## Prototype: builds the first realm's valley and photographs it as the
## phone would show it (720 x 1280), from far and close.
## Run:  godot --path . -s tools/prototypes/valley_map/shoot.gd -- <out_dir>

const T := preload("res://tools/prototypes/valley_map/terrain.gd")
const D := preload("res://tools/prototypes/valley_map/dressing.gd")
const L := preload("res://tools/prototypes/valley_map/layout.gd")
const LOOK := preload("res://tools/prototypes/valley_map/look.gd")

const SIZE := Vector2i(720, 1280)
## Camera tilt (degrees below the horizon) and horizontal field of view.
const PITCH := 52.0
const FOV := 42.0
## name, point looked at, distance.
const SHOTS := [
	["1_todo", Vector3(0, 0, -6), 80.0],
	["2_medio", Vector3(0, 0, -4), 52.0],
	["3_casa", Vector3(0, 0, 11), 26.0],
	["4_salon", Vector3(-2, 2, -18), 26.0],
	["5_terrazas", Vector3(16, 1, 2), 26.0],
]


func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var started := Time.get_ticks_msec()
	var view := SubViewport.new()
	view.size = SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	LOOK.environment(world)
	var terrain := T.new()
	terrain.build()
	var ground := MeshInstance3D.new()
	ground.mesh = terrain.mesh()
	var gm := StandardMaterial3D.new()
	gm.vertex_color_use_as_albedo = true
	gm.roughness = 1.0
	gm.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	gm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	ground.material_override = gm
	world.add_child(ground)
	var dressing := D.new(terrain)
	world.add_child(dressing.placeholders(_load("res://assets/map/house.glb")))
	dressing.scatter(world)
	print("built in %d ms" % (Time.get_ticks_msec() - started))
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = FOV
	cam.far = 400.0
	world.add_child(cam)
	for shot in SHOTS:
		var target: Vector3 = shot[1]
		var dist: float = shot[2]
		var p := deg_to_rad(PITCH)
		cam.look_at_from_position(target + Vector3(0, sin(p), cos(p)) * dist, target)
		for f in 6:
			await process_frame
		view.get_texture().get_image().save_png("%s/%s.png" % [out_dir, shot[0]])
	quit()


func _load(path: String) -> Node3D:
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D
