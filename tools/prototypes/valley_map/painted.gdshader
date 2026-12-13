// Painted look for the valley: the sun's light falls off in a soft two-tone
// band instead of a smooth gradient, like brush shading on the references.
// The shaded side keeps only the sky's ambient light (cool, never black).
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
// Colour strength of the painting (1 keeps it, 0 is grey).
uniform float saturation = 1.0;
// Weathering: blotches of `stain` where the noise is high, faded colour.
uniform float weather = 0.0;
uniform vec3 stain : source_color = vec3(0.35, 0.33, 0.3);
uniform sampler2D weather_noise : filter_linear_mipmap, repeat_enable;
// Glow of the lit paper: the bright parts of the painting give off light.
uniform float glow = 0.0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_albedo_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_normal_tex = false;
uniform float normal_depth = 1.0;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_emission_tex = false;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
// Where the light turns into shade, and how soft the turn is.
uniform float band = 0.15;
uniform float softness = 0.1;

void fragment() {
	vec4 c = albedo;
	if (use_albedo_tex) {
		c *= texture(albedo_tex, UV);
	}
	float grey = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	float paper = smoothstep(0.62, 0.74, grey);
	float sat = saturation * (1.0 - 0.35 * weather);
	c.rgb = mix(vec3(grey), c.rgb, sat);
	if (weather > 0.0) {
		float n = texture(weather_noise, UV * 1.6).r;
		float m = smoothstep(0.45, 0.78, n) * weather * 0.5;
		c.rgb = mix(c.rgb, stain, m) * (1.0 - 0.08 * weather);
	}
	ALBEDO = c.rgb;
	ROUGHNESS = 1.0;
	if (use_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	vec3 e = emission_color;
	if (use_emission_tex) {
		e = texture(emission_tex, UV).rgb;
	}
	EMISSION = e * emission_energy + c.rgb * paper * glow;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(band - softness * 0.5, band + softness * 0.5, ndl) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * lit / PI;
}
