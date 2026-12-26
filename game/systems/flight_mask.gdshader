shader_type canvas_item;
render_mode unshaded;

uniform int system_id = -1;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 0.0;
uniform float phase = 0.0;
uniform float ignition = 0.0;
uniform bool economy_fx = false;

float hash(float p) { return fract(sin(p * 127.1) * 4375.5453); }
float band(float x, float w) { return 1.0-smoothstep(0.0,w,abs(fract(x)-.5)); }

// Hex cell edges. Using the nearer of two rectangular lattices keeps the
// frost contiguous at the corners of the screen.
float frost(vec2 p) {
	vec2 span=vec2(1.73205,1.0);
	vec2 a=mod(p,span)-span*.5;
	vec2 b=mod(p+span*.5,span)-span*.5;
	vec2 d=abs(dot(a,a)<dot(b,b)?a:b);
	return smoothstep(.45,.5,max(d.y,dot(d,vec2(.866025,.5))));
}

void fragment(){
	vec2 p=2.*UV-1.;
	float edge=max(abs(p.x),abs(p.y));
	if(edge<.52) discard;
	float falloff=smoothstep(.52,1.,edge);
	vec2 q=p*vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
	float r=length(q);
	float angle=atan(q.y,q.x);
	float fx=0.;
	float wave=band(edge*1.7-phase*.95,.085);
	if(system_id==0){
		// Air brake: contracting acquisition ellipses and stepped azimuth marks.
		float radius=length(p*vec2(.87,1.));
		float marks=step(.59,fract(angle*34.37747));
		fx=band(radius*5.2+phase*1.3,.042)*(.26+.74*marks)
			+.42*band(radius*5.2+phase*1.3+.12,.019);
	}else if(system_id==2){
		fx=frost(q*14.)*(.29+.71*wave)+.23*wave;
	}else if(system_id==4){
		// Long, slow laminar streamlines for efficient cruise.
		float stream=abs(p.y)+.16*cos(3.*p.x+phase*1.3)+.25*p.x*p.x;
		fx=.54*band(11.*stream-phase*.47,.066)+.25*wave;
	}else if(system_id==5){
		float dial=angle*3.81972+2.2*r-phase*2.1;
		fx=band(dial,.12)*smoothstep(.24,.76,fract(4.*r-phase))+.38*wave;
	}else{
		// Outward trails with stable lengths per angular sector.
		bool fast=system_id==3;
		float rays=angle*(fast?51.5662:32.4676);
		float seed=hash(floor(rays));
		float streak=band(rays,.045+.22*seed);
		float travel=fract(r*(fast?1.5:2.6)-phase*(2.1+seed*2.7)+seed*8.);
		fx=streak*smoothstep(.24,.96,travel)*(.32+.68*seed);
		if(fast)fx+=.38*band(length(p)*4.-phase*4.,.054);
	}
	float aura=.36*pow(edge,6.)+.14*falloff;
	float pulse=ignition*band(edge*1.25-ignition*.65,.14);
	float opacity=falloff*(aura+.91*fx+.55*pulse)*strength;
	COLOR=vec4(mix(tint.rgb,vec3(1.),.46*fx),min(.72,opacity)*(economy_fx?.72:1.));
}
