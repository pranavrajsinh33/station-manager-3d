shader_type spatial;
render_mode cull_disabled;

#include "res://Shaders/Field.gdshaderinc"
varying vec3 local_position;
varying float height;
// The imported COLOR_0 values are linear. Compatibility shades in sRGB.
void vertex() {
	local_position=VERTEX;
	height=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
	if (OUTPUT_IS_SRGB) {
		vec3 c = max(COLOR.rgb, vec3(0.0));
		COLOR.rgb = mix(12.92 * c, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
	}
}

void fragment() {
	vec2 p=local_position.xy+local_position.z*vec2(.38,.56);
	float dust=layers(p*vec2(2.,.59));
	float skirt=1.-smoothstep(.52,1.78,height);
	float recess=(1.-smoothstep(.1,.27,max(COLOR.r,max(COLOR.g,COLOR.b))))*smoothstep(1.65,2.6,height);
	AO=1.-.45*recess-.34*skirt;
	ALBEDO=COLOR.rgb*(.78+.13*dust-.16*skirt)*(1.-.32*recess);
	METALLIC = 0.12;
	ROUGHNESS = .38+.16*dust+.14*skirt;
	EMISSION = COLOR.rgb * 0.055;
}
