class_name PieceThumbs
extends Node
## The pictures of the look-maker's choices: each one a young figure in
## neutral colours wearing the choice (CharacterMaker.sample_look), seen
## where it is worn (the head, the whole figure, the legs or the feet).
## They are made here, in a stage of their own out of sight, one at a time,
## the first time they are asked for, and kept on disk: a piece added to the
## pack gets its picture by itself, and one changed in the pack gets a new
## one (its file's time is in the picture's name).

## A picture is made.
signal made(key: String, texture: Texture2D)

## The picture's size, pixels: a little taller than wide, as a figure is.
const SIZE := Vector2i(176, 216)
const FOV := 30.0
## The frames: [height looked at, as a share of the figure's height; how
## tall a view, as a share of it (the head and the feet in metres)].
const FRAMES := {
	"head": [0.9, 0.0, 0.36], "whole": [0.5, 1.08, 0.0], "legs": [0.27, 0.6, 0.0],
	"feet": [0.1, 0.0, 0.5],
}
## Frames the stage takes to show a figure before its picture is read.
const SETTLE_FRAMES := 3

var maker: CharacterMaker
var dresser: CharacterDresser
var cache_dir := "user://cache/thumbs"
## Makes a picture's image instead of the stage (for the tests): func(look:
## Dictionary, frame: String) -> Image.
var renderer: Callable
## How many pictures were made (not read from disk).
var made_count := 0

var _textures := {}
var _queue: Array[String] = []
var _jobs := {}
var _stage: SubViewport
var _camera: Camera3D
var _figure: Node3D
var _waiting := -1
var _current := ""


func _init(maker_used: CharacterMaker, dresser_used: CharacterDresser) -> void:
	maker = maker_used
	dresser = dresser_used
	name = "PieceThumbs"


## The picture of a choice, or null while it is being made (made() tells
## when). Asked again, the newest asked goes first.
func texture(body: String, row: String, value: String) -> Texture2D:
	var key := key_of(body, row, value)
	if _textures.has(key):
		return _textures[key]
	var path := cache_dir.path_join(key + ".png")
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null and not image.is_empty():
			var tex := ImageTexture.create_from_image(image)
			_textures[key] = tex
			return tex
	_queue.erase(key)
	_queue.push_front(key)
	_jobs[key] = [body, row, value]
	return null


## A choice's picture's name: its body, list and choice, and for a piece the
## time of its file in the pack.
func key_of(body: String, row: String, value: String) -> String:
	var stamp := 0
	var glb := maker.lib.path_join(body).path_join(value + ".glb")
	if value != "" and FileAccess.file_exists(glb):
		stamp = FileAccess.get_modified_time(glb)
	var safe := value if value != "" else "none"
	return "%s/%s/%s_%d" % [body, row, safe, stamp]


## How many pictures wait to be made.
func waiting() -> int:
	return _queue.size() + (1 if _current != "" else 0)


func _process(_delta: float) -> void:
	if _current != "":
		_waiting -= 1
		if _waiting <= 0:
			_finish(_stage.get_texture().get_image())
		return
	if _queue.is_empty():
		return
	# with no renderer (headless) there is nothing to read a picture from
	if not renderer.is_valid() and DisplayServer.get_name() == "headless":
		return
	_current = _queue.pop_front()
	var job: Array = _jobs[_current]
	var look := maker.sample_look(job[0], job[1], job[2])
	var frame := maker.frame_of(job[1], job[2])
	if renderer.is_valid():
		_finish(renderer.call(look, frame))
		return
	_show(look, frame)


func _finish(image: Image) -> void:
	var key := _current
	_current = ""
	if _figure != null:
		_figure.get_parent().remove_child(_figure)
		_figure.queue_free()
		_figure = null
	if image == null or image.is_empty():
		push_warning("no picture made for %s" % key)
		return
	var path := cache_dir.path_join(key + ".png")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	image.save_png(ProjectSettings.globalize_path(path))
	var tex := ImageTexture.create_from_image(image)
	_textures[key] = tex
	made_count += 1
	made.emit(key, tex)


## Dresses the figure on the stage and points the camera at its frame; the
## picture is read a few frames later.
func _show(look: Dictionary, frame: String) -> void:
	if _stage == null:
		_build_stage()
	_figure = dresser.dress(look)
	if _figure == null:
		_finish(null)
		return
	_stage.add_child(_figure)
	CharacterDresser.play(_figure, "idle")
	var box := ValleyCard.bounds(_figure)
	var height := box.end.y if box.size.y > 0.5 else 1.6
	var f: Array = FRAMES[frame]
	var tall: float = float(f[1]) * height if float(f[1]) > 0.0 else float(f[2])
	var at := Vector3(0, height * float(f[0]), 0)
	var distance := tall * 0.5 / tan(deg_to_rad(FOV) * 0.5)
	_camera.look_at_from_position(at + Vector3(0, 0.02, distance), at)
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_waiting = SETTLE_FRAMES


func _build_stage() -> void:
	_stage = SubViewport.new()
	_stage.size = SIZE
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	add_child(_stage)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.97, 0.9)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 0.95
	_stage.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_stage.add_child(_camera)
