shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;
uniform sampler2D reflected : source_color, repeat_disable, filter_linear;
uniform sampler2D scuff : repeat_enable, filter_linear_mipmap;
uniform float polish=0.;
uniform float wake=0.0;
uniform float entry=1.08;
uniform float floor_mix=1.0;
uniform float span=7.9;
uniform vec3 bogie;
uniform vec2 nose_leg;
uniform bool twin;
uniform vec3 service_jack=vec3(0.);
varying vec2 deck;
void vertex(){
	deck=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float pool(vec2 q,vec2 size){
	q/=size;
	return exp(-dot(q,q));
}
void fragment(){
	vec2 d=vec2(abs(deck.x),deck.y);
	vec2 wheels=d-bogie.xz;
	vec2 nose=d-vec2(0.,nose_leg.y);
	float outer=twin?.49:.366;
	float weight=pool(wheels,vec2(outer,.51))+pool(nose,vec2(.31,.44));
	float contact=pool(wheels,vec2(outer*.54,.21))+pool(nose,vec2(.171,.16));
	float approach=pool(wheels,vec2(.69,.83))+pool(nose,vec2(.58,.63));
	float footprint=.76*pool(d-vec2(0.,.5),vec2(2.64,5.87))
		+.36*pool(d-vec2(.39*span,.65+.52*d.x),vec2(.48*span,2.02))
		+.25*pool(nose,vec2(.98,2.39));
	float burn=pool(d-vec2(1.45,7.6),vec2(1.25,2.95))*wake;
	float scatter=pool(d-vec2(1.5,7.25),vec2(2.86,3.75))*wake;
	float extension=smoothstep(entry,entry+.52,SCREEN_UV.y);
	float feet=clamp(contact+weight+.63*approach,0.,1.);
	float fade=floor_mix*max(max(extension,.82*feet),smoothstep(.408,.634,SCREEN_UV.y));
	ALBEDO=mix(vec3(.001,.002,.004),vec3(.3,.47,.82),scatter*.65);
	EMISSION=vec3(.8,.46,.24)*burn;
	float shade=clamp(fade*clamp(.79*footprint+.50*scatter+.39*burn,0.,.77)
		+floor_mix*(.175*approach+.57*weight+.63*contact),0.,.985);
	if (service_jack.z>.0) {
		vec2 q=d-service_jack.xy;
		float pad=.79*pool(q,vec2(.285,.235))+.37*pool(q,vec2(.51,.43));
		shade=1.-(1.-shade)*(1.-min(.985,pad)*service_jack.z);
	}
	if (polish>.0 && fade>.0) {
		// Reflection gets softer with distance from a contact patch. Tiny
		// world-space variations break the reflected light into fine streaks.
		vec2 axis=vec2(SCREEN_UV.x,1.-SCREEN_UV.y);
		float haze=1.-clamp(approach+contact,0.,1.);
		float scratch=texture(scuff,deck*vec2(.11,1.9)).r-.5;
		axis.y+=scratch*(.017+.028*haze);
		vec2 blur=vec2(.003,.012)*(.32+haze);
		vec4 gloss=texture(reflected,axis)*.24;
		for(int i=1;i<=3;i++){
			float w=float(i);
			vec2 offset=blur*vec2(sin(w*4.),w);
			gloss+=(texture(reflected,axis-offset)+texture(reflected,axis+offset))*(.194-.0336*w);
		}
		float sheen=clamp(gloss.a*polish*max(max(.51*extension,feet),smoothstep(.437,.682,SCREEN_UV.y))*(.207+.14*scratch),0.,.257);
		float mixed=shade+sheen*(1.-shade);
		ALBEDO=(ALBEDO*shade*(1.-sheen)+gloss.rgb*sheen*vec3(1.07,1.19,1.32))/max(.0001,mixed);
		shade=mixed;
	}
	ALPHA=shade;
}
