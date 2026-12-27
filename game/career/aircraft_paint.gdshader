shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_paint : source_color;
uniform vec3 panel_paint : source_color;
uniform vec3 trim_paint : source_color;
uniform vec3 inlay_paint : source_color;
uniform vec3 rest_offset;
uniform int livery;
uniform float finish;
uniform int airframe;
uniform int zone;
instance uniform vec3 wing_bus = vec3(0.); // cruise, vector, elapsed
uniform bool edge_metal;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D serial : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 part_position;
varying vec3 part_normal;

void vertex() {
	part_position = VERTEX;
	part_normal = NORMAL;
}

float band(float d, float width) {
	float pixel = max(0.0001, fwidth(d));
	return 1.0 - smoothstep(width - pixel * 0.5, width + pixel * 0.5, abs(d));
}

// Pixel coverage keeps narrow metal inlays fine even in chase view.
float line_cover(float d, float half_width) {
	float px = max(fwidth(d), 0.0001);
	return clamp((half_width + 0.5 * px - abs(d)) / px, 0.0, min(1.0, 2.0 * half_width / px));
}

// Broad, non-repeating facets in the aircraft's rest pose. No texture seams
// between panels and no swimming when the model rolls or breaks apart.
vec3 disrupt(vec3 paint, vec3 rest) {
	vec2 q = rest.xz + rest.y * vec2(0.32, -0.77);
	if (livery == 6) {
		// Wind-shaped sand ridges crossing the body and deployed flaps.
		float ridge = q.x + 0.63*q.y + sin(q.y*1.49 + q.x*.42)*.76;
		float crest = sin(2.39*ridge) + .38*sin(q.y*2.21 - q.x*.92);
		float px = max(fwidth(crest), .007);
		paint = mix(paint, panel_paint, smoothstep(.43-px,.43+px,crest)*.76);
		return mix(paint, inlay_paint, smoothstep(.51-px,.51+px,-crest)*.62);
	}
	float cut = q.y - 0.59 * abs(q.x + 1.16) + 0.86 * abs(q.x - 2.47);
	float fold = 0.93 * abs(q.y - 0.73) - abs(q.x - 0.56) + q.y * 0.58;
	float a = band(cut - 1.3, 0.82);
	float b = band(fold + 1.95, 1.08);
	float c = band(q.x + 0.81 * abs(q.y + 1.7) - 2.05, 0.67);
	if (livery == 2) {
		return mix(paint, vec3(0.18, 0.114, 0.071), 0.42 * max(a, c)) * (1.0 - 0.19 * b);
	}
	return mix(paint, inlay_paint, 0.36 * a) * (1.0 - 0.22 * max(b, c));
}

float stencil(vec2 point, vec2 size) {
	vec2 uv = point / size + vec2(0.5);
	float mask = texture(serial, uv).r;
	// Suppress the coarsest levels before isolated glyphs become flat boxes.
	return mask * (1.0 - smoothstep(0.18, 0.48, length(fwidth(uv)))) *
		(1.0 - step(0.5, max(abs(uv.x - 0.5), abs(uv.y - 0.5))));
}

// Recess, stamped lip, burnished skin and the removable panel itself.
// Distances are in metres, in the coordinate frame of the moving part.
vec4 access_panel(vec2 q, vec2 half_size, float seam) {
	vec2 edge = abs(q) - half_size;
	float lid = max(max(edge.x, edge.y), (edge.x + edge.y + 0.045) * 0.7071);
	float px = max(fwidth(q.x), fwidth(q.y));
	float joint = min(abs(lid), seam);
	float slot = line_cover(joint, 0.009);
	float lip = line_cover(lid + 0.022, 0.008);
	// Four captive fasteners per hatch. Resolve only at close zoom.
	float stud = length(edge + vec2(0.054, 0.046));
	float pin = (1.0 - smoothstep(0.011, 0.018 + px, stud)) *
		(1.0 - smoothstep(0.012, 0.042, px));
	float rub = 1.0 - smoothstep(0.005, 0.083, joint);
	float plate = 1.0 - smoothstep(-0.014, 0.014, lid);
	return vec4(max(slot, pin), lip, rub, plate) * (1.0 - smoothstep(0.038, 0.12, px));
}

