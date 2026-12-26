shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Fixed in the local space of the machined part. The optical aperture and
// base flange use the same finish, with independently specified substrates.
varying vec3 position_local;
varying vec3 normal_local;
uniform float test_power : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D micro : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float feed_position = -2.0;
uniform vec3 diode : source_color = vec3(0.21, 0.74, 0.80);
uniform vec3 body_tone : source_color;
uniform vec3 panel_tone : source_color;
uniform float finish = 0.0;
uniform float echosound = 0.0;
uniform vec3 cured : source_color = vec3(0.18, 0.25, 0.31);

void vertex() {
	position_local = VERTEX;
	normal_local = NORMAL;
}

float grain(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1331, 0.11369, 0.13787));
	q += dot(q, q.yzx + 13.37);
	return fract((q.x + q.y) * q.z) - 0.5;
}

void fragment() {
	vec2 p = position_local.xy + vec2(0.63, 0.77) * position_local.z;
	vec2 dp = max(fwidth(p), vec2(0.00001));
	float machining = dot(p, vec2(1346.0, 347.0));
	float grooves = sin(machining) * (1.0 - smoothstep(1.0, 3.3, fwidth(machining)));
	float d = max(dp.x, dp.y);
	float pores = grain(floor(p * 670.0)) * (1.0 - smoothstep(0.0006, 0.003, d));
	float bead = grain(floor(p * 183.0)) * (1.0 - smoothstep(0.001, 0.009, d));
	vec3 pigment=COLOR.rgb;
	float metal = UV2.x;
	if (metal>1.5){
		pigment=mix(mix(panel_tone,body_tone,COLOR.r),vec3(.41,.397,.348),COLOR.g);
		metal-=2.;
	}
	float relief = mix(0.09 * bead + 0.11 * pores, 0.038 * grooves + 0.04 * pores, metal);
	// Cured woven glass cloth on the dielectric shell. Preserve the visual
	// discontinuity of the erosion strip and the nickel lightning diverters.
	float laminate = step(1.5,UV2.x)*step(.5,COLOR.b);
	float warp = (UV.x+UV.y*.5)*TAU*480.;
	float weft = (UV.x-UV.y*.5)*TAU*480.;
	float cloth = sin(warp)*cos(weft)*(1.-smoothstep(1.1,3.1,max(fwidth(warp),fwidth(weft))));
	vec4 resin = texture(micro,vec2(UV.x*4.,UV.y*2.5));
	float edge = min(UV.y-.036,.916-UV.y);
	float fillet = 1.-smoothstep(.0,.021+fwidth(UV.y),edge);
	relief += laminate * (.041*cloth + .087*(resin.b-.5) - .153*fillet);
	float clear_layer = laminate * (.000036*cloth + .00019*(resin.g-.5) - .00042*fillet);
	vec3 u=dFdx(VERTEX), v=dFdy(VERTEX);
	vec3 s=cross(v,NORMAL), t=cross(NORMAL,u);
	float area=dot(u,s);
	NORMAL = normalize(max(abs(area),1e-10)*NORMAL - sign(area)*(s*dFdx(clear_layer)+t*dFdy(clear_layer)));
	float mask = 1.0 - COLOR.a;
	float coat = mask * finish;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 ink = mix(pigment, cured, coat) * (1.0 + relief * (1.0 - 0.38 * coat));
	ALBEDO = ink * (1.0 + 0.092 * rim * coat);
	METALLIC = mix(metal, 0.21, coat);
	ROUGHNESS = clamp(UV2.y + relief - 0.039 * coat, 0.08, 0.91);
	SPECULAR = mix(0.32, 0.55, metal);
	CLEARCOAT = metal * 0.09 + laminate * (.07 + .15 * fillet);
	CLEARCOAT_ROUGHNESS = 0.27;
	// Thin nickel test pads light up on the antenna itself, not the entire array.
	float illuminated = 1.0 - smoothstep(0.0, 0.083, abs(position_local.x - feed_position));
	EMISSION = diode * (test_power * illuminated * 1.09 * max(0.0, -normal_local.z)
		+ 0.11 * echosound * mask * rim * (1.0 - 0.81 * coat));
}
