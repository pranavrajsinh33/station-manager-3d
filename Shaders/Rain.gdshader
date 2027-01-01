shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;
uniform bool runoff=false;
uniform float strength=1.;
varying float opacity;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	float speed = 12.0 + fract(p.z * 3.28) * 4.0;
	float slope=runoff ? .015 : mix(.04,.17,strength);
	if(runoff){
		p.y=1.52+mod(p.y-TIME*speed*.43,4.65);
	}else{
		p.y = mod(p.y - TIME * speed,22.0);
		p.x += slope*(22.-p.y);
	}
	float lateral = abs(mod(p.x,28.0)-14.0);
	bool covered = abs(p.x)<56.0 && abs(p.z)<34.0 && abs(lateral-9.1)<4.1;
	vec3 eye = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	bool bridge=abs(p.z+39.)<2. && abs(p.x)<56. && p.y<11.8;
	bool hall=p.x< -51. && p.x> -62. && abs(p.z-51.)<12. && p.y<6.;
	bool platform=abs(p.x)<56. && abs(lateral-9.1)<4.7 && abs(p.z)<66. && p.y<1.5;
	bool office=abs(p.x+56.95)<2.29 && abs(p.z-59.)<3.4 && p.y>11.28 && p.y<14.52;
	bool sheltered=!runoff && (office||(covered && p.y<6.65)||bridge||hall||platform);
	opacity = (sheltered ? 0.0 : mix(.14,.34,strength)) * (1.0-smoothstep(45.0,120.0,length(eye)));
	VERTEX = eye + vec3(VERTEX.x,0.0,0.0) + mat3(VIEW_MATRIX)*vec3(-slope,1.0,0.0)*VERTEX.y;
}
void fragment() {
	ALBEDO = vec3(0.69,0.81,0.95);
	ALPHA = opacity;
}
