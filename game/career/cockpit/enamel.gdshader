shader_type spatial;
render_mode cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex(){
	local_pos = VERTEX;
}
void fragment(){
	vec2 p = (local_pos.xy + vec2(.41, .73) * local_pos.z);
	float wear = texture(grain, p * 2.47).r;
	float grit = texture(grain, p * 14.2).r - .5;
	vec3 paint = COLOR.rgb * COLOR.rgb;
	float brushed = smoothstep(.42, .76, COLOR.a);
	float lamp = smoothstep(.91, .96, COLOR.a);
	float scuff = smoothstep(.61, .8, wear + grit * .36);
	ALBEDO = paint * (.97 + grit * .42 + .28 * wear + scuff * .51);
	METALLIC = mix(.11, .59, brushed);
	ROUGHNESS = clamp(.84 - brushed * .43 + grit * .23 - scuff * .16,.26,.97);
	SPECULAR = .32;
	// Bounced skylight survives in the deep recesses underneath the glareshield.
	float fill = .81 + .27 * wear + .21 * grit;
	EMISSION = (vec3(.007, .009, .011) + paint * vec3(.225, .25, .26)) * fill + paint * lamp * 1.37;
}
