shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// Wingtip condensation is separate from the two hotter exhaust streams.
// Positions and air-relative headings are fixed at the moment of shedding.
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
varying vec2 trail;
varying float density;
varying vec2 point;

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz - VERTEX;
	float range_m = dot(eye, INV_VIEW_MATRIX[2].xyz);
	vec3 across = cross(NORMAL, eye);
	across *= inversesqrt(max(.0001, dot(across, across)));
	float spread = (.073 + .28 * UV.y) * smoothstep(2., 6., range_m);
	point = vec2(dot(VERTEX, vec3(.078, .044, -.099)), VERTEX.y * .084 + .1 * UV.x);
	VERTEX += across * (spread * UV.x);
	trail = UV;
	density = COLOR.a * smoothstep(5., 17., range_m) * smoothstep(0., .063, UV.y);
}

void fragment() {
	float n = texture(eddies, point).r - .5;
	float x = trail.x - n * (.07 + .32 * trail.y);
	float roll = exp2(-7.6 * x * x);
	float envelope = 1. - smoothstep(.15, .99, abs(trail.x));
	ALBEDO = vec3(.75, .84, .91);
	ALPHA = density * (.21 * envelope + .65 * roll) * (.81 + n * .41);
}
