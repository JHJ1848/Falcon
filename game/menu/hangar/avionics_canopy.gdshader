shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform vec3 transmitted : source_color = vec3(0.18, 0.31, 0.35);
uniform vec3 oxide : source_color = vec3(0.78, 0.58, 0.31);
uniform float laminate = 0.0;
uniform float windscreen = 0.0;
uniform sampler2D opaque_pass : hint_screen_texture, filter_linear, repeat_disable;
varying vec3 local;
varying vec3 world;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

// Finite distance reflection of the clerestory. The sky convolves the same
// paired lights for the rest of the aircraft. Here their angular separation
// and projected length change as the curved ballistic pane rises on its hinge.
vec3 trusses(vec3 dir, vec3 base) {
	vec2 roof=base.xz/10.6 + dir.xz*(1.-base.y/10.6)/max(.13,dir.y);
	vec2 tile=abs(mod(roof+.29,.58)-.29);
	vec2 px=clamp(fwidth(roof),vec2(.002),vec2(.3));
	float limit=(1.-smoothstep(1.76,2.2,abs(roof.x)))*(1.-smoothstep(1.89,2.16,abs(roof.y)));
	float shade=smoothstep(.12,.3,dir.y)*limit;
	float light=abs(tile.x-.235);
	float strip=(1.-smoothstep(.004,.015+px.x,light))*(1.-smoothstep(.195,.22+px.y,tile.y));
	float frame=(1.-smoothstep(.179,.2+px.x,tile.x))*(1.-smoothstep(.227,.254+px.y,tile.y));
	float slat=smoothstep(.004,.011+px.y,abs(mod(roof.y+.0725,.145)-.0725));
	float filter_px=1.-smoothstep(.06,.26,length(px));
	return shade*filter_px*(vec3(1.57,1.96,2.34)*strip*min(1.,.022/px.x)+vec3(.068,.13,.21)*frame*(.48+.52*slat));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float nv = clamp(abs(dot(n, VIEW)), 0.001, 1.0);
	// A conductive oxide between two polycarbonate laminations. Optical
	// thickness and the longer edge path give the crown a faint warm shift.
	float grazing = pow(1.0 - nv, 3.35);
	float thickness = 385.0 + 88.0 * laminate + 10.5 * sin(local.z * 2.4 + local.y);
	float path = sqrt(1.0 - (1.0 - nv * nv) / 2.29);
	vec3 interference = 0.5 + 0.5 * cos(19.0 * thickness * path / vec3(660., 535., 450.));
	vec3 reflection = mix(oxide, vec3(0.16, 0.25, 0.34), interference.b);
	float seam = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float adhesive = 1.0 - smoothstep(0.002, 0.014, seam);
	// Heated windscreen wires converge into the inboard bus bars.
	float coordinate = UV.x * 54.0;
	float px = max(fwidth(coordinate), 0.0001);
	float wire = (1.0 - smoothstep(0.004, 0.012 + px, abs(fract(coordinate) - 0.5)))
			* (1.0 - smoothstep(0.05, 0.52, px)) * windscreen;
	// A front reflection and a fainter offset return from the interior
	// lamination. Only opaque geometry contributes to the refracted image,
	// so raised glass over the empty bay stays transparent.
	vec3 fresnel=mix(oxide,vec3(.38,.58,.7),interference*.52);
	float coat=.18+.33*laminate;
	vec3 ray=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	vec3 lamps=trusses(ray,world);
	vec3 ghost=trusses(normalize(ray+vec3(.007,-.004,.009)),world);
	vec2 slope = n.xy * vec2(-1.,1.) * sign(dot(n,VIEW));
	vec2 offset = slope * (.0028+.0041*(1.-nv)) * min(1.,5./max(.1,-VERTEX.z));
	vec4 refracted = textureLod(opaque_pass,clamp(SCREEN_UV+offset,vec2(.0),vec2(1.)),0.);
	vec3 tint=mix(transmitted,reflection*(.51+.16*interference),.13+.55*grazing);
	tint+=fresnel*coat*(.24+.37*grazing);
	float dip=1.-.8*adhesive;
	EMISSION=dip*(mix(vec3(.72,.84,1.),fresnel,.51)*(lamps+ghost*.145)*(.334+.45*grazing+.13*laminate)
		+refracted.rgb*refracted.a*(1.-grazing)*(.22+.1*windscreen)
		+fresnel*(.018+.071*laminate+.134*grazing));
	ALBEDO = mix(tint, vec3(0.014, 0.022, 0.024), 0.74 * adhesive);
	ALPHA = clamp(0.315 + 0.50 * grazing + 0.17 * adhesive + 0.025 * windscreen
			+ 0.064 * laminate + 0.11 * wire, 0.2, 0.86);
	METALLIC = 0.16 + 0.15 * laminate;
	ROUGHNESS = 0.109 - 0.043 * laminate + 0.052 * adhesive + 0.015 * interference.r;
	SPECULAR = 0.59 + 0.13 * grazing;
	CLEARCOAT = 0.68;
	CLEARCOAT_ROUGHNESS = 0.092;
}
