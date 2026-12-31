shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://Shaders/Field.gdshaderinc"
varying vec2 metres;
void vertex() {
	metres = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
	// A 60 mm grid with rounded studs. Fade out subpixel detail in wide views.
	vec2 grid = metres/0.06;
	float visibility = 1.0-smoothstep(0.23,0.95,length(fwidth(grid)));
	vec2 local = fract(grid)-0.5;
	float r = length(local);
	float edge = smoothstep(0.08,0.17,r)*(1.0-smoothstep(0.17,0.26,r));
	vec2 slope = local/max(r,0.001)*edge*visibility*0.62;
	float joint = 1.0-smoothstep(0.002,0.006,abs(mod(metres.y+0.15,0.3)-0.15));
	float wear = 1.0-visibility*(0.17*joint+0.12*edge);
	ALBEDO = vec3(0.97,0.64,0.055)*wear*(.92+.13*layers(metres*3.));
	ROUGHNESS = 0.72-0.18*visibility*(1.0-smoothstep(0.12,0.2,r));
	NORMAL = normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(slope.x,0.0,slope.y));
}
