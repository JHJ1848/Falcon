// Annular AX-72, convergent AX-91 and shielded AX-80. Evaluate optical
// depth along the view ray, then resolve sub-pixel compression disks
// analytically. The fleet path shares the same section and shock geometry.
uniform int design = 0;
uniform float power = 0.;
uniform float wet = 0.;
uniform float overload = 0.;
uniform float kick = 0.;
uniform float stability = .25;
uniform float pitch_m = 1.2;
uniform float pixel_m = 25.;
uniform vec4 plume_color : source_color = vec4(1., 1., 1., 0.);
// Zero on stock engines. Reheat in a relay ramjet compresses the central
// column and lights a wider, alternating series of annular shocks.
uniform int relay_core = 0;
uniform float lip_depth = 0.;
uniform vec2 vector_mode = vec2(0.); // bypass flow, emergency divergence

float downstream(float z) {
	return clamp((z-lip_depth)/max(.04,span_z-lip_depth),0.,1.);
}

vec2 section(float f) {
	// The exit is an ellipse cut by moving side petals. The minor axis
	// catches up downstream. Rounded, weakly four-lobed shocks disappear as
	// the two shear layers entrain ambient air.
	if (design == 1) return vec2(1. - .284 * smoothstep(.035, .52, f));
	if (design == 2) {
		float transition = smoothstep(.0, .67, f);
		float opening = 1. + .17 * overload + .09 * vector_mode.y - .21 * vector_mode.x;
		return vec2(1.+(.139*f+.038*transition)*opening,1.+(.16*transition+.142*f)*opening);
	}
	return vec2(1. + .051 * sin(4.72 * f));
}

float radius_at(vec2 xy, float f) {
	float r = length(xy);
	if (design != 2) return r;
	vec2 sq = xy * xy;
	float layers = smoothstep(.0,.095,f)*(1.-smoothstep(.13,.59,f));
	return mix(r,sqrt(sqrt(dot(sq,sq)+.59*sq.x*sq.y)),layers*.40);
}

