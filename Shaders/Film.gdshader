shader_type canvas_item;
render_mode unshaded;
uniform float heat=0.;
uniform float bloom=.045;
uniform float exposure=0.58;
vec3 bright(vec3 c){
	return c*smoothstep(.64,.98,dot(c,vec3(.27,.62,.11)));
}
void fragment(){
	vec2 sample_uv=UV;
	if(heat>.001){
		float band=smoothstep(.22,.53,UV.y)*(1.-smoothstep(.68,.94,UV.y));
		float wave=sin(UV.y*208.+TIME*3.4+sin(UV.x*43.-TIME))*sin(UV.x*71.+UV.y*54.+TIME*2.);
		sample_uv.x=clamp(UV.x+heat*band*wave*.00115,0.,1.);
	}
	vec3 c=texture(TEXTURE,sample_uv).rgb;
	vec3 halo=vec3(0.);
	if(bloom>0.){
		for(int i=0;i<8;i++){
			float angle=float(i)*2.39996;
			vec2 step_uv=vec2(cos(angle),sin(angle))*(1.4+float(i)*.93)*TEXTURE_PIXEL_SIZE;
			halo+=bright(texture(TEXTURE,clamp(sample_uv+step_uv,vec2(0.),vec2(1.))).rgb);
		}
	}
	vec3 x=pow(max(c,vec3(0.)),vec3(2.2))+halo*(bloom*.125);
	// Preserve deep shadow visibility while reducing daylight and sky glare.
	x*=mix(0.83,exposure,smoothstep(0.0,0.19,max(x.r,max(x.g,x.b))));
	float luma=dot(x,vec3(.2126,.7152,.0722));
	x*=mix(vec3(.94,.99,1.085),vec3(1.075,1.015,.93),smoothstep(.04,.72,luma));
	// Soft shoulder and toe, normalized for the GLES viewport.
	x=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14);
	vec2 r=UV-.5;
	float vignette=1.-.13*smoothstep(.07,.5,dot(r,r));
	float grain=fract(52.982*fract(dot(FRAGCOORD.xy+floor(TIME*24.),vec2(.06711,.00584))))-.5;
	COLOR=vec4(pow(x,vec3(.45455))*vignette+grain*.012,1.);
}
