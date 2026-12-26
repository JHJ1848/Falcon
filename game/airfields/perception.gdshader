shader_type canvas_item;
render_mode unshaded;
uniform float tunnel;
uniform float shock;
uniform float streak;
uniform float cloud;
uniform float time;
void fragment(){
	vec2 q=UV-vec2(.5,.44);
	q.x*=1.22;
	float d=length(q)*1.59;
	float angle=atan(q.y,q.x);
	float g=smoothstep(.21,1.14,d)*tunnel;
	float vapor=1.-smoothstep(.0,.21,abs(d-(1.-shock)*1.51));
	float v=smoothstep(.18,.88,shock)*vapor;
	float ray=floor(angle*173.);
	float seed=fract(sin(ray*34.16+37.3)*673.112);
	float flash=smoothstep(.8,1.,fract(d*(1.+seed*1.5)-time*(1.43+seed*2.3)+seed*39.));
	float lines=streak*smoothstep(.61,1.,d)*flash*step(.68,seed)*.18;
	vec3 tint=mix(vec3(.78,.92,1.),vec3(.024,.037,.048),smoothstep(.0,.5,g));
	float opacity=g*.76+v*.27+cloud*(.12+.13*d)+lines;
	COLOR=vec4(tint,clamp(opacity,0.,.81));
}
