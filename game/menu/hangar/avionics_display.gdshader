shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform int instrument = 0; // attitude, systems, tactical, combiner
uniform float boot : hint_range(0.0, 1.0) = 0.0;
uniform float calibration : hint_range(0.0, 1.0) = 0.0;
uniform float ready : hint_range(0.0, 1.0) = 0.0;
uniform float elapsed = 0.0;
uniform float aspect = 1.4;
uniform vec3 phosphor : source_color = vec3(0.55, 1.0, 0.80);

float stroke(float v, float half_width, float px) {
	return 1.0 - smoothstep(half_width, half_width + px, abs(v));
}

float rect(vec2 p, vec2 half_size, float px) {
	vec2 d = abs(p) - half_size;
	return 1.0 - smoothstep(0.0, px, max(d.x, d.y));
}

float target(vec2 p, float size, float px) {
	vec2 d = abs(p) - vec2(size);
	float bracket = stroke(max(d.x, d.y), 0.006, px) * smoothstep(-size * 0.6, -size * 0.55, min(d.x, d.y));
	float pip = rect(p, vec2(0.012), px);
	return max(bracket, pip);
}

// Analytic 3-digit segmented readout. One glyph and no text atlas lookup
// per covered fragment. The taper mask keeps strokes separate at close range.
const int SEGMENTS[10] = {63, 6, 91, 79, 102, 109, 125, 7, 127, 111};
float counter(vec2 p, float value, float height, float px) {
	vec2 a = p / height;
	if (abs(a.x) > 1.09 || abs(a.y) > .62) { return 0.; }
	int cell = clamp(int(floor(a.x / .724 + 1.5)), 0, 2);
	a.x -= float(cell - 1) * .724;
	int divider = cell == 0 ? 100 : (cell == 1 ? 10 : 1);
	int mask = SEGMENTS[(int(floor(value + .5)) / divider) % 10];
	int horizontal = abs(a.y) < .25 ? 64 : (a.y < 0. ? 1 : 8);
	int vertical = a.x < 0. ? (a.y < 0. ? 32 : 16) : (a.y < 0. ? 2 : 4);
	vec2 h = vec2(abs(a.x), abs(a.y - clamp(round(a.y * 2.), -1., 1.) * .5));
	vec2 v = vec2(abs(abs(a.y) - .25), abs(abs(a.x) - .244));
	float d = 1.;
	if ((horizontal & mask) != 0) { d = max(h.y, h.x + h.y - .205); }
	if ((vertical & mask) != 0) { d = min(d, max(v.y, v.x + v.y - .21)); }
	float pixel = px / height;
	return (1.-smoothstep(.033, .059 + pixel, d)) * (1.-smoothstep(.076, .226, pixel));
}
float reference(vec2 p, float size, float px, float heading) {
	vec2 h = p + vec2(0., .408);
	float ticks = stroke(fract(h.x * 15. + .5) - .5, .031, px*15.) * step(.133, abs(h.x))
		* step(abs(h.x), size * .3) * step(abs(h.y+.011), .027);
	float window = stroke(max(abs(h.y)-.064,abs(h.x)-.11), .003, px);
	return max(max(ticks,window), counter(h, heading, .082, px));
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float px = clamp(fwidth(p.x) + fwidth(p.y), 0.002, 0.045) * 0.54;
	vec3 layer = vec3(0.0);
	float ink = 0.0;
	float angle = 0.19 * sin(elapsed * 1.44) * (1.0 - ready);
	vec2 h = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	h.y += (1.0 - calibration) * 0.14;
	float horizon = stroke(h.y, 0.006, px) * step(abs(h.x), 0.46 * aspect);
	float ladder = stroke(fract(h.y * 9.0 + 0.5) - 0.5, 0.024, px * 8.0)
			* step(abs(h.x), 0.19) * step(0.035, abs(h.x)) * step(abs(h.y), 0.38);
	float tape = stroke(abs(p.x) - 0.37 * aspect, 0.004, px);
	tape += stroke(fract(p.y * 14.0 + 0.5) - 0.5, 0.028, px * 12.0)
			* step(abs(abs(p.x) - 0.398 * aspect), 0.033 * aspect);
	float sweep = stroke(p.y - (boot * 1.32 - 0.65), 0.012, px);
	if (instrument == 0) {
		layer = mix(vec3(0.026, 0.107, 0.137), vec3(0.095, 0.051, 0.025), smoothstep(-0.012, 0.012, h.y));
		ink = max(horizon, max(ladder, tape)) * step(abs(p.y), .328);
		ink = max(ink, reference(p,aspect,px,calibration * 270.));
		float align = 1.-abs(2.*calibration-1.);
		ink += counter(p-vec2(.362*aspect,.412),align*824.,.081,px);
		ink += counter(p-vec2(-.362*aspect,.412),align*272.,.081,px);
		float bank = stroke(length(p)-.309,.003,px) * step(p.y,-.244);
		ink = max(ink,.66*bank);
		vec2 marker = vec2(abs(p.x) - 0.122, p.y);
		layer += vec3(0.9, 0.5, 0.08) * max(rect(marker, vec2(0.071, 0.012), px), rect(p, vec2(0.014), px));
	} else if (instrument == 1) {
		// Engine tapes and independent bus checks come online in sequence.
		float row = floor((p.y + 0.5) * 6.0);
		vec2 lane = vec2(UV.x, fract((p.y + 0.5) * 6.0));
		float value = smoothstep(0.0, 0.9, boot * 1.25 - row * 0.06) * (0.49 + 0.28 * sin(row * 2.7 + 0.35 * elapsed));
		float bar = step(0.16, lane.x) * step(lane.x, 0.16 + value * 0.674) * step(abs(lane.y - 0.5), 0.121);
		float scale = stroke(lane.y-.75, .021, px*5.) * step(.16,lane.x) * step(lane.x,.684);
		float test = rect(lane - vec2(0.091, 0.5), vec2(0.025, 0.19), px);
		layer += mix(vec3(0.9, 0.39, 0.086), phosphor, ready) * test;
		ink = max(bar,.35 * scale);
		ink += counter(vec2((UV.x-.835)*aspect, (lane.y-.5)/6.),value*100.,.084,px);
	} else if (instrument == 2) {
		vec2 q = p + vec2(0.0, -0.31);
		float r = length(q);
		float bearing = atan(q.x, -q.y + 0.00001);
		float field = step(abs(bearing), 0.78) * step(r, 0.78);
		ink = 0.41 * field * stroke(fract(r * 5.0) - 0.5, 0.018, px * 4.0);
		float azimuth = 0.77 * sin(elapsed * 2.84) * (1.0 - ready);
		ink += field * stroke(bearing - azimuth, 0.018, px) * 0.75;
		ink += target(p - vec2(0.108, -0.11), 0.047, px) * calibration;
		float rail = stroke(abs(bearing)-.782, .004, px) * step(r,.78);
		ink = max(ink, .65*rail);
		ink = max(ink, counter(p - vec2(.0,.407),128.*calibration,.077,px));
		layer += vec3(.93,.51,.105) * calibration * target(p-vec2(.108,-.11), .054,px);
	} else {
		float scale = mix(0.23, 0.092, calibration);
		vec2 spot = mix(vec2(0.2 * sin(elapsed * 3.1), 0.08 * cos(elapsed * 2.6)), vec2(0.0), calibration);
		ink = 0.66 * max(ladder, max(horizon, tape)) * step(abs(p.y),.33);
		ink = max(ink,reference(p,aspect,px,270.*calibration));
		// Reserve the strip below the two tapes for the self-test readout.
		// The mounting rail occludes the bottom tenth from the seat.
		ink = max(ink, counter(p-vec2(.285*aspect,.369),ready*100.,.061,px));
		ink += target(p - spot, scale, px);
		ink += ready * stroke(length(p) - 0.064, 0.005, px);
	}
	float test = max(ink, sweep) * boot;
	ALBEDO = instrument == 3 ? vec3(0.02, 0.125, 0.076) : vec3(0.005, 0.016, 0.019);
	EMISSION = (layer * boot + phosphor * test) * (instrument == 3 ? 2.0 : 1.24);
	ROUGHNESS = 0.62;
	ALPHA = instrument == 3 ? clamp(0.21 + test, 0.0, 0.94) : 1.0;
}
