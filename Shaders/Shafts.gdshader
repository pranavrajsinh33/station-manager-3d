shader_type spatial;
render_mode blend_add,unshaded,fog_disabled,cull_disabled,depth_draw_never,depth_test_disabled;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_dir;
uniform float intensity;
uniform int samples=8;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}
// Project samples toward the sun onto the eight canopy roofs and footbridge.
float opening(vec3 p){
	vec2 roof=p.xz+sun_dir.xz*(6.4-p.y)/max(.085,sun_dir.y);
	float dx=abs(abs(mod(roof.x,28.)-14.)-9.1);
	float covered=(1.-smoothstep(3.9,4.3,dx))*(1.-smoothstep(33.,35.,abs(roof.y)));
	float ribs=smoothstep(.07,.16,abs(fract(dx)-.5));
	float truss=smoothstep(.07,.27,abs(mod(roof.y+4.,8.)-4.));
	float glass=.38*ribs*truss*(1.-smoothstep(2.45,2.7,dx));
	float passage=1.-covered*(1.-glass)*step(abs(roof.x),56.)*step(p.y,6.4);
	vec2 bridge=p.xz+sun_dir.xz*(11.68-p.y)/max(.085,sun_dir.y);
	return passage*(1.-step(abs(bridge.y+39.),1.95)*step(abs(bridge.x),56.)*step(p.y,11.68));
}
void fragment(){
	float depth=texture(scene_depth,SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 clip=vec3(SCREEN_UV,depth)*2.-1.;
	#else
	vec3 clip=vec3(SCREEN_UV*2.-1.,depth);
	#endif
	vec4 eye=INV_PROJECTION_MATRIX*vec4(clip,1.);
	vec3 ray=mat3(INV_VIEW_MATRIX)*normalize(eye.xyz);
	float stride=min(136.,length(eye.xyz)/max(eye.w,.00001))/float(samples);
	float jitter=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711,.00584))));
	float total=0.;
	for(int i=0;i<12;i++){
		if(i>=samples) break;
		vec3 p=CAMERA_POSITION_WORLD+ray*((float(i)+jitter)*stride);
		total+=opening(p)*exp(-.115*max(p.y,0.));
	}
	float phase=.14+.86*pow(max(0.,dot(ray,sun_dir)),5.);
	ALBEDO=vec3(1.,.68,.34)*total*stride*.0036*phase*intensity;
	ALPHA=1.;
}
