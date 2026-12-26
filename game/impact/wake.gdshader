shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix, fog_disabled;
#include "res://impact/fuel.gdshaderinc"

uniform float phase;
uniform float oxygen;
uniform float strength;

// Swept coordinates prevent foreshortening from stretching world-space noise
// into transverse streaks. Each parcel keeps its arc length as the camera moves.
void fragment() {
	float elapsed = UV.y;
	float dist = length(VERTEX);
	float fade = smoothstep(1.8, 6.3, dist) * (1.0 - smoothstep(1.16, 1.86, elapsed));
	if (fade < 0.001) { discard; }
	float width = UV2.x;
	float reach = scene_distance(SCREEN_UV, INV_PROJECTION_MATRIX) - dist;
	if (reach < -0.82 * width) { discard; }
	float young = exp(-elapsed * 5.5);
	float soot = smoothstep(0.024, 0.28, elapsed);
	float across = UV.x / width;
	float outer = abs(across);
	float glow = oxygen * (0.13 + 0.87 * young);
	vec3 p = vec3(UV.x, UV2.y * 0.43, life * 0.64 + elapsed * 1.21) * 0.051 + phase;
	float curl = eddy(p);
	float fold = eddy(p.zxy * 2.17 + vec3(curl * 0.23, -curl * 0.29, life * 0.043));
	float warp = curl * 1.11 + fold * 0.63;
	float x = across + 0.37 * warp;
	float up = COLOR.r * 2.0 - 1.0;
	float filaments = eddy(p * 19.7 + vec3(fold * 0.29, curl * 0.38, life * 0.15));
	vec3 radiance = vec3(0.0);
	float transmission = 1.0;
	for (int j = 0; j < 4; ++j) {
		float z = float(j) * 0.4 - 0.60;
		float clearance = smoothstep(-0.11, 0.19, reach - z * width);
		vec3 q = p + vec3(0.0, 0.0, z * width * 0.051);
		float rolls = eddy(q.yzx * 3.3 + vec3(0.13 * fold, curl * 0.28, -0.13 * life));
		float detail = eddy(q * 7.9 + vec3(rolls * 0.17, fold * 0.11, phase));
		float edge = 0.618 - length(vec2(x, z)) + warp * 0.67 + rolls * 0.38 + detail * 0.29 + filaments * 0.15;
		float density = smoothstep(-0.18, 0.23, edge) * (1.0 - smoothstep(0.72, 1.0, outer));
		float alpha = (0.61 + 0.145 * soot) * clearance * density;
		float burn = oxygen * (0.68 * young + 0.115) - 0.46 * outer - 0.25 * soot;
		burn += (curl * 0.64 - fold * 1.29 + rolls * 1.39 + detail * 1.01 + filaments * 0.68) * (1.0 - 0.58 * soot);
		float rim = clamp(0.49 + 0.67 * up - 1.39 * edge + rolls * 0.86 - fold * 1.57, 0.0, 1.0);
		radiance += transmission * alpha * combust(burn, rim * rim, glow * (1.0 - soot));
		transmission *= 1.0 - alpha;
	}
	ALBEDO = radiance / max(1.0 - transmission, 0.0001);
	ALPHA = (1.0 - transmission) * fade * strength * smoothstep(0.0, 0.012, elapsed);
}
