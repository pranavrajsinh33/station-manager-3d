shader_type spatial;
render_mode cull_disabled;
#include "res://Shaders/Field.gdshaderinc"
varying vec2 p;
void vertex(){ p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz; }
void fragment(){
	float dust=layers(p*2.);
	ALBEDO=vec3(.14,.46,.54)*(.86+.19*dust);
	ROUGHNESS=.09+.16*dust;
	METALLIC=.22;
	ALPHA=.26+.16*dust+.18*pow(1.-abs(dot(VIEW,NORMAL)),3.);
}
