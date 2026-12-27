shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform float clock_s = 0.0;
uniform float impulse = 0.0;
uniform vec4 phosphor : source_color = vec4(.32,.77,1.,1.);
uniform vec3 impact = vec3(0.,0.,1.);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 unit = normalize(local);
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0., 1.);
	float rim = pow(1. - facing, 3.45);
	vec2 p = UV * vec2(48., 14.);
	vec2 step_size = vec2(1.73205,1.);
	vec2 a = mod(p, step_size) - .5 * step_size;
	vec2 b = mod(p + .5 * step_size, step_size) - .5 * step_size;
	vec2 cell = abs(dot(a,a)<dot(b,b)?a:b);
	float edge = max(dot(cell,vec2(.866025,.5)),cell.y);
	float seams = smoothstep(.45,.495,edge);
	float scan = smoothstep(.925,1.,cos(unit.z * 10. - clock_s*3.2));
	float contact = acos(clamp(dot(unit,impact),-.999,.999));
	float wave = exp(-14. * abs(contact - 3.1*(1. - impulse)));
	vec3 hue = mix(phosphor.rgb,vec3(1.,.9,.53),wave*impulse);
	ALBEDO = hue * (1.1 + wave * 2.);
	ALPHA = min(.82, (.26 + .15*seams)*rim + .058*seams*scan
		+ impulse * (.08 + .42*seams + .52*wave));
}
