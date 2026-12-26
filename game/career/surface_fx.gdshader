shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform int region;
uniform bool economy;
uniform float clock;
varying vec4 parcel;
varying vec2 surface_uv;

// All motion is relative to the original tangent frame. Never use TIME here:
// the approach to a frozen crash and its rupture have a separate time scale.
void vertex() {
	float age = max(0., clock - INSTANCE_CUSTOM.x);
	float force = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	float kind = INSTANCE_CUSTOM.w;
	vec2 q = UV * 2. - 1.;
	q.y = -q.y;
	mat3 local = mat3(MODEL_MATRIX);
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 offset = vec3(0.);
	float alpha = force;
	float r = fract(31.13 * seed);
	float s = fract(173.63 * seed);
	if (kind < 1.5) {
		float spread = 1. - exp(-3.5 * age);
		float drift = spread * (4.1 + force * 3.8 + .83 * seed);
		float rise = spread * (.95 + 2.1 * force) + .08;
		alpha *= smoothstep(0., .012, age) * (1. - smoothstep(.08, .72 + seed * .19, age));
		if (kind < .5) {
			// The skin of the wake stays on the water, snow or valley floor.
			vec2 half_span = vec2(1.95 + spread * 3.2, economy ? 6.9 : 4.95);
			offset = local * vec3(drift + q.x * half_span.x, .018, q.y * half_span.y + spread * 1.3);
		} else {
			// An inclined, breaking fan with its foot tangent to the ground.
			float height = rise * (1.13 + .95 * seed) + .32 * force;
			float lift = (q.y + 1.) * .5;
			offset = local * vec3(drift + lift * (.76 + 1.28 * r) + q.x * (1.7 + rise),
				height * lift, .38 + lift * (1.6 + r) + q.x * (s - .5) * 1.9);
		}
	} else if (kind < 2.5) {
		// Drag slows the broad mist cloud faster than individual ballistic grains.
		float flight = 1. - exp(-2.75 * age);
		float reach = (2.85 + s * 6.3) * flight;
		float height = (.45 + (3.8 + 6.1 * r) * flight) * force;
		float lift = (q.y + 1.) * .5;
		offset = local * vec3(reach * (.32 + .85 * lift), height * lift,
			q.x * (.65 + flight * 2.8) * (.52 + lift));
		alpha *= .62 * (1. - smoothstep(.16, .97 + .58 * seed, age));
	} else if (kind < 3.5) {
		float vy = (4.6 + 15. * r) * force;
		float vx = (3.9 + 17. * s) * force;
		float drop = (region == 0 ? 8.6 : 6.5);
		float height = age * (vy - drop * age);
		vec3 v = local * vec3(vx, vy - 2. * drop * age, 0.);
		vec2 dir = normalize(vec2(dot(v, right), dot(v, up)) + vec2(.0001));
		vec2 radius = region == 0 ? vec2(.024 + seed * .063, .13 + .41 * seed) : vec2(.045 + .09 * seed, .075 + .11 * seed);
		vec2 streak = dir * q.y * radius.y + vec2(-dir.y, dir.x) * q.x * radius.x;
		offset = local * vec3(vx * age, height, 0.) + right * streak.x + up * streak.y;
		alpha *= smoothstep(-.08, .13, height) * (1. - smoothstep(.68, 1.8, age));
	} else {
		float radius = 1.8 + age * (14. - 2. * age);
		offset = vec3(q.x, 0., q.y) * radius;
		alpha *= 1. - smoothstep(.12, 2.32, age);
	}
	parcel = vec4(age, alpha, seed, kind);
	// Collapse expired cards before rasterization, even if the pool has wrapped.
	VERTEX = origin + (alpha > .003 ? offset : vec3(0.));
	surface_uv = VERTEX.xz;
}

void fragment() {
	float age = parcel.x;
	float seed = parcel.z;
	float kind = parcel.w;
	float alpha = parcel.y * smoothstep(1.2, 4.8, length(VERTEX));
	vec2 q = UV * 2. - 1.;
	vec3 base = region == 0 ? vec3(.53, .83, .93) : (region == 1 ? vec3(.58, .271, .11) : vec3(.56, .73, .91));
	vec3 light = region == 0 ? vec3(1.46, 1.67, 1.74) : (region == 1 ? vec3(1.16, .71, .41) : vec3(1.53, 1.66, 1.82));
	vec3 color = base;
	if (kind > 2.5 && kind < 3.5) {
		float edge = region == 0 ? dot(q, q) : abs(q.x + .26 * q.y) + .7 * abs(q.y);
		alpha *= 1. - smoothstep(.53, .99, edge);
		color = region == 1 ? mix(vec3(.068, .034, .018), base, seed) : light * (1. + seed * .74);
	} else {
		vec2 coord = (kind < .5 || kind > 3.5) ? surface_uv * vec2(.089, .044) : UV * vec2(.48, .67) + seed * 7.2;
		float n = texture(field, coord + vec2(-.21, .13) * age).r;
		float f = economy ? n : texture(field, coord.yx * 4.8 + vec2(n * .15, age * .39)).r;
		float noise = n * .66 + f * .34;
		if (kind > 3.5) {
			// Fractured concentric crests, separated by dark refracting troughs.
			float d = length(q) + (noise - .5) * .067;
			float crest = 1. - smoothstep(.009, .069, abs(d - .82));
			crest += .47 * (1. - smoothstep(.005, .038, abs(d - .62)));
			float trough = 1. - smoothstep(.018, .075, abs(d - .91));
			alpha *= (.18 + .78 * noise) * (crest + .55 * trough);
			color = mix(vec3(.025, .14, .17), light, crest);
		} else if (kind < .5) {
			float w = abs(q.x + (n - .5) * .64);
			float envelope = (1. - smoothstep(.25, 1., w)) * (1. - smoothstep(.08, 1., abs(q.y)));
			float foam = smoothstep(.38, .62, noise + .065 * (1. - w));
			float seam = 1. - smoothstep(.01, .19, abs(w - .38));
			color = mix(base, light, foam);
			if (region == 0) {
				alpha *= envelope * (.15 + .66 * foam + .25 * seam);
			} else {
				// A narrow scoured centre, fringed with lighter suspended fines.
				color = mix(base * .51, light, smoothstep(.18, .54, w) * foam);
				alpha *= envelope * (.24 + .31 * foam);
			}
		} else {
			float h = 1. - UV.y;
			float edge = abs(q.x + (noise - .5) * .64);
			float billow = (1. - smoothstep(.18, 1., edge)) * (1. - smoothstep(.77, 1., max(h, abs(q.x))));
			float cap = 1. - smoothstep(.05, .88, h + .83 * (.49 - noise));
			float grains = smoothstep(.52, .74, f);
			alpha *= billow * cap * smoothstep(0., .16, h) * (.26 + .64 * noise + .19 * grains);
			color = mix(base, light, clamp(.29 + h * .41 + grains * .58, 0., 1.));
		}
	}
	ALBEDO = color;
	ALPHA = clamp(alpha, 0., .94);
}

