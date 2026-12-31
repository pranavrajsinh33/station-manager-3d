shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0,1) = 0.72;
uniform float metal : hint_range(0,1) = 0.0;
uniform float wetness = 0.0;
uniform float tile_m = 1.0;
uniform float wear = 0.055;
uniform bool use_maps = false;
uniform bool is_slab = false;
uniform bool is_ballast = false;
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 metres;
varying vec3 world_normal;

void vertex() {
	metres = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 axis = abs(n);
	vec2 world_uv = axis.y > 0.5 ? metres.xz : (axis.x > 0.5 ? metres.zy : metres.xy);
	vec2 coord = world_uv / tile_m;
	float grain = fract(52.982 * fract(dot(floor(coord * 90.0), vec2(0.0671, 0.00584))));
	float detail = clamp(1.0 - length(VERTEX) / 58.0, 0.0, 1.0);

	// Macro weathering breaks up tiling across long platforms and ballast corridors.
	float macro = value_noise(world_uv * 0.09) * 0.65 + value_noise(world_uv * 0.27) * 0.35;
	float weather = mix(0.88, 1.08, macro);

	ALBEDO = tint.rgb * weather * (1.0 + wear * (grain - 0.5) * detail);
	METALLIC = metal;
	ROUGHNESS = clamp(roughness + wear * (grain - 0.5) * detail, 0.08, 1.0);

	if (use_maps) {
		vec3 orm = texture(orm_map, coord).rgb;
		ALBEDO *= texture(base_map, coord).rgb;
		// Stronger normal-map relief for crisp close and mid-range surface detail.
		vec2 slope = texture(normal_map, coord).rg * 2.0 - 1.0;
		vec3 u = axis.y > 0.5 || axis.x <= 0.5 ? vec3(1, 0, 0) : vec3(0, 0, 1);
		vec3 v = axis.y > 0.5 ? vec3(0, 0, -1) : vec3(0, -1, 0);
		vec3 bumped = normalize(n + (u * slope.x + v * slope.y) * (0.42 + 0.68 * detail));
		NORMAL = normalize(mat3(VIEW_MATRIX) * bumped);
		AO = mix(1.0, orm.r, 0.92);
		ROUGHNESS = clamp(orm.g * mix(0.92, 1.08, macro), 0.14, 1.0);
		METALLIC = orm.b;
	}

	// Subtle Indian station platform stone expansion joints and foot-traffic wear.
	if (is_slab && axis.y > 0.5) {
		vec2 seam = abs(fract(world_uv * 0.5) - 0.5);
		float joint = smoothstep(0.475, 0.495, max(seam.x, seam.y));
		ALBEDO *= mix(1.0, 0.80, joint * (0.4 + 0.6 * detail));
		ROUGHNESS = mix(ROUGHNESS, 0.95, joint * 0.5);
	}

	// Oil darkening & rust tinting along active track ballast beds.
	if (is_ballast && axis.y > 0.5) {
		float oil = value_noise(world_uv * vec2(0.45, 0.12));
		ALBEDO *= mix(0.76, 1.02, oil);
	}

	float lane = abs(mod(metres.x, 28.0) - 14.0);
	bool roof = abs(metres.x) < 56.0 && abs(metres.z) < 34.0 && abs(lane - 9.1) < 4.1;
	float wet = roof ? 0.0 : wetness * max(n.y, 0.0);
	ALBEDO *= 1.0 - 0.34 * wet;
	ROUGHNESS = mix(ROUGHNESS, 0.16, wet);
}
