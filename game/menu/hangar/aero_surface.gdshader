shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Rest-coordinate masks are independent of the hinge transform. UV spans a
// machined panel, UV2 carries its dimensions in metres, COLOR.r its stock code.
uniform vec3 base_paint : source_color;
uniform vec3 panel_paint : source_color;
uniform vec3 edge_paint : source_color;
uniform vec3 trim_paint : source_color;
uniform vec3 cured_paint : source_color;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D serial : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D placard : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int airframe;
uniform int livery;
uniform int tier;
uniform bool tail;
uniform float finish : hint_range(0.,1.);
uniform float echosound : hint_range(0.,1.);
uniform float fin_height;
uniform vec3 registration;
uniform float span;
varying vec3 rest;
varying vec3 face;
varying flat int stock;

void vertex(){
	rest = VERTEX;
	face = NORMAL;
	stock = int(COLOR.r*255.+.5);
}

float hair(float d,float w){
	float px = max(.00015,fwidth(d));
	return clamp((w-abs(d))/px+.5,0.,min(1.,2.*w/px));
}

float stencil(sampler2D map,vec2 uv){
	float foot = length(fwidth(uv));
	float area = 1.-smoothstep(.12,.4,foot);
	float m = 1.-step(.5,max(abs(uv.x-.5),abs(uv.y-.5)));
	return texture(map,uv).r*m*area;
}

float seam_box(vec2 p,vec2 size){
	vec2 edge = abs(p)-size;
	return max(max(edge.x,edge.y), (edge.x+edge.y+.033)*.7071);
}

vec3 camouflage(vec3 paint,vec3 p){
	vec2 q = p.xz+p.y*vec2(.32,-.77);
	if(livery==6){
		float ridge = q.x+.63*q.y+sin(q.y*1.49+q.x*.42)*.76;
		float crest = sin(2.39*ridge)+.38*sin(q.y*2.21-q.x*.92);
		float px = max(fwidth(crest),.007);
		paint = mix(paint,panel_paint,smoothstep(.43-px,.43+px,crest)*.76);
		return mix(paint,edge_paint,smoothstep(.51-px,.51+px,-crest)*.62);
	}
	float cut = q.y-.59*abs(q.x+1.16)+.86*abs(q.x-2.47);
	float fold = .93*abs(q.y-.73)-abs(q.x-.56)+q.y*.58;
	float a = hair(cut-1.3,.82);
	float b = hair(fold+1.95,1.08);
	float c = hair(q.x+.81*abs(q.y+1.7)-2.05,.67);
	if(livery==2) return mix(paint,vec3(.18,.114,.071),.42*max(a,c))*(1.-.19*b);
	return mix(paint,edge_paint,.36*a)*(1.-.22*max(b,c));
}

