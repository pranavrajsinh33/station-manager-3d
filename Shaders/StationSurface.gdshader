shader_type spatial;
#include "res://Shaders/Field.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness = .72;
uniform float metal = 0.0;
uniform float rainfall=0.0;
uniform float wetness = 0.0;
uniform float glow = 0.0;
uniform float yard_glow = 0.0;
uniform int finish = 0;
uniform bool local_space=false;
uniform bool vertex_paint=false;
varying vec3 local_pos;
varying vec3 metres;
varying vec3 wn;
void vertex(){
	local_pos=VERTEX;
	metres=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 n=normalize(wn);
	vec2 p=abs(n.y)>.6?metres.xz:(abs(n.x)>.6?metres.zy:metres.xy);
	if(local_space) p=local_pos.xy+local_pos.z*vec2(.61,.79);
	float broad=layers(p*.76);
	float detail=1.-smoothstep(.02,.25,length(fwidth(p)));
	float grit=(field(p*36.)-.5)*detail;
	float tone=.88+.21*broad+.085*grit;
	float cavity=1.;
	float relief=.05;
	vec3 base=tint.rgb;
	if(vertex_paint){
		vec3 paint=max(COLOR.rgb,vec3(0.));
		base*=OUTPUT_IS_SRGB?pow(paint,vec3(.45455)):paint;
	}
	float foot=1.-smoothstep(.04,1.65,metres.y);
	if(finish==1 || finish==2){ // ribbed bark and sawn planks
		vec2 uv=finish==1?p:p.yx;
		float grain=layers(uv*vec2(26.,2.1)+broad*2.);
		float groove=smoothstep(.53,.81,grain);
		tone=.7+.42*broad+.32*grain-.28*groove;
		if(finish==2){
			float seam=abs(fract(uv.x*5.)-.5);
			tone+=.08*sin(uv.x*160.+grain*13.)*detail;
			cavity=1.-.31*smoothstep(.46,.5,seam)*detail;
		}
		relief=.16;
	}else if(finish==3){ // fired clay
		vec2 tile=p*vec2(4.,3.);
		tile.x+=.5*mod(floor(tile.y),2.);
		vec2 f=fract(tile);
		tone*=.88+.18*seed2(floor(tile))+.09*sin(6.283*f.x);
		cavity=.73+.27*smoothstep(.0,.15,f.y);
		relief=.24;
	}else if(finish==4 || finish==5){ // masonry and plaster
		cavity=1.-foot*(.36+.24*broad);
		base=mix(base,vec3(.25,.32,.12),foot*smoothstep(.52,.79,broad+grit*.18)*.74);
		tone+=grit*.19;
		if(finish==5){
			vec2 b=p*vec2(3.,8.);
			b.x+=floor(b.y)*.5;
			vec2 f=abs(fract(b)-.5);
			tone+=.14*(seed2(floor(b))-.5);
			cavity*=1.-.23*smoothstep(.42,.49,max(f.x,f.y))*detail;
		}
		relief=.13;
	}else if(finish==6 || finish==7){ // ballast and riverbank
		float crags=abs(2.*layers(p*6.)-1.);
		tone=.73+.34*broad+.4*crags+grit*.33;
		if(finish==7){
			float moss=smoothstep(.39,.66,broad+.19*crags);
			base=mix(vec3(.39,.27,.16),vec3(.28,.4,.15),moss);
		}
		relief=.33;
	}else if(finish==8){ // mountain rock, moss at sheltered elevations
		float ledge=layers(vec2(metres.x+metres.z,metres.y*3.)*.12);
		base=mix(vec3(.33,.27,.24),vec3(.28,.36,.19),smoothstep(.55,.95,n.y)*smoothstep(.2,.64,ledge));
		tone=.67+.31*ledge+.31*broad;
		cavity=.62+.38*smoothstep(.0,.85,n.y);
	}else if(finish==9){
		cavity=.38+.22*broad;
	}else if(finish==10){
		tone=.91+.13*broad+.09*field(p*vec2(5.,128.))*detail;
	}
	float wet=0.;
	float puddle=0.;
	if(wetness>.001){
		float edge=abs(abs(mod(metres.x,28.)-14.)-9.1);
		bool covered=abs(metres.x)<56. && abs(metres.z)<34. && edge<4.1 && metres.y<6.;
		float exposed=covered ? .08 : 1.;
		wet=wetness*exposed*(.4+.6*smoothstep(.17,.73,broad));
		if(n.y>.88 && metres.y<1.39 && finish!=10 && !covered){
			float pool=field(p*.43)+.24*broad;
			puddle=smoothstep(.69,.775,pool)*smoothstep(.08,.64,wetness);
			relief*=1.-.95*puddle;
			if(rainfall>.01 && puddle>.01 && detail>.01){
				vec2 cell=floor(p*1.8);
				float age=fract(TIME*1.7+seed2(cell)*8.);
				float radius=length(fract(p*1.8)-.5);
				float ripple=sin(86.*(radius-age*.45))*(1.-smoothstep(.01,.09,abs(radius-age*.45)));
				tone+=rainfall*puddle*ripple*(1.-age)*.21;
			}
		}
	}
	float h=tone*cavity;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 grad=dFdx(h)*cross(dy,NORMAL)+dFdy(h)*cross(NORMAL,dx);
	NORMAL=normalize(NORMAL-grad*relief*detail/max(.0001,length(cross(dx,dy))));
	ALBEDO=base*tone*mix(.5,1.,cavity)*(1.-.32*wet);
	AO=cavity;
	ROUGHNESS=clamp(roughness+.13*(broad-.5)-.52*wet,.09,1.);
	ROUGHNESS=mix(ROUGHNESS,.065,puddle);
	METALLIC=mix(metal,.32,puddle);
	ALBEDO=mix(ALBEDO,vec3(.09,.13,.16),puddle*.48);
	EMISSION=base*glow*tone;
	if(yard_glow>0.001 && abs(metres.z)>78.0 && abs(metres.z)<368.0 && abs(metres.x)<82.0 && metres.y<10.5){
		float az=abs(metres.z);
		float edge_fade=smoothstep(78.0,96.0,az)*(1.0-smoothstep(340.0,368.0,az));
		float side_fade=1.0-smoothstep(60.0,82.0,abs(metres.x));
		// Fast mobile-friendly quadratic lamp pools (no exp() per pixel).
		float dz_side=abs(mod(az-94.0+19.0,38.0)-19.0);
		float dx_side=abs(metres.x)-56.0;
		float sp=max(0.0,1.0-(dx_side*dx_side*0.0020+dz_side*dz_side*0.0023));
		float side_pool=sp*sp;
		float dz_gantry=abs(mod(az-101.0+16.0,32.0)-16.0);
		float dx_lane=abs(mod(metres.x+14.0,28.0)-14.0);
		float gp=max(0.0,1.0-(dx_lane*dx_lane*0.0036+dz_gantry*dz_gantry*0.0028));
		float gantry_pool=gp*gp;
		float corridor=0.22*(1.0-smoothstep(48.0,78.0,abs(metres.x)));
		float pool=clamp(side_pool*1.15+gantry_pool*0.85+corridor,0.0,1.6)*edge_fade*side_fade;
		float reflect_boost=1.0+wet*0.65+(finish==10?0.45:0.0);
		vec3 warm=vec3(1.0,0.82,0.56);
		EMISSION+=mix(ALBEDO,vec3(0.75,0.68,0.58),0.22)*warm*pool*yard_glow*reflect_boost;
	}
	if(finish==8){
		float haze=smoothstep(130.,465.,length(VERTEX));
		ALBEDO*=1.-haze*.5;
		EMISSION+=vec3(.19,.23,.31)*haze;
	}
}
