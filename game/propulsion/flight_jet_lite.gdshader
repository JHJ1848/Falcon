shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Small formation traffic and economy preset. The rasterizer tests the
// entry face against opaque depth, without requesting a depth texture.
#define FLEET
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform float span_z = 1.;
uniform float aperture = .54;
uniform float phase = 0.;
uniform float noise_seed = 0.;
uniform vec2 shape = vec2(1.);
uniform float bound = 1.25;
varying vec3 at_exit;
varying vec3 origin;
void vertex() {
	VERTEX.xy *= bound * 2.;
	VERTEX.z = (VERTEX.z + .5) * span_z;
	at_exit = VERTEX;
	origin = (inverse(MODELVIEW_MATRIX) * vec4(0., 0., 0., 1.)).xyz;
}
vec2 trace_interval(vec3 dir, vec2 screen, mat4 inverse_project) {
	vec3 stop = mix(vec3(-bound, -bound, 0.), vec3(bound, bound, span_z), step(vec3(0.), dir));
	vec3 faces = abs(stop - at_exit) / max(abs(dir), vec3(.000001));
	float start = distance(at_exit, origin);
	return vec2(start, start + min(min(faces.x, faces.y), faces.z));
}
#include "res://propulsion/flight_column.gdshaderinc"
