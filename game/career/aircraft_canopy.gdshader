shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The canopy is a closed shell with no interior. Vary absorption from the
// black gasket to the crown and leave the reflections to the actual sky.
varying float crown;

void vertex() {
	crown = smoothstep(-0.13, 0.74, VERTEX.y);
}

void fragment() {
	float incidence = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = incidence * incidence;
	vec3 smoke = mix(vec3(0.009, 0.017, 0.021), vec3(0.031, 0.063, 0.080), crown);
	ALBEDO = mix(smoke, vec3(0.117, 0.093, 0.061), rim * 0.84);
	ROUGHNESS = mix(0.255, 0.174, crown * 0.55 + rim * 0.45);
	METALLIC = 0.22;
	SPECULAR = 0.43;
	CLEARCOAT = 0.19;
	CLEARCOAT_ROUGHNESS = 0.28;
}
