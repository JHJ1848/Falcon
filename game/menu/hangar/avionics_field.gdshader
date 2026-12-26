shader_type spatial;
// Mix must carry opacity through the transparent hangar viewport. Additive
// light alone disappears wherever the next opaque surface is the 2D backdrop.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform int geometry = 0; // main lobe, azimuth grid, acquired return, guard beam
uniform float signal_power = 0.0;
uniform float tracked = 0.0;
uniform float locked = 0.0;
uniform float elapsed = 0.0;
uniform vec3 tint : source_color = vec3(0.22, 0.71, 0.81);

void vertex() {
	if (geometry == 2) {
		// The return is a reticle at a 3D sample, readable at every orbit angle.
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

float line(float d, float thickness, float px) {
	return 1.0 - smoothstep(thickness, thickness + max(px, 0.001), abs(d));
}

void fragment() {
	vec2 px = clamp(fwidth(UV), vec2(0.0001), vec2(0.1));
	float alpha = 0.0;
	if (geometry == 0 || geometry == 3) {
		float phase = fract(UV.y * 3.0 - elapsed * 1.38);
		float pulse = line(phase - 0.79, 0.023, px.y * 3.0);
		float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.2);
		float weight = smoothstep(0.0, 0.043, UV.y) * (1.0 - smoothstep(0.78, 0.954, UV.y));
		float antenna = exp(-UV.y * 4.3);
		float guide = line(fract(UV.x * 4.0 + 0.5) - 0.5, 0.004, px.x * 3.5);
		alpha = (0.133 + 0.44 * rim + 0.45 * pulse + 0.273 * antenna + 0.18 * guide) * weight;
		if (geometry == 3) {
			alpha *= (1.0 - tracked) * 0.53;
		}
	} else if (geometry == 1) {
		float spoke = line(fract(UV.x * 8.0 + 0.5) - 0.5, 0.006, px.x * 6.0);
		float gate = line(fract(UV.y * 4.0 + 0.51) - 0.5, 0.004, px.y * 3.0);
		float marks = line(fract(UV.x * 36.0 + 0.5) - 0.5, 0.022, px.x * 20.0) * step(0.958, UV.y);
		float edge = line(UV.y - 0.994, 0.003, px.y * 1.5);
		alpha = (0.036 + 0.24 * spoke + 0.32 * gate + 0.57 * marks + 0.25 * edge)
				* smoothstep(0.083, 0.475, UV.y);
	} else {
		vec2 p = abs(UV - vec2(0.5));
		float short_side = min(p.x, p.y);
		float long_side = max(p.x, p.y);
		float width = mix(0.4, 0.284, locked);
		float corners = line(long_side - width, 0.018, max(px.x, px.y))
				* smoothstep(width * 0.46, width * 0.68, short_side);
		float marker = line(length(p) - 0.104, 0.013, max(px.x, px.y)) * locked;
		float tick = line(short_side, 0.013, max(px.x, px.y)) * step(width * 0.68, long_side)
				* step(long_side, width * 1.13);
		alpha = (corners + tick + marker + line(length(p), 0.02, px.x)) * tracked;
	}
	ALBEDO = geometry == 2 ? mix(vec3(1.36, 0.72, 0.26), vec3(0.67, 1.6, 1.14), locked)
			: mix(tint, vec3(0.32, 0.81, 0.88), locked * 0.36) * 1.8;
	ALPHA = clamp(alpha * signal_power, 0.0, 1.0);
}
