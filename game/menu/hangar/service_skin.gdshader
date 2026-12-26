shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 paint : source_color;
uniform vec3 trim : source_color;
uniform vec3 detail : source_color;
uniform vec3 stripe : source_color;
uniform int livery = 0;
uniform vec3 cured : source_color;
uniform float finish = 0.0;
uniform float echosound = 0.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stencil : repeat_disable, filter_linear_mipmap_anisotropic;
uniform bool cell = false;
uniform int variant = 0;
uniform float grade = 0.0;
uniform float proof_rating = 0.72;
uniform float aft = 2.0;
uniform float gauge = 0.0;
uniform float phase = 0.0;
varying vec3 rest;

void vertex() {
	// UV2 holds coordinates before splitting the two loaders into individual
	// moving parts. Reconstruct the same paint-space datum as the GLB shell.
	rest = vec3(UV2,UV.y);
	if (cell) {
		rest.x += sign(MODEL_MATRIX[3].x)*1.468;
	} else {
		rest.yz = mat2(vec2(0.992198,0.124675),vec2(-0.124675,0.992198))*rest.yz
			+ vec2(1.106,0.0);
	}
}

float line(float x, float width) {
	float px = max(0.00001, fwidth(x));
	return clamp((width + px*0.5 - abs(x))/px, 0.0, min(1.0, 2.0*width/px));
}

float chamfer(vec2 p, vec2 extent, float cut) {
	vec2 d = abs(p) - extent;
	return max(max(d.x, d.y), (d.x + d.y + cut)*0.7071);
}

vec3 relief(vec3 n, vec3 pos, float height) {
	vec3 a = dFdx(pos), b = dFdy(pos);
	vec3 r1 = cross(b,n), r2 = cross(n,a);
	float det = dot(a,r1);
	vec3 slope = (dFdx(height)*r1 + dFdy(height)*r2)*sign(det);
	return normalize(max(0.00000001,abs(det))*n - slope);
}

