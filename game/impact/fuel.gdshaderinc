// Both volumes use the same seamless 3D turbulence and linear HDR colour response.
uniform sampler3D flow : repeat_enable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float life = 0.0;

float scene_distance(vec2 uv, mat4 inv_proj) {
	float z = textureLod(scene_depth, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0; // OpenGL clip space
#endif
	vec4 p = inv_proj * vec4(uv * 2.0 - 1.0, z, 1.0);
	return length(p.xyz) / max(p.w, 0.00001);
}

float eddy(vec3 p) {
	return textureLod(flow, p, 0.0).r - 0.5;
}

vec3 combust(float fuel, float light, float glow) {
	vec3 ash = vec3(0.004, 0.0043, 0.0052) + vec3(0.078, 0.073, 0.067) * light;
	ash += vec3(0.109, 0.026, 0.004) * glow;
	vec3 flame = mix(vec3(0.32, 0.028, 0.003), vec3(2.95, 0.395, 0.015), smoothstep(0.1, 0.47, fuel));
	flame = mix(flame, vec3(5.1, 1.45, 0.14), smoothstep(0.5, 0.91, fuel));
	flame = mix(flame, vec3(8.3, 5.2, 1.84), smoothstep(0.91, 1.27, fuel));
	return mix(ash, flame, smoothstep(0.03, 0.24, fuel));
}
