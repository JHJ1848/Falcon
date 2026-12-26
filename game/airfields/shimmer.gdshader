shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D gust : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float throttle;
void fragment(){
	vec2 q = UV*2.0-1.0;
	float run = clock*(.52+throttle*.44);
	vec2 u = UV*vec2(.24, .41)+vec2(0.,run);
	float a=texture(gust,u).r-.5;
	float b=texture(gust,u*1.37-vec2(run*.12,0.)).r-.5;
	vec2 k=vec2(a,b)*vec2(.006,.009)*throttle;
	ALBEDO=textureLod(scene,SCREEN_UV+k,0.).rgb;
	ALPHA=(1.-smoothstep(.13,1.,dot(q,q)))*.58;
}
