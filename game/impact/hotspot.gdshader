shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled;
uniform vec3 point;
uniform float gain;
uniform float clock;
varying vec3 wp;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float r=length(wp-point);
	float front=1.-abs(dot(NORMAL,VIEW));
	float band=pow(.5+.5*cos(9.*r-7.*clock),8.);
	float glow=exp(-.62*r*r);
	ALBEDO=vec3(1.7,.228,.017)*(.38+.56*band+1.7*front)+vec3(3.12,1.13,.246)*glow;
	ALPHA=gain*(.44+.56*exp(-r*.35));
}
