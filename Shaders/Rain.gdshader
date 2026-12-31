shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;
varying float opacity;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	float speed = 12.0 + fract(p.z * 3.28) * 4.0;
	p.y = mod(p.y - TIME * speed,22.0);
	p.x += 0.12 * (22.0-p.y);
	float lateral = abs(mod(p.x,28.0)-14.0);
	bool covered = abs(p.x)<56.0 && abs(p.z)<34.0 && abs(lateral-9.1)<4.1;
	vec3 eye = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	opacity = (covered && p.y<6.65 ? 0.0 : 0.29) * (1.0-smoothstep(45.0,120.0,length(eye)));
	VERTEX = eye + vec3(VERTEX.x,0.0,0.0) + mat3(VIEW_MATRIX)*vec3(-0.12,1.0,0.0)*VERTEX.y;
}
void fragment() {
	ALBEDO = vec3(0.69,0.81,0.95);
	ALPHA = opacity;
}
