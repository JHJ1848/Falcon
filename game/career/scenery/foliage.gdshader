shader_type spatial;
render_mode cull_disabled;
uniform sampler2D spray : filter_linear_mipmap, repeat_disable;
uniform float hoarfrost;
varying float individual;
varying float light_side;
void vertex(){
	vec2 root=MODEL_MATRIX[3].xz;
	individual=fract(sin(dot(root,vec2(.3219,1.1437)))*571.91);
	light_side=clamp((MODEL_NORMAL_MATRIX*NORMAL).y,0.,1.);
}
void fragment(){
	vec2 needle=texture(spray,UV).rg;
	float alpha=UV.x<0.?1.:needle.r;
	ALPHA=alpha;
	ALPHA_SCISSOR_THRESHOLD=mix(.49,.343,smoothstep(80.,590.,length(VERTEX)));
	float tip=needle.g/max(.24,alpha);
	float rim=smoothstep(.40,.91,tip);
	vec3 foliage=COLOR.rgb*(.52+.59*rim)*mix(.7,1.21,individual);
	foliage*=mix(vec3(1.02,.85,.76),vec3(.87,1.08,1.14),individual);
	float exposure=hoarfrost*COLOR.a*light_side*mix(.26,1.03,individual);
	foliage=mix(foliage,vec3(.44,.526,.61),min(.84,exposure*(.57+rim*.61)));
	ALBEDO=foliage;
	if(!FRONT_FACING)NORMAL=-NORMAL;
	BACKLIGHT=foliage*.21;
	ROUGHNESS=.89;
	SPECULAR=.125;
}
