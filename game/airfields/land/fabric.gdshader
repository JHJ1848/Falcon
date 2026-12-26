shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One dispatch per rigid assembly. Vertex RGB is linear and A indexes the
// finish family. UV is in metres, UV2 stores sky visibility and arris wear.
uniform bool winter;
uniform bool reduced;
uniform float seconds;
uniform sampler2D runoff : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mantle : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mantle_bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying flat int family;
varying vec3 rest;
varying vec3 slope;
varying float offset;

void vertex() {
	family = int(floor(COLOR.a * 15.9375));
	rest = VERTEX;
	slope = NORMAL;
	offset = fract(dot(MODEL_MATRIX[3].xz, vec2(.073, .143)));
}

// A world-width line, filtered even when facing the camera at a shallow angle.
float rule(float dist, float radius) {
	float px = max(.0001, fwidth(dist));
	return clamp(.5 + (radius - abs(dist)) / px, 0., min(1., 2. * radius / px));
}

void fragment() {
	vec3 coat = COLOR.rgb;
	vec3 facing = normalize(slope);
	float up = max(0., facing.y);
	float ao = clamp(UV2.x, .46, 1.);
	float arris = UV2.y;
	vec2 chart = UV + vec2(1.7, 3.2) * offset;
	vec4 small = texture(runoff, chart * .264);
	vec4 large = texture(runoff, chart * .052);
	vec2 bump = (small.ba * 2. - 1.) * .32;
	float patina = large.g - .5;
	float leak = smoothstep(.53, .9, small.r * .64 + large.r * .36);
	float rough = .62;
	float metal = .09;
	float spec = .41;
	vec3 glow = vec3(0.);
	if (family == 8 || family == 9 || family == 10) {
		// Bedding, spalled ridges and wind fill. Share the active landscape
		// scans so a banked view sees the same minerals beyond the footing.
		vec2 uv = vec2(chart.x, -chart.y) * (winter ? .039 : .049);
		uv.y += .064 * patina + .051 * sin(rest.x * .147 + .093 * rest.z);
		vec3 face = texture(stone, uv).rgb;
		vec2 rock_n = texture(stone_bump, uv).rg * 2. - 1.;
		vec2 cap = rest.xz * (winter ? .028 : .091) + .067 * large.gr;
		vec3 fill = texture(mantle, cap).rgb;
		float top = smoothstep(.52, .95, up + .31 * patina);
		if (winter) {
			vec3 mica = face * vec3(2.38, 2.63, 2.95) + coat * .16;
			vec3 powder = (fill * .78 + vec3(.29, .32, .33)) * (coat * .49 + .54);
			float snow = family == 9 ? smoothstep(.079, .46, up + .31 * patina) : .83 * top;
			coat = mix(mica, powder, snow);
			bump = mix(rock_n * .84, texture(mantle_bump, cap).rg - .5, snow);
			rough = .85 - .23 * max(0., -patina) * snow;
		} else {
			float bed = rest.y + .043 * rest.z + 2.9 * sin(.05 * rest.x + .04 * rest.z);
			bed += 2.4 * patina + small.g * .41 + face.r * 1.7;
			float strata = .53 * sin(bed * .53) + .26 * sin(1.31 * bed) + .16 * sin(3.14 * bed);
			vec3 pigment = mix(vec3(1.19, .92, .97), vec3(1.66, 1.48, 1.64), .5 + .49 * strata);
			vec3 cliff = (.81 * face * pigment + .19 * coat) * (1. + .28 * patina);
			coat = mix(cliff, fill * vec3(.98, .71, .61), .48 * top);
			bump = rock_n * .84;
			rough = .89;
		}
		ao *= 1. - .14 * leak;
		metal = 0.;
		spec = .29;
	} else if (family == 0 || family == 11) {
		vec3 plaster = texture(cast_scan, chart * .114).rgb;
		float tone = dot(plaster, vec3(.34, .47, .19));
		float tide = 1. - smoothstep(.03, 1.06, rest.y + .19 * patina);
		float face = 1. - abs(facing.y);
		float marks = leak * (.09 + face * .21);
		float dirt = clamp(.83 + 2.73 * tone + .27 * patina - .14 * tide - marks, .48, 1.29);
		coat *= dirt;
		bump += (large.ba * 2. - 1.) * .41;
		rough = .83 + .17 * patina;
		metal = .012;
		if (family == 0) {
			// Cast lifts, formwork panels and paired tie-rod recesses.
			vec2 pitch = vec2(3.21, 1.62);
			vec2 tile = (fract(UV / pitch) - .5) * pitch;
			vec2 d = abs(tile);
			float lift = min(pitch.x * .5 - d.x, pitch.y * .5 - d.y);
			float seam = rule(lift, .0075) * face;
			float hole = rule(length(d - vec2(1.31, .46)), .035) * face;
			coat *= 1. - .24 * seam - .49 * hole + arris * .14;
			ao *= 1. - .22 * seam - .36 * hole;
			rough -= arris * .10;
		} else {
			// Oil, scuffed concrete and wet areas under the sliding leaves.
			float slick = smoothstep(.631, .77, large.g + .17 * small.g - .09);
			float wear = smoothstep(.28, .69, small.r) * .18;
			coat *= 1. - slick * .44 - wear;
			rough = mix(.69 + wear, .18 + .11 * small.g, slick);
			bump *= 1. - .87 * slick;
			spec = .46;
		}
	} else if (family == 1 || family == 2 || family == 14) {
		metal = family == 2 ? .82 : .29;
		rough = family == 2 ? .32 : .48;
		float brush = small.r - .5;
		float bare = arris * smoothstep(.25, .74, large.r + .18 * small.g);
		float rust = smoothstep(.68, .89, large.g * .71 + small.r * .29);
		rust *= (1. - up) * (.19 + .72 * arris + .78 * leak);
		coat = mix(coat, vec3(.134, .053, .022), rust * .58);
		coat *= 1. + .097 * brush + .152 * patina - .118 * leak;
		coat += bare * vec3(.089, .091, .097);
		metal += bare * .21 - .12 * rust;
		rough += .17 * brush + .37 * rust - .087 * arris;
		bump *= .45;
		if (family == 14) {
			float phase = UV.x * 49.05;
			float fidelity = 1. - smoothstep(.67, 3.61, fwidth(phase));
			float ridge = sin(phase) * fidelity;
			bump.x += .205 * ridge;
			coat *= .943 + .065 * ridge - .12 * leak;
			float seam = rule(mod(UV.y + 1.01, 2.02) - 1.01, .013);
			coat *= 1. - .29 * seam;
			ao *= 1. - .18 * seam;
		}
		if (winter && family != 2) {
			float frost = smoothstep(.78, .97, up + .13 * patina) * smoothstep(.22, .73, large.g);
			coat = mix(coat, vec3(.64, .69, .71), .38 * frost);
			rough += frost * .19;
			metal *= 1. - .7 * frost;
		}
	} else if (family == 3) {
		// The angled thermal glazing reflects the live sky through Godot's
		// specular pass. An interior strip stays warm when the sun is low.
		float rim = pow(1. - clamp(dot(VIEW, NORMAL), 0., 1.), 3.);
		coat *= .55 + rim * .87;
		rough = .124 + .08 * leak;
		metal = .34;
		spec = .91;
		bump *= .046;
		float blade = rule(mod(rest.y, 1.77) - .19, .048);
		glow = vec3(.47, .32, .16) * blade * (.26 + .58 * small.g);
	} else if ((family >= 4 && family <= 7) || family == 13) {
		rough = .21;
		metal = .16;
		bump *= 0.;
		float power = 2.86;
		if (family == 5) {
			float flash = fract(seconds * .84 + offset * .17);
			power = .69 + 6.41 * (1. - smoothstep(.15, .23, flash));
		}
		if (family == 6) {
			float sweep = fract(seconds * .82 - abs(rest.x) * .067 - rest.y * .13);
			power = .8 + 3.87 * (1. - smoothstep(.04, .29, sweep));
		}
		if (family == 13) {
			float wave = fract(seconds * 1.31 + floor(-rest.z * .0843) / 5.);
			power = .9 + 4.98 * (1. - smoothstep(.07, .29, wave));
		}
		glow = coat * power;
	} else if (family == 12) {
		coat *= .96 + .11 * patina - .09 * leak;
		rough = .67;
		metal = .016;
		bump *= .28;
	} else {
		rough = .78;
		metal = .021;
		coat *= .95 + .14 * patina;
	}
	ALBEDO = clamp(coat, vec3(.002), vec3(.94));
	METALLIC = clamp(metal, 0., 1.);
	ROUGHNESS = clamp(rough, .103, .98);
	SPECULAR = spec;
	AO = clamp(ao, .26, 1.);
	AO_LIGHT_AFFECT = .17;
	EMISSION = glow;
	NORMAL_MAP = vec3(.5 + .5 * bump, 1.);
	NORMAL_MAP_DEPTH = reduced ? .55 : .92;
}
