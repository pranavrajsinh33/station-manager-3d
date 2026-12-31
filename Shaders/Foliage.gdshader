shader_type spatial;
render_mode cull_disabled;
#include "res://Shaders/Field.gdshaderinc"
varying float shelter;
void vertex(){
	shelter=INSTANCE_CUSTOM.x;
	vec3 anchor=MODEL_MATRIX[3].xyz;
	VERTEX.x+=.045*sin(TIME*1.8+anchor.z*.63+anchor.x)*(1.-UV.y);
}
void fragment(){
	// A spray of tapered leaves on each crossed card.
	vec2 uv=UV*vec2(5.,6.);
	vec2 cell=floor(uv);
	float r=seed2(cell);
	vec2 a=fract(uv)-.5;
	a.x+=a.y*(r-.5)*1.35;
	float blade=abs(a.x)+.68*a.y*a.y*2.;
	float mask=max(blade-.32-.11*r,length(UV-.5)-.49);
	if(mask>0.) discard;
	float grain=field(uv*2.);
	ALBEDO=mix(vec3(.12,.25,.055),vec3(.48,.62,.16),r*.63+grain*.37)*(.52+.48*shelter);
	ALBEDO+=.06*(1.-smoothstep(.0,.035,abs(a.x)));
	AO=shelter;
	ROUGHNESS=.85;
	if(!FRONT_FACING) NORMAL=-NORMAL;
}
void light(){
	float wrap=.27+.73*max(dot(NORMAL,LIGHT),0.);
	float trans=pow(max(dot(-VIEW,LIGHT),0.),5.)*shelter;
	DIFFUSE_LIGHT+=(ALBEDO*wrap+vec3(.68,.82,.15)*trans)*LIGHT_COLOR*ATTENUATION/PI;
}
