shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float clock;
uniform float rate;

void fragment() {
	// UV.y is the arc length of the bent manifold in metres. Index rings
	// interrupt the moving portion of the virtual flow cutaway.
	float s = UV.y - clock;
	float pulse = smoothstep(.24,.91,sin(26.*s+.24*cos(17.*UV.x)));
	float gap = 1.-smoothstep(.02,.15,abs(fract(s*4.05)-.5));
	float flow = pulse*.52+gap*.42;
	vec3 petrol = mix(vec3(.18,.058,.013),vec3(.79,.414,.069),flow);
	float clamp_band = smoothstep(.382,.40,abs(fract(UV.y*4.)-.5));
	float sight = rate*(1.-.96*clamp_band);
	ALBEDO = mix(vec3(.111,.145,.16),petrol,sight);
	METALLIC = mix(.66,.12,sight);
	ROUGHNESS = mix(.41,.135,sight);
	EMISSION = sight*vec3(.84,.41,.081)*(.09+.28*flow);
}
