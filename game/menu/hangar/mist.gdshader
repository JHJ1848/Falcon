shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
varying vec4 hue;
void vertex(){
	hue=COLOR;
	vec3 center=(MODELVIEW_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	VERTEX.xy*=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),vec4(center,1.));
}
void fragment(){
	vec2 p=UV*2.-1.;
	float edge=max(0.,1.-dot(p,p));
	float vein=.82+.18*cos(11.*p.x+3.*cos(9.*p.y+TIME));
	ALBEDO=hue.rgb;
	ALPHA=edge*edge*vein*hue.a;
}
