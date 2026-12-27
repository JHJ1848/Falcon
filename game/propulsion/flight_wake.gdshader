shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// xyz world position, w engine output. Air records the emission time,
// condensation potential, reheat and temperature at that same station.
uniform vec4 port[32];
uniform vec4 starboard[32];
uniform vec4 air[32];
uniform ivec2 ring;
uniform vec4 section;
uniform vec3 reach;
uniform vec4 flow; // simulation seconds, head offset, surge gain and travel
uniform float opacity;
uniform bool budget;
uniform sampler2D eddies : filter_linear_mipmap, repeat_enable;
varying vec2 drift;
varying vec4 vapor;
varying vec2 shear;

void vertex() {
	int age_index = min(int(VERTEX.x + .5), ring.y - 1);
	int k = (ring.x - age_index + 32) % 32;
	int k0 = age_index > 0 ? (k + 1) % 32 : k;
	int k1 = age_index < ring.y - 1 ? (k + 31) % 32 : k;
	float lane = VERTEX.y;
	float edge = VERTEX.z;
	vec4 plume = lane < 0. ? port[k] : starboard[k];
	vec3 track = lane < 0. ? port[k0].xyz - port[k1].xyz : starboard[k0].xyz - starboard[k1].xyz;
	track *= inversesqrt(max(dot(track, track), .0001));
	vec3 span = starboard[k].xyz - port[k].xyz;
	span *= inversesqrt(max(dot(span, span), .0001));
	vec3 lift = cross(span, track);

	vec4 state = air[k];
	float seconds = max(0., flow.x - state.x);
	float distance_m = float(age_index) * reach.x + flow.y;
	float age = clamp(max(seconds / reach.z, distance_m / reach.y), 0., 1.);
	float phase = state.x * section.w + seconds * 4.7 + lane * .82;
	float swirl = sin(phase);
	// Counter-rotating wakes drift apart, then buoyant hot air rises.
	vec3 p = plume.xyz + (span * lane * (.26 + .21 * swirl) + lift * .17 * cos(phase)) * age;
	p.y += seconds * seconds * (.31 + state.w * 1.56);
	vec3 eye = INV_VIEW_MATRIX[3].xyz - p;
	vec3 across = cross(track, eye * inversesqrt(max(.0001, dot(eye, eye))));
	float aspect = length(across);
	across /= max(aspect, .0001);

	// A single swept compression front, attached to the parcel of air
	// released on ignition. Its two lips fade into the older shear layer.
	float offset = distance_m - flow.w;
	float front = flow.z * (1. - smoothstep(.7, 10.5, abs(offset)));
	float width = section.x + section.y * age + .99 * front;
	width *= 1. + section.z * (2. * abs(dot(span, across)) - 1.);

	// Fade axially and before passing the lens in chase view. The first
	// few metres are left to the near-field combustion and refraction pass.
	float depth = dot(eye, INV_VIEW_MATRIX[2].xyz);
	float visible = smoothstep(.031, .212, aspect) * smoothstep(4.8, 14.5, depth);
	// Collapse the strips at the lens to avoid rasterizing an invisible
	// full-screen quad when the chase camera crosses the wake.
	width *= smoothstep(1.8, 5.5, depth);
	VERTEX = p - MODEL_MATRIX[3].xyz + across * (edge * width);
	float head = smoothstep(2.7 + 3.3 * state.z, 7.8 + 5.6 * state.z, distance_m);
	float tail = 1. - smoothstep(.09, 1., age);
	tail *= clamp(float(ring.y - 1 - age_index), 0., 1.);
	float strength = smoothstep(.025, .55, plume.w) * mix(.6, 1., plume.w);
	vapor = vec4(edge, age, opacity * strength * head * tail * visible, state.y);
	shear = vec2(swirl, front);
	// Emission coordinates stay with each history sample. They never
	// reset at the ring seam and remain frozen when simulation is paused.
	drift = vec2(state.x * 3.84 + seconds * .68, edge * .126 + lane * .26 + seconds * .31);
}

void fragment() {
	float noise = texture(eddies, drift).r - .5;
	float curl = noise;
	if (!budget) {
		curl = texture(eddies, drift.yx * vec2(2.14, 2.73) + vec2(.23, noise * .092)).r - .5;
	}
	float spread = vapor.y;
	float r = vapor.x - (.17 + .39 * spread) * noise;
	// A fine rolling filament lies inside a much softer humidity veil.
	float veil = 1. - smoothstep(.04, .99, abs(r));
	float strand = r + .21 * shear.x + .24 * curl;
	float core = exp2(-strand * strand * (18. - 8. * spread));
	float rim = abs(r) - .56 + .12 * curl;
	float compression = exp2(-48. * rim * rim);
	float density = vapor.w * (.077 * veil + .061 * core);
	density += shear.y * (.033 * veil + .104 * compression);
	float edge = 1. - smoothstep(.71, 1., abs(vapor.x));
	ALBEDO = mix(vec3(.65, .73, .81), vec3(.90, .93, .97), .36 * core + .47 * shear.y);
	ALPHA = vapor.z * edge * density * clamp(1. + .81 * noise + .47 * curl, .24, 1.33);
}
