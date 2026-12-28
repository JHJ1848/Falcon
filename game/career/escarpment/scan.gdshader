shader_type spatial;
render_mode cull_back, diffuse_burley;

// The scan atlas has a single set of original, non-tiled UVs. A second,
// continuous world-space layer breaks up repeated outcrops along a ravine.

#include "res://career/scenery/daylight.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stone_data : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D strata : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cover : source_color, filter_linear_mipmap, repeat_enable;
uniform float inverse_mean;
uniform int region;
uniform bool economy;
varying vec3 point;
varying vec3 slope;
varying float exposure;
varying float local_height;

void vertex() {
	// Subtle variation of the crown, locked to the resting rock in all LODs.
	float t = VERTEX.y;
	VERTEX.y += t * (0.19 * VERTEX.x * INSTANCE_CUSTOM.r +
		0.056 * sin(7.2 * VERTEX.x + INSTANCE_CUSTOM.g) * t);
	if (INSTANCE_CUSTOM.a > 0.5) {
		// Vary the rake and taper of the alpine outcrops. They keep the
		// original footprint and identical silhouette at each LOD boundary.
		float crown = smoothstep(0.23, 1.0, t);
		float rake = sin(INSTANCE_CUSTOM.g * 1.71);
		float taper = crown * (0.37 + 0.24 * INSTANCE_CUSTOM.r);
		VERTEX.x = mix(VERTEX.x, rake * 0.36, taper);
		VERTEX.y += crown * (0.3 * rake * VERTEX.x - 0.13 * abs(2.0 * VERTEX.x));
	}
	local_height = VERTEX.y;
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat3 axes = mat3(MODEL_MATRIX);
	// These are deliberately non-uniform instances (steep faces and reefs).
	slope = normalize(axes * (NORMAL / vec3(dot(axes[0], axes[0]),
		dot(axes[1], axes[1]), dot(axes[2], axes[2]))));
	exposure = INSTANCE_CUSTOM.b;
}

void fragment() {
	vec3 n = normalize(slope);
	vec3 base = terrain_scan(texture(atlas, UV).rgb);
	vec4 maps = texture(stone_data, UV);
	float cavity = maps.b;
	float signal = dot(base, vec3(0.32, 0.51, 0.17)) * inverse_mean;
	float detail = mix(0.74, 1.12, cavity) * clamp(signal, 0.19, 2.65);
	vec2 face = vec2(point.z + point.x * 0.41, -point.y + 0.14 * point.x);
	vec3 joint = terrain_scan(texture(strata, face * (region == 1 ? 0.038 : 0.026)).rgb);
	float grain = clamp((joint.r - 0.148) * 1.1, -0.18, 0.27);
	float deposits = n.y + 0.16 * (signal - 1.0) + 0.16 * (cavity - 0.53);
	float rough = clamp(maps.r, 0.62, 0.98);
	float gloss = 0.22;
	vec3 rock;
	if (region == 0) {
		float wet = 1.0 - smoothstep(0.25, 4.4, point.y + 0.8 * (signal - 1.0));
		float moss = smoothstep(0.56, 0.91, deposits) * smoothstep(4.0, 17.0, point.y);
		vec3 basalt = vec3(0.111, 0.114, 0.112) * detail * (1.0 + grain);
		vec3 grass = terrain_scan(texture(cover, point.xz * 0.056).rgb) * vec3(0.39, 0.77, 1.68);
		rock = mix(basalt, grass * (detail * 0.4 + 0.6), moss * 0.91) * (1.0 - 0.57 * wet);
		rough = mix(rough, 0.37, wet);
		gloss += 0.15 * wet;
	} else if (region == 1) {
		float bed = point.y + 0.021 * point.z + 2.61 * sin(0.028 * point.x + 0.016 * point.z) + 2.1 * grain;
		float band = 0.45 * sin(0.16 * bed) + 0.27 * sin(0.42 * bed) + 0.16 * sin(0.85 * bed);
		vec3 ochre = mix(vec3(0.208, 0.063, 0.029), vec3(0.355, 0.157, 0.072), smoothstep(-0.6, 0.83, band));
		rock = mix(ochre, joint * vec3(1.32,1.07,1.16), 0.21) * detail;
		// Continue the valley's two sand scales through the talus, with
		// irregular windblown dust extending up the sheltered toe.
		vec2 uv = point.xz * 0.093;
		vec2 uv2 = mat2(vec2(0.7071,0.7071),vec2(-0.7071,0.7071)) * uv * 0.338 + vec2(0.368,0.793);
		vec3 silt = mix(terrain_scan(texture(cover,uv).rgb), terrain_scan(texture(cover,uv2).rgb), 0.44) * vec3(1.21,0.95,0.74);
		float toe = 1.0 - smoothstep(0.28,0.63,local_height + 0.083 * (detail - 1.0) + 0.31 * grain);
		float dust = max(0.72 * toe, 0.74 * smoothstep(0.66,0.96,deposits));
		rock = mix(rock, silt * mix(1.0,detail,0.39), dust);
		rough = mix(rough, 0.88, dust);
	} else {
		float snow = smoothstep(0.39, 0.64, deposits + clamp((point.y - 100.0) * 0.00052,-0.06,0.24));
		float frost = clamp((terrain_scan(texture(cover, point.xz * 0.0125).rgb).r - 0.25) * 1.52, -0.32, 0.34);
		vec3 ice = vec3(0.673, 0.745, 0.82) + frost * vec3(0.91, 0.83, 0.72);
		vec3 slate = vec3(0.092, 0.112, 0.145) * detail * clamp(0.79 + 1.53 * sqrt(joint.r), 0.78, 1.27);
		rock = mix(slate, ice * (0.78 + 0.27 * cavity), snow);
		rough = mix(rough, 0.61, snow);
		gloss = mix(0.27, 0.36, snow);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = terrain_albedo(rock * exposure);
	ROUGHNESS = rough;
	SPECULAR = gloss;
	AO = 0.39 + 0.61 * cavity;
	AO_LIGHT_AFFECT = 0.29;
	if (!economy) {
		vec2 xy = maps.ag * 2.0 - 1.0;
		NORMAL_MAP = vec3(maps.ag, 0.5 + 0.5 * sqrt(max(0.0,1.0 - dot(xy,xy))));
		NORMAL_MAP_DEPTH = 0.78 * (1.0 - smoothstep(270.0,790.0,length(VERTEX)));
	}
}
