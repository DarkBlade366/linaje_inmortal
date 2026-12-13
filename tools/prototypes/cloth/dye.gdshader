// Paints a piece from its dye map: up to three colours (the cloth, its trim, an embroidery), keeping the
// shading, folds and embroidery of the original texture. Made by dye_zones.py.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D dye_map : filter_linear_mipmap, repeat_enable;
uniform vec3 colour_1 : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 colour_2 : source_color = vec3(0.9, 0.75, 0.3);
uniform vec3 colour_3 : source_color = vec3(0.9, 0.2, 0.2);
uniform float alpha_cut = 0.5;

void fragment() {
	vec4 d = texture(dye_map, UV);
	vec3 base = mix(mix(colour_1, colour_2, d.g), colour_3, d.b);
	float l = d.r;
	vec3 col = base * (0.35 + 1.05 * l);
	col = mix(col, vec3(1.0), smoothstep(0.82, 1.0, l) * 0.3);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 1.0;
	ALPHA = d.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
