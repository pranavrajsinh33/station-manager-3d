shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
#include "res://Shaders/Field.gdshaderinc"
uniform bool clear_signal=false;
uniform float damp=0.;
void fragment(){
	vec2 q=UV*2.-1.;
	float grain=field(vec2(q.x*5.,q.y*62.));
	float glint=1.-smoothstep(.03,.94,abs(q.x+(grain-.5)*.32));
	float edge=1.-smoothstep(.06,.98,abs(q.y));
	float grazing=.26+.74*pow(1.-abs(dot(NORMAL,VIEW)),2.);
	ALBEDO=clear_signal?vec3(.03,1.,.14):vec3(1.,.055,.012);
	ALPHA=damp*glint*edge*grazing*(.19+.73*grain);
}
