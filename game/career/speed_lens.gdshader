shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 eye_speed;
uniform float amount;

// Perspective displacement from translation over a 1/72 s exposure.
// The near reject protects the canopy, hands and chase aircraft.
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - 0.5;
	float periphery = smoothstep(0.28, 0.49, max(abs(centered.x), abs(centered.y)));
	if (periphery < 0.001) discard;
	float z = textureLod(scene_depth, uv, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		z = z * 2.0 - 1.0;
	#endif
	vec4 point = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0,z,1.0);
	float depth = -point.z / max(abs(point.w),0.000001);
	if (depth < 43.0 || depth > 2200.0) discard;
	vec2 travel = vec2(PROJECTION_MATRIX[0][0],-PROJECTION_MATRIX[1][1]) * 0.5 * eye_speed.xy;
	vec2 smear = (travel + centered * eye_speed.z) / (72.0 * depth);
	float px = length(smear * VIEWPORT_SIZE);
	smear *= min(1.0, 7.5 / max(px, 0.001));
	vec3 blur = vec3(0.0);
	for (int i=0; i<4; i++) {
		blur += textureLod(scene_color, uv + smear * ((float(i)-1.5)*0.32),0.0).rgb;
	}
	ALBEDO = blur * 0.25;
	ALPHA = amount * periphery * smoothstep(43.0,68.0,depth) * smoothstep(0.25,2.5,px);
}