void fragment(){
	vec3 p = rest;
	float s = abs(p.x);
	vec3 n = normalize(face);
	bool fin = tail && airframe!=2 && p.y>.32;
	vec2 pl = fin ? vec2(p.z,p.y) : vec2(s,p.z);
	vec2 sample_uv = fin ? pl+vec2(.13,-.67)*p.x : p.xz+vec2(.53,-.86)*p.y;
	vec4 dirt = texture(grain,sample_uv*.36);
	float blot = dirt.r-.5;
	float brushed = texture(grain,sample_uv*vec2(2.8,.146)).b-.5;
	float film = texture(grain,sample_uv*vec2(2.04,1.4)).g-.5;
	vec3 paint = mix(base_paint,cured_paint,finish);
	vec3 secondary = mix(panel_paint,paint*.64,finish*.55);
	vec3 trim = mix(trim_paint,paint,.18*finish);
	vec3 leading = mix(edge_paint,paint,finish*.34);
	if(livery==1 || livery==2) leading = mix(paint,vec3(1.),.12);
	vec3 light_ink = (livery==3 || livery==4 || livery==7) ? trim : vec3(.56,.599,.608);
	if(livery==6) light_ink = vec3(.037,.022,.018);
	float rough = .435+.046*blot+.091*finish;
	float metal = .255-.095*finish;
	float ao = 1.;
	float relief = 0.;
	vec3 glow = vec3(0.);
	// Raw metals, tapes, oxide ceramics, hard-anodised knuckles and lamps.
	if(stock==5 || stock==6 || stock==15){
		paint = stock==5 ? vec3(.027,.033,.042) : vec3(.012,.016,.021);
		rough = stock==6 ? .76 : .56;
		metal = stock==6 ? .035 : .25;
		ao = stock==5 ? .87 : .60;
	}else if(stock>=7 && stock<=11){
		paint = stock==7 ? vec3(.31,.34,.36) : vec3(.078,.098,.119);
		if(stock==9) paint = vec3(.206,.202,.19);
		if(stock==10) paint = vec3(.44,.441,.414);
		if(stock==11) paint = vec3(.238,.123,.056);
		metal = stock==10 ? .08 : .82;
		rough = (stock==10 ? .50 : .307)+.11*brushed;
	}else if(stock==12 || stock==13){
		paint = stock==12 ? vec3(.29,.021,.009) : vec3(.008,.17,.096);
		glow = paint*.46;
		rough = .17;
		metal = .054;
	}else{
		if(stock==1) paint = mix(paint,secondary,.32);
		if(stock==16) paint=mix(paint,secondary,.67);
		if(stock==17) {
			paint=mix(paint,secondary,.48);
			rough-=.05;
			metal+=.11;
		}
		if(stock==2){
			paint = mix(leading,paint,.24+.08*finish);
			rough -= .111;
			metal += .337-.096*finish;
		}
		if(stock==3 || stock==4){
			paint = mix(paint,secondary,stock==4 ? .52 : .31);
			rough += .047;
		}
		if(stock==14){
			paint = mix(paint,secondary,.48);
			metal += .055;
		}
		if(livery==2 || livery==3 || livery==6) paint = camouflage(paint,p);
		float badge = 0.;
		float label = 0.;
		float line = 0.;
		if(fin){
			float top = p.y-fin_height;
			float cant = airframe==0 ? .633 : .572;
			float height_m=(p.y+cant*(s-2.09))/(1.+cant*cant);
			float dy=height_m-registration.y;
			vec2 id=vec2(-(p.z-registration.x-registration.z*dy)*sign(n.x),-dy);
			badge=stencil(serial,id/(airframe==0 ? vec2(.697,.457) : vec2(.603,.401))+.5);
			badge *= smoothstep(.51,.72,abs(n.x));
			line = hair(top+.5,.049)+.6*hair(top+.62,.014);
			if(livery==4 || livery==7) line = hair(top+.47,.025);
			else if(livery!=0) paint = mix(paint,trim,.9*smoothstep(-.49,-.475,top));
			if(livery==7) paint = mix(paint,edge_paint,hair(top+.65,.032));
			label = stencil(placard,vec2((p.z-(airframe==0 ? 2.79 : 3.86))*-sign(n.x),.725-p.y)/vec2(.429,.143)+.5);
		}else if(!tail){
			float slope = airframe==0 ? .18 : (airframe==1 ? .27 : -.42);
			float pivot = airframe==0 ? 3.87 : (airframe==1 ? 4.22 : 3.27);
			float offset = span-s-(airframe==2 ? 1.48 : .86)+slope*(p.z-pivot);
			float width = airframe==2 ? .16 : .099;
			if(livery==1 || livery==3){
				paint = mix(paint,livery==3 ? leading : secondary,1.-smoothstep(.32,.33,offset));
				line = hair(offset-.38,width);
			}else if(livery==2){
				paint = mix(paint,leading,.9*(1.-smoothstep(.42,.44,offset)));
				line = hair(offset-.44,width+.064);
			}else if(livery==5){
				float sweep = offset-.21*abs(p.z-3.4);
				paint = mix(paint,panel_paint,1.-smoothstep(.651,.693,sweep));
				line = hair(sweep-.41,.17+.034*finish);
				paint = mix(paint,edge_paint,hair(sweep-.77,.033)+hair(sweep-.06,.047));
			}else if(livery==6){
				line = hair(offset-.16,.22);
				paint = mix(paint,edge_paint,hair(offset-.52,.058+.01*finish));
			}else if(livery==7){
				float chevron = offset-.34*abs(p.z-3.16)-.68;
				paint = mix(paint,panel_paint,1.-smoothstep(-.017,.017,chevron));
				line = hair(chevron,.071+.018*finish);
				paint = mix(paint,edge_paint,hair(chevron-.19,.020)+hair(chevron+.28,.051));
			}else if(livery==4){
				float intercept = airframe==2 ? .667*s-4.03 : (airframe==1 ? 1.51*s-4.8 : .93*s-2.76);
				line = hair(min(offset,p.z-intercept-.235),.034);
			}else{
				paint = mix(paint,secondary,.72*(1.-smoothstep(-.08,-.047,offset)));
				line = hair(offset,width)+.54*hair(offset-.19,.018);
			}
			// The hangar's inspection direction is from the nose: screen
			// right is -X, screen down is -Z. Rotate both marks together.
			if(airframe==2) badge = stencil(serial,(vec2(sign(p.x)*4.725,1.20)-p.xz)/vec2(1.36,.95)+.5)*.77;
			// Keep the entire sign on the moving inboard airbrake. Using
			// its own panel UV prevents the stencil crossing the piano hinge.
			float inner_limit=airframe==0?5.21:(airframe==1?4.51:8.43);
			if(stock==4 && s<inner_limit) {
				vec2 patch=vec2((.5-UV.x)*sign(p.x),.5-UV.y)*UV2;
				label=stencil(placard,patch/vec2(.537,.179)+.5);
			}
			badge *= smoothstep(.62,.86,n.y);
			label *= smoothstep(.6,.85,n.y);
		}
		paint = mix(paint,trim,.92*line);
		if(livery==4 || livery==7){
			rough = mix(rough,.355,line);
			metal = mix(metal,.674,line);
			if(livery==7) glow = trim*line*(.118+finish*.06);
		}
		paint = mix(paint,light_ink,.835*badge);
		paint = mix(paint,light_ink,.62*label);

		// Fastener pitch and joint width are physical dimensions. Integrated
		// pixel coverage keeps rows from aliasing away into black dotted grids.
		vec2 border = min(UV,vec2(1.)-UV)*UV2;
		float edge = min(border.x,border.y);
		float outline = hair(edge,mix(.0048,.0029,finish));
		float lip = hair(edge-.011,.0028);
		vec2 pitch = max(vec2(.05),UV2/max(vec2(1.),floor(UV2/.125)));
		vec2 repeat_dist = abs(fract((UV2/pitch)*UV)-.5)*pitch;
		float screw = min(length(vec2(border.x-.028,repeat_dist.y)),length(vec2(repeat_dist.x,border.y-.028)));
		float bolts = hair(screw,.0082)*smoothstep(.09,.31,min(UV2.x,UV2.y));
		float wear = 1.-smoothstep(.002,.055,edge);
		float hatch = 0.;
		if(stock<=1 && min(UV2.x,UV2.y)>.43){
			vec2 size = min(vec2(.249,.126), UV2*vec2(.19,.21));
			vec2 center = (UV-vec2(.43,.67))*UV2;
			float lid = seam_box(center,size);
			hatch = hair(lid,.0041);
			lip += hair(lid+.012,.0022)*.82;
			bolts = max(bolts,hair(length(abs(center)-size+.028),.008));
			paint *= .948+.052*smoothstep(-.004,.004,lid);
			rough -= .027*(1.-smoothstep(-.004,.004,lid));
		}
		float recess = max(max(outline,hatch),bolts);
		float dust = smoothstep(.41,.77,dirt.a)*smoothstep(.18,.69,dirt.g);
		paint *= 1.-.55*recess+.198*lip+.058*wear*(1.-finish)-.11*dust*wear;
		// Grow the lossy perimeter tape and toothed scarf in step with
		// the fuselage. The hinge itself remains an unpainted steel pin.
		float edge_u = border.x<border.y ? UV.y*UV2.y : UV.x*UV2.x;
		float tooth = abs(mod(edge_u+.13,.26)-.13);
		float tape = hair(edge-.036,.019)*smoothstep(.05,.28,finish);
		float bond = hair(edge-.043-tooth*.44,.012)*smoothstep(.38,.5,finish);
		// Filter the periodic reinforcement by its unwrapped footprint.
		// Taking derivatives of mod() causes dark crawling stripes in orbit.
		float fibre=pl.x+.43*pl.y;
		float lattice=hair(mod(fibre,.008)-.004,.0011);
		float cap=smoothstep(.55,.75,finish)*mix(lattice,.275,smoothstep(.0019,.007,fwidth(fibre)));
		float edge_coat = smoothstep(.78,.98,finish)*(1.-smoothstep(.0,.101,edge));
		float ram = clamp(.184*tape+.33*bond+.14*cap+.49*edge_coat,0.,1.);
		paint = mix(paint,secondary*.67,ram);
		rough += .09*ram;
		metal -= .11*ram;
		rough += .080*recess-.093*wear+.055*brushed;
		metal += .105*wear;
		ao = 1.-.34*recess;
		relief = .00062*lip-.0021*recess;
		if(tier>=2 && (stock==3 || stock==4 || stock==14)){
			vec2 tow = pl*vec2(215.,198.);
			float coverage = 1.-smoothstep(.06,.62,max(fwidth(tow.x),fwidth(tow.y)));
			float twill = cos(tow.x+tow.y)*cos(tow.x-tow.y)*coverage;
			rough += twill*.044;
			paint *= 1.+twill*.034;
		}
		// Grazing polarization shift in the cured layer under RF inspection.
		float grazing = pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
		paint *= mix(vec3(1.),vec3(.88,1.09,1.12),echosound*grazing*finish);
	}
	// Surface-gradient relief. No tangents or UV seams required by the camber.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 sx = cross(dy,NORMAL), sy = cross(NORMAL,dx);
	float det = dot(dx,sx);
	float height = relief + (.00029*film+.00017*brushed)*(1.-finish*.36);
	vec3 relief_n = (dFdx(height)*sx+dFdy(height)*sy)*sign(det)/max(abs(det),1.e-8);
	NORMAL = normalize(NORMAL-relief_n*min(1.,.32/max(.001,length(relief_n))));
	ALBEDO = paint*(1.+.082*blot+.047*film);
	METALLIC = clamp(metal,0.,.95);
	ROUGHNESS = clamp(rough+.034*film,.163,.84);
	SPECULAR = .412;
	CLEARCOAT = (stock<5 || stock==14) ? .13-.099*finish : 0.;
	CLEARCOAT_ROUGHNESS = .41;
	AO = ao;
	EMISSION = glow;
}
