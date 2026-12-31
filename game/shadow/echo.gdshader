shader_type spatial;
render_mode unshaded, blend_mix, depth_prepass_alpha, cull_back, shadows_disabled;

// Bound the contribution of the layered airframe. Each shell blends with
// the ocean once instead of summing the glow of internal meshes.
uniform float opacity = 1.;
uniform float clock = 0.;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0., 1.);
	float rim = pow(1. - facing, 2.1);
	float dorsal = .5 + .5 * dot((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz, normalize(vec3(-.48, .76, -.34)));
	float lines = smoothstep(.68, .96, sin(1.1 * FRAGCOORD.y - clock * 4.));
	vec3 skin = mix(vec3(.031, .031, .040), vec3(.34, .26, .17), dorsal);
	ALBEDO = mix(skin, vec3(1., .64, .24), rim * .91 + lines * .045);
	ALPHA = opacity * (.56 + .26 * rim);
}
