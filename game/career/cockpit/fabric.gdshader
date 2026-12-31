shader_type spatial;
render_mode fog_disabled, diffuse_burley, specular_schlick_ggx;
// Calibrated, tiling CC0 scans. UV2.x is a short-range hemispherical bake.
// Blender glTF exports V flipped, including UV2, so recover the finish code.
uniform sampler2D weave_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D knit_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D knit_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D knit_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hide_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hide_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hide_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D resin_normal : hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D resin_rough : repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool economy=false;
// x = throttle hand, y = stick hand. Both are game-side grip pressure.
uniform vec2 effort=vec2(0.);
float luminance(vec3 rgb) { return dot(rgb,vec3(.2126,.7152,.0722)); }
void fragment(){
	float id=1.-UV2.y;
	float bounce=clamp(UV2.x,.17,1.);
	vec3 base=pow(max(COLOR.rgb,vec3(.001)),vec3(2.18));
	vec3 nrm=vec3(.5,.5,1.);
	float detail=1.;
	float rough=.67;
	float metal=0.;
	float sheen=0.;
	float micro_ao=1.;
	vec2 uv=UV;
	float dielectric=.33;
	if (id<.15) {
		// A complete wrap per sleeve. The lap uses the same metric family.
		// The folded edge, soft pile and load-bearing tape use different BRDFs.
		float welt=1.-step(.003,abs(id-.07));
		float loop=1.-step(.003,abs(id-.09));
		float belt=step(.10,id);
		vec2 weave=uv;
		if(welt>.5){
			// The seam runs vertically in its own UV space, 200 mm per unit.
			float stitch=uv.y*74.;
			float exposure=1.-smoothstep(.30,.91,fwidth(stitch));
			float needle=mix(.74,smoothstep(.045,.18,abs(fract(stitch)-.5)),exposure);
			base*=mix(.14,.86,needle);
		}
		vec3 values=texture(weave_arm,weave).rgb;
		nrm=texture(weave_normal,weave).rgb;
		micro_ao=values.r;
		float lum=luminance(texture(weave_albedo,weave).rgb);
		float dye=clamp(1.+(lum-.581)*4.35,.69,1.29);
		base*=dye;
		detail=2.42+.77*loop-.66*welt;
		rough=clamp(.82+(values.g-.81)*2.28+.073*loop-.16*belt-.095*welt,.55,.966);
		sheen=.060+.048*loop-.028*belt;
		dielectric=.255+.112*belt+.05*welt;
		if(!economy){
			// Wider warp groups on harness webbing. Resolve thread relief only
			// when the projected period clears the pixel footprint.
			vec2 phase=mix(vec2(254.,246.),vec2(124.,252.),belt)*weave*6.2831853;
			vec2 visible=1.-smoothstep(vec2(1.25),vec2(3.04),fwidth(phase));
			vec2 slope=sin(phase)*visible;
			float twill=dot(cos(phase)*visible,vec2(.67,.33));
			nrm.xy+=slope*mix(vec2(.018,.013),vec2(.042,.010),belt);
			base*=1.+(.060+.091*belt)*twill;
			rough-=.035*twill;
			// Crepe and dye variation persist one mip beyond individual yarns.
			vec3 low=texture(weave_normal,vec2(-uv.y,uv.x)*.213).rgb;
			nrm.xy+=vec2(low.g-.5,.5-low.r)*.59;
			// The base folds are modelled. Tighten their finer creases from
			// the inside seam with load, anchored to the fitted sleeve UVs.
			if(id>.032 && id<.041){
				float right=step(.036,id);
				float load=mix(effort.x,effort.y,right);
				float x=(uv.x-mix(.415,.58,right))*mix(-1.,1.,right);
				float y=1.-uv.y;
				float bend=x+.043*sin(28.*y+7.*x);
				float gather=(1.-smoothstep(.10,.226,abs(bend)))*
					(1.-smoothstep(.018,.23,abs(y-.239))+.96*smoothstep(.59,.836,y));
				float slack=sin(98.*y+15.*bend+1.8*sin(42.*y-7.*bend)+.55*load);
				float pull=sin(142.*y-41.*bend+1.6*sin(15.*x+4.*y)-.28*load);
				float pleat=gather*(.019+.014*load);
				nrm.xy+=vec2(.28*slack-.31*pull,slack+.54*pull)*pleat;
				rough-=.018*slack*gather;
			}
		}
	}else if(id<.55){
		// The signed distance in mm follows the cut line of the palm leather.
		float d=(id-.37)*125.;
		float seam_aa=clamp(.43*fwidth(d),.088,1.15);
		float hide=smoothstep(-seam_aa,seam_aa,d);
		vec2 leather=uv*.89;
		vec2 jersey=uv*.82;
		// Subtract the small horizontal bias in this particular normal scan.
		vec3 leather_n=texture(hide_normal,leather).rgb;
		leather_n.x+=.025;
		nrm=mix(texture(knit_normal,jersey).rgb,leather_n,hide);
		vec3 values=mix(texture(knit_arm,jersey).rgb,texture(hide_arm,leather).rgb,hide);
		micro_ao=values.r;
		float wool=luminance(texture(knit_albedo,jersey).rgb);
		float grain=luminance(texture(hide_albedo,leather).rgb);
		base=mix(base*clamp(1.+3.7*(wool-.429),.64,1.32),
			vec3(.0085,.0099,.0115)*clamp(1.+3.4*(grain-.288),.63,1.41),hide);
		rough=clamp(mix(.807,.604,hide)+1.30*(values.g-mix(.802,.617,hide)),.41,.95);
		detail=mix(2.48,1.76,hide);
		sheen=.071*(1.-hide);
		dielectric=mix(.29,.325,hide);
		float lip=1.-smoothstep(.11,.59+seam_aa,abs(d));
		float stitch=1.-smoothstep(.12,.38+seam_aa,abs(d-1.52));
		float course=dot(uv,vec2(71.,56.8));
		float thread=mix(smoothstep(.18,.33,fract(course)),.72,smoothstep(.23,.74,fwidth(course)));
		float second=1.-smoothstep(.08,.31+seam_aa,abs(d-2.57));
		float cotton=(stitch+.68*second)*thread;
		base*=1.-.62*lip;
		base=mix(base,vec3(.041,.045,.048),clamp(.72*cotton,0.,1.));
		rough=mix(rough,.744,clamp(cotton,0.,1.));
		vec2 grad=vec2(dFdx(d),dFdy(d));
		vec2 weave_dir=dFdx(uv)*grad.x+dFdy(uv)*grad.y;
		vec2 rib_dir=weave_dir*inversesqrt(max(1e-9,dot(weave_dir,weave_dir)));
		nrm.xy+=.121*rib_dir*(smoothstep(-.75,.75,d)-.5)*lip;
		if(!economy){
			vec3 crepe=texture(hide_normal,uv*.31).rgb;
			nrm.xy+=(crepe.xy-vec2(.475,.497))*.48*hide;
		}
	}else{
		// Pebbled thermoplastic, the cast carrier, knurled alloy and lacquer.
		vec2 grip=uv*1.29;
		nrm=texture(resin_normal,grip).rgb;
		metal=smoothstep(.725,.845,id)*(1.-smoothstep(.86,.90,id));
		float grain=texture(resin_rough,grip).r-.5;
		rough=clamp(mix(.64,.38,metal)+.33*grain,.28,.88);
		if(id>.9)rough=.43;
		base*=clamp(1.+grain*1.19,.78,1.22);
		if(!economy){
			float pebbles=texture(weave_arm,grip*.38).r;
			float high=texture(resin_rough,grip*.41).r;
			base*=clamp(.87+.21*pebbles+.44*(high-.51),.78,1.21);
			rough=clamp(rough+.14*(high-.59),.33,.78);
		}
		detail=mix(.92,.39,metal);
	}
	float ao=bounce*mix(.72,1.,micro_ao);
	ALBEDO=base*mix(.37,1.,ao);
	NORMAL_MAP=nrm;
	NORMAL_MAP_DEPTH=detail*(economy?.58:1.);
	ROUGHNESS=rough;
	METALLIC=metal;
	SPECULAR=mix(dielectric,.48,metal);
	AO=ao;
	AO_LIGHT_AFFECT=.52;
	RIM=sheen;
	RIM_TINT=.91;
	EMISSION=base*vec3(.084,.10,.12)*ao*step(.55,id);
}
