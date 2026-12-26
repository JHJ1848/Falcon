shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 vertical = vec3(0., 1., 0.);
varying vec3 sight;
void vertex(){
	sight = VERTEX;
}
void fragment(){
	// Collimated zero-pitch bars meet the outside horizon even with reduced camera roll.
	vec3 ray = sight / max(.01, -sight.z);
	vec2 xy = ray.xy * 477.73;
	float horizon = dot(ray, vertical) * 477.73;
	float slot = smoothstep(57., 59., abs(xy.x)) * (1. - smoothstep(106., 109., abs(xy.x)));
	float line = (1. - smoothstep(.45, 1.18, abs(horizon))) * slot;
	float index = 1. - smoothstep(.45, 1.25, abs(abs(xy.x)-107.));
	line = max(line, index * (1. - smoothstep(2., 4., abs(horizon + 2.))));
	line *= 1. - smoothstep(72., 92., abs(xy.y));
	float coat = .017 + .036 * smoothstep(67., 136., abs(xy.x));
	float sheen = smoothstep(69., 124., xy.x + .63 * xy.y);
	ALBEDO = mix(vec3(.073,.245,.216) + sheen * vec3(.19,.25,.3), vec3(.59, 1.62, 1.05), line);
	ALPHA = coat + .025 * sheen + .61 * line;
}
