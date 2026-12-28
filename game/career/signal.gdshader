shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform float pulse;
varying float extent;
varying float radius_px;

uniform int mode = 1;
uniform bool low_mark = false;
uniform float focus;
uniform float success;
uniform float strength;

void vertex(){
	float distance_m=max(1.,-MODELVIEW_MATRIX[3].z);
	radius_px=length(MODEL_MATRIX[0].xyz)*abs(PROJECTION_MATRIX[1].y)*VIEWPORT_SIZE.y*.5/distance_m;
	// Keep the world-space capture rim honest. Only the four locator
	// brackets spread out when the aperture subtends too few pixels.
	extent=(low_mark||success>.5)?1.:clamp(12./max(.1,radius_px),1.,4.5);
	VERTEX.xy*=extent;
}
void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.55 * extent;
	float d = length(q);
	float phi = atan(q.y,q.x);
	float arc = abs(sin(phi * 2.0));
	float rim = abs(d - 0.92);
	float aa = max(0.008, fwidth(d)*0.82);
	float ring = (1.0-smoothstep(0.026,0.026+aa,rim)) * smoothstep(0.05,0.125,arc);
	float groove = (1.0-smoothstep(0.009,0.009+aa,abs(d-1.035))) * step(0.67,arc);
	float cardinal = (1.0 - smoothstep(0.045,0.045+aa,min(abs(q.x),abs(q.y)))) *
		(1.0-smoothstep(0.135,0.135+aa,abs(d-0.96)));
	float gleam = pow(max(0.0,cos(phi*2.0-pulse)),9.0);
	float soft = exp(-rim*12.0);
	float core = (1.0-smoothstep(0.03,0.045+aa,abs(abs(q.x)+abs(q.y)-0.13)));
	float alpha = max(max(ring,cardinal),max(0.71*groove,core)) + (0.22+gleam*.35)*soft;
	// A thin amber hairline on the approach side remains visible over sunlit water.
	float shadow = (1.0-smoothstep(.048,.05+aa,rim))*smoothstep(0.06,0.10,arc);
	float glow = (1.0+focus*.8+.85*gleam)*ring + cardinal + core + .2*soft + .68*groove;
	vec3 gold = mix(vec3(1.78,.535,.036),vec3(2.64,1.79,.58),gleam*.57+cardinal*.37);
	ALBEDO = mix(gold,vec3(1.4,2.6,2.9),success)*glow;
	if (mode < 2 || low_mark) {
		// Optical sight graphics. Short, anti-aliased lines mark the true
		// capture radius without a solid luminous hoop around the airplane.
		float e = clamp(fwidth(d)*.86,.005,.070);
		float stroke = .013+e*.56;
		float ticks = (1.-smoothstep(.49,.64,arc))*(1.-smoothstep(stroke,stroke+e,rim));
		float edge = (1.-smoothstep(.50,.67,arc))*(1.-smoothstep(stroke+e,stroke+2.*e+.012,rim));
		float centre = abs(abs(q.x)+abs(q.y)-.088);
		float pip = (1.-smoothstep(.013+e*.15,.016+e,centre))*focus;
		float feather = (1.-smoothstep(.025,.025+e,min(abs(q.x),abs(q.y))))*(1.-smoothstep(.068,.09+e,abs(d-.92)));
		alpha = max(max(ticks,feather),pip);
		shadow = max(edge,.93*(1.-smoothstep(.026+e,.036+e*2.,centre))*focus);
		if(mode==0){
			alpha=max(pip,alpha*.4);
			shadow*=.55;
		}
		vec3 ink = mix(vec3(1.57,.79,.151),vec3(.61,1.65,1.84),success);
		if(low_mark){
			float cue=abs(q.y-.25*abs(q.x));
			float head=min(cue,abs(q.y-.25*abs(q.x)-.22));
			float vee=(1.-smoothstep(.026+e,.028+1.9*e,head))*(1.-smoothstep(.34,.4,abs(q.x)));
			float accent=(1.-smoothstep(.49,.63,arc))*(1.-smoothstep(stroke,stroke+e,abs(d-.79)));
			alpha=max(max(ticks,accent),vee);
			shadow=max(edge,(1.-smoothstep(.056+e,.065+2.4*e,head))*(1.-smoothstep(.36,.42,abs(q.x))));
			ink=vec3(1.98,.57,.095);
		}
		ALBEDO=ink*alpha;
		if(success>.5){alpha*=.53;shadow*=.36;}
	}
	if(!low_mark && success<.5){
		// Real occluders still win the depth test. Sample only the optical
		// reticle in the opaque pass, without an extra mip chain or readback.
		float px=1./max(1.,radius_px);
		float arc_mask=1.-smoothstep(mode==0?.45:.78,mode==0?.62:.94,arc);
		float weight=mode==0?.67:1.;
		float width=clamp((.89+.20*focus)*px,.012,.19);
		float stroke=(1.-smoothstep(.46*width,1.36*width,rim))*arc_mask;
		float contour=(1.-smoothstep(1.88*width,3.10*width,rim))*arc_mask;
		float locator=abs(d-extent*.98);
		float arms=1.-smoothstep(.40,.55,arc);
		float far=(1.-smoothstep(9.,19.,radius_px))*(.74+.26*focus);
		float bracket=(1.-smoothstep(.56*px,1.54*px,locator))*arms*far;
		float border=(1.-smoothstep(1.78*px,2.96*px,locator))*arms*far;
		float pulse_gain=.5+.5*sin(pulse*2.1);
		float dot_mark=(1.-smoothstep(.75*px,1.82*px,d))*focus;
		float base=max(max(alpha,weight*stroke),max(bracket,dot_mark));
		float outline=max(max(shadow,contour),max(border,(1.-smoothstep(2.20*px,3.75*px,d))*focus));
		float halo=(1.-smoothstep(.34*width,3.5*width,rim))*(.085+.16*pulse_gain)*weight;
		if(max(max(base,outline),halo)<.006)discard;
		float luma=dot(textureLod(scene,SCREEN_UV,0.).rgb,vec3(.2126,.7152,.0722));
		float bright=smoothstep(.09,.44,luma);
		vec3 ink=mix(vec3(2.42,1.40,.23),vec3(1.63,.63,.035),bright);
		vec3 rim_color=mix(vec3(.010,.018,.024),vec3(.003,.006,.010),bright);
		float glint=max(dot_mark,max(bracket,.68*gleam));
		vec3 lit=mix(ink,vec3(2.92,2.38,1.24),glint)*(.92+.23*pulse_gain);
		ALBEDO=mix(rim_color,lit,smoothstep(.055,.89,base+.20*halo));
		alpha=max(max(base,halo),outline*(.74+.26*bright));
		shadow=0.;
	}
	ALPHA = strength*clamp(max(alpha,shadow*.67),0.0,1.0)*smoothstep(3.5,13.0,-VERTEX.z);
}
