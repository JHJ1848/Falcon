shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// UV.x is the slab type. Paint is laid out in actual airfield metres so it
// crosses CAD sections, curved exits and construction joints without seams.
uniform mat4 site_from_world;
uniform float half_length = 500.0;
uniform bool winter;
uniform bool economy;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sediment : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 site;
varying float up;

void vertex() {
	mat4 frame = site_from_world * MODEL_MATRIX;
	site = (frame * vec4(VERTEX, 1.0)).xyz;
	up = (mat3(frame) * NORMAL).y;
}

float cell(vec2 a) {
	vec3 c = fract(a.xyx * vec3(.1337, .0973, .1378));
	c += dot(c, c.yxz + 33.33);
	return fract((c.x + c.z) * c.y);
}

float coat(float dist, float pixel) {
	return 1.0 - smoothstep(-pixel, pixel, dist);
}

float bar(float d, float radius, float pixel) {
	return coat(abs(d) - radius, pixel) * min(1.0, 1.6 * radius / pixel);
}

float box_sdf(vec2 point, vec2 radius) {
	vec2 d = abs(point) - radius;
	return max(d.x, d.y);
}

float bevel(vec2 point, vec2 radius, float cut) {
	vec2 d = abs(point) - radius;
	return max(max(d.x, d.y), (d.x + d.y + cut) * .707107);
}

// Angular stencil faces, 7.0 m wide by 19.0 m long. The observer on the
// positive Z threshold reads 36. The reciprocal approach reads 18.
float designator(vec2 p, bool north) {
	bool left = p.x < 0.0;
	p.x += left ? 4.65 : -4.65;
	float hull = bevel(p, vec2(3.5, 9.5), 1.35);
	float upper = bevel(p - vec2(0.0, 4.75), vec2(1.52, 2.93), .44);
	float lower = bevel(p + vec2(0.0, 4.75), vec2(1.52, 2.93), .44);
	if (north && left) {
		float gaps = box_sdf(vec2(p.x + 1.65, abs(p.y) - 4.75), vec2(3.17, 2.93));
		hull = max(hull, -gaps);
		hull = max(hull, p.x - 1.98 - abs(p.y) * 1.24);
	} else if (north) {
		float cut = box_sdf(p - vec2(1.7, 4.75), vec2(3.22, 2.93));
		hull = max(hull, -min(cut, lower));
	} else if (left) {
		float stem = box_sdf(p - vec2(.78, 0.0), vec2(1.15, 9.5));
		float hook = max(box_sdf(p - vec2(-1.46, 7.18), vec2(1.85, 2.32)), p.y - p.x - 9.88);
		hull = min(stem, hook);
	} else {
		hull = max(hull, -min(upper, lower));
		hull = max(hull, abs(p.x) - 2.36 - abs(p.y) * 1.45);
	}
	return hull;
}

float runway_paint(vec2 p, vec2 aa) {
	float w = abs(p.x);
	float d = half_length - abs(p.y);
	float ink = bar(w - 21.65, .255, aa.x);
	if (d < 76.0) {
		// Threshold keys and transverse limit bar.
		float keys = bar(mod(w - 1.35, 3.26) - 1.63, .98, aa.x);
		keys *= bar(d - 21.2, 13.25, aa.y) * step(1.35, w) * step(w, 20.92);
		ink = max(ink, max(keys, bar(d - 4.1, .74, aa.y) * step(w, 21.9)));
	} else {
		float pitch = (half_length - 83.0) / (winter ? 10.0 : 8.0);
		float dash = bar(mod(d - 83.0, pitch) - pitch * .5, pitch * .306, aa.y);
		if (p.y > 0.0 && d < 123.0) { dash = 0.0; }
		ink = max(ink, bar(w, .31, aa.x) * dash);
		ink = max(ink, bar(w - 11.95, 2.12, aa.x) * bar(d - 230.0, 20.0, aa.y));
		float pair = bar(abs(w - 11.55) - 1.53, .79, aa.x);
		ink = max(ink, pair * bar(abs(d - 230.0) - 104.0, 11.7, aa.y));
		ink = max(ink, bar(w - 10.02, .79, aa.x) * bar(d - 437.0, 11.7, aa.y));
	}
	// Launch numbers sit ahead of the waiting cockpit (chainage 72).
	// The reciprocal numbers sit alongside the approach threshold.
	float offset = d - (p.y > 0.0 ? 109.5 : 53.5);
	if (abs(offset) < 13.0) {
		float number = designator(vec2(p.x * sign(p.y), offset), p.y > 0.0);
		ink = max(ink, coat(number, min(1.0, max(aa.x, aa.y))));
	}
	return ink;
}

