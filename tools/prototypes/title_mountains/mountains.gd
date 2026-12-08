class_name Mountains
extends Control
## Prototype: three ink layers of mountains, mist between them and the
## lineage flame on the highest peak.

const STEP := 6.0

var seconds := 0.0
var peak := Vector2(360, 470)
var _ridges: Array[PackedFloat32Array] = []
## base height, roughness, height of the main bump, drift in pixels, drift speed
## base line, spires (x, height, half width), roughness, drift in pixels, drift speed
var _layers := [
	{"base": 760.0, "spires": [[30, 230, 80], [140, 340, 70], [245, 200, 90], [470, 290, 65], [585, 380, 80], [700, 240, 85]], "rough": 14.0, "drift": 4.0, "speed": 0.04, "seed": 11},
	{"base": 860.0, "spires": [[-30, 260, 150], [360, 480, 175], [190, 230, 120], [580, 220, 140], [770, 290, 140]], "rough": 18.0, "drift": 8.0, "speed": 0.06, "seed": 23},
	{"base": 1010.0, "spires": [[60, 150, 160], [300, 90, 200], [520, 130, 170], [740, 170, 150]], "rough": 12.0, "drift": 14.0, "speed": 0.08, "seed": 37},
]
## colour at the ridge and colour lower down, where the layer sinks into mist
var _top := [Color("343a4a"), Color("1d212b"), Color("0e1016")]
var _low := [Color(0.08, 0.09, 0.12, 0.0), Color("121419"), Color("08090c")]
var _fade := [260.0, 300.0, 200.0]
var _ridge_ink := [0.10, 0.20, 0.30]
var _mists: Array[ColorRect] = []
var sparks: CPUParticles2D

const MIST := "
shader_type canvas_item;
uniform float speed = 0.01;
uniform float strength = 0.35;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float t = 0.0; float s = 0.5; for (int i = 0; i < 5; i++) { t += s * noise(p); p *= 2.0; s *= 0.5; } return t; }
void fragment() {
	float m = fbm(vec2(UV.x * 3.0 + TIME * speed, UV.y * 2.0 + TIME * speed * 0.3));
	float band = smoothstep(0.0, 0.5, UV.y) * (1.0 - smoothstep(0.5, 1.0, UV.y));
	COLOR = vec4(vec3(0.62, 0.64, 0.70), m * m * band * strength);
}
"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for layer: Dictionary in _layers:
		var noise := FastNoiseLite.new()
		noise.seed = layer.seed
		noise.frequency = 0.03
		noise.fractal_octaves = 3
		var ridge := PackedFloat32Array()
		var x := -40.0
		while x <= 760.0:
			var height := 0.0
			for s: Array in layer.spires:
				var d := absf(x - float(s[0])) / float(s[2])
				if d < 1.0:
					height = maxf(height, float(s[1]) * pow(1.0 - pow(d, 1.6), 2.2))
			ridge.append(layer.base - height + noise.get_noise_1d(x) * layer.rough)
			x += STEP
		_ridges.append(ridge)
	# The summit is where the ridge of the middle layer is highest.
	var middle := _ridges[1]
	var best := 0
	for i in middle.size():
		if middle[i] < middle[best]:
			best = i
	peak = Vector2(-40.0 + best * STEP, middle[best])
	# Mist between the layers, drawn by children so it sits on top of the
	# layer behind it: z order handled by drawing mountains in sub-controls.
	for i in 3:
		var holder := _LayerCanvas.new()
		holder.owner_mountains = self
		holder.index = i
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(holder)
		var mist := ColorRect.new()
		mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shader := Shader.new()
		shader.code = MIST
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("speed", 0.008 + 0.006 * i)
		mat.set_shader_parameter("strength", [0.22, 0.18, 0.12][i])
		mist.material = mat
		mist.position = Vector2(-40, [620.0, 760.0, 940.0][i])
		mist.size = Vector2(800, 260)
		add_child(mist)
		_mists.append(mist)
		if i == 1:
			sparks = _make_sparks()
			add_child(sparks)


func _process(delta: float) -> void:
	seconds += delta
	for child in get_children():
		if child is _LayerCanvas:
			child.queue_redraw()
	if sparks != null:
		sparks.position = peak_now() + Vector2(0, -40)


func shift(i: int) -> float:
	return sin(seconds * _layers[i].speed * TAU) * _layers[i].drift


func peak_now() -> Vector2:
	return peak + Vector2(shift(1), 0)


func draw_layer(canvas: CanvasItem, i: int) -> void:
	var ridge := _ridges[i]
	var dx := shift(i)
	var line := PackedVector2Array()
	for j in ridge.size():
		line.append(Vector2(-40.0 + j * STEP + dx, ridge[j]))
	var fade: float = _fade[i]
	for j in range(line.size() - 1):
		var a := line[j]
		var b := line[j + 1]
		var quad := PackedVector2Array([a, b, b + Vector2(0, fade), a + Vector2(0, fade)])
		var colors := PackedColorArray([_top[i], _top[i], _low[i], _low[i]])
		canvas.draw_polygon(quad, colors)
	if _low[i].a > 0.0:
		var below := PackedVector2Array()
		for point in line:
			below.append(point + Vector2(0, fade - 0.5))
		below.append(Vector2(line[line.size() - 1].x, 1400))
		below.append(Vector2(line[0].x, 1400))
		canvas.draw_colored_polygon(below, _low[i])
	canvas.draw_polyline(line, Color(Style.INK, _ridge_ink[i]), 1.5, true)
	if i == 1:
		var top := peak_now()
		# Light of the flame on the slopes.
		Style.draw_glow(canvas, top + Vector2(0, -20), 260, Style.GOLD, 0.55)
		var breath := 0.92 + 0.08 * sin(seconds * 1.3)
		Style.draw_lamp(canvas, top + Vector2(0, 2), 1.25, breath, Style.GOLD, 0.05 * sin(seconds * 0.7), seconds, 1.0)


func _make_sparks() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 46
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 14.0
	p.direction = Vector2(0, -1)
	p.spread = 30.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 12.0
	p.initial_velocity_max = 34.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(Style.PULSE, 0.0), Color(Style.GOLD, 0.95), Color(Style.GOLD, 0.0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	p.color_ramp = ramp
	return p


class _LayerCanvas:
	extends Control
	var owner_mountains: Mountains
	var index := 0

	func _draw() -> void:
		owner_mountains.draw_layer(self, index)
