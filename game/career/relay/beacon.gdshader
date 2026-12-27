shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 hue : source_color;
uniform float stamp;
varying float angle;

void vertex(){
	angle = atan(VERTEX.z, VERTEX.x);
}

void fragment(){
	float wheel = angle / 6.2831853;
	float face = max(0.,dot(NORMAL,VIEW));
	float arc = smoothstep(.07,.118,abs(fract((wheel-.014*stamp)*4.)-.5));
	float lit = smoothstep(.64,.88,cos((wheel*6.2831853+stamp*.59)*3.));
	float scale = step(.62,fract(wheel*60.));
	float core = smoothstep(.81,.985,face);
	vec3 beam = hue.rgb * (1.15 + lit*.86 + scale*.17);
	ALBEDO = beam+mix(hue.rgb,vec3(1.),.7)*core;
	ALPHA = (.35+.54*face)*max(.15,arc);
}
