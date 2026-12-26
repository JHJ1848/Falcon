shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled, unshaded, fog_disabled;
// The original hangar plate ends at the camera's lower limit. Continue its
// concrete apron in metres when the inspection camera looks down.
uniform sampler2D slab : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform float entry=1.5;
uniform float present=0.;
uniform float side=10.;
uniform vec3 axle;
uniform vec2 steer;
varying vec2 surface;
void vertex(){
	surface=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float stripe(float d,float r,float dpx) {
	return clamp((r-abs(d))/dpx+.5,0.,1.);
}
float oval(vec2 point,vec2 span) {
	vec2 axis = point/span;
	return exp(-dot(axis,axis));
}
void fragment(){
	float amount=smoothstep(entry,entry+.52,SCREEN_UV.y);
	vec2 p=surface;
	vec2 a=abs(p);
	// The old plate includes an inspection pit at the left border. Extend
	// the same light-catching floor under all three wheels as they cross it.
	float service=1.-smoothstep(4.7,10.9,length(p*vec2(1.,.78)));
	float left=1.-smoothstep(.036,.355,SCREEN_UV.x);
	float pad=service*smoothstep(.432,.624,SCREEN_UV.y);
	float side_beam=left*smoothstep(.497,.71,SCREEN_UV.y);
	amount=max(amount,present*max(.52*pad,side_beam));
	vec2 dx=max(vec2(.0001),fwidth(p));
	float px=max(dx.x,dx.y);
	vec3 concrete=texture(slab,p*.0926).rgb;
	vec4 surface_grain=texture(patina,p*.093);
	vec4 wear=texture(patina,p*.806);
	vec4 polish=texture(patina,p*vec2(.045,.32));
	float dust=surface_grain.a-.5;
	float rough=clamp((concrete.g-.15)*.61+polish.r*.45+surface_grain.g*.44,0.,1.);
	float base=clamp(.83+1.79*(concrete.g-.108)+.12*dust+.13*(wear.g-.5),.52,1.46);
	vec3 pigment=vec3(.033,.046,.069)*base;
	// Fine aggregate, trowel passes, cold joints and fasteners in the
	// paired flush tie-down sockets of the servicing strip.
	vec2 step_m=vec2(4.4,4.8);
	vec2 local=abs(mod(p+vec2(.24,2.02),step_m)-step_m*.5);
	vec2 seam=step_m*.5-local;
	float joint=max(stripe(seam.x,.009,dx.x),stripe(seam.y,.009,dx.y));
	float lip=max(stripe(seam.x-.016,.005,dx.x),stripe(seam.y-.016,.005,dx.y));
	vec2 mount=vec2(a.x-4.14,mod(p.y+2.02,4.8)-2.4);
	float r=length(mount);
	vec2 stops=vec2(a.x-side,abs(p.y+.67)-10.76);
	float yellow=max(stripe(stops.x,.054,dx.x)*step(stops.y,0.),stripe(stops.y,.049,dx.y)*step(stops.x,0.));
	float ticks=step(.52,mod(p.y+.34,1.32))*stripe(stops.x-.21,.022,dx.x)*step(stops.y,0.);
	float center=stripe(p.x,.043,dx.x)*(1.-smoothstep(steer.y-1.42,steer.y-.21,p.y));
	float stopbar=stripe(p.y-steer.y,.035,dx.y)*(1.-smoothstep(.61,.69,a.x));
	float datum=max(stripe(a.x-axle.x,.026,dx.x)*step(abs(p.y-axle.z),.41),
		stripe(p.y-axle.z,.025,dx.y)*step(abs(a.x-axle.x),.43));
	float paint=max(max(yellow,ticks),max(center,stopbar))*smoothstep(.852,.991,amount);
	float scrape=smoothstep(.38,.7,wear.g*.51+wear.b*.21+surface_grain.g*.28);
	pigment=mix(pigment,vec3(.261,.15,.039),paint*(.39+.38*scrape));
	pigment=mix(pigment,vec3(.24,.281,.274),datum*scrape);
	float tether=1.-smoothstep(.109-px,.109+px,r);
	pigment=mix(pigment,vec3(.015,.025,.035),tether);
	pigment+=vec3(.11,.133,.141)*(stripe(r-.086,.008,px)+tether*stripe(mount.y,.013,px));
	pigment*=1.-.73*joint+.27*lip;
	float tread=oval(vec2(a.x-axle.x,p.y-3.4),vec2(.154,7.1));
	float tyre=tread+oval(p-vec2(0.,steer.y),vec2(.108,3.97));
	pigment*=1.-tyre*(.13+wear.a*.29);
	// Soft clerestory reflection in sealed concrete. Disturb the reflected
	// direction, leaving the seam, socket and parking marks firmly registered.
	vec3 eye=normalize(CAMERA_POSITION_WORLD-vec3(p.x,-2.43,p.y));
	vec2 ceiling=p-13.03*eye.xz/max(.18,eye.y);
	ceiling+=vec2(surface_grain.r-.5,polish.g-.5)*1.08+(wear.gb-.5)*.794;
	vec2 panel=abs(mod(ceiling+3.074,6.148)-3.074);
	float light=oval(panel-vec2(2.42,0.),vec2(.31+rough,2.05));
	light*=1.-smoothstep(14.,24.,length(ceiling*vec2(.91,.72)));
	float hatch=oval(ceiling-vec2(17.,5.),vec2(8.,10.));
	vec3 highlight=vec3(.049,.071,.099)*light+vec3(.061,.106,.149)*hatch;
	highlight+=vec3(.06,.043,.025)*oval(ceiling-vec2(-15.,3.),vec2(5.,16.));
	highlight*=clamp(1.04-.68*rough+.061*dust+wear.b*.25,.39,1.28)*(1.-.47*joint-.52*paint);
	float vignette=1.-.56*smoothstep(.225,.68,length((SCREEN_UV-.5)*vec2(1.,.84)));
	ALBEDO=(pigment+highlight)*vignette;
	ALPHA=amount;
}
