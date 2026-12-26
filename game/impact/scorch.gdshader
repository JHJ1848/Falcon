shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,blend_mix;
uniform sampler2D field : repeat_enable,filter_linear_mipmap;
uniform float temperature = 1.;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 uv=vec2(local.x*.38+local.z*.16,local.y*.31+local.z*.13);
	float coarse=texture(field,uv*.61).r;
	float crack=texture(field,uv*1.28+coarse*.12).r;
	float stain=texture(field,uv*4.+crack*.16).r;
	float edge=(1.-smoothstep(.0,.018,abs(crack-.43)))*smoothstep(.49,.73,coarse);
	float heat=edge*(.38+stain)*temperature;
	ALBEDO=vec3(.017,.014,.011)+vec3(2.9,.47,.033)*heat;
	ALPHA=clamp(.08+smoothstep(.28,.73,coarse*.78+stain*.22)*.64+edge*.42,.035,.94);
}
