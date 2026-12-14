// The dye shader for sheer cloth (a face veil): painted the same way, but see-through, so the face
// shows behind it.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled;

uniform sampler2D dye_map : filter_linear_mipmap, repeat_enable;
uniform vec3 colour_1 : source_color = vec3(0.9, 0.9, 0.95);
uniform vec3 colour_2 : source_color = vec3(0.9, 0.75, 0.3);
uniform vec3 colour_3 : source_color = vec3(0.9, 0.2, 0.2);
// how much of what is behind the cloth it hides
uniform float opacity = 0.5;
// the veil's UV (build_ornaments.py): its top edge lies at v 0.70, its sides at u 0.11 and 0.89. The cloth
// thins out towards the top edge and the sides: cut off hard there, it read as a surgical mask
uniform float top_v = 0.70;
uniform float side_u = 0.11;

void fragment() {
	vec4 d = texture(dye_map, UV);
	vec3 base = mix(mix(colour_1, colour_2, d.g), colour_3, d.b);
	vec3 col = base * (0.35 + 1.05 * d.r);
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 1.0;
	float edge = smoothstep(top_v, top_v - 0.10, UV.y)
		* smoothstep(side_u, side_u + 0.10, UV.x) * smoothstep(1.0 - side_u, 0.9 - side_u, UV.x);
	ALPHA = d.a * opacity * edge;
}
