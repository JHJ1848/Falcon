shader_type spatial;
render_mode shadow_to_opacity,depth_draw_never,cull_back,specular_disabled;
uniform float entry=1.08;
uniform float floor_mix=1.0;
void fragment(){
	ALBEDO=vec3(.008,.013,.021);
	ROUGHNESS=1.;
	ALPHA=.49*floor_mix*max(smoothstep(.485,.65,SCREEN_UV.y),smoothstep(entry,entry+.52,SCREEN_UV.y));
}
