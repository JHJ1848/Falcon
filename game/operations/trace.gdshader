shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform float opacity = 1.;
uniform float clock = 0.;

void fragment() {
	float rim = pow(1. - max(dot(NORMAL, VIEW), 0.), 1.5);
	float scan = .5 + .5 * sin(1.3 * FRAGCOORD.y - 9. * clock);
	ALBEDO = mix(vec3(.88, .14, .045), vec3(1., .64, .26), rim);
	ALPHA = opacity * (.15 + rim * .54 + scan * .12);
}
