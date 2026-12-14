class_name ValleyWorld
extends Node3D
## The valley in 3D: its ground and water, every building with the model of
## the level the game has it at, the bridge, and the trees and small pieces,
## under the valley's light and in its painted look.
##
## Models are read through a loader: a Callable taking a model's name (a
## built .glb's name without its extension) and giving its scene, or null.
## glb_loader() reads them from a folder of .glb files.

const LOOK := preload("res://src/world/look.gd")
const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_grass = false;
uniform float tile = 4.0;
void fragment() {
	vec3 c = COLOR.rgb;
	if (use_grass) {
		vec3 g = texture(grass, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz / tile).rgb;
		// The painting's light and dark, on the ground's own colour.
		c *= 0.55 + 0.9 * dot(g, vec3(0.3, 0.59, 0.11));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
"""
const WATER_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D ripples : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_ripples = false;
uniform vec3 deep : source_color = vec3(0.16, 0.38, 0.5);
uniform vec3 shallow : source_color = vec3(0.42, 0.66, 0.68);
void fragment() {
	vec2 xz = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Two slow layers of the painted water drifting past each other.
	float r = 0.5;
	if (use_ripples) {
		float a = dot(texture(ripples, xz / 9.0 + vec2(TIME * 0.02, TIME * 0.01)).rgb, vec3(0.33));
		float b = dot(texture(ripples, xz / 13.0 - vec2(TIME * 0.012, -TIME * 0.017)).rgb, vec3(0.33));
		r = (a + b) * 0.5;
	}
	ALBEDO = mix(deep, shallow, smoothstep(0.35, 0.85, r));
	ROUGHNESS = 0.25;
	SPECULAR = 0.4;
}
"""

var terrain: ValleyTerrain
## Models or nodes asked for that the loader did not have ("model/node").
var missing: Array[String] = []
var _models := {}
var _loader: Callable
var _tex_dir := ""


## Builds everything. `tex_dir` is the folder of the shared paintings (with
## turf.png for the ground); empty, the pieces keep their plain colours.
## `ground` may be given (a smaller one in tests); else the whole valley's.
func build(state: GameState, loader: Callable, tex_dir: String = "", ground: ValleyTerrain = null) -> void:
	_loader = loader
	terrain = ground if ground != null else ValleyTerrain.baked()
	if terrain == null:
		terrain = ValleyTerrain.new()
	if terrain.heights.is_empty():
		terrain.build()
	add_child(_ground(tex_dir))
	add_child(_water(tex_dir))
	add_child(ValleyClouds.new())
	_tex_dir = tex_dir
	rebuild_buildings(state)
	var decor := Node3D.new()
	decor.name = "Decor"
	add_child(decor)
	for p in ValleyPieces.decor():
		_put(decor, p, terrain.height(p.at))
	if not tex_dir.is_empty():
		LOOK.paint(decor, tex_dir)
	# The decor's models were only copied from: let them go. The buildings'
	# stay, to put a building up again when it changes level.
	for name: String in ["trees", "props"]:
		if _models.get(name) != null:
			(_models[name] as Node).free()
		_models.erase(name)


## Puts every building up again as the state has it (after one changed
## level), without touching the ground, the water or the decor.
func rebuild_buildings(state: GameState) -> void:
	var old := get_node_or_null("Buildings")
	if old != null:
		remove_child(old)
		old.free()
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	add_child(buildings)
	for p in ValleyPieces.buildings(state):
		_put(buildings, p, p.rise)
	if not _tex_dir.is_empty():
		LOOK.paint(buildings, _tex_dir)


## A copy of the building on a site as it stands now (its level's model,
## painted), at no place and no turn, or null if it is not up.
func building_copy(site: String, state: GameState) -> Node3D:
	var buildings := get_node_or_null("Buildings")
	if buildings == null:
		return null
	var standing := buildings.get_node_or_null(ValleyPieces.building_model(site, state)) as Node3D
	if standing == null:
		return null
	var copy := standing.duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	return copy


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for m in _models.values():
			if m != null:
				(m as Node).free()
		_models.clear()


## A loader reading <dir>/<name>.glb, each file once.
static func glb_loader(dir: String) -> Callable:
	return func(model: String) -> Node3D:
		var path := "%s/%s.glb" % [dir, model]
		if path.begins_with("res://"):
			# Imported by Godot: a scene read at once.
			return (load(path) as PackedScene).instantiate() as Node3D if ResourceLoader.exists(path) else null
		if not FileAccess.file_exists(path):
			return null
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(path, st) != OK:
			return null
		return doc.generate_scene(st) as Node3D


func _model(name: String) -> Node3D:
	if not _models.has(name):
		_models[name] = _loader.call(name)
	return _models[name]


func _put(parent: Node3D, p: ValleyPieces.Placed, y: float) -> void:
	var source := _model(p.model)
	if source == null:
		missing.append(p.model)
		return
	var from: Node = source
	if not p.node.is_empty():
		from = source.find_child(p.node, true, false)
		if from == null:
			missing.append("%s/%s" % [p.model, p.node])
			return
	var piece := from.duplicate() as Node3D
	# The booth's ground around a piece (nodes named site...) stays out.
	for child in piece.get_children():
		if String(child.name).begins_with("site"):
			piece.remove_child(child)
			child.free()
	piece.name = p.node if not p.node.is_empty() else p.model
	piece.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(p.yaw)).scaled(Vector3.ONE * p.scale),
		Vector3(p.at.x, y, p.at.y))
	parent.add_child(piece, true)


func _ground(tex_dir: String) -> MeshInstance3D:
	var g := MeshInstance3D.new()
	g.name = "Ground"
	g.mesh = terrain.mesh()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	mat.shader = sh
	var grass := LOOK.texture("%s/turf.png" % tex_dir) if not tex_dir.is_empty() else null
	if grass != null:
		mat.set_shader_parameter("grass", grass)
		mat.set_shader_parameter("use_grass", true)
	g.material_override = mat
	return g


func _water(tex_dir: String) -> MeshInstance3D:
	var w := MeshInstance3D.new()
	w.name = "Water"
	w.mesh = terrain.water_mesh()
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = WATER_SHADER
	mat.shader = sh
	var painted := LOOK.texture("%s/waterfall.png" % tex_dir) if not tex_dir.is_empty() else null
	if painted != null:
		mat.set_shader_parameter("ripples", painted)
		mat.set_shader_parameter("use_ripples", true)
	w.material_override = mat
	return w
