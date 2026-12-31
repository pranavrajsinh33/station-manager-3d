float seed2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x+q.y)*q.z);
}
float field(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(seed2(i),seed2(i+vec2(1,0)),f.x),
		mix(seed2(i+vec2(0,1)),seed2(i+1.0),f.x),f.y);
}
float layers(vec2 p) {
	mat2 turn=mat2(vec2(1.63,1.22),vec2(-1.22,1.63));
	return .56*field(p)+.29*field(turn*p+3.1)+.15*field(turn*turn*p+8.7);
}