void fragment() {
	vec3 dir = normalize(at_exit - origin);
	vec2 limits = trace_interval(dir, SCREEN_UV, INV_PROJECTION_MATRIX);
	float path = limits.y - limits.x;
	if (path < .001 || power <= .008) discard;
	vec3 start = origin + dir * limits.x;
	// Cull empty box corners, preserving the flat plume's outer shearing layer.
	vec2 a = start.xy / shape;
	vec2 b = dir.xy / shape;
	float c = dot(a, a) - (design == 2 ? 3.69 : 1.34) * aperture * aperture;
	float slope = dot(b, b);
	if (slope > .00001) {
		float parallel = dot(a, b);
		float disc = parallel * parallel - slope * c;
		if (disc <= 0.) discard;
		float delta = sqrt(disc);
		float near_m = max(0., (-parallel - delta) / slope);
		float far_m = min(path, (-parallel + delta) / slope);
		if (far_m <= near_m) discard;
		start += dir * near_m;
		path = far_m - near_m;
	} else if (c > .0) {
		discard;
	}
	float axial_view = abs(dir.z);
	float hot = smoothstep(.14, .53, power);
	float boost = min(1., wet + .38 * kick);
	float secondary = relay_core == 0 ? 0. : (relay_core == 2 ? 1. : smoothstep(.54,.94,boost));
	float cell_gain = (.14 + .13 * hot + .73 * boost) * smoothstep(.13, .64, power);
	float flow = (1.12 - .53 * stability + .91 * overload + .18 * kick);
	float hz = design == 0 ? 17.53 : (design == 1 ? 24.43 : 12.75);
	float wave = phase * hz + noise_seed;
	float pitch = pitch_m * (1. + (.009 + .019 * overload) * sin(wave) * flow);
	float exit_offset = design == 2 ? lip_depth : 0.;
	if (design == 2) {
		pitch *= .74 + .24 * boost + .08 * overload - .08 * vector_mode.x;
		cell_gain *= .87 + .31 * boost - .32 * vector_mode.x;
	}
	float first_cell = design == 0 ? .924 : (design == 1 ? 1.122 : .799);
	float angle_gain = smoothstep(12., 57., pixel_m);
	// The first stage has one diffuse core. A ceramic liner, deeper
	// mixer, cooled lip and final guide vanes progressively constrain it.
	float liner = smoothstep(.14, .30, stability);
	float mixer = smoothstep(.31, .49, stability);
	float lip = smoothstep(.51, .68, stability);
	float vanes = smoothstep(.70, .88, stability);
	float projection = (1. - angle_gain) * smoothstep(.71, .98, axial_view);
#ifdef FLEET
	int samples = pixel_m < 6. ? 4 : 7;
#else
	int samples = pixel_m < 7. ? 7 : (pixel_m < 31. ? 13 : 22);
	if (axial_view > .83) samples += pixel_m < 31. ? 4 : 11;
#endif
	float ds = path / float(samples);
	vec4 column = vec4(0.);
	vec4 rays = vec4(0.);
	float filament = 0.;
	float inv_r = 1. / max(.06, aperture);
	float nozzle_hz = design == 1 ? 1.24 : (design == 2 ? .73 : 1.);
	vec2 scroll = vec2(noise_seed, -phase * nozzle_hz);
	float variation = .064 * sin(phase * 3.45) + .18 * overload * cos(wave);
	float runners = 8. + floor(stability * 10.);
	for (int i = 0; i < samples; i++) {
		vec3 p = start + dir * ((float(i) + .5) * ds);
		float f = design == 2 ? downstream(p.z) : clamp(p.z / span_z, 0., 1.);
		float station = (p.z-exit_offset) / pitch - first_cell;
		float shock = cos(6.2831853 * station);
		vec2 tex = vec2(p.x + .26 * p.y, p.z * .45 + p.y * .4) * .157 + scroll * vec2(1., .67);
		vec2 curl;
		curl.x = textureLod(field, tex, 1.55 - .38 * angle_gain).r - .5;
#ifdef FLEET
		curl.y = -curl.x;
#else
		vec2 tex2 = vec2(p.y - p.x * .475, p.z * .411 - p.x * .36) * .213 + vec2(.219, scroll.y * .91);
		curl.y = textureLod(field, tex2, 1.76 - .72 * angle_gain).r - .5;
#endif
		vec2 drift = (.012 + .186 * f) * curl * flow;
		drift += (.009 + .052 * overload) * vec2(sin(wave - f * 17.), cos(wave * 1.28 - f * 10.)) * f;
		if (design == 2) drift *= smoothstep(0.,.19,f) * (1.14-.35*vector_mode.x);
		vec2 uv = (p.xy - drift) / (shape * section(f)) * inv_r;
		float radial = radius_at(uv,f);
		// Oscillate the inner compression fan, leaving a continuous outer
		// boundary. Rapid oscillation is reserved for thermal distress.
		float local_r = .849 - .033 * shock * cell_gain - .238 * f + curl.x * (.057 + .19 * f) * flow;
		if (design == 2) local_r = mix(.962,local_r+.13*f,smoothstep(.0,.18,f));
		float r = radial / max(.135, local_r);
		float burn = smoothstep(.0, .094, p.z) * (1. - smoothstep(.549, .997, f)) * (1. - .37 * f) * ds;
		float envelope = 1. - smoothstep(.37, 1.04 + .12 * f, r);
		float core_r = radial;
		if (design == 1) {
			// In the long diverging duct the supersonic core narrows and
			// the converging compression fronts form a second short waist.
			core_r *= 1.12 + .13 * f - .084 * shock * boost;
		}
		if (design == 2) {
			float response = smoothstep(.0,.054,f)*(1.-smoothstep(.19,.81,f));
			float across = cos(5.18*station + noise_seed*.28);
			float shear = cos(8.39*station + .46 + curl.y*.86);
			vec2 core_uv = uv * (vec2(.98,.98) + response*vec2(.10*across,.13*shear)*cell_gain);
			core_r = radius_at(core_uv,f);
			float fold = abs(uv.x)*.82 + abs(uv.y)*.43;
			float oblique = abs(fract(station+.5+.13*curl.y)-.5)*1.64;
			float d = fold-oblique;
			envelope += response * (.17+.24*boost)*exp(-82.*d*d)*(.76+.61*curl.x);
		}
		float axial = exp(-9.86 * core_r * core_r) * (.939 + .265 * cell_gain * shock);
		float diameter = .192 + .041 * liner + .058 * shock * cell_gain - (.102 - .036 * lip) * f + .031 * curl.x * flow;
		float tube = core_r / max(.101, diameter);
		float front = 1. - smoothstep(.083 + .069 * lip, .759 + .096 * mixer + .091 * vanes, f);
		rays.x += (1. - smoothstep(.2, 1.16, tube)) * burn * front * (.42 + .69 * boost);
		float branch = radial - .404 + .046 * shock - .019 * curl.y;
		rays.y += exp(-294. * branch * branch) * burn * front * (.8 + .21 * curl.x);
		rays.z += exp(-5.6 * core_r * core_r - 2.84 * f) * burn * (.84 + .24 * curl.y);
		rays.w += exp(-5.9 * radial * radial - 1.34 * p.z * p.z) * burn;
#ifndef FLEET
		if (pixel_m > 11.) {
			float slot = atan(uv.y, uv.x + .00001) * runners + p.z * .652;
			float slot_wave = sin(slot + curl.y * 1.67 + variation);
			float vein = branch + .031 * slot_wave + .094 * f;
			filament += exp(-1930. * vein * vein) * burn * front * (.32 + .68 * slot_wave * slot_wave);
		}
#endif
		// A thin cooling film is entrained at the tips of the outer guides.
		float shell_r = r - .759 - .059 * lip * shock;
		float shell = exp(-111. * shell_r * shell_r) * (.84 + lip * .47);
		float crossing = abs(fract(station + .5) - .5) * 2.;
		float diagonal = radial - (.062 + .484 * crossing) * (1. - .22 * f);
		float cones = exp(-341. * diagonal * diagonal) * cell_gain * (1. - .38 * f) * (.79 + .27 * mixer + .31 * vanes);
		float streak = 1. + .31 * curl.y + .079 * sin(57. * radial + 12. * curl.x - 2.7 * p.z);
		column += vec4(envelope, axial, shell, cones) * burn * streak;
	}
	vec4 depth = vec4(1.) - exp(-column * vec4(1.24, 3.14, 1.73, 3.826));
	vec4 light = vec4(1.) - exp(-rays * vec4(3.02, 4.84, 2.83, 2.17));
	float threads = 1. - exp(-filament * 11.2);
	float coverage = dot(depth, vec4(.268, .445, .092, .25)) * (.54 + .46 * power);
	coverage += (1. - coverage) * (.31 * threads + .163 * light.y * boost);
	coverage += (1. - coverage) * (.375 * light.x + .49 * light.z);
	vec3 base = vec3(.063, .032, .331);
	vec3 axial_light = vec3(.123, .221, .803);
	vec3 annulus = vec3(.153, .906, 2.37);
	vec3 central = vec3(1.085, .611, .195);
	if (design == 1) {
		base = vec3(.022, .079, .38);
		axial_light = vec3(.105, .317, .824);
		annulus = vec3(.147, 1.02, 2.53);
		central = vec3(.884, .493, .206);
	} else if (design == 2) {
		base = vec3(.018, .078, .169);
		axial_light = vec3(.104, .31, .624);
		annulus = vec3(.193, 1.16, 1.97);
		central = vec3(.588, .653, .816);
	}
	vec3 gas = base + axial_light * depth.y;
	gas += vec3(.047, .035, .367) * depth.z + vec3(.065, .207, .844) * depth.w;
	gas += vec3(.061, .105, .318) * light.y * boost + vec3(.132, .291, .61) * threads;
	// The player's finish dyes only the cooler gas. White-hot gas stays hot.
	gas = mix(gas, plume_color.rgb * gas.b, plume_color.a * (.83 - .46 * depth.y));
	float along = clamp((start.z + .5 * path * dir.z) / span_z, .0, 1.);
	float near_field = exp(-3.05 * max(0., along - .041));
	if (design == 1) central = mix(central, vec3(.16, .65, 1.23), smoothstep(.18, .60, along));
	if (design == 2) {
		central = mix(central, vec3(.29, .77, 1.13), smoothstep(.05, .29, along));
		gas = mix(gas,gas.b*vec3(.11,.71,.97)+vec3(.045,.17,.14)*depth.x,.82*vector_mode.x);
		gas += vec3(.42,.27,.49)*vector_mode.y*depth.w;
		float bands = light.x * boost * (.54 + .39 * stability + .27 * projection);
		gas += vec3(.62, .86, 1.14) * bands;
		coverage += (1. - coverage) * .445 * bands;
	}
	gas += central * light.z * (.13 + .48 * boost) * near_field;
	gas = mix(gas, design == 2 ? vec3(1.08, .71, .476) : vec3(2.34, .815, .128), light.w);
	gas += central * light.x * (.28 + .69 * near_field) * (1. - .44 * plume_color.a);
	// Closest approach in the anisotropic metric of each compression disk.
	// Compensate for subpixel rings and nearly edge-on silhouettes.
	vec3 shocks = vec3(0.);
	float spread = 1. / max(1., pixel_m);
	float softness = min(.103, .026 + .42 * spread);
	float align = (1. - .563 * pow(axial_view, 6.)) * (1. + .32 * projection);
	int max_cells = design == 0 ? 8 : (design == 1 ? 15 : 8);
	if (secondary > .0) max_cells += 4;
	float z1 = start.z + dir.z * path;
	float z_min = min(start.z, z1);
	float z_max = max(start.z, z1);
	for (int i = 0; i < max_cells; i++) {
		float z = exit_offset + (first_cell + float(i)) * pitch;
		if (z >= span_z || cell_gain < .001 || z > z_max + 1.35) break;
		if (z < z_min - 1.35) continue;
		float f = design == 2 ? downstream(z) : z / span_z;
		vec2 ellipse = shape * section(f);
		if (design == 2) ellipse *= vec2(1.+.015*cos(float(i)*2.11),1.-.028*cos(float(i)*2.11));
		// Project the circle in its local section, then measure distance
		// normal to the ellipse in the ray's image plane. This is continuous
		// through a grazing view, where the ellipse becomes a line segment.
		vec3 axis = vec3(dir.xy / ellipse, dir.z);
		float inv_len = inversesqrt(dot(axis, axis));
		float transverse = length(axis.xy);
		vec2 tangent = transverse > .00001 ? axis.xy / transverse : vec2(1., 0.);
		vec3 to_center = vec3(0., 0., z) - start;
		vec2 d = to_center.xy / ellipse;
		float cos_theta = abs(axis.z) * inv_len;
		float x = dot(d, vec2(-tangent.y, tangent.x));
		float y = (dot(d, tangent) * dir.z - transverse * to_center.z) * inv_len;
		float radius = aperture * (.315 + .081 * projection + .047 * mixer - .131 * f) * (1. + .048 * sin(phase * 17.5 + float(i) * 5.3));
		if (design == 2) radius *= 1.12 - .07*f;
		if (secondary > .0) radius *= 1. + secondary * ((i % 2 == 0) ? .42 : -.13);
		float eccentricity = max(.075, cos_theta);
		vec2 circle = vec2(x, y / eccentricity);
		float axis_r = length(circle);
		if (design == 2) {
			vec2 planar = circle.x*vec2(-tangent.y,tangent.x)+circle.y*tangent;
			axis_r = mix(axis_r,radius_at(planar,f),smoothstep(.35,.83,cos_theta));
		}
		float normal_scale = axis_r / max(.0001, length(circle / vec2(1., eccentricity)));
		float edge = (axis_r - radius) * (axis_r < .0001 ? eccentricity : normal_scale);
		// The first-order distance overestimates the interior near the
		// major axis. Bound it by the distance to the nearer half-ellipse.
		float cap = sqrt(max(0., radius * radius - x * x)) * eccentricity;
		edge = max(edge, max(abs(x) - radius, -cap));
		float line = length(vec2(max(0., abs(x) - radius), y));
		float error = mix(line, abs(edge), smoothstep(.07, .345, cos_theta));
		float plane_gap = max(0., max(z_min - z, z - z_max));
		float width = softness * (1.28 - .28 * cos_theta);
		float ring = exp(-error * error / (width * width) - 140. * plane_gap * plane_gap);
		ring *= .735 + .23 * sin(12. * x + 16. * y + phase * 11. + float(i));
		vec3 central_metric = vec3(1. / (ellipse * ellipse), .039);
		float closest = clamp(dot(to_center * central_metric, dir) / dot(dir * central_metric, dir), 0., path);
		vec3 core = dir * closest - to_center;
		float waist = length(core.xy / ellipse);
		float disk = exp(-79. * (dot(core * central_metric, core) + .175 * abs(core.z) * waist));
		float fade = cell_gain * (1. - smoothstep(.224 + .068 * liner + .063 * vanes, .906 + .065 * lip, f)) * align;
		if (design == 1) fade *= .87 + .10 * cos(float(i) * 3.14159);
		if (design == 2) {
			// A softer recompression shoulder surrounds the bright shock rim.
			ring += .26 * exp(-.117*error*error/(width*width) - 48.*plane_gap*plane_gap);
			disk *= 1.12 - .48 * smoothstep(.16, .60, f);
			fade *= 1.05 + .19 * vector_mode.y;
		}
		shocks = max(shocks, vec3(ring, disk, disk * (1. - smoothstep(.13, .69, f))) * fade);
	}
	vec3 edge_light = mix(annulus, plume_color.rgb * 1.16 + vec3(.17), plume_color.a * .91);
	if (secondary > .0) {
		vec3 crown = relay_core == 2 ? vec3(2.7,.125,.055) : vec3(2.54,1.16,.13);
		edge_light = mix(edge_light, crown, .84*secondary);
		gas += secondary * (crown*threads*.69 + vec3(1.52,.97,.62)*light.x*depth.y);
	}
	gas = mix(gas, max(gas, edge_light), .425 * shocks.x);
	gas += edge_light * (.407 * shocks.x + .34 * shocks.y);
	gas = mix(gas, vec3(3.41, 1.57, .614), .67 * shocks.z * (design == 2 ? .27 : 1.));
	coverage += (1. - coverage) * (.58 * shocks.x + .38 * shocks.y);
	float ext = design == 2 ? (.755 + .094 * boost) : 1.;
	float intensity = .667 + .176 * hot + .12 * wet + .143 * kick + .069 * overload * (1. + sin(wave));
	coverage = clamp(coverage * smoothstep(.016, .261, power), 0., .926);
	if (coverage < .001) discard;
	// Long pursuit rays integrate several cells at once. Keep their
	// cooler edge optically distinct from the thin hot core.
	float focus = smoothstep(.68, .993, axial_view);
	float filament_gain = .36 * light.x + .46 * light.w;
	float split = mix(.53, .36, focus) + .23 * filament_gain;
	vec3 pilot = vec3(.347, .097, .011) * light.w;
	ALBEDO = (gas * split + pilot) * intensity * ext;
	ALPHA = coverage * mix(ext, 1., .18);
}
