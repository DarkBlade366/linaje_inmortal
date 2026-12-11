class_name CharacterFigure
extends Node3D
## The 3D figure of a person: the body with its skeleton and animations, and
## the 3D pair of each piece the person wears, all moved by that skeleton and
## painted with the person's colours in a cel (toon) look.

const OUTLINE_WIDTH := 0.012
const INK := Color(0.08, 0.06, 0.05)

var look: CharacterLook
var animation_player: AnimationPlayer
var skeleton: Skeleton3D


func _init(person: CharacterLook) -> void:
	look = person
	var dir := "res://assets/characters/%s/3d/" % look.body
	var body := (load(dir + "body.glb") as PackedScene).instantiate()
	add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	animation_player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for piece in look.pieces_3d():
		_wear(load(dir + piece + ".glb") as PackedScene, piece)
	_paint(self)


## The pieces worn, by the name of their file.
func worn() -> PackedStringArray:
	var out := PackedStringArray()
	for child in skeleton.get_children():
		if child is MeshInstance3D and child.has_meta("piece"):
			out.append(child.get_meta("piece"))
	return out


## Plays one of the animations of the body, looping.
func play(animation: String, start_at: float = 0.0) -> void:
	var anim := animation_player.get_animation(animation)
	anim.loop_mode = Animation.LOOP_LINEAR
	animation_player.play(animation)
	animation_player.seek(fmod(start_at, anim.length), true)


func _wear(scene: PackedScene, piece: String) -> void:
	var inst := scene.instantiate()
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.owner = null
		mesh.get_parent().remove_child(mesh)
		skeleton.add_child(mesh)
		mesh.skeleton = NodePath("..")
		mesh.set_meta("piece", piece)
	inst.free()


func _zone_color(zone: String) -> Variant:
	if zone == "skin":
		return look.skin
	if look.colors.has(zone):
		return (look.colors[zone] as Array)[1]
	return null


func _paint(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var count := mi.mesh.get_surface_count()
		for s in count:
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null:
				continue
			var mat: BaseMaterial3D
			if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				# The painted eyes keep their picture, lit evenly.
				mat = src.duplicate() as BaseMaterial3D
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			else:
				var color: Variant = _zone_color(src.resource_name.get_slice(".", 0))
				mat = _toon(color if color != null else src.albedo_color)
			# One surface takes the whole-mesh override: pieces share their
			# meshes between people, and that keeps each person's paint apart.
			if count == 1:
				mi.material_override = mat
			else:
				mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_paint(child)


## The material a surface of a worn mesh is painted with.
static func painted(mi: MeshInstance3D, surface: int) -> Material:
	if mi.material_override != null:
		return mi.material_override
	return mi.get_surface_override_material(surface)


## A cel material of one colour with the ink outline, for any mesh.
static func toon(color: Color) -> StandardMaterial3D:
	return _toon(color)


static func _toon(color: Color) -> StandardMaterial3D:
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.cull_mode = BaseMaterial3D.CULL_FRONT
	line.grow = true
	line.grow_amount = OUTLINE_WIDTH
	line.albedo_color = INK
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.next_pass = line
	return mat
