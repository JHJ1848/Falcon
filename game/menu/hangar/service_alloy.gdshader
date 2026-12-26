shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 by_rim : source_color;
uniform vec3 by_body : source_color;
uniform vec3 by_trim : source_color;
varying vec3 part;
varying vec3 orientation;

void vertex() {
	part = VERTEX;
	orientation = NORMAL;
}

// Each packed batch carries its per-vertex colour, metallicity and roughness.
// The brushed grain is part-local so it remains attached to moving fasteners.
void fragment() {
	vec3 n = abs(orientation);
	vec2 q = part.xz + part.y * (n.z > n.x ? vec2(0.37,1.0) : vec2(1.0,0.29));
	float depth = max(fwidth(q.x),fwidth(q.y));
	vec3 hash = fract(floor(q.xyx*831.0)*vec3(0.1731,0.1387,0.1245));
	hash += dot(hash,hash.yzx+17.17);
	float scratches = fract((hash.x+hash.y)*hash.z)-0.5;
	float roll = 3596.0*dot(vec2(0.82,0.29),q);
	float satin = sin(roll)*(1.0 - smoothstep(0.37,2.9,fwidth(roll)));
	float grain = 0.077*scratches*(1.0-smoothstep(0.001,0.005,depth)) + UV2.x*0.035*satin;
	vec3 pigment=COLOR.rgb;
	if (COLOR.a<.9) pigment=COLOR.a<.4 ? by_rim : (COLOR.a<.64 ? by_body : by_trim);
	ALBEDO = pigment*(1.0+grain);
	METALLIC = UV2.x;
	ROUGHNESS = clamp(UV2.y+grain,0.16,0.87);
	SPECULAR = 0.42;
}
