shader_type spatial;
render_mode cull_disabled;

// The imported COLOR_0 values are linear. Compatibility shades in sRGB.
void vertex() {
	if (OUTPUT_IS_SRGB) {
		vec3 c = max(COLOR.rgb, vec3(0.0));
		COLOR.rgb = mix(12.92 * c, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * 0.84;
	METALLIC = 0.12;
	ROUGHNESS = 0.49;
	EMISSION = COLOR.rgb * 0.055;
}