// Two tangent reverse curves join the runway and parallel apron centreline.
// v = 0 is the junction between the two quarter circles at each exit.
float turn_dist(float x, float z, float radius) {
	float a = winter ? 100.0 : 66.0;
	float b = half_length - 55.0;
	float v = abs(z - (a + b) * .5) - (b - a) * .5;
	if (v < -radius) {
		return abs(x - 2.0 * radius);
	}
	vec2 p = vec2(x - radius, v);
	if (x < radius) {
		return abs(length(p - vec2(0.0, radius)) - radius) + max(0.0, v - radius);
	}
	return abs(length(p + vec2(0.0, radius)) - radius) + max(0.0, v);
}

float closest_line(float z, vec4 positions) {
	vec4 d = abs(positions - z);
	return min(min(d.x, d.y), min(d.z, d.w));
}

void fragment() {
	vec2 p = site.xz;
	vec2 aa = clamp(fwidth(p) * .54, vec2(.0018), vec2(2.7));
	float pixel = min(.92, max(aa.x, aa.y));
	float w = abs(p.x);
	float x = winter ? p.x : -p.x;
	float z = p.y;
	float radius = winter ? 30.0 : 29.0;
	float kind = round(UV.x);
	float base_r = min(UV.y, 1.0 - UV.y) / .46;
	float grain = texture(concrete, p * .112).r;
	vec2 skew = vec2(.79 * p.x - .61 * p.y, .61 * p.x + .79 * p.y);
	float macro = texture(concrete, skew * .0237).g;
	float grit = texture(concrete, p * .63).g;
	float speck = clamp((grit - .028) * 17.0, -.45, .65);
	float stain = clamp((macro - .028) * 29.0, -.58, .58);
	vec3 patina = texture(sediment, skew * .059).rgb;
	vec3 n = texture(relief, skew * .217).rgb * 2.0 - 1.0;
	vec3 finish = COLOR.rgb;
	float metal = min(UV.x, 1.0);
	float recess = 0.0;
	float wet = 0.0;
	float rub = 0.0;
	float bank = 0.0;
	float scrape = 0.0;
	vec2 bump = vec2(0.0);
	if (kind >= 16.0) {
		metal = 0.0;
		bool runway = kind == 16.0;
		bool stands = kind == 17.0;
		float film = 0.0;
		float yellow = 0.0;
		float danger = 0.0;
		float outline = 0.0;
		float taint = 0.0;
		float slab_w = runway ? 5.75 : 6.25;
		vec2 metre = vec2(slab_w, runway ? 10.0 : 7.5);
		vec2 edge = (fract(p / metre + .5) - .5) * metre;
		float tile = cell(floor(p / metre));
		if (kind != 20.0) {
			float seal = max(bar(edge.x, .017, aa.x), bar(edge.y, .019, aa.y));
			float dirt = max(bar(edge.x, .084, aa.x), bar(edge.y, .094, aa.y));
			recess = seal * .66 + dirt * .19;
			bump = sign(edge) * vec2(bar(edge.x, .056, aa.x), bar(edge.y, .056, aa.y)) * .18;
			finish *= .92 + .15 * tile;
		}
		finish *= clamp(.78 + grain * 6.5 + stain * .19 + speck * .24, .63, 1.4);
		if (runway) {
			film = runway_paint(p, aa);
			float shoulder = step(23.0, w);
			float slant = bar(mod(z + w * 1.25, 8.6) - 4.3, .32, pixel);
			float shoulder_ink = slant * bar(w - 24.97, 1.28, aa.x);
			yellow = shoulder_ink * step(1.44, turn_dist(x, z, radius));
			// Repeated hard braking leaves long paired streaks. Vehicle tread
			// paths fan out from either touchdown zone rather than tiling.
			float d = half_length - abs(z);
			float wobble = sin(z * .012) * .64 + sin(z * .109) * .067;
			float band = abs(p.x + wobble);
			float stripes = texture(concrete, vec2(p.x * .34, z * .005)).g;
			float skid = 1.0 - smoothstep(.34, 2.05, abs(band - 2.48));
			float worn = 1.0 - smoothstep(84.0, 249.0, abs(d - 184.0));
			float touch = clamp((.056 - stripes) * 27.0, .06, 1.0);
			rub = (skid + .21 * bar(w, 5.7, aa.x)) * (.16 + .68 * worn) * touch;
			float narrow = abs(abs(p.x + .061 * sin(z * .16)) - 1.96);
			float brake = bar(abs(narrow - .21), .089, aa.x) * bar(d - 104.0, 38.0, aa.y);
			rub = min(.86, rub + .32 * brake);
			taint = smoothstep(.25, .86, touch + stain * .76) * bar(w, 3.7, aa.x) * bar(d - 71.0, 14.0, aa.y);
			if (!economy) {
				// Transverse traction grooves cut at 4 cm pitch. Suppress them
				// as soon as a pixel covers a full groove period.
				float weight = (1.0 - smoothstep(.004, .019, aa.y)) * (1.0 - shoulder);
				float cut = 157.079633 * z;
				scrape = weight * (.5 + .5 * cos(cut));
				bump.y += weight * sin(cut) * .095;
			}
			bank = smoothstep(16.6, 27.8, w + stain * 6.3 + speck * 2.1);
			bank *= .6 + .4 * smoothstep(.06, .31, patina.r);
		} else if (stands) {
			float lane = radius * 2.0;
			float park = winter ? 98.0 : 94.0;
			float stop = closest_line(z, winter ? vec4(481.,371.,261.,147.) : vec4(375.,284.,196.,110.));
			float doors = closest_line(z, winter ? vec4(430.,316.,202.,-900.) : vec4(336.,244.,152.,-900.));
			float stand = box_sdf(vec2(x - park, stop), vec2(14.0, 15.8));
			float axis = step(lane, x) * max(bar(stop, .109, aa.y) * step(x, park + 5.9), bar(doors, .14, aa.y));
			film = bar(abs(x - park) - 6.0, .14, aa.x) * step(stop, 3.5);
			film = max(film, bar(x - 40.2, .14, aa.x) * step(4.5, turn_dist(x, z, radius)));
			danger = bar(stand, .17, pixel) * step(1.55, stop);
			yellow = max(axis, bar(x - park + 6.9, .2, aa.x) * step(stop, 3.3));
			// Hatch the envelope immediately behind each jet nozzle.
			yellow = max(yellow, step(9.4, x - park) * step(x - park, 14.0) * step(stop, 15.76)
				* bar(mod(x + z, 2.35) - 1.175, .21, pixel));
			rub = .32 * bar(stand, 5.0, pixel) * clamp(.6 + stain, .0, 1.0);
			taint = step(stand, -5.0) * smoothstep(.25, .7, .12 - stain + .36 * speck);
			bank = 1.0 - smoothstep(38.5, 45.0, x + stain * 6.0 + speck);
		} else if (kind == 18.0) {
			yellow = bar(x - 116.0, .14, aa.x);
			film = bar(abs(x - 116.0) - 19.0, .23, aa.x);
			danger = bar(mod(x + z, 3.6) - 1.8, .5, pixel) * step(20.5, abs(x - 116.0));
		} else if (kind == 19.0) {
			float axis = min(min(abs(z - 75.0), abs(z - 220.0)), abs(z - (winter ? 409.0 : 330.0)));
			yellow = bar(axis, .106, aa.y) * step(w, 81.0) * step(4.0, mod(w, 6.5));
			film = bar(axis - 7.33, .13, aa.y) * step(w, 75.0);
			float fuel = box_sdf(vec2(w - 128.0, z - 146.0), vec2(28.9, 53.25));
			danger = bar(fuel, .24, pixel);
			yellow = max(yellow, bar(fuel - 1.97, 1.41, pixel) * bar(mod(w + z, 3.2) - 1.6, .41, pixel));
			bank = clamp(.04 + stain * .41 + speck * .15, 0.0, .4);
		} else {
			float ends = max(z - (half_length - 50.0), -z - (half_length - 92.0));
			float circuit = length(vec2(w - 43.0, max(0.0, ends)));
			film = bar(circuit - 11.4, .154, aa.x);
			yellow = bar(w - 43.0, .097, aa.x) * step(0.0, -ends) * step(4.5, mod(z, 9.0));
			rub = .17 * bar(abs(circuit - 7.5) - 1.19, .41, aa.x);
			bank = smoothstep(9.4, 15.0, circuit + stain * 4.0 + speck);
		}
		if ((runway || stands) && x > 0.0) {
			float curve = turn_dist(x, z, radius);
			float way = bar(curve, .144, min(pixel, aa.x + .06));
			outline = bar(curve, .273, min(pixel, aa.x + .08));
			// Paired full and broken holding bars face the crossing.
			float hold = bar(abs(x - 42.0) - .45, .139, aa.x);
			hold += bar(abs(x - 43.8) - .45, .139, aa.x) * step(.84, mod(z, 1.72));
			hold *= step(curve, 9.0) * step(39.0, x);
			yellow = max(yellow, max(way * (1.0 - film), min(hold, 1.0)));
			bank *= smoothstep(2.0, 10.0, curve);
		}
		float peel = clamp(.93 + .24 * stain + .41 * speck, .38, 1.0);
		vec3 paint = mix(vec3(.021,.024,.026), vec3(.88,.526,.043), yellow);
		paint = mix(paint, vec3(.84,.836,.769), film);
		paint = mix(paint, vec3(.672,.062,.027), danger);
		float pigment = max(max(film, yellow), max(outline, danger)) * peel;
		finish = mix(finish, paint, pigment);
		finish *= 1.0 - .071 * scrape;
		finish = mix(finish, vec3(.019,.022,.023), rub * .85);
		wet = clamp(taint * .76 + smoothstep(.282, .455, -stain + .11 * speck)
			* (winter ? .73 : .16) * (1.0 - .63 * pigment), 0.0, .95);
		finish *= 1.0 - .37 * wet;
		vec3 sediment_tint = winter ? patina * .91 + vec3(.31,.35,.395) : patina * .83 + vec3(.09,.05,.027);
		float cover = min(1.0, bank + (winter ? .027 : .051) * max(0.0, 1.0 + stain));
		finish = mix(finish, sediment_tint, cover);
		finish *= 1.0 - recess * .72;
		base_r = mix(base_r - pigment * .13 - rub * .11, .19, wet);
		base_r = mix(base_r, .91, cover);
		bump += n.xy * mix(.21, .62, cover) * (1.0 - wet);
	}
	if (up > .74) {
		vec3 local_delta = vec3(bump.x, 0.0, bump.y);
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * transpose(mat3(site_from_world)) * local_delta);
	}
	ALBEDO = clamp(finish, vec3(.002), vec3(.96));
	METALLIC = metal;
	ROUGHNESS = clamp(base_r + .052 * speck, .15, .99);
	AO = 1.0 - recess * .79;
	SPECULAR = .43 + .12 * wet;
}
