shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color = vec4(.42,.81,1.,1.);
uniform vec4 state = vec4(1.,0.,0.,0.); // fraction, active, cooling, unavailable
uniform vec4 effects = vec4(0.,0.,0.,0.); // hover, swipe, ignition, ready
uniform float level = 0.;
uniform float motion = 1.;
varying vec4 inherited;

float rim(float d,float width,float aa) {
	return 1.-smoothstep(width-aa,width+aa,abs(d));
}

void vertex() {
	inherited = COLOR;
}

void fragment() {
	vec2 p = UV-.5;
	float aa=max(.001,fwidth(UV.x)*.62);
	vec2 edge=abs(p)-vec2(.328);
	float sd=length(max(edge,vec2(0.)))+min(max(edge.x,edge.y),0.)-.122;
	float mask=1.-smoothstep(-aa,aa,sd);
	float angle=fract(atan(p.x+.000001,-p.y)/TAU+1.);
	float t=TIME*motion;
	float breath=.5+.5*sin(t*2.56);
	float gleam=pow(max(0.,cos(TAU*angle-t*2.58)),9.);
	float fraction=clamp(state.x,0.,1.);
	float lit=step(angle,fraction);
	float shadow=state.z*(1.-lit);
	float pulse=effects.z;
	vec2 coord=p*(1.106-.065*effects.x)+.5;
	vec3 image=texture(TEXTURE,coord).rgb;
	float mono=dot(image,vec3(.2126,.7152,.0722));
	image=mix(image,vec3(mono)*vec3(.61,.72,.82),max(shadow*.96,state.w*.86));
	image*=1.-.58*shadow-.32*state.w;
	float scan=1.-smoothstep(.0,.145,abs(p.x+p.y*.39+(.81-effects.y*1.62)));
	image+=scan*effects.x*(vec3(.105)+accent.rgb*.19);
	image+=accent.rgb*(.048*breath+.046*gleam)*(1.-state.z)*(1.-state.w)*smoothstep(-.23,0.,sd);
	image+=pulse*(.34+accent.rgb*.45)*(1.-smoothstep(.02,.55,length(p)));
	// Dual conductive bezel: a continuous dark gasket plus two traces.
	float keyline=rim(sd+.017,.016,aa);
	float wire=rim(sd+.009,.009,aa);
	vec3 energy=mix(accent.rgb,vec3(1.),.17*gleam);
	float intensity=(.44+.18*breath+.46*gleam)*(1.-state.w*.63);
	image=mix(image,vec3(.014,.057,.096),keyline*.94);
	image+=energy*wire*(intensity+state.y*.5+pulse)*(1.-shadow*.77);
	if (level>.5) {
		float arc=step(.56,abs(sin(TAU*angle*2.)));
		image+=mix(energy,vec3(.99,.81,.47),.46)*rim(sd+.05,.006,aa)*arc*(.6+.39*gleam);
	}
	float r=length(p);
	float track=rim(r-.368,.022,aa);
	image=mix(image,vec3(.015,.039,.077),track*state.y*.86);
	image+=energy*track*lit*state.y*(.9+.18*breath);
	float mark=rim(r-.384,.012,aa)*(1.-smoothstep(.0,.015,abs(fraction-angle)));
	image+=mark*(state.z+.6*state.y)*accent.rgb;
	float halo=(1.-smoothstep(.0,.049,max(sd,0.)))*(.17+.13*state.y+.32*pulse);
	float echo=rim(r-(.19+.296*(1.-effects.w)),.015,aa)*effects.w;
	image+=echo*vec3(.92);
	COLOR=vec4(mix(energy,image,mask)*inherited.rgb,max(mask,max(halo,echo))*inherited.a);
}
