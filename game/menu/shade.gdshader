shader_type canvas_item;
render_mode unshaded;
uniform float strength = 1.;
uniform bool home = false;
uniform bool free_flight = false;
uniform bool missions = false;
uniform vec2 frame_scale = vec2(1.);
void fragment(){
	float lower = smoothstep(.59,1.09,UV.y)*.63;
	float top = .61*(1.-smoothstep(-.07,.27,UV.y));
	float v = .14*pow(length((UV-.5)*1.38),2.);
	float left = (1.-smoothstep(-.10,.72,UV.x))*smoothstep(.50,.82,UV.y)*.31;
	float density = (top+lower+v+left)*strength+.044;
	// Anchor contrast to the safe frame, including on ultrawide screens.
	vec2 p=(UV-.5)*frame_scale+.5;
	if(free_flight || missions) {
		float header=.74*(1.-smoothstep(.05,.25,p.y));
		float bottom=.86*smoothstep(missions ? .35 : .40,missions ? .68 : .74,p.y);
		float rail=missions ? .8*(1.-smoothstep(.12,.35,p.x)) : 0.;
		density=1.-(1.-header)*(1.-bottom)*(1.-rail);
	} else if(home) {
		// Keep the water, sky and aircraft clear between the two rails.
		float side = smoothstep(.04,.43,abs(p.x-.5));
		float header = (1.-smoothstep(.03,.24,p.y))*(.14+.54*side);
		float foot = smoothstep(.53,1.02,p.y)*(1.-smoothstep(.4,.9,p.x));
		density = header+foot*.88+v*.63;
	}
	COLOR=vec4(.015,.041,.072,clamp(density,0.,.93));
}
