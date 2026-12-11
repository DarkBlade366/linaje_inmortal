class_name CharacterPortrait
extends Control
## The painted portrait of a person: the mannequin and one layer per piece,
## each grey layer painted with its three tones. It breathes gently.

const BREATH_SECONDS := 4.2
const BREATH_SCALE := 0.006
const RAMP := """
shader_type canvas_item;
uniform vec4 shadow : source_color;
uniform vec4 mid : source_color;
uniform vec4 light : source_color;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float k = t.r;
	vec3 c = k < 0.5 ? mix(shadow.rgb, mid.rgb, k * 2.0) : mix(mid.rgb, light.rgb, (k - 0.5) * 2.0);
	COLOR = vec4(c, t.a * COLOR.a);
}
"""

var look: CharacterLook
var _layers: Control
var _time := 0.0
static var _ramp_shader: Shader


func _init(person: CharacterLook) -> void:
	look = person
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_layers = Control.new()
	_layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_layers)
	var dir := "res://assets/characters/%s/2d/" % look.body
	_add(dir + "base.png", null)
	for layer in look.layers_2d():
		var zone := "" if layer.begins_with("face_") else look.zone_of_layer(layer)
		_add(dir + layer + ".png", look.colors.get(zone) if zone != "" else null)
		# The skin a piece drew again (a hand in a sleeve, toes in a sandal)
		# goes on top of it in its own colour, never dyed like the cloth.
		if ResourceLoader.exists(dir + layer + "_skin.png"):
			_add(dir + layer + "_skin.png", null)
	resized.connect(_fit)
	_fit()


## The skin layer that goes with a piece, by its name.
static func skin_of(layer: String) -> String:
	return layer + "_skin"


## The names of the layers on screen, from the bottom up.
func layer_names() -> PackedStringArray:
	var out := PackedStringArray()
	for child in _layers.get_children():
		out.append(child.name)
	return out


func _add(path: String, tones: Variant) -> void:
	var rect := TextureRect.new()
	rect.name = path.get_file().get_basename()
	rect.texture = load(path)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if tones != null:
		if _ramp_shader == null:
			_ramp_shader = Shader.new()
			_ramp_shader.code = RAMP
		var mat := ShaderMaterial.new()
		mat.shader = _ramp_shader
		mat.set_shader_parameter("shadow", tones[0])
		mat.set_shader_parameter("mid", tones[1])
		mat.set_shader_parameter("light", tones[2])
		rect.material = mat
	_layers.add_child(rect)


func _fit() -> void:
	_layers.pivot_offset = Vector2(size.x / 2.0, size.y)


func _process(delta: float) -> void:
	_time += delta
	var s := 1.0 + BREATH_SCALE * sin(_time * TAU / BREATH_SECONDS)
	_layers.scale = Vector2(1.0, s)
