shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// CV-18. One vessel-scale stencil, independent physically scaled anti-skid,
// staggered panel courses, recessed fasteners, welds and exposed primer.
uniform sampler2D plan : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool economy;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float panel_id(vec2 st) {
	vec3 p = fract(vec3(st.xyx)*vec3(.1031,.103,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec2 p = local_pos.xz;
	float near_factor = 1.-smoothstep(49.,248.,length(VERTEX));
	vec4 mark = texture(plan,(p+vec2(30.,150.))/vec2(96.,312.));
	vec4 field = texture(wear,p*.042);
	vec4 scale = texture(wear,p*.218+field.ba*.011);
	vec4 grit = texture(wear,p*.866+scale.ba*.013);
	float grain = grit.b-.5;
	float wear_value = .28*grit.b+.39*scale.a+.33*field.a;
	float varnish = smoothstep(.658,.831,wear_value+grain*.114);
	float rubber = smoothstep(.051,.89,mark.a+grain*.062);
	float paint = clamp((mark.r+mark.g+mark.b)*1.26,0.,1.);
	float abrasion = smoothstep(.62,.92,grit.b*.65+scale.a*.35);
	float chips = smoothstep(.52,.85,.53*scale.a+.47*field.a)*abrasion;
	paint *= 1.-min(.82,.43*abrasion+.68*chips);
	vec3 pigment = vec3(.645,.676,.627)*mark.r + vec3(.904,.463,.044)*mark.g +
		vec3(.535,.053,.022)*mark.b;
	vec2 pitch = vec2(3.68,8.43);
	vec2 q = vec2(abs(p.x)-.47,p.y);
	q.y += 4.215*mod(floor(q.x/pitch.x),2.);
	vec2 panel = floor(q/pitch);
	vec2 rim = (fract(q/pitch+.5)-.5)*pitch;
	vec2 border = abs(rim);
	vec2 footprint = clamp(fwidth(p),vec2(.003),vec2(1.6));
	vec2 joints = (1.-smoothstep(vec2(.007),vec2(.014)+.63*footprint,border))*
			min(vec2(1.),.059/footprint);
	float seam = max(joints.x,joints.y)*near_factor;
	float fastener = 0.;
	vec2 indent = vec2(0.);
	if (!economy && near_factor>.001) {
		// Counterbored fasteners flanking the butt weld every 0.46 metres.
		vec2 slot = vec2(mod(q.x+.23,.46)-.23,abs(rim.y)-.087);
		fastener = (1.-smoothstep(.021,.031+.46*footprint.x,length(slot)))*
			(1.-smoothstep(.017,.117,footprint.x))*near_factor;
		indent = normalize(slot+vec2(.00001))*fastener*vec2(.11,.11*sign(rim.y));
	}
	float sheet = panel_id(panel);
	float silt = .35*scale.a+.24*grit.b+.41*field.a;
	vec3 bed = mix(vec3(.051,.062,.069),vec3(.092,.106,.113),sheet*.48+silt*.52);
	bed *= 1.+.29*grain+.28*(wear_value-.5);
	bed *= (1.-rubber*.72)*(1.-seam*.6);
	vec3 color = mix(bed,pigment*(1.-.31*rubber),paint);
	color = mix(color,vec3(.132,.146,.153),fastener*.67);
	float salt = smoothstep(.64,.87,.73*field.a+.27*scale.a);
	color = mix(color,vec3(.258,.266,.255),salt*(1.-paint)*.14);
	color *= 1.-varnish*.16;
	ALBEDO = max(vec3(.001),color);
	METALLIC = clamp(.176-.092*paint+.51*fastener+.045*grain,.026,.78);
	ROUGHNESS = clamp(.748+.226*grain+.068*scale.a-.185*paint-.195*rubber
		-.47*varnish-.33*fastener,.145,.949);
	AO = clamp(1.-.39*seam-.28*fastener-.08*scale.a-.12*rubber,.26,1.);
	vec2 normal_xy = (grit.rg*2.-1.)*(.193-.125*paint-.118*varnish);
	normal_xy += sign(rim)*joints*.16+indent;
	NORMAL = normalize(NORMAL+(VIEW_MATRIX*MODEL_MATRIX*
		vec4(normal_xy.x,0.,normal_xy.y,0.)).xyz*near_factor);
}
