shader_type spatial;
render_mode unshaded,depth_draw_never,cull_disabled;
#include "res://Shaders/Field.gdshaderinc"
void fragment(){
	float d=length(UV-.5)*2.;
	ALBEDO=vec3(.025,.035,.047);
	ALPHA=(1.-smoothstep(.03,1.,d))*(.49+.32*layers(UV*5.));
}
