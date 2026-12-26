shader_type spatial;
render_mode cull_front, depth_draw_never, unshaded, shadows_disabled, fog_disabled;
// Service-pit view. The glazing, rafters, light boxes and travelling crane
// are on independent planes. A ray to each layer keeps them registered
// with the hangar's overhead reflection when the observer orbits the gear.
uniform sampler2D metal : repeat_enable, filter_linear_mipmap;
uniform float entry=1.1;
const float pitch_m=6.148;
vec2 floor_of(vec3 eye,vec3 ray,float h){
	return eye.xz+ray.xz*((h-eye.y)/max(.055,ray.y));
}
vec2 tile(vec2 p){
	return mod(p+.5*pitch_m,pitch_m)-.5*pitch_m;
}
float beam(float v,float w,float px){
	return clamp((w-abs(v))/px+.5,0.,1.);
}
float rib(float v,float spacing,float w,float px){
	return beam(mod(v+spacing*.5,spacing)-spacing*.5,w,px);
}
float box(vec2 p,vec2 size,vec2 px){
	return beam(p.x,size.x,px.x)*beam(p.y,size.y,px.y);
}
void fragment(){
	vec3 ray=(INV_VIEW_MATRIX*vec4(-VIEW,0.)).xyz;
	vec3 eye=CAMERA_POSITION_WORLD;
	vec2 roof=floor_of(eye,ray,14.58);
	vec2 branch=floor_of(eye,ray,13.92);
	vec2 high=floor_of(eye,ray,12.13);
	vec2 rail=floor_of(eye,ray,10.67);
	vec2 track=floor_of(eye,ray,8.91);
	vec2 px=clamp(fwidth(roof),vec2(.002),vec2(.541));
	vec2 cell=abs(tile(roof));
	vec4 streak=texture(metal,roof*vec2(.073,.13));
	vec4 chips=texture(metal,branch*vec2(.071,.2));
	float variation=.63+.36*streak.a+.22*chips.g;
	vec3 steel=vec3(.016,.024,.036)*variation;
	vec3 skylight=vec3(.064,.113,.164)*(.57+.68*streak.a+.15*streak.g);
	float glass=box(cell,vec2(1.98,2.73),px);
	float mullion=max(rib(roof.x,1.02467,.043,px.x),rib(roof.y,1.537,.044,px.y));
	float fold=rib(roof.x,.236,.023,px.x);
	vec3 ink=mix(steel*(.81+.37*fold),skylight,glass*(1.-.89*mullion));
	// Each roof truss carries two opposing diagonals and a lower tie.
	vec2 q=tile(branch);
	float diagonal=min(abs(q.x+.68*q.y),abs(q.x-.68*q.y));
	float flange=max(beam(diagonal,.041,length(px)),max(beam(q.x,.074,px.x),beam(q.y,.057,px.y)));
	ink=mix(ink,steel*.58,flange);
	vec2 top=abs(tile(high));
	float lacing=beam(top.x-2.55,.278,px.x)*max(rib(high.y+high.x,.65,.038,length(px)),rib(high.y-high.x,.65,.038,length(px)));
	float side=max(beam(top.x-2.77,.091,px.x),beam(top.x-2.33,.078,px.x));
	float span=max(side,max(lacing,beam(top.y-2.9,.13,px.y)));
	float joint=box(top-vec2(2.54,2.756),vec2(.36,.31),px);
	ink=mix(ink,steel*.46+.009*streak.g,max(span,joint));
	vec2 p=abs(tile(rail));
	float channel=beam(p.x-2.48,.239,px.x);
	float edge=beam(abs(p.x-2.48)-.219,.024,px.x);
	float clips=channel*max(beam(p.y-.32,.061,px.y),beam(p.y-2.23,.06,px.y));
	ink=mix(ink,steel*(.39+.51*clips+.89*edge),channel);
	vec2 point=p-vec2(2.48,1.304);
	float fixture=box(point,vec2(.127,.769),px);
	float led=box(point,vec2(.067,.702),px)*(1.-.41*rib(point.y,.214,.01,px.y));
	vec2 foot=max(abs(point)-vec2(.026,.693),vec2(0.));
	float bloom=exp(-dot(foot,foot)*7.81);
	vec3 lamp=vec3(.51,.715,.94);
	ink+=lamp*(.124*fixture+.69*led+.058*bloom);
	// Warm paint is confined to the two bridge beams and conduit runs.
	float web=abs(abs(track.y)-10.17);
	float bridge=max(beam(web,.249,px.y),beam(web-.418,.069,px.y));
	float cable=beam(web-.729,.032,px.y);
	vec3 ochre=mix(vec3(.063,.035,.016),vec3(.137,.079,.024),chips.r);
	vec3 gantry=mix(ochre,steel,clamp(beam(web-.214,.072,px.y)+rib(track.x,2.61,.076,px.x),0.,1.));
	ink=mix(ink,gantry,bridge);
	ink=mix(ink,steel*.23,cable);
	float depth=1.-smoothstep(17.,52.,length(rail));
	float falloff=1.-.68*smoothstep(.22,.81,length(SCREEN_UV-.5));
	ink=mix(vec3(.018,.029,.043),ink,.25+.75*depth);
	ALBEDO=ink*falloff*.73;
	ALPHA=smoothstep(entry,entry+.46,1.-SCREEN_UV.y)*smoothstep(.076,.28,ray.y);
}
