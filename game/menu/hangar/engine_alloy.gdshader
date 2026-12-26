shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D field : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 casing : source_color = vec3(0.41, 0.45, 0.50);
uniform vec3 cured : source_color;
uniform float finish=0.;
uniform float echosound=0.;
uniform float soak = 0.0;
uniform float flame = 0.0;
uniform float clock_s = 0.0;
uniform float insulation = 0.0;

// Linear reflected colour and roughness. Order agrees with engine_turning.gd.
const vec4 FINISH[15] = vec4[15](
	vec4(0.233,0.245,0.265,0.36), vec4(0.552,0.583,0.584,0.25),
	vec4(0.301,0.268,0.224,0.405), vec4(0.098,0.112,0.137,0.414),
	vec4(0.074,0.084,0.095,0.498), vec4(0.015,0.018,0.023,0.701),
	vec4(0.410,0.389,0.342,0.568), vec4(0.353,0.374,0.393,0.343),
	vec4(0.391,0.235,0.101,0.340), vec4(0.058,0.042,0.029,0.479),
	vec4(0.156,0.181,0.211,0.305), vec4(0.176,0.192,0.209,0.435),
	vec4(0.145,0.153,0.153,0.526), vec4(0.273,0.061,0.016,0.438),
	vec4(0.109,0.122,0.134,0.398));
const float METAL[15] = float[15](.88,.95,.89,.81,.31,.14,.08,.84,.89,.62,.79,.44,.16,.32,.81);

varying vec3 part;
varying float batch;

void vertex() {
	part = VERTEX;
	batch = fract(float(INSTANCE_ID)*.61803399);
}

