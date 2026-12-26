shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The CAD export carries linear paint in COLOR and an integer surface
// class in UV.x. Real-world metres keep the grime continuous over seams.
uniform sampler2D joints : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int region;
uniform bool economy;
instance uniform float confirmed=0.;
varying vec3 axis;
varying vec3 part;
varying vec3 lateral;

void vertex(){
	axis=MODEL_NORMAL_MATRIX*NORMAL;
	part=VERTEX;
	lateral=NORMAL;
}

void fragment(){
	vec3 n=normalize(axis);
	vec3 facing=abs(lateral);
	vec2 plane=facing.y>max(facing.x,facing.z)?part.xz:(facing.z>facing.x?part.xy:part.zy);
	float range_m=length(VERTEX);
	float close=1.-smoothstep(65.,520.,range_m);
	vec4 corrosion=texture(joints,plane*.093);
	vec4 rough=texture(joints,plane*.452+corrosion.r*.008);
	vec3 base=COLOR.rgb;
	float kind=floor(UV.x);
	float dirt=clamp(.38*rough.r+.67*corrosion.r-.11,0.,1.);
	float chip=smoothstep(.39,.79,.45*rough.r+.64*rough.g+.58*corrosion.g);
	float grit=rough.r-.5;
	float metal=.07;
	float coat=.58;
	float ao=1.-.17*corrosion.g;
	float bump=.024;
	bool solid=kind!=6.0 && kind!=5.0;
	if(kind==0.){
		base=mix(base,vec3(.085,.073,.053),chip*.59);
		metal=.21+chip*.37;
		coat=.47+.08*chip;
	}
	if(kind==1.){
		metal=.76;
		coat=.38;
		float oxide=smoothstep(.52,.77,dirt+.41*corrosion.g);
		metal-=oxide*.33;
		base=mix(base,vec3(.231,.101,.049),oxide*.48);
	}
	if(kind==2.){
		metal=.38;
		coat=.76;
		base=mix(base,vec3(.44,.154,.042),.47*chip);
		bump=.076;
	}
	if(kind==3. || kind>=7.){
		metal=.016;
		coat=.84;
		bump=.113;
		vec2 panel=abs(fract(plane*vec2(.185,.148)+.5)-.5);
		vec2 wo=clamp(fwidth(plane)*.16,vec2(.002),vec2(.055));
		vec2 joints_m=1.-smoothstep(vec2(.003),wo+vec2(.005),panel);
		float seal=max(joints_m.x,joints_m.y)*close;
		if(kind!=7.) {
			ao*=1.-seal*.44;
			base*=(1.-seal*.32-.38*rough.g);
		}
	}
	if(kind==4.){
		metal=0.;
		coat=.84;
		ao*=.83;
	}
	if(kind==5.){
		metal=.35;
		coat=.153;
		EMISSION=base*.087;
	}
	if(kind==6.){
		metal=.21;
		coat=.34;
		float ping=.97;
		if(base.r>.79 && base.g<.17){
			ping=.12+.88*smoothstep(.51,.83,cos(TIME*5.45+.1*part.x));
			base=mix(base,vec3(.057,1.,.33),confirmed);
			ping=mix(ping,1.,confirmed);
		}
		EMISSION=base*(2.0+1.3*close)*ping;
	}
	if(kind>=8.){
		// The old landing strip has patch repairs, transverse cracks,
		// twin touchdown lanes and underlying pavement through worn paint.
		float tracks=abs(abs(part.x)-4.2);
		float wear=(1.-smoothstep(.6,2.4,tracks))*(.82+.17*sin(7.7*part.x));
		float landing=1.-smoothstep(23.,145.,abs(abs(part.z)-108.));
		float fracture=smoothstep(.23,.6,corrosion.g+.49*rough.g);
		if(kind==9.)base=mix(base,vec3(.098,.095,.087),clamp(fracture+dirt*.42,0.,.93));
		base*=1.-clamp(.58*wear*landing+.45*fracture,0.,.83);
	}
	if(solid){
		float salt=clamp(.5+.6*corrosion.r+.3*grit,0.,1.);
		if(region==0){
			float wet=1.-smoothstep(.7,6.4,part.y+1.64*grit);
			coat=mix(coat,.26,wet);
			base*=1.-wet*.32;
		}
		if(region==1){
			float sand=.23*smoothstep(.37,1.,salt+.36*n.y-.17);
			base=mix(base,vec3(.388,.238,.144),sand);
		}
		if(region==2){
			float snow=smoothstep(.81,1.2,n.y*.84+salt*.54-.27*rough.g)*.88;
			base=mix(base,vec3(.792,.871,.963),snow);
			metal*=1.-snow;
			coat=mix(coat,.94,snow);
		}
		base*=clamp(.97+grit*.35+.29*(corrosion.r-.5),.65,1.28);
	}
	if(solid && close>.002 && !economy){
		vec2 noise=texture(grain,plane*.41).xy*2.-1.;
		vec3 delta=facing.y>max(facing.x,facing.z)?vec3(noise.x,0.,noise.y):
			(facing.z>facing.x?vec3(noise.xy,0.):vec3(0.,noise.y,noise.x));
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*MODEL_MATRIX*vec4(delta,0.)).xyz*bump*close);
	}
	ALBEDO=base;
	METALLIC=metal;
	ROUGHNESS=clamp(coat+grit*.13,.079,1.);
	AO=clamp(ao,.18,1.);
}