vec4 skin_detail(vec3 p, vec3 n) {
	vec2 q = p.xz;
	vec4 marks = vec4(0.0);
	if (zone == 1) {
		// Clear the real vent grids and markings on all three planforms.
		q.x = abs(q.x);
		vec2 extent = vec2(0.245, 0.11);
		float pitch = 0.62;
		float joint = q.x - 2.97 - 0.19 * (q.y - 2.0);
		if (airframe == 0) {
			q -= vec2(0.98, 1.06);
		} else if (airframe == 1) {
			joint = q.x - 2.02 - 0.29 * (q.y - 2.0);
			q -= vec2(1.54, 2.15);
			extent = vec2(0.245, 0.16);
			pitch = 0.45;
		} else {
			joint = q.x - 5.14 + 0.41 * (q.y - 1.7);
			q -= vec2(2.47, 1.55);
			extent = vec2(0.38, 0.20);
			pitch = 0.41;
		}
		q.y -= pitch * q.x;
		marks = access_panel(q, extent, abs(joint));
	} else if (zone == 3) {
		// Dorsal radio cover, behind the cooling outlets.
		marks = access_panel(q - vec2(0.0, 2.46), vec2(0.2, 0.34),
			abs(p.z - 1.98 - 0.14 * abs(p.x)));
	} else if (zone == 4) {
		// Cowl inspection lid and transverse breaks before the hot section.
		float split = min(abs(p.z + 1.5), abs(p.z - 2.13));
		marks = access_panel(q + vec2(0.0, 2.05), vec2(0.22, 0.32), split);
	}
	return marks * smoothstep(0.44, 0.83, n.y);
}

