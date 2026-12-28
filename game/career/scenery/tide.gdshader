shader_type spatial;
#include "res://career/scenery/daylight.gdshaderinc"
// Opaque sea, no grab pass. UV.x is the height of the coincident seabed mesh.
uniform sampler2D waves : repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool economy;
varying vec3 sea;
void vertex(){
	sea=vec3(VERTEX.x,0.,VERTEX.z);
	VERTEX=sea;
}
void fragment(){
	vec2 p=sea.xz;
	float t=TIME;
	float range=length(VERTEX);
	vec4 swell=texture(waves,p*.0081+vec2(-.014,.012)*t);
	vec4 chop=texture(waves,p.yx*vec2(.027,-.024)+vec2(.015,.026)*t);
	vec4 ripples=economy?vec4(.5):texture(waves,p*.127-vec2(-.018,.048)*t+swell.rg*.03);
	vec2 gradient=(swell.xy-.5)*.48+(chop.yx-.5)*vec2(.32,-.32)+(ripples.rg-.5)*.26;
	vec3 n=normalize(vec3(gradient.x,1.,gradient.y));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	float breaker=1.4*sin(UV.x*1.39-t*1.57+chop.g*3.4+swell.r*3.2);
	float foam_line=UV.x+4.6*(swell.a-.42)+2.42*(chop.b-.42)+breaker;
	float froth=smoothstep(.27,.76,ripples.b*.59+chop.g*.41);
	float shore=smoothstep(-3.5,1.15,foam_line+ripples.r*1.71)*(.25+.75*froth);
	float spume=smoothstep(.805,.979,.47*chop.b+.53*swell.b+.23*(ripples.b-.5));
	float wash=max(shore,spume*.84)*(1.-smoothstep(340.,1750.,range));
	float shallow=smoothstep(-19.,-.4,UV.x+swell.a*4.);
	vec3 water=mix(vec3(.004,.052,.108),vec3(.013,.284,.277),shallow*shallow);
	ALBEDO=terrain_albedo(mix(water*(.76+.48*swell.a),vec3(.60,.81,.8),wash));
	ROUGHNESS=mix(.157+.064*swell.r,.64,wash);
	SPECULAR=.285;
}