void fragment() {
	int kind = clamp(int(UV.x+.5),0,14);
	float load = UV.y;
	vec4 stock = FINISH[kind];
	vec3 paint = stock.rgb;
	if(kind==11){
		paint=mix(casing,cured,finish*.821)*(1.-.09*echosound);
		stock.a+=.084*finish;
	}
	float is_metal = smoothstep(.31,.83,METAL[kind]);
	// Stationary tool marks, diffusion oxidation and oil haze. The texture
	// follows each individual leaf and sleeve through installation.
	vec2 sheet = vec2(part.x*.68+part.y,part.z+part.x*.17);
	float grain = texture(field,sheet*vec2(.77,.17)+batch).r-.5;
	float spot = texture(field,sheet*.329+vec2(batch,.16)).r-.5;
	float grooves = (part.z+part.y*.007+grain*.002)*133.0;
	float filt = 1.-smoothstep(.19,.54,fwidth(grooves));
	float brush = filt*sin(grooves*6.2831853);
	float oxide = smoothstep(.17,.58,load)*(.52+.48*sin(part.z*7.9+spot*4.4+batch));
	vec3 patina = mix(vec3(.67,.76,.89),vec3(1.,.81,.58),oxide);
	paint *= mix(vec3(1.),patina,is_metal*min(.74,load*1.11));
	paint *= 1.+.12*grain+.10*spot+.026*brush+.036*(batch-.5);
	// The exposed hot end has a dark diffusion layer with a narrow band
	// of straw, blue and oxide violet just inside the rolled lip.
	float leaf = float(part.z < 1.432 && load>.205 && kind!=11 && kind!=5);
	float burnish = smoothstep(.299,1.194,part.z+.103*spot)*leaf;
	vec3 bloom = vec3(.41,.475,.572)+vec3(.121,.058,.092)*cos(14.4*part.z+2.3*spot+vec3(0.,2.1,4.2));
	paint *= mix(vec3(1.),bloom,.869*burnish);
	stock.a+=.105*burnish+.016*leaf;
	paint *= 1.-smoothstep(.45,.79,load)*.69;
	// Sub-0.1 mm surface relief in view-space derivatives. This deliberately
	// does not depend on UV tangents on the turned and lofted surfaces.
	vec3 du = dFdx(VERTEX);
	vec3 dv = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 v = cross(dv,n);
	vec3 u = cross(n,du);
	float det = dot(du,v);
	float depth = .000088*grain+.00008*spot+.000007*brush;
	// Recessed shingle joints, axial cooling slots and slightly different
	// oxide growth on adjacent leaves keep the hot inner skin legible.
	float liner = float((kind==6 || kind==3) && load>.66 && part.z<1.65);
	float channel = abs(fract((part.y+part.x*.12)*26.)-.5);
	float slots = liner*(1.-smoothstep(.025,.091+fwidth(channel),channel));
	slots *= 1.-smoothstep(.19,.53,fwidth(channel));
	float lip_cool = smoothstep(.18,1.26,part.z);
	paint *= 1.-liner*(.26+.39*lip_cool)-.28*slots;
	depth -= slots*.00023;
	if (kind==11 && part.y<0.0) {
		// Rolled lower skins use the duct axis for layout. Quarter-turn fasteners
		// follow the service perimeter instead of a repeating square grid.
		float arc=atan(part.x,-part.y+.00001);
		float station=part.z+.065*abs(arc);
		float sill=abs(abs(arc)-.753);
		float split=min(abs(station-.332),min(abs(station-2.44),abs(part.z-4.312)));
		vec2 well=abs(vec2(arc+.265,part.z-1.364))-vec2(.245,.695);
		float hatch=max(max(well.x,well.y),.707*(well.x+well.y+.121));
		float bay=max(max(abs(arc-.26)-.36,abs(part.z-1.504)-.738),
			.707*(abs(arc-.26)+abs(part.z-1.504)-.98));
		float seam=min(abs(hatch),min(abs(bay),min(sill,split)));
		float aa=max(.00046,.52*length(fwidth(part)));
		float cut=clamp((.0048-seam)/aa+.5,0.,min(1.,.0096/aa));
		float bevel=clamp((.0037-abs(seam-.0093))/aa+.5,0.,min(1.,.0074/aa));
		float stud=length(vec2(seam-.024,mod((sill<split ? part.z : arc)+.048,.096)-.048));
		float pin=clamp((.008-stud)/aa+.5,0.,1.)*(1.-smoothstep(.014,.06,aa));
		paint*=1.-.715*cut+.164*bevel-.38*pin-.19*(1.-step(0.,hatch))-.325*(1.-step(0.,bay));
		paint=mix(paint,vec3(.084,.092,.108)*(.93+.17*spot),smoothstep(2.539,2.664,part.z)*.47);
		stock.a+=.108*cut+.047*smoothstep(3.7,4.312,part.z);
		depth+=(-.00168*cut+.00052*bevel-.0011*pin)*(1.-smoothstep(.027,.061,aa));
	}
	vec3 slope = (dFdx(depth)*v+dFdy(depth)*u)*sign(det);
	NORMAL = normalize(n-slope/max(abs(det),.00000001));
	// Intake apron, countersunk retaining ring and longitudinal doubler.
	if(kind==11 && part.z<-.8) {
		float seam=abs(part.z+1.882+.33*part.x+.14*part.y);
		float px=clamp(fwidth(seam),.0004,.16);
		float recess=1.-smoothstep(.002,.006+px*.61,seam);
		float spine=abs(part.y+.524+.086*part.z-.118*part.x);
		float band=1.-smoothstep(.025,.12,spine);
		paint*=1.-.53*recess-.084*band;
		stock.a+=.08*recess-.04*band;
	}
	ALBEDO = paint;
	METALLIC = METAL[kind]-(kind==11?.124*finish:0.);
	ROUGHNESS = clamp(stock.a+grain*.13+spot*.06+brush*.023,.22,.76);
	AO = 1.-load*.21;
	// The compressor turns inside a dark duct, with radial shadow at both
	// the shroud and hub. The vane's leading edge catches the entrance light.
	if(kind==14) {
		float radius = length(part.xy);
		float open = smoothstep(.092,.192,radius)*(1.-smoothstep(.289,.402,radius));
		AO = .19+.49*open;
		AO_LIGHT_AFFECT = .79;
		ROUGHNESS += .065*(1.-open);
	}
	if(kind==5 && part.z<-.42) {
		AO = mix(.41,.91,smoothstep(1.76,2.51,-part.z));
		AO_LIGHT_AFFECT = .76;
	}
	// Fuel lights the recessed flame holders rapidly. The liner and lip
	// respond on a separate time constant, remaining hot after fuel cut.
	float hot = soak*load*(1.-insulation*.22*(1.-load));
	hot *= 1.-liner*(.125+.45*lip_cool+.079*batch-.11*spot)-.09*slots;
	float incandescent = pow(smoothstep(.155,1.,hot),2.);
	vec3 radiation = vec3(.61,.067+.117*hot,.009+.021*hot)*incandescent;
	vec3 ignition = vec3(0.);
	if (kind==9) {
		float roll = .935+.065*sin(clock_s*21.1+part.x*41.+batch*5.73);
		ignition = mix(vec3(1.,.18,.026),vec3(1.,.46,.125),smoothstep(.22,.83,flame));
		ignition *= (.75+1.24*flame)*smoothstep(.02,.36,flame)*roll;
	}
	EMISSION = radiation+ignition;
}
