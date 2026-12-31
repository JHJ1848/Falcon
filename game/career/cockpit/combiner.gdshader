shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	// The coating stays almost clear head-on and gains a restrained cool edge
	// reflection at grazing angles, as a real thin-film combiner does.
	float incidence=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.0,1.0);
	float fresnel=0.04+0.96*pow(1.0-incidence,5.0);
	float grazing=smoothstep(0.12,0.92,1.0-incidence);
	vec3 tint=mix(vec3(0.29,0.41,0.43),vec3(0.39,0.25,0.40),grazing);
	ALBEDO=tint;
	ALPHA=0.009+0.036*fresnel;
}
