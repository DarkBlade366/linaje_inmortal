class_name Backdrop
extends ColorRect
## The night behind every screen: dark paper, a slow mist and a warm light
## low on the page, as if a lamp were lit just out of sight.

const SHADER := "
shader_type canvas_item;

uniform vec4 night : source_color;
uniform vec4 high : source_color;
uniform vec4 glow : source_color;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float size = 0.5;
	for (int i = 0; i < 4; i++) {
		total += size * noise(p);
		p *= 2.0;
		size *= 0.5;
	}
	return total;
}

void fragment() {
	vec2 uv = UV;
	vec3 color = mix(high.rgb, night.rgb, smoothstep(0.0, 0.75, uv.y));
	// Mist drifting sideways, thicker in the middle of the page.
	float mist = fbm(vec2(uv.x * 2.2 + TIME * 0.012, uv.y * 4.0 - TIME * 0.004));
	float band = smoothstep(0.15, 0.5, uv.y) * (1.0 - smoothstep(0.55, 0.95, uv.y));
	color += vec3(0.09, 0.10, 0.13) * mist * band;
	// The lamp out of sight.
	float lamp = 1.0 - smoothstep(0.0, 0.75, distance(uv, vec2(0.5, 0.52)) * vec2(1.0, 1.0).x);
	color += glow.rgb * lamp * lamp * 0.10;
	// Paper grain and darker edges.
	color += (hash(uv * vec2(720.0, 1280.0)) - 0.5) * 0.018;
	color *= 1.0 - 0.55 * pow(distance(uv, vec2(0.5)) * 1.25, 2.6);
	COLOR = vec4(color, 1.0);
}
"


func _ready() -> void:
	color = Style.NIGHT
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	shader_material.set_shader_parameter("night", Style.NIGHT)
	shader_material.set_shader_parameter("high", Style.NIGHT_HIGH)
	shader_material.set_shader_parameter("glow", Style.GOLD)
	material = shader_material
