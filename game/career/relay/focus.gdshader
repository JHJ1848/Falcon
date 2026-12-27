shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float softness = 2.45;
uniform float amount = 1.;
void fragment() {
	vec2 p = SCREEN_UV - .5;
	float distance_to_edge = smoothstep(.10,.68,length(p * vec2(1.,1.08)));
	vec3 air = textureLod(scene, SCREEN_UV, softness * amount).rgb;
	float lum = dot(air,vec3(.21,.68,.11));
	vec3 steel = mix(air,vec3(lum * .61,lum*.93,lum*1.11),.6);
	vec3 film = steel * (.45 - .29 * distance_to_edge) + vec3(.009,.031,.053);
	COLOR = vec4(film, amount);
}
