shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0]*size.x, INV_VIEW_MATRIX[1]*size.y, INV_VIEW_MATRIX[2]*size.z, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a*(1.0-smoothstep(0.08,1.0,dot(p,p)));
}
