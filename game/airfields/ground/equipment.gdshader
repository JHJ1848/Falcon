shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Common service equipment palette. All optical timings use the simulation
// clock, including the strobes on moving vehicles and runway approach sequence.
uniform mat4 site_from_world;
uniform float half_length = 500.0;
uniform float phase = 0.0;
instance uniform float wind_speed = 4.0;
uniform bool winter;
uniform bool economy;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D sediment : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 surface;
varying vec3 in_site;
varying vec3 local_normal;
varying vec3 source;
varying float optics;
varying float power_out;

float strobe(float t, float span) {
	float pulse = abs(fract(t) - .5);
	return 1.0 - smoothstep(span * .33, span, pulse);
}

void vertex() {
	mat4 frame = site_from_world * MODEL_MATRIX;
	vec3 anchor = frame[3].xyz;
	vec3 observer = (site_from_world * INV_VIEW_MATRIX[3]).xyz;
	vec3 delta = observer - anchor;
	float optical_size = smoothstep(65.0, 520.0, length(delta));
	float face = sign(anchor.z);
	float end_dist = half_length - abs(anchor.z);
	float kind = round(UV.x);
	optics = kind;
	power_out = 0.0;
	source = COLOR.rgb;
	surface = VERTEX;
	if (kind == 9.0) {
		// The hoop and bridle stay rigid. Integrating a circular bend keeps
		// the sleeve centreline the same length even on a calm day.
		float u = clamp((VERTEX.x - 1.0) / 4.56, 0.0, 1.0);
		float live = smoothstep(.0, 9.5, wind_speed);
		float gust = sin(phase * 2.1 + anchor.x * .31) * .087;
		float bend = max(.045, mix(2.22, .13, live) + gust);
		float angle = u * bend;
		float r = 4.56 / bend;
		float flick = phase * (7.1 + live * 4.0) - 9.3 * u + anchor.z;
		float wave = sin(flick) * .12 + sin(flick * 1.53) * .057;
		float shake = u * u * (.16 + live);
		float width = VERTEX.y * (1.0 + wave * u * .27);
		VERTEX.x = 1.0 + (r + width) * sin(angle);
		VERTEX.y = r * (cos(angle) - 1.0) + width * cos(angle) + shake * wave;
		VERTEX.z += shake * (.194 * cos(flick * .7) + .051 * sin(flick * 1.7));
		NORMAL.xy = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * NORMAL.xy;
	} else if (kind == 2.0) {
		power_out = 2.82;
	} else if (kind == 3.0) {
		float blink = phase * 1.18 + sign(VERTEX.x) * .18;
		power_out = .34 + 9.6 * max(strobe(blink, .092), strobe(blink + .215, .061));
	} else if (kind == 4.0) {
		// A point source occupies at least a fraction of a distant pixel.
		// Only the recessed optical glass grows, never the fixture itself.
		VERTEX.xz *= 1.0 + 3.2 * optical_size;
		VERTEX.y += optical_size * .086;
		float roll = strobe(phase * 1.1 + anchor.z / 150.0, .144);
		power_out = 2.7 + 8.1 * roll;
		if (end_dist < 140.0 && delta.z * face < 0.0) {
			source = vec3(1.0,.045,.013);
		}
	} else if (kind == 5.0) {
		VERTEX.xz *= 1.0 + optical_size * 3.0;
		VERTEX.y += .122 * optical_size;
		source = delta.z * face > 0.0 ? vec3(.047,1.0,.31) : vec3(1.0,.031,.009);
		power_out = 5.1;
	} else if (kind == 6.0) {
		// Four independent precision-approach units. Red/white balance is
		// determined by the actual view elevation from each optical head.
		float unit = clamp(round((abs(anchor.x) - 31.2) / 1.9), 0.0, 3.0);
		float slope = (delta.y - .56) / max(1.0, abs(delta.z));
		float aim = .04366 + unit * .00584;
		float white = smoothstep(aim - .00073, aim + .00073, slope);
		source = mix(vec3(1.0,.018,.009), vec3(1.0,.95,.82), white);
		float beam = 1.0 - smoothstep(.19, .41, abs(delta.x) / max(1.0, abs(delta.z)));
		power_out = delta.z * face > 0.0 ? 1.3 + beam * 7.6 : .1;
	} else if (kind == 7.0) {
		VERTEX.xz *= 1.0 + 2.03 * optical_size;
		VERTEX.y = .19 + (VERTEX.y - .19) * (1.0 + optical_size);
		power_out = 4.63;
	} else if (kind == 8.0) {
		VERTEX.xz *= 1.0 + 2.53 * optical_size;
		VERTEX.y = .17 + (VERTEX.y - .17) * (1.0 + optical_size * 1.52);
		if (end_dist < 194.0 && delta.z * face < 0.0) {
			source = vec3(1.0,.36,.052);
		}
		power_out = 3.93;
	} else if (kind == 10.0) {
		power_out = .69;
	} else if (kind == 11.0) {
		float row = round((-end_dist - 9.0) / 15.0);
		float chase = strobe(phase * 1.72 + row * .135, .135);
		power_out = delta.z * face > 0.0 ? 2.1 + 15.0 * chase : .05;
	}
	in_site = (frame * vec4(VERTEX, 1.0)).xyz;
	local_normal = NORMAL;
}

