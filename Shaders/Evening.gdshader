shader_type sky;
#include "res://Shaders/Field.gdshaderinc"
uniform vec3 sun_dir=vec3(-.988,.15,0.);
uniform float day=.4;
uniform float sunlight=.95;
uniform float drift=0.;
uniform float cloud_cover=0.;
uniform float summer_heat=0.;

float density(vec2 p){
	return smoothstep(.42-.27*cloud_cover,.72-.13*cloud_cover,layers(p)+.12*(field(p*7.)-.5));
}
vec3 bank(vec3 sky_rgb,vec2 p,float spread,float coverage,float toward){
	float mass=density(p);
	float edge=density(p+sun_dir.xz*spread);
	float rim=clamp((mass-edge)*2.8,0.,1.);
	vec3 shade=mix(vec3(.043,.057,.11),vec3(.43,.52,.67),day);
	vec3 bright=mix(vec3(1.85,.65,.25),vec3(1.38,1.29,1.18),day);
	vec3 lit=shade+bright*sunlight*(1.-.85*cloud_cover)*(.43*(1.-edge)+rim*(.46+toward));
	return mix(sky_rgb,lit,coverage*mass);
}
void sky(){
	vec3 ray=EYEDIR;
	float h=max(ray.y,0.);
	float facing=max(dot(ray,sun_dir),0.);
	float halo=pow(facing,12.);
	float dusk=sunlight*(1.-day);
	vec3 top=mix(vec3(.017,.039,.105),vec3(.095,.34,.76),day);
	vec3 horizon=mix(vec3(.085,.12,.21),vec3(.69,.83,1.04),day);
	horizon+=vec3(1.08,.39,.14)*dusk*(.55+halo);
	horizon=mix(horizon,vec3(.95,.70,.44),summer_heat*day*.28);
	vec3 rgb=mix(horizon,top,pow(h,.48));
	rgb+=sunlight*vec3(1.,.58,.23)*(.43*halo+1.4*pow(facing,220.));
	rgb+=vec3(15.,9.,4.)*sunlight*pow(1.-cloud_cover,3.)*smoothstep(.99991,.99997,facing);
	float fade=smoothstep(.006,.13,h);
	vec2 q=ray.xz/(.12+h);
	rgb=bank(rgb,q*vec2(1.7,3.4)+vec2(drift,13.),.14,.49*fade,halo);
	rgb=bank(rgb,q*.88+vec2(4.3,drift*.68),.095,.95*fade,halo);
	vec3 grey=mix(vec3(.036,.055,.09),vec3(.32,.405,.51),day);
	rgb=mix(rgb,grey*(1.2-.43*h),cloud_cover*.64);
	COLOR=mix(vec3(.042,.046,.062)+day*vec3(.15,.12,.09),rgb,smoothstep(-.17,.02,ray.y));
}
