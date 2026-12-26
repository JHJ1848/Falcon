shader_type canvas_item;
render_mode unshaded;
uniform float strength = 1.;
void fragment(){
	float lower = smoothstep(.59,1.09,UV.y)*.63;
	float top = .61*(1.-smoothstep(-.07,.27,UV.y));
	float v = .14*pow(length((UV-.5)*1.38),2.);
	float left = (1.-smoothstep(-.10,.72,UV.x))*smoothstep(.50,.82,UV.y)*.31;
	COLOR=vec4(.015,.041,.072,clamp((top+lower+v+left)*strength+.044,0.,.93));
}
