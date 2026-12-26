shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
#include "res://impact/fuel.gdshaderinc"

uniform float ignition = 0.0;
uniform float opacity = 1.0;
uniform int samples = 10;
varying vec3 eye;
varying vec3 exit_point;

void vertex() {
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	exit_point = VERTEX;
}

// Rasterize only the far faces of the bounding box. Integrate the ellipsoid up to
// the first opaque surface, including when the eye is inside the bounding box.
void fragment() {
	vec3 dir = normalize(exit_point - eye);
	float mid = -dot(eye, dir);
	vec3 closest = eye + dir * mid;
	float chord2 = 1.0 - dot(closest, closest);
	if (chord2 <= 0.0) { discard; }
	float chord = sqrt(chord2);
	float scale_m = length((MODEL_MATRIX * vec4(dir, 0.0)).xyz);
	float start = max(mid - chord, 1.1 / scale_m);
	float stop = min(mid + chord, scene_distance(SCREEN_UV, INV_PROJECTION_MATRIX) / scale_m);
	if (stop <= start) { discard; }
	// Keep the integration lattice independent of scene depth. Clipping the last
	// interval avoids reprojecting the texture onto gate walls and debris.
	float dt = (mid + chord - start) / float(samples);
	float t = start + dt * 0.5;
	float warmth = 0.63 * exp(-life * 2.66) + 0.14 * ignition;
	float cooling = smoothstep(0.32, 1.3, life);
	vec3 drift = vec3(0.026, -0.24, 0.14) * life;
	vec3 radiance = vec3(0.0);
	float transmission = 1.0;
	for (int i = 0; i < samples; ++i) {
		vec3 p = eye + dir * t;
		vec3 q = p * 0.34 + drift;
		float body = eddy(q + vec3(0.72, 0.23, 0.43));
		float roll = eddy(q.yzx * 2.19 + vec3(body * 0.31, -body * 0.37, life * 0.23));
		float grit = eddy(q.zxy * 6.85 - drift + vec3(roll * 0.25, body * 0.28, 0.0));
		float r = length(p);
		float edge = 0.687 - r + 0.87 * body + 0.51 * roll + 0.26 * grit;
		float density = smoothstep(-0.12, 0.22, edge) * (1.0 - smoothstep(0.82, 1.0, r));
		float span = min(dt, stop - t + 0.5 * dt);
		float alpha = 1.0 - exp(-span * 5.85 * density * smoothstep(1.1, 4.1, t * scale_m));
		float shroud = smoothstep(0.015, 0.25, life) * smoothstep(-0.14, 0.17, body + p.y * 0.18);
		float burn = warmth - 0.52 * r - 0.21 * p.y + body * 1.09 - roll * 1.73 + grit * 0.84;
		burn -= 0.26 * shroud + 0.16 * cooling;
		float rim = clamp(0.43 + p.y * 0.59 - edge * 1.8 + roll * 1.3, 0.0, 1.0);
		vec3 rgb = combust(mix(burn, -0.2, cooling), rim * rim, warmth * (1.0 - rim));
		radiance += transmission * alpha * rgb;
		transmission *= 1.0 - alpha;
		if (transmission < 0.025 || t + dt * 0.5 >= stop) { break; }
		t += dt;
	}
	ALBEDO = radiance / max(1.0 - transmission, 0.0001);
	ALPHA = (1.0 - transmission) * opacity;
}
