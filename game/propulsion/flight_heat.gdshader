shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://menu/hangar/engine_trace.gdshaderinc"
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 gust = vec2(0.);
uniform float pixel_m = 25.;

void fragment() {
	vec3 dir = normalize(at_exit - origin);
	vec2 limits = trace_interval(dir, SCREEN_UV, INV_PROJECTION_MATRIX);
	if (limits.y <= limits.x || run < .006) discard;
	vec3 entry = origin + dir * limits.x;
	vec2 ray = dir.xy / shape;
	float axis = clamp(-dot(ray, entry.xy / shape) / max(.00001, dot(ray, ray)), 0., limits.y - limits.x);
	vec3 p = entry + dir * axis;
	float f = clamp(p.z / span_z, 0., 1.);
	float spread = aperture * (1.26 + .85 * f);
	vec2 section = shape;
	if (shape.y < .81) section *= vec2(1.-.10*f,1.+.69*smoothstep(.01,.65,f));
	float r = length(p.xy / section) / max(.01, spread);
	float mixing = mix(smoothstep(.17, .61, r), 1., smoothstep(.43, .78, f));
	float mask = mixing * (1. - smoothstep(.58, 1., r)) * smoothstep(.0, .081, f) * (1. - smoothstep(.51, 1., f));
	if (mask < .004) discard;
	// Counter-sheared plies: fast fine vortices at the lip, slower broad
	// refraction downstream. Pixel space bounds the displacement on zoom.
	vec2 a = vec2(p.x + .41 * p.y, p.z * .38 + p.y * .62) * .447 + vec2(noise_seed, -.91 * phase);
	vec2 b = vec2(p.y - .54 * p.x, p.z * .46 - p.x * .43) * .31 + vec2(.57, -1.09 * phase);
	vec2 bend = vec2(textureLod(field, a, 1.03).r, textureLod(field, b, 1.34).r) - .5;
	float gain = run * mask * (.69 + .76 * gust.x + .91 * gust.y);
	vec2 offset = bend * vec2(.79, 1.) * min(22., pixel_m * .47) * gain / VIEWPORT_SIZE;
	vec2 coord = clamp(SCREEN_UV + offset, vec2(.001), vec2(.999));
	// Don't smear foreground geometry into the plume when a wing or canyon
	// wall is in front of the displaced lookup. The HUD is a separate canvas.
	float z = textureLod(scene_depth, coord, 0.).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0; // OpenGL clip space
#endif
	vec4 eye = INV_PROJECTION_MATRIX * vec4(coord * 2. - 1., z, 1.);
	if (z > .000001 && length(eye.xyz) / max(eye.w, .000001) < limits.x - .14) discard;
	ALBEDO = textureLod(scene, coord, 0.).rgb;
	ALPHA = min(.365, .273 * gain);
}
