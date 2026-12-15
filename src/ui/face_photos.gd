class_name FacePhotos
extends Node
## A photo of each person's own face, for their portrait in the lists and
## sheets: their 3D figure, dressed as on the map, standing in a small stage of
## its own with the camera on their head and shoulders. Taken once, one person
## a few frames at a time so the game does not stall, cut round and kept on
## disk, so the next time it is only read.
##
## Only when the generator's pack of looks is on this machine (pack); without
## it, and for whoever has no look yet, there is no photo and the screens
## show the painted bust of the group.

## A photo was taken and can now be asked for.
signal taken(key: String)

## How wide a photo is, in pixels.
const SIDE := 256
## Frames the figure stands before the photo, for its pose and its swinging
## cloth to settle.
const SETTLE_FRAMES := 8
## The frame the camera is aimed, once the body has taken its pose.
const AIM_FRAME := 3
const CACHE_DIR := "user://cache/faces"
const HEAD_BONE := "J_Bip_C_Head"
## The camera: how wide it sees, how far in front of the head it stands and
## a little above, and where on the head it looks (the face, above the bone).
const FOV := 24.0
const DISTANCE := 0.72
const LIFT := 0.06
const FACE_ABOVE := 0.06
## The soft rim of the round cut, in pixels.
const EDGE := 2.0

## The pack of looks; empty: no photos are taken (those on disk still show).
var pack := ""
var cache_dir := CACHE_DIR
## How many photos were taken (not read from disk).
var shots := 0

var _dresser: CharacterDresser
var _photos := {}
var _queue: Array[Dictionary] = []
var _asked := {}
# The photo being taken: key, viewport, figure, camera, frames.
var _shooting := {}


## The same look always gives the same key, whatever the order of its fields.
static func key_of(look: Dictionary) -> String:
	return "%x" % hash(JSON.stringify(look, "", true))


## The photo of that look, or null while there is none (it is taken soon,
## when it can be).
func photo(look: Dictionary) -> Texture2D:
	if look.is_empty():
		return null
	var key := key_of(look)
	if _photos.has(key):
		return _photos[key]
	var kept := _read(key)
	if kept != null:
		_photos[key] = kept
		return kept
	if not pack.is_empty() and not _asked.has(key):
		_asked[key] = true
		_queue.append(look.duplicate(true))
	return null


## How many photos are still waiting to be taken.
func waiting() -> int:
	return _queue.size() + (0 if _shooting.is_empty() else 1)


func _process(_delta: float) -> void:
	if _shooting.is_empty():
		if not _queue.is_empty():
			_start(_queue.pop_front())
		return
	_shooting["frames"] += 1
	if _shooting["frames"] == AIM_FRAME:
		_aim()
	elif _shooting["frames"] >= SETTLE_FRAMES:
		_finish()


func _start(look: Dictionary) -> void:
	if _dresser == null:
		_dresser = CharacterDresser.shared(pack)
	var figure := _dresser.dress(look)
	if figure == null:
		return
	var stage := SubViewport.new()
	stage.name = "FaceStage"
	stage.size = Vector2i(SIDE, SIDE)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.96, 0.88)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 25, 0)
	sun.light_energy = 0.95
	stage.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = FOV
	camera.position = Vector3(0, 1.5, 2)
	stage.add_child(camera)
	stage.add_child(figure)
	add_child(stage)
	CharacterDresser.play(figure, "idle")
	_shooting = {"key": key_of(look), "stage": stage, "figure": figure, "camera": camera, "frames": 0}


# The camera on the head and shoulders, once the body stands in its pose.
func _aim() -> void:
	var figure: Node3D = _shooting["figure"]
	var camera: Camera3D = _shooting["camera"]
	var found := figure.find_children("*", "Skeleton3D", true, false)
	var head := Vector3(0, 1.45, 0)
	if not found.is_empty():
		var skeleton := found[0] as Skeleton3D
		var bone := skeleton.find_bone(HEAD_BONE)
		if bone >= 0:
			head = skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	var face := head + Vector3(0, FACE_ABOVE, 0)
	camera.look_at_from_position(face + Vector3(0, LIFT, DISTANCE), face)


func _finish() -> void:
	var stage: SubViewport = _shooting["stage"]
	var key: String = _shooting["key"]
	var picture := stage.get_texture().get_image()
	stage.queue_free()
	_shooting = {}
	if picture == null or picture.is_empty():
		return
	picture.convert(Image.FORMAT_RGBA8)
	cut_round(picture)
	DirAccess.make_dir_recursive_absolute(cache_dir)
	picture.save_png(cache_dir.path_join(key + ".png"))
	_photos[key] = ImageTexture.create_from_image(picture)
	shots += 1
	taken.emit(key)


func _read(key: String) -> Texture2D:
	var path := cache_dir.path_join(key + ".png")
	if not FileAccess.file_exists(path):
		return null
	var picture := Image.load_from_file(path)
	if picture == null or picture.is_empty():
		return null
	return ImageTexture.create_from_image(picture)


## Cuts a square picture round, with a soft rim: outside the circle it is
## transparent.
static func cut_round(picture: Image) -> void:
	var middle := Vector2(picture.get_width(), picture.get_height()) / 2.0
	var radius := minf(middle.x, middle.y)
	for y in picture.get_height():
		for x in picture.get_width():
			var reach := (Vector2(x + 0.5, y + 0.5) - middle).length()
			var keep := clampf((radius - reach) / EDGE, 0.0, 1.0)
			if keep < 1.0:
				var colour := picture.get_pixel(x, y)
				colour.a *= keep
				picture.set_pixel(x, y, colour)
