shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One shared marine coating. CV-18's CAD streams store surface properties in
// UV (metal, roughness), UV2 (cavity, light level), COLOR (linear enamel).
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool economy;
uniform bool bridge_glass;
uniform bool hull_plating;
varying vec3 part;
varying vec3 face;

void vertex() {
	part = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 axis = abs(face);
	bool horizontal = axis.y > max(axis.x, axis.z);
	vec2 p = horizontal ? part.xz : (axis.z > axis.x ? part.xy : part.zy);
	float dist = length(VERTEX);
	float near_factor = 1. - smoothstep(45., 320., dist);
	vec4 plate = texture(wear, p * .074);
	vec4 grit = texture(wear, p * .68 + plate.ba * .012);
	float dirt = .53 * plate.a + .25 * grit.a + .22 * grit.b;
	float grain = grit.b - .5;
	vec3 base = COLOR.rgb;
	float cavity = UV2.x;
	float roughness = UV.y;
	float metal = UV.x;
	vec3 light = vec3(0.);
	if (bridge_glass) {
		float fresnel = pow(1.-clamp(dot(VIEW, NORMAL),0.,1.),3.);
		vec3 reflection = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL),0.)).xyz;
		float band = smoothstep(-.025,.045,reflection.y+.048*grain);
		base *= .83+.29*plate.a;
		base += mix(vec3(.002,.006,.011),vec3(.025,.062,.078),band);
		light = vec3(.012,.029,.042) * (.49+.85*fresnel);
		roughness = .143+.08*grit.a;
	} else if (UV2.y > .25) {
		// Mast and vehicle flashers, interior work lamps and lanterns.
		float blink = 1.;
		if (base.g < .075 && base.r > .78) {
			blink = .16+.84*smoothstep(.21,.57,cos(TIME*5.34));
		} else if (base.r > .93 && base.g < .42) {
			blink = .24+.76*smoothstep(.29,.92,sin(TIME*9.4+part.x*2.1));
		}
		light = base * UV2.y * blink;
	} else {
		// Moist salt dries in a pale halo above the boot topping. The vertical
		// projection elongates corrosion below drainage holes and weld seams.
		vec4 drips = texture(wear, p * (horizontal ? vec2(.41,.16) : vec2(.46,.048)));
		float salt = smoothstep(.64,.89,.6*plate.a+.4*drips.a);
		float rust = smoothstep(.69,.88,.47*drips.a+.32*plate.a+.21*grit.b);
		float exposed = smoothstep(.21,.49,metal);
		float wet = (1.-smoothstep(-17.63,-15.15,part.y+.43*plate.a)) * float(hull_plating);
		float chips = smoothstep(.69,.94,grit.b+grain*.21)*smoothstep(.48,.71,grit.a);
		float seam = 0.;
		if (hull_plating && !horizontal) {
			vec2 pitch = vec2(6.8,2.35);
			vec2 q = p + vec2(3.4*mod(floor(p.y/pitch.y),2.),0.);
			vec2 groove = abs(fract(q/pitch+.5)-.5)*pitch;
			vec2 aa = max(fwidth(p),vec2(.005));
			vec2 line = 1.-smoothstep(vec2(.006),vec2(.018)+aa,groove);
			seam = max(line.x,line.y) * near_factor;
			rust += seam*drips.a*.18;
			cavity *= 1.-seam*.21;
		}
		base *= 1. + grain*.22 + .28*(dirt-.5) - wet*.33 - seam*.17;
		base = mix(base,vec3(.312,.353,.359),salt*exposed*.27);
		base = mix(base,vec3(.314,.336,.34),chips*exposed*near_factor*.48);
		base = mix(base,vec3(.173,.065,.028),rust*exposed*.67);
		metal *= 1.-rust*.6;
		roughness = mix(roughness+.14*grain+salt*.13+rust*.073,.21,wet*.88);
		cavity *= 1.-.11*grit.a;
		if (!economy && near_factor>.001) {
			vec2 bump = grit.rg*2.-1.;
			vec3 delta = horizontal ? vec3(bump.x,0.,bump.y) :
				(axis.z > axis.x ? vec3(bump,0.) : vec3(0.,bump.y,bump.x));
			NORMAL = normalize(NORMAL+(VIEW_MATRIX*MODEL_MATRIX*vec4(delta,0.)).xyz*
				(.043+.062*rust)*near_factor);
		}
	}
	ALBEDO = max(vec3(.001),base);
	AO = clamp(cavity,.17,1.);
	METALLIC = clamp(metal,0.,1.);
	ROUGHNESS = clamp(roughness,.12,.98);
	EMISSION = light;
}
