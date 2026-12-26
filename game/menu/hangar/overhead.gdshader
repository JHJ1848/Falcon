shader_type sky;

// Specular light sources live in the radiance map. The canvas keeps its original
// hangar photograph. The zero-parallax ceiling is for reflections only.
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform sampler2D bay : source_color, filter_linear, repeat_disable;
float soft_box(vec2 p, vec2 half_span, float feather) {
	vec2 edge=abs(p)-half_span;
	return 1.0-smoothstep(-feather,feather,max(edge.x,edge.y));
}
void sky() {
	vec3 d=EYEDIR;
	vec3 hdr=min(texture(panorama, SKY_COORDS).rgb,vec3(16.0));
	vec2 wall=vec2(atan(d.x,-d.z)/TAU+.5,.55-asin(clamp(d.y,-1.,1.))/PI);
	vec3 surround=texture(bay,vec2(1.-abs(wall.x*2.-1.),wall.y)).rgb;
	vec3 bounce=mix(vec3(.064,.071,.079),vec3(.108,.142,.196),d.y*.5+.5);
	vec3 room=hdr*.084 + surround*.58 + bounce*.68;
	// Glass clerestory and twin, segmented work lights along four roof trusses.
	if (d.y>.10) {
		vec2 p=d.xz/d.y;
		vec2 tile=vec2(mod(p.x+.29,.58)-.29,mod(p.y+.29,.58)-.29);
		float cut=soft_box(p,vec2(1.58,2.13),.045);
		float skylight=soft_box(tile,vec2(.192,.254),.009);
		float strips=soft_box(vec2(abs(tile.x)-.235,tile.y),vec2(.013,.213),.005);
		room+=cut*(vec3(.14,.24,.38)*skylight + vec3(4.0,5.4,7.8)*strips);
	}
	vec2 portal=d.zy/max(.001,abs(d.x));
	if(d.x>.2)room+=vec3(1.15,1.81,2.7)*soft_box(portal-vec2(.52,.28),vec2(.13,.44),.016);
	if(d.x<-.2)room+=vec3(4.15,2.22,.92)*soft_box(vec2(mod(portal.x+.5,1.)-.5,portal.y-.2),vec2(.115,.068),.015);
	COLOR=room;
}