void fragment() {
	float metal = UV.x <= 1.0 ? UV.x : .0;
	float rough = min(UV.y, 1.0 - UV.y) / .46;
	vec3 tint = source;
	float cavity = COLOR.a;
	vec3 nt = normalize(local_normal);
	// Stable in part space so the tyre and truck surface wear follows them.
	vec2 paint_uv = vec2(surface.x + .47 * surface.z, surface.y - .73 * surface.z);
	float mote = texture(grain, paint_uv * .32).g;
	float scour = texture(grain, paint_uv * vec2(.186,.027)).r;
	float dust = clamp((mote - .028) * 18.0, -.55, .55);
	vec3 relief_map = texture(relief, paint_uv * .48).rgb * 2.0 - 1.0;
	vec2 regolith_uv = in_site.xz * .154 + in_site.y * vec2(.021,.082);
	vec3 loose = texture(sediment, regolith_uv).rgb;
	if (optics == 12.0) {
		tint = winter ? loose * .94 + vec3(.34,.36,.414) : loose * .86 + vec3(.059,.039,.021);
		float verge = smoothstep(-.15, .31, in_site.y);
		tint *= (.67 + .29 * verge) * (1.0 + dust * .13);
		rough = .925;
		cavity *= .73 + .27 * verge;
		relief_map = texture(relief, regolith_uv).rgb * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * transpose(mat3(site_from_world))
			* vec3(relief_map.x, 0.0, relief_map.y) * .61);
	} else if (optics < 2.0) {
		float exposed = smoothstep(.19, .55, rough);
		float near_soil = 1.0 - smoothstep(.02, 1.14, in_site.y);
		float streak = smoothstep(.038, .077, scour);
		float seam = 1.0 - cavity;
		float rusty = min(.52, metal * (seam + .37) * streak * .9);
		float dirt = (.46 * near_soil + seam + .21 * streak) * exposed;
		tint *= 1.0 + exposed * (.216 * dust - .131 * streak);
		tint = mix(tint, vec3(.193,.063,.028), rusty);
		tint = mix(tint, winter ? vec3(.209,.221,.23) : vec3(.231,.131,.072), .26 * dirt);
		rough = clamp(rough + .086 * dust + .12 * rusty, .1, .97);
		if (winter) {
			// Up-facing exposed joints collect frost while glazed surfaces
			// and vertical, heated panels remain largely clear.
			float cap = smoothstep(.57, .92, nt.y) * exposed * smoothstep(.03,.42,in_site.y);
			cap *= clamp(.13 + seam * .8 + dust * .38 + streak * .63, 0.0, .78);
			tint = mix(tint, vec3(.611,.681,.758), cap);
			rough = mix(rough, .89, cap);
			metal *= 1.0 - cap;
		}
		if (!economy) {
			vec3 scratch = vec3(relief_map.x, relief_map.y, relief_map.x * .31);
			scratch -= nt * dot(nt, scratch);
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * scratch * .12 * exposed);
		}
	} else if (optics == 9.0) {
		tint *= .96 + .13 * dust;
		BACKLIGHT = tint * .37;
	}
	ALBEDO = clamp(tint, vec3(.002), vec3(1.0));
	EMISSION = source * power_out;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = cavity;
	SPECULAR = .52;
}
