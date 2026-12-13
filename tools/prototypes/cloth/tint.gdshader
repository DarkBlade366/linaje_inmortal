// Paints a texture in another colour keeping its light and dark: the iris of an eye, the eyebrows.
// Unshaded, as VRoid draws the face (KHR_materials_unlit): shaded, the eyes came out darker than their
// colour (amber and gold read olive).
shader_type spatial;
render_mode cull_disabled, specular_disabled, unshaded;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 colour : source_color = vec3(0.3, 0.5, 0.9);
// the texture's own average lightness (linear; wardrobe.gd mean_light()), painted exactly in the colour
uniform float mean_light = 0.5;

void fragment() {
	vec4 t = texture(tex, UV);
	float l = dot(t.rgb, vec3(0.2126, 0.7152, 0.0722)) / max(mean_light, 0.01);
	ALBEDO = clamp(colour * l, 0.0, 1.0);
	ROUGHNESS = 1.0;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
