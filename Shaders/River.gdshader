shader_type spatial;
#include "res://Shaders/Field.gdshaderinc"
varying vec3 pos;
varying float crest;
void vertex(){
	vec2 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	float a=dot(p,vec2(.78,.34))+TIME*1.45;
	float b=dot(p,vec2(-.42,.93))+TIME*.86;
	crest=.68*sin(a)+.32*sin(b);
	VERTEX.y+=.16*crest;
	NORMAL=normalize(vec3(-.085*cos(a)+.022*cos(b),1.,-.037*cos(a)-.048*cos(b)));
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float i=clamp(floor((pos.z-68.)/48.+.5),-6.,3.);
	vec2 d=abs(pos.xz-vec2(-107.-13.*mod(i,3.),68.+48.*i))-vec2(1.5,5.);
	float hull=length(max(d,vec2(0.)))+min(max(d.x,d.y),0.);
	float shore=min(hull,43.-abs(pos.x+138.));
	float ripple=layers(pos.xz*vec2(1.5,3.)+vec2(.42,-.2)*TIME);
	float froth=layers(pos.xz*4.-TIME*.26);
	float foam=smoothstep(.51,.78,froth+crest*.16)*(1.-smoothstep(.0,1.05,shore));
	foam+=smoothstep(.91,1.15,crest+.29*(froth-.5))*.42;
	float occlusion=mix(.31,1.,smoothstep(.0,2.1,shore));
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(dFdx(ripple),0.,dFdy(ripple))*.38);
	ALBEDO=mix(vec3(.045,.23,.23)*(.83+.38*ripple),vec3(.81,.88,.79),foam)*occlusion;
	ROUGHNESS=.12+.12*ripple+.52*foam;
	SPECULAR=.72*occlusion;
	AO=occlusion;
}
void light(){
	float back=pow(max(dot(-VIEW,LIGHT),0.),6.)*smoothstep(.46,1.,crest);
	float glint=pow(max(dot(normalize(VIEW+LIGHT),NORMAL),0.),128.);
	DIFFUSE_LIGHT+=(ALBEDO*max(dot(NORMAL,LIGHT),0.)+vec3(.14,.74,.54)*back)*LIGHT_COLOR*ATTENUATION/PI;
	SPECULAR_LIGHT+=vec3(glint)*LIGHT_COLOR*ATTENUATION;
}
