// The exit of the bounding solid supplies a single fragment per pixel,
// including when the inspection camera is inside the volume. Clamp the
// physical interval to the *opaque* scene depth so no heat or light leaks
// through petals, tailplanes or the fuselage.
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
uniform float run = 0.;
uniform float span_z = 1.;
uniform float aperture = .54;
uniform float phase = 0.;
uniform float noise_seed = 0.;
uniform vec2 shape = vec2(1.);
uniform float bound = 1.25;
varying vec3 at_exit;
varying vec3 origin;

void vertex() {
	VERTEX.xy *= bound*2.;
	VERTEX.z = (VERTEX.z+.5)*span_z;
	at_exit = VERTEX;
	origin = (inverse(MODELVIEW_MATRIX)*vec4(0.,0.,0.,1.)).xyz;
}

vec2 trace_interval(vec3 dir, vec2 screen, mat4 inverse_project) {
	vec3 near_plane = mix(vec3(bound,bound,span_z),vec3(-bound,-bound,0.),step(vec3(0.),dir));
	vec3 entry = abs(near_plane-at_exit)/max(abs(dir),vec3(.000001));
	float far_stop = distance(origin,at_exit);
	float first = max(0.,far_stop-min(min(entry.x,entry.y),entry.z));
	float depth = textureLod(scene_depth,screen,0.).r;
	if (depth>.000001) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth = depth * 2.0 - 1.0; // OpenGL clip space
#endif
		vec4 eye = inverse_project*vec4(screen*2.-1.,depth,1.);
		far_stop = min(far_stop,length(eye.xyz)/max(.000001,eye.w));
	}
	return vec2(first,far_stop);
}
