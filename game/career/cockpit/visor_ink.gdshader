shader_type canvas_item;

uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int sensor_mode = 0;

void fragment() {
	vec3 scene=textureLod(scene_texture,SCREEN_UV,0.0).rgb;
	float background_luma=dot(scene,vec3(0.2126,0.7152,0.0722));
	float bright_scene=smoothstep(0.18,0.82,background_luma);
	float ink_luma=max(dot(COLOR.rgb,vec3(0.2126,0.7152,0.0722)),0.04);
	vec3 chroma=COLOR.rgb/ink_luma;
	if (ink_luma<.1) {
		COLOR.a*=mix(.43,1.,bright_scene);
	} else {
		float target_luma;
		float mode_alpha;
		if (sensor_mode==1) {
			target_luma=mix(.83,.80,bright_scene);
			mode_alpha=mix(.88,1.,bright_scene);
		} else if (sensor_mode==2) {
			target_luma=mix(.90,.83,bright_scene);
			mode_alpha=mix(.9,1.,bright_scene);
		} else {
			target_luma=mix(1.02,.88,bright_scene);
			mode_alpha=mix(.95,1.,bright_scene);
		}
		COLOR.rgb=chroma*target_luma;
		COLOR.a*=mode_alpha;
	}
}
