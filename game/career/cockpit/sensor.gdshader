shader_type canvas_item;
render_mode unshaded, blend_mix;
uniform sampler2D outside : filter_linear, repeat_disable;
uniform sampler2D view : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 pixel_step;
uniform bool distributed;
uniform bool economy;
uniform float night_gain=0.;

float luminance(vec3 c){
	return dot(c,vec3(.2126,.7152,.0722));
}
float val(vec2 q){
	if(distributed) return luminance(textureLod(outside,q,0.).rgb);
	return luminance(textureLod(view,q,0.).rgb);
}
float grain(vec2 q) {
	vec3 p=fract(vec3(q.xyx)*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z)-.5;
}
void fragment(){
	vec2 p=abs(UV*2.-1.);
	float r=pow(dot(pow(p,vec2(3.6)),vec2(1.)),1./3.6);
	float feather=1.-smoothstep(.89,1.,r);
	vec2 q=distributed?UV:SCREEN_UV;
	vec3 src=distributed?textureLod(outside,q,0.).rgb:textureLod(view,q,0.).rgb;
	float y=luminance(src);
	float average=y;
	if(!economy){
		vec2 x=vec2(pixel_step.x*1.68,0.);
		vec2 z=vec2(0.,pixel_step.y*1.68);
		average=(val(q-x)+val(q+x)+val(q-z)+val(q+z))*.25;
	}
	// Local contrast and gentle roll-off. Do not synthesize targets.
	float detail=clamp((y-average)*.54,-.12,.12);
	float noise=grain(floor(FRAGCOORD.xy)+mod(floor(TIME*24.),137.));
	vec3 result;
	if(distributed){
		// Visible-light, white-hot style approximation. Make sky and water
		// cooler than rough terrain without claiming measured temperatures.
		float cool=clamp((src.b-src.r)*1.9,0.,.42);
		float level=clamp(.79-y*.65+detail*1.4-cool*.58+noise*.017,.052,.84);
		result=vec3(.925,.977,1.)*level;
	}else{
		// Automatic gain rolls off in daylight and recovers deep shadow at night.
		float ampl=mix(1.5,12.,night_gain);
		float gain=log(1.+ampl*y)/log(1.+ampl);
		float bloom=max(average-.74,0.)*.22;
		float level=clamp(.008+gain*mix(.61,.87,night_gain)+detail+bloom+noise*(.011+.04*(1.-gain)),0.,1.);
		result=vec3(.77,.96,.88)*level;
	}
	COLOR=vec4(result*(1.-smoothstep(.56,1.,r)*.19),feather);
}