void fragment() {
	vec3 p = part_position;
	vec3 n = normalize(part_normal);
	vec3 paint = base_paint;
	vec3 ivory = vec3(0.52, 0.58, 0.59);
	float ink = 0.0;
	float gold = 0.0;
	if (livery == 2 || livery == 3 || livery == 6) {
		paint = disrupt(paint, p + rest_offset);
	}
	if (zone == 1) {
		// Offsets follow each outboard panel. The NF wing's flap rotates
		// separately, so its stripe ends entirely outboard of the hinge.
		float span = abs(p.x);
		float d = span - 4.36 - 0.18 * (p.z - 3.38);
		if (airframe == 1) {
			d = span - 3.94 - 0.27 * (p.z - 4.65);
		} else if (airframe == 2) {
			d = span - 7.05 + 0.42 * (p.z - 2.46);
			// Larger VX delta needs a broader paint mask for the same visual weight.
			if ((livery >= 1 && livery <= 3) || livery >= 5) {
				d = (d + 0.49) * 0.62;
			}
			ink = stencil(p.xz - vec2(2.62, 0.48), vec2(1.38, 0.96)) *
				smoothstep(0.65, 0.90, n.y);
		}
		float aa = max(fwidth(d), 0.001);
		if (livery == 0) {
			float tip = smoothstep(-aa, aa, d);
			paint = mix(paint, panel_paint * 0.65, 0.84 * tip);
			paint = mix(paint, trim_paint, band(d, 0.105 + 0.04 * finish));
			paint = mix(paint, ivory, band(d + 0.205, 0.025) * (0.48 + 0.42 * finish));
			if (finish >= 0.5) {
				paint = mix(paint, trim_paint, band(d - 0.255, 0.027 + 0.032 * finish));
			}
		} else if (livery == 1) {
			paint = mix(paint, panel_paint, smoothstep(-0.8 - aa, -0.8 + aa, d));
			paint = mix(paint, trim_paint, band(d + 0.54, 0.166 + 0.045 * finish));
			paint = mix(paint, inlay_paint, band(d + 0.1, 0.087));
		} else if (livery == 2) {
			paint = mix(paint, inlay_paint, smoothstep(-0.11 - aa, -0.11 + aa, d));
			paint = mix(paint, trim_paint, band(d + 0.54, 0.177 + 0.045 * finish));
		} else if (livery == 3) {
			paint = mix(paint, trim_paint, smoothstep(-0.64 - aa, -0.64 + aa, d));
			paint = mix(paint, inlay_paint, band(d + 0.35, 0.056 + 0.04 * finish));
		} else if (livery == 5) {
			float sweep = d + .21*abs(p.z-2.85);
			paint = mix(paint, panel_paint, smoothstep(-.68-aa,-.68+aa,sweep));
			paint = mix(paint, trim_paint, band(sweep+.41,.17+.034*finish));
			paint = mix(paint, inlay_paint, line_cover(sweep+.77,.033));
			paint = mix(paint, inlay_paint, line_cover(sweep+.06,.047));
		} else if (livery == 6) {
			paint = mix(paint, trim_paint, band(d+.16,.22));
			paint = mix(paint, inlay_paint, line_cover(d+.52,.058+.01*finish));
		} else if (livery == 7) {
			float chevron = d + .34*abs(p.z-2.61) + .68;
			paint = mix(paint, panel_paint, smoothstep(-aa,aa,chevron));
			gold = line_cover(chevron,.071+.018*finish);
			paint = mix(paint, inlay_paint, line_cover(chevron+.19,.020));
			paint = mix(paint, inlay_paint, line_cover(chevron-.28,.051));
		} else {
			// A fine metallic inlay follows the sweep of each leading edge,
			// then turns toward the trailing edge just inside the tip.
			float sweep = p.z - 0.93 * span + 0.89;
			if (airframe == 1) {
				sweep = p.z - 1.51 * span + 1.48;
			} else if (airframe == 2) {
				sweep = p.z - 0.667 * span + 2.59;
			}
			float turn = max(d + 0.34, -sweep);
			gold = line_cover(turn, 0.038 + 0.014 * finish) * smoothstep(0.35, 0.72, span);
			paint = mix(paint, panel_paint, smoothstep(-aa, aa, turn));
		}
	} else if (zone == 2) {
		// Both faces read correctly even when a fin is seen across the tail.
		vec2 anchor = airframe == 0 ? vec2(0.74, 1.18) : vec2(1.76, 0.75);
		vec2 extent = airframe == 0 ? vec2(0.82, 0.57) : vec2(0.68, 0.47);
		vec2 local = (p.zy - anchor) * vec2(-sign(n.x), -1.0);
		ink = stencil(local, extent) * smoothstep(0.48, 0.72, abs(n.x));
		if (livery == 0) {
			if (airframe == 0) {
				paint = mix(paint, trim_paint, band(p.y - 1.87, 0.082 + 0.055 * finish));
			}
			float keyline = band(p.y - 1.63, 0.022 + 0.02 * finish);
			paint = mix(paint, ivory, keyline * (0.43 + 0.5 * finish));
		} else if (livery == 4 || livery == 7) {
			gold = line_cover(p.y - 1.79, 0.039 + 0.01 * finish);
			if (livery == 7) {
				paint = mix(paint, inlay_paint, line_cover(p.y - 1.92,.025));
			}
		} else {
			float cap = airframe == 0 ? 1.76 : 2.08;
			paint = mix(paint, trim_paint, smoothstep(cap, cap + 0.035, p.y));
			paint = mix(paint, inlay_paint, band(p.y - 1.63, 0.039 + 0.025 * finish));
		}
	} else if (zone == 3 && livery != 0) {
		float shoulder = abs(p.x) + 0.054 * max(0.0, p.z - 0.6) - 0.35;
		float spine = smoothstep(-1.78, -1.52, p.z) * (1.0 - smoothstep(2.7, 3.57, p.z));
		if (livery == 4 || livery == 7) {
			gold = line_cover(shoulder, 0.028 + 0.009 * finish) * spine;
		} else {
			paint = mix(paint, trim_paint, band(shoulder, 0.084 + 0.035 * finish) * spine);
		}
	}
	vec3 stencil_paint = livery == 3 || livery == 4 || livery == 7 ? trim_paint : ivory;
	if (livery == 6) stencil_paint = vec3(.037,.022,.018);
	paint = mix(paint, stencil_paint, ink * (airframe == 2 ? 0.45 : 0.86));
	paint = mix(paint, trim_paint, gold);

	// Fixed projections keep the grain attached to flaps and debris without UVs.
	vec2 uv = p.xz + p.y * vec2(0.61, -0.83);
	float bloom = texture(grain, uv * 0.115).r - 0.5;
	float scuff = texture(grain, uv * vec2(1.67, 0.48)).r - 0.5;
	float wear = (0.95 - finish * 0.56) * (bloom + 0.6 * scuff);
	vec4 relief = skin_detail(p, n);
	// The rubbed border catches a soft glint. Keep contrast in the groove,
	// not in repeated stripes or painted outlines around every triangle.
	float rubbed = relief.z * clamp(0.52 + scuff * 1.3 - 0.18 * finish, 0.0, 1.0);
	paint = mix(paint, vec3(0.21, 0.22, 0.23), rubbed * 0.115);
	paint *= (1.0 - 0.58 * relief.x + 0.26 * relief.y - 0.09 * relief.w);
	if (zone == 4) {
		float hot = smoothstep(1.8, 2.78, p.z + 0.14 * bloom);
		paint *= mix(vec3(1.0), vec3(0.76, 0.71, 0.67), hot);
	}
	ALBEDO = paint * (1.0 + wear * 0.18);
	ROUGHNESS = (edge_metal ? 0.50 : 0.62) - 0.062 * finish + wear * 0.13;
	METALLIC = (edge_metal ? 0.41 : 0.19) + 0.055 * finish;
	SPECULAR = 0.34;
	if (livery == 4 || livery == 7) {
		METALLIC = mix(edge_metal ? 0.52 : 0.38, 0.72, gold);
		ROUGHNESS = mix(0.53 - 0.04 * finish + wear * 0.095, 0.38, gold);
	}
	if (livery == 7) EMISSION = trim_paint * (.18 + finish*.12) * gold;
	if (zone == 1 && airframe == 2 && wing_bus.x + wing_bus.y > .001) {
		// Use the actual moving skin. The sequencer advances from the wing
		// root to the outboard jets and follows both halves of the elevon.
		float reach=abs(part_position.x);
		float leading=part_position.z-.759*reach+2.74;
		float track=leading-.36-.15*smoothstep(3.4,3.7,reach);
		float bus=1.-smoothstep(.026,.061,abs(track));
		float line=1.-smoothstep(.012,.032,abs(track-.164));
		float gate=1.-smoothstep(.29,.48,abs(fract(1.54*reach)-.5));
		float channel=(bus*.82+line*gate)*smoothstep(.33,1.,reach);
		float sweep=wing_bus.z*11.-reach;
		float led=smoothstep(-.21,.03,sweep)*(.65+.35*cos(3.4*reach-7.*wing_bus.z));
		EMISSION+=channel*led*(vec3(.18,2.79,1.87)*wing_bus.x+vec3(.34,1.6,3.7)*wing_bus.y);
	}
	ROUGHNESS = clamp(ROUGHNESS + 0.11 * relief.x - 0.15 * rubbed - 0.042 * relief.w, 0.34, 0.84);
	METALLIC = min(0.8, METALLIC + 0.16 * rubbed);
	AO = 1.0 - 0.28 * relief.x;
}
