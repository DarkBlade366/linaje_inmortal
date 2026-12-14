// Ink outline over the whole view: a thin dark line wherever the depth jumps
// (silhouettes, one piece in front of another), fading out in the distance.
// Drawn on a quad that covers the screen; reads only the depth buffer, so it
// works on the Mobile renderer.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 line_color : source_color = vec3(0.17, 0.12, 0.09);
uniform float thickness = 1.6;
// Relative depth jump that starts a line.
uniform float sensitivity = 0.012;
uniform float strength = 0.9;
uniform float fade_start = 70.0;
uniform float fade_end = 140.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = thickness / VIEWPORT_SIZE;
	float c = linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float near = c;
	near = min(near, linear_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX));
	near = min(near, linear_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX));
	near = min(near, linear_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX));
	near = min(near, linear_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX));
	// Only the far side of a jump draws, so the line hugs the nearer piece.
	float jump = (c - near) / max(near, 0.001);
	float edge = smoothstep(sensitivity, sensitivity * 2.0, jump);
	edge *= 1.0 - smoothstep(fade_start, fade_end, near);
	ALBEDO = line_color;
	ALPHA = edge * strength;
}
