class_name ValleyClouds
extends Node3D
## The sea of clouds round the valley: everything past the floor's edge lies
## under it, the river's two ends too, so nobody sees where the land stops
## nor where the water comes from and goes. Later the world can open in any
## direction from under it.
##
## A few layers of drifting cloud, each a wide sheet whose cover grows from
## nothing at the floor's edge to whole beyond it. cover() says how covered a
## point is without the drifting, the same as the shader does.

const L := preload("res://src/world/valley_layout.gd")
## Where the cover starts and where it is whole, in the floor's own measure
## (1 is its edge: ValleyLayout.FLOOR_RADII from its centre).
const START := 0.9
const WHOLE := 1.04
## How far the drifting pushes the cover's edge outwards (same measure).
const WOBBLE := 0.1
## Each layer: its height and how far out its edge sits (added to START and
## WHOLE): the lower ones reach in further, so the edge has depth.
const LAYERS := [[1.2, 0.0], [3.5, 0.03], [6.0, 0.07]]
const SIZE := 420.0
const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 centre;
uniform vec2 radii;
uniform float start;
uniform float whole;
uniform float wobble;
uniform float seed;
uniform vec3 lit : source_color = vec3(0.97, 0.97, 0.99);
uniform vec3 shade : source_color = vec3(0.72, 0.76, 0.84);
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 drift = vec2(TIME * 0.6, TIME * 0.25);
	float n1 = texture(noise, (world_xz + drift + seed) / 90.0).r;
	float n2 = texture(noise, (world_xz - drift * 0.7 + seed * 2.0) / 31.0).r;
	float n = n1 * 0.65 + n2 * 0.35;
	// The drift only ever pushes the edge outwards: inside START it is always clear.
	float e = length((world_xz - centre) / radii) - n * wobble;
	float a = smoothstep(start, whole, e);
	// Puffs: thick where the noise is high, thinner between, never a hole
	// once the cover is whole.
	float puff = smoothstep(0.25, 0.75, n);
	ALPHA = a * mix(mix(0.75, 1.0, puff), 1.0, a);
	ALBEDO = mix(shade, lit, puff);
	EMISSION = ALBEDO * 0.25;
	ROUGHNESS = 1.0;
}
"""


func _ready() -> void:
	name = "Clouds"
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 256
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	noise.noise = fn
	var sh := Shader.new()
	sh.code = SHADER
	for k in LAYERS.size():
		var layer: Array = LAYERS[k]
		var mi := MeshInstance3D.new()
		mi.name = "Layer%d" % k
		var plane := PlaneMesh.new()
		plane.size = Vector2(SIZE, SIZE)
		mi.mesh = plane
		mi.position = Vector3(L.FLOOR_CENTRE.x, layer[0], L.FLOOR_CENTRE.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("noise", noise)
		mat.set_shader_parameter("centre", L.FLOOR_CENTRE)
		mat.set_shader_parameter("radii", L.FLOOR_RADII)
		mat.set_shader_parameter("start", START + layer[1])
		mat.set_shader_parameter("whole", WHOLE + layer[1])
		mat.set_shader_parameter("wobble", WOBBLE)
		mat.set_shader_parameter("seed", 37.0 * k)
		mat.render_priority = k
		mi.material_override = mat
		add_child(mi)


## How covered a point is by the lowest layer, before the drift: 0 open, 1
## hidden.
static func cover(p: Vector2) -> float:
	var e := ((p - L.FLOOR_CENTRE) / L.FLOOR_RADII).length()
	var lowest: Array = LAYERS[0]
	# The drift can push the edge out by WOBBLE: whole only past that.
	return smoothstep(START + lowest[1], WHOLE + lowest[1] + WOBBLE, e)
