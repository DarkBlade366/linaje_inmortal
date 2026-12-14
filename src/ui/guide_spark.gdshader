// The guide spark, drawn on quads that always face the camera.
// look 0: the flame itself, a drop of fire, white at the heart, gold, then
//         a soft orange rim, licking upwards and never still;
// look 1: the halo round it, a soft round glow;
// look 2: the sparks it sheds, small round motes coloured by the particles.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;

uniform int look = 0;
// How bright the spark burns: 1 at rest, more while it speaks.
uniform float brightness : hint_range(0.0, 3.0) = 1.0;
uniform vec3 heart : source_color = vec3(1.0, 0.99, 0.94);
uniform vec3 body : source_color = vec3(1.0, 0.80, 0.36);
uniform vec3 rim : source_color = vec3(1.0, 0.46, 0.12);
// A seed so two sparks never flicker together.
uniform float seed = 0.0;

varying vec4 mote;

float wave(float x) {
	return sin(x) * 0.6 + sin(x * 2.37 + 1.3) * 0.3 + sin(x * 5.11 + 2.1) * 0.1;
}

void vertex() {
	// Face the camera, keeping the place and size the node or particle gives.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	mote = COLOR;
}

void fragment() {
	float t = TIME + seed * 17.0;
	if (look == 0) {
		// The quad is twice as tall as wide; x in flame widths, y up from
		// the round belly near the bottom.
		vec2 q = vec2((UV.x - 0.5) * 1.0, (0.78 - UV.y) * 2.0);
		float up = max(q.y, 0.0);
		// It sways more the higher it goes, and its tip licks up and down.
		q.x += wave(q.y * 5.0 - t * 6.0) * 0.05 * up;
		q.x += wave(t * 1.9) * 0.015 * up;
		float lick = 1.0 + wave(t * 3.3) * 0.12;
		float reach = 0.95 * lick;
		float narrow = pow(clamp(1.0 - up / reach, 0.0, 1.0), 0.7);
		float width = 0.25 * max(narrow, 0.001);
		float side = abs(q.x) / width;
		float below = q.y < 0.0 ? -q.y / 0.24 : 0.0;
		float d = length(vec2(side, below));
		float flame = 1.0 - smoothstep(0.35, 1.0, d);
		flame *= 1.0 - smoothstep(reach * 0.8, reach, up);
		float core = (1.0 - smoothstep(0.0, 0.55, d)) * (1.0 - smoothstep(0.0, reach * 0.55, up));
		vec3 colour = mix(rim, body, smoothstep(0.95, 0.4, d));
		colour = mix(colour, heart, core);
		float strength = flame * (0.75 + 0.35 * brightness) + core * 0.5;
		ALBEDO = colour * strength;
		ALPHA = 0.0;
	} else if (look == 1) {
		float d = length(vec2(UV.x - 0.5, UV.y - 0.5)) * 2.0;
		float breath = 1.0 + wave(t * 2.3) * 0.08;
		float glow = exp(-d * d * 6.0 / breath) * (1.0 - smoothstep(0.7, 1.0, d));
		ALBEDO = mix(rim, body, glow) * glow * 0.26 * brightness;
		ALPHA = 0.0;
	} else {
		float d = length(vec2(UV.x - 0.5, UV.y - 0.5)) * 2.0;
		float dot = exp(-d * d * 7.0) * (1.0 - smoothstep(0.8, 1.0, d));
		ALBEDO = mix(mote.rgb, heart, dot * 0.5) * dot * mote.a * 1.4;
		ALPHA = 0.0;
	}
}