void fragment() {
	// Physical coordinates are encoded before cutting the curved surface.
	// Slots, rivet rows and maintenance marks stay registered while it opens.
	vec2 p = vec2(UV.x*0.66, UV.y);
	vec2 q = vec2(abs(p.x),p.y);
	float bend = q.y - q.x*(variant == 1 ? 0.56 : 0.30);
	float station = cell ? 0.72 : 0.55;
	float tail = cell ? aft : aft+0.10;
	float strip = abs(q.x - (cell ? 0.445 : 0.475));
	float join = min(abs(bend-station), abs(bend-tail));
	join = min(join,strip);
	float door = chamfer(q-vec2(0.315,1.32),vec2(0.109,0.235),0.046);
	if (cell) {
		door = chamfer(q-vec2(0.365,1.30),vec2(0.064,0.259),0.032);
	}
	float dist = min(join,abs(door));
	float fastener = length(vec2(q.x-(cell ? 0.471 : 0.508), mod(q.y+0.09,0.195)-0.0975));
	float rivet = line(fastener,0.0062);
	float recess = max(line(dist,0.0035),rivet);
	float rim = line(dist-0.008,0.0021) + line(fastener-0.008,0.002);
	float burnish = (1.0-smoothstep(0.003,0.047,dist));
	float weave = texture(grain, p*vec2(3.28,1.6)).r-0.5;
	float scuff = texture(grain, p*vec2(7.2,0.62)).r-0.5;
	float patch = texture(grain,p*0.29).r-0.5;
	float rough = clamp(0.463-0.029*grade + 0.082*weave + 0.097*patch+0.091*finish,0.36,0.69);
	vec3 body = mix(paint,cured,finish);
	vec3 insert = mix(trim,body*0.64,0.45*finish);
	vec3 base = mix(body,insert,0.081+0.085*smoothstep(0.455,0.605,q.x));
	if (livery == 2 || livery == 3) {
		float a = rest.z-0.59*abs(rest.x+1.16)+0.86*abs(rest.x-2.47);
		float b = 0.93*abs(rest.z-0.73)-abs(rest.x+0.56)+rest.z*0.58;
		base = mix(base,livery == 2 ? vec3(0.18,0.106,0.066) : detail,(1.0-smoothstep(0.78,0.80,abs(a-1.3)))*0.39);
		base *= 1.0-0.19*(1.0-smoothstep(0.64,0.66,abs(b+1.95)));
	}
	if (livery == 6) {
		vec2 sand = rest.xz+rest.y*vec2(0.32,-0.77);
		float dune = sand.x+0.63*sand.y+0.76*sin(sand.y*1.49+sand.x*0.42);
		base = mix(base,insert,0.52*(1.0-smoothstep(0.31,0.36,abs(mod(dune+1.165,2.33)-1.165))));
		base = mix(base,detail,0.36*(1.0-smoothstep(0.14,0.18,abs(mod(dune+1.745,2.33)-1.165))));
	}
	if (!cell) {
		float mask = (1.0-smoothstep(3.45,4.45,rest.z))*line(abs(rest.x)+0.061*max(0.0,rest.z)-0.335,0.042);
		base = mix(base,stripe,mask*(livery==0 ? 0.34 : 0.90));
	}
	float tape = smoothstep(0.05,0.29,finish)*line(strip-0.027,0.014);
	float saw = abs(mod(q.y+0.13,0.26)-0.13);
	float bond = smoothstep(0.38,0.5,finish)*line(strip-0.034-0.30*saw,0.008);
	float cured_edge = smoothstep(0.78,0.98,finish)*(1.0-smoothstep(0.0,0.101,strip));
	float skin_ram = min(1.0,0.18*tape+0.36*bond+0.55*cured_edge);
	base = mix(base,insert*0.67,skin_ram);
	base = mix(base,trim,0.24*(1.0-smoothstep(-0.004,0.0,door)));
	base *= 1.0 + 0.075*weave + 0.09*patch + 0.048*scuff;
	base = mix(base,detail,burnish*max(0.0,0.11+scuff*0.18));
	base *= (1.0 - 0.62*recess + 0.34*rim);
	// Original etched placard. Avoid stretching paint across the hinge seam.
	vec2 stamp = cell ? vec2(-p.x,0.665-p.y) : p-vec2(variant==0 ? -0.192 : 0.0,0.932);
	stamp = stamp / (cell ? vec2(0.232,0.077) : vec2(0.287,0.088)) + vec2(0.5);
	float ink = texture(stencil,stamp).r;
	ink *= (1.0-step(0.5,max(abs(stamp.x-0.5),abs(stamp.y-0.5))));
	ink *= 1.0-smoothstep(0.12,0.50,length(fwidth(stamp)));
	vec3 mark = (paint.g > 0.31) ? vec3(0.028,0.034,0.037) : vec3(0.58,0.61,0.58);
	base = mix(base,mark,ink*0.84);

	float lift = rim*0.00062-recess*0.00135+weave*0.00017+scuff*0.00007;
	NORMAL = relief(NORMAL,VERTEX,lift);
	ROUGHNESS = clamp(rough+0.13*recess-burnish*0.088+0.071*skin_ram,0.28,0.80);
	METALLIC = max(0.04,0.255+grade*0.03+rim*0.115-0.095*finish-0.09*skin_ram);
	CLEARCOAT = 0.13-0.099*finish;
	CLEARCOAT_ROUGHNESS = 0.435;
	AO = 1.0 - recess*0.36;
	SPECULAR = 0.37;
	if (cell) {
		// The inspection aperture progressively sweeps aft. Its high side
		// remains visible as an edged section, not an alpha-blended outer hull.
		float stop = mix(0.82,aft,gauge);
		float slice = chamfer(p-vec2(0.0,0.5*(0.82+stop)),
				vec2(0.365*gauge,0.5*(stop-0.82)),0.072*gauge);
		float lip = line(slice,0.007)*smoothstep(0.0,0.23,gauge);
		if (gauge > 0.001 && slice < 0.0) {discard;}
		base = mix(base,vec3(0.3,0.47,0.5),lip);
		EMISSION = vec3(0.069,0.21,0.25)*lip;
	} else {
		// Strain fringes concentrate around the hinge bosses and dissipate
		// along the new longitudinal webs. Visible only under proof load.
		float axis = q.x - 0.443 - 0.027*sin(3.1*q.y);
		float near_boss = length(vec2(axis, min(abs(q.y-0.65),abs(q.y-aft))));
		float wave = 0.5+0.5*sin(phase*4.2 - q.y*3.3);
		float load = mix(1.01,0.57,smoothstep(0.58,0.925,proof_rating));
		float field = (0.32*exp(-7.2*abs(axis))+0.63*exp(-4.3*near_boss)+0.16*wave)*load;
		float band = line(fract(field*9.0+0.5)-0.5,0.058);
		float mesh = line(fract(p.x*11.1)-0.5,0.022) + line(fract(bend*7.0)-0.5,0.022);
		float weight = gauge * smoothstep(0.02,0.25,q.y)*(1.0-smoothstep(aft+0.48,aft+1.1,q.y));
		vec3 cold = mix(vec3(0.014,0.143,0.25),vec3(0.03,0.57,0.49),smoothstep(0.08,0.40,field));
		vec3 field_color = mix(cold,vec3(0.92,0.38,0.096),smoothstep(0.44,0.86,field));
		base = mix(base,field_color,weight*(0.12+0.39*field));
		EMISSION = weight*field_color*(0.09+0.21*mesh+0.38*band);
	}
	ALBEDO = base*(1.0-0.135*echosound);
}
