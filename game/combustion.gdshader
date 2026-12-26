shader_type spatial;
render_mode unshaded,shadows_disabled;
uniform float stamp;
uniform float throttle;
uniform float seed;
varying vec3 loc;
void vertex(){loc=VERTEX;}
void fragment(){
	float r=length(loc.xy)*2.;
	float a=atan(loc.y,loc.x+.00001);
	float burn=smoothstep(.12,.85,throttle);
	float fluct=.88+.071*sin(34.*stamp+18.*r+4.*a+seed)+.055*sin(41.*stamp-9.*a+seed);
	float rack=abs(sin(9.*a));
	float break_up=.78+.22*smoothstep(.02,.43,rack);
	float edge=1.-smoothstep(.56,.93,r);
	float hub=smoothstep(.11,.39,r);
	float rings=.54+.137*sin(38.*r+.24*sin(13.*a))+.12*sin(69.*r);
	float slots=smoothstep(.54,.60,r)*smoothstep(.22,.85,abs(sin(a*27.)));
	float face=hub*edge*(rings*.65+.29*slots)*break_up;
	float core=exp(-r*r*3.1);
	vec3 base=vec3(.012,.012,.014)+vec3(.55,.151,.036)*face*throttle;
	vec3 hot=vec3(1.,.278,.05)*face*1.52+vec3(1.,.38,.132)*(.375+.14*rings)*core;
	ALBEDO=base+hot*burn*fluct;
}