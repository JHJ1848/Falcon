shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 shell : source_color;
uniform vec3 panel : source_color;
uniform vec3 rim : source_color;
uniform vec3 stripe : source_color;
uniform vec3 cured : source_color;
uniform int livery;
uniform int zone; // 0 centre, 1 nacelle, 2 chine, 3 spine, 4 leading-edge stock, 5 VX outer cheek
uniform int stock; // painted, recessed, machined, carbon, ceramic, seal, hot metal
uniform int frame_id;
uniform vec3 offset;
uniform float finish=0.;
uniform sampler2D surface_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plates : repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 pos;
varying vec3 face;

void vertex(){
	pos=VERTEX+offset;
	face=NORMAL;
}

float line_at(float d,float h,float px){
	return clamp((h-abs(d))/px+.5,0.,min(1.,2.*h/px));
}
float wrap(float v,float w){ return mod(v+w*.5,w)-w*.5; }

float decal(vec2 p, vec2 span, int row){
	vec2 uv=p/span+.5;
	float valid=1.-step(.5,max(abs(uv.x-.5),abs(uv.y-.5)));
	float footprint=max(fwidth(uv.x),fwidth(uv.y));
	uv.y=(uv.y+float(row))*.25;
	return texture(plates,uv).r*valid*(1.-smoothstep(.08,.44,footprint));
}
// A joint normal derived in view space. Imported chamfers have no tangent
// channel. The height gradient therefore follows their own real geometric basis.
vec3 worn_normal(vec3 v,vec3 n,float h){
	vec3 u=dFdx(v),w=dFdy(v);
	vec3 r1=cross(w,n),r2=cross(n,u);
	float det=dot(u,r1);
	vec3 slope=(dFdx(h)*r1+dFdy(h)*r2)*sign(det);
	return normalize(max(abs(det),1e-9)*n-slope);
}

void fragment(){
	vec3 n=normalize(face);
	vec3 p=pos;
	float flank=abs(p.x);
	vec2 q=vec2(flank,p.z);
	vec3 body=mix(shell,cured,finish);
	vec3 insert=mix(panel,body*.64,.45*finish);
	vec3 paint=body;

	float rough=.435+finish*.091;
	float metal=.255-.095*finish;
	float thermal=0.;
	if(stock==1)paint=insert;
	if(stock==2){
		paint=mix(rim,body,.24+.31*finish);
		metal=.64-.2*finish;rough=.297+.085*finish;
	}
	if(stock==3){paint=insert*.58;metal=.13;rough=.45;}
	if(stock==4){paint=mix(rim,vec3(.42,.43,.42),.52);metal=.08;rough=.61;}
	if(stock==5){paint=vec3(.011,.015,.02);metal=.05;rough=.67;}
	if(stock==6){paint=vec3(.104,.127,.151);metal=.79;rough=.33;thermal=.56;}

	// Slightly irregular aluminium sheet widths follow fuselage stations;
	// circular cowling joints unwrap around the actual engine axes.
	float y=abs(n.y);

	float angle=atan(p.y,flank-1.468);
	vec2 sheet=vec2(flank+.33*abs(p.y),p.z);
	if(zone==1){
		sheet=vec2(angle*.96,p.z);
		thermal=max(thermal,.72*smoothstep(3.59,4.8,p.z));
	}
	if(zone==2)sheet.x-=.405*(p.z+4.);
	// One continuous projection below the canopy. Normals turn quickly at
	// the side rails, so selecting panel coordinates by normal here tore
	// the access doors into wedges when following the cheek in profile.
	if(zone==0){
		float cheek=1.-smoothstep(-3.15,-2.34,p.z);
		float side_axis=mix(1.-smoothstep(.37,.63,y),1.,cheek);
		sheet.x=mix(sheet.x,p.y+.16*flank,side_axis);
	}
	if(zone==3)sheet.x+=.107*p.z;
	if(zone==4 || zone==5)sheet.x+=p.z*.16;
	float x=sheet.x;
	float r=sheet.y;
	float spacing=zone==1 ? .754 : (zone==0 ? .514 : .622);
	float parting=wrap(x-.166,spacing);
	float station=wrap(r+.105*abs(parting)+.15*(zone==1 ? -1. : 1.),1.46);
	bool keel=zone==0 && n.y<-.6 && p.z>-5.5;
	if(keel){
		float waist=smoothstep(-4.7,-1.82,r)*(1.-smoothstep(3.24,5.5,r));
		float w=.33+.241*waist;
		parting=flank-w;
		float lock=abs(flank-.034);
		if(lock<abs(parting))parting=lock;
		float nose=abs(r+2.78-.183*flank);
		float foot=min(abs(r-2.883+.122*flank),abs(r-.248+.195*flank));
		station=min(nose,foot);
	}
	float join=min(abs(parting),abs(station));
	float along=abs(parting)<abs(station) ? r : x;
	vec2 hatch=vec2(parting,station-.18);
	vec2 ext=abs(hatch)-vec2(.158,.29);
	if(keel){
		hatch=vec2(flank-.304, r<.23 ? r+1.081 : r-1.56);
		ext=abs(hatch)-vec2(.197,r<.23 ? .687 : 1.082);
	}
	float door=max(max(ext.x,ext.y),(ext.x+ext.y+.05)*.7071);
	float show_door=(zone==1 || zone==3 || keel) ? 1. : 0.;
	if(zone==0 && !keel)show_door=(1.-smoothstep(.53,.7,y))*smoothstep(-3.03,-2.52,p.z);
	float px=max(.00016,length(fwidth(p))*.62);
	float aa_fine=1.-smoothstep(.019,.072,px);
	float seam_width=mix(.0048,.0029,finish);
	float lid=line_at(door,.0054,px)*show_door;
	float groove=max(line_at(join,seam_width,px),lid);
	float bevel=max(line_at(join-.008,.0024,px),line_at(door+.011,.003,px)*show_door);
	float spacing_r=zone==1 ? .098 : .123;
	float head=length(vec2(join-.021,wrap(along,spacing_r)));
	float stud=line_at(head,.0066,px)*aa_fine;
	float countersink=line_at(head-.0067,.0019,px)*aa_fine;
	float screw=length(ext+vec2(.030,.039));
	float captive=line_at(screw,.012,px)*show_door;
	float fasten_slot=line_at(ext.y+.039,.002,px)*captive;
	if(keel){
		float tether=length(vec2(flank-.291,p.z+.097));
		float marker=line_at(tether-.055,.009,px)+line_at(tether,.032,px);
		float lift=decal(vec2(p.x,-p.z-2.16),vec2(.632,.152),2);
		float ground=decal(vec2(p.x,-p.z+3.23),vec2(.531,.135),3);
		paint=mix(paint,vec3(.693,.72,.665),max(lift,ground)*.76);
		paint=mix(paint,vec3(.782,.472,.116),marker*.88);
		paint*=1.+.094*(1.-step(0.,door));
	}
	float joint=max(groove,max(countersink,fasten_slot));
	float outline=1.-smoothstep(.004,.066,join);
	if(stock>=4){joint*=.3;stud=0.;captive=0.;bevel*=.14;}
	if(zone==1 && stock<3) {
		float detail=decal(vec2((3.54-p.z)*sign(p.x),.38-p.y),vec2(.69,.17),1);
		paint=mix(paint,vec3(.71,.67,.53),detail*smoothstep(.32,.72,abs(n.x))*.86);
	}
	// Masked livery follows fixed original coordinates, even on sliding stock.
	if(stock<=2){
		if(livery==6) {
			vec2 rest=p.xz+p.y*vec2(.32,-.77);
			float dune=rest.x+.63*rest.y+.76*sin(rest.y*1.49+rest.x*.42);
			paint=mix(paint,insert,.52*(1.-smoothstep(.31,.36,abs(wrap(dune,2.33)))));
			paint=mix(paint,rim,.36*(1.-smoothstep(.14,.18,abs(wrap(dune+.58,2.33)))));
		}
		if(livery==2 || livery==3){
			float a=p.z-.59*abs(p.x+1.16)+.86*abs(p.x-2.47);
			float b=.93*abs(p.z-.73)-abs(p.x+.56)+p.z*.58;
			paint=mix(paint,livery==2 ? vec3(.18,.106,.066) : rim,(1.-smoothstep(.78,.80,abs(a-1.3)))*.39);
			paint*=1.-.19*(1.-smoothstep(.64,.66,abs(b+1.95)));
		}
		if(zone==2 || zone==3){
			float stripe_line=zone==2 ? q.x-.42*(q.y+5.8)-.5 : q.x+.061*max(.0,q.y)-.335;
			float mask=smoothstep(-5.45,-4.9,q.y)*(1.-smoothstep(-.8,.8,q.y));
			if(zone==3)mask=1.-smoothstep(3.45,4.45,q.y);
			paint=mix(paint,stripe,mask*line_at(stripe_line,.042,px)*(livery==0?.34:.9));
		}
	}
	// Pigment, brushed wear, oxidation and carbon weave use different physical scales.
	vec2 tex=vec2(p.x+p.y*.53,p.z-p.y*.86);
	if(zone==1)tex=sheet;
	vec4 grain=texture(surface_map,tex*.36);
	vec4 grit=texture(surface_map,tex*vec2(2.04,1.4));
	vec4 brushed=texture(surface_map,tex*vec2(2.8,.146));
	float weave=sin((tex.x+tex.y)*1300.)*sin((tex.x-tex.y)*1300.);
	weave*=1.-smoothstep(.00055,.0035,px);
	float buff=outline*(.09+grain.g*.18)*(1.-.47*finish);
	float streak=smoothstep(.71,.89,brushed.b)*.088*aa_fine;
	float dust=smoothstep(.41,.77,grain.a)*smoothstep(.18,.69,grain.g);
	float grime=(.7*dust+.3*grain.r)*outline;
	float coat_pitch=mix(.014,.006,finish);
	float bias=frame_id==1 ? 1.38 : (frame_id==2 ? .65 : .97);
	float tooth=abs(wrap(r*bias,.26));
	float tape=line_at(abs(parting)-.036,.019,px)*smoothstep(.05,.28,finish);
	float bond=line_at(abs(parting)-.043-tooth*.44,.012,px)*smoothstep(.38,.5,finish);
	float lattice=line_at(wrap(x+.43*r,coat_pitch),.0011,px)*(1.-smoothstep(.002,.016,px));
	float cap=smoothstep(.55,.75,finish)*lattice;
	float edge_coat=smoothstep(.78,.98,finish)*(1.-smoothstep(.0,.101,abs(parting)));
	float ram=clamp(.18*tape+.307*bond+.16*cap+.49*edge_coat,0.,1.);
	paint=mix(paint,insert*.67,ram);
	vec3 oxide=mix(vec3(.67,.58,.48),vec3(.42,.52,.69),.5+.5*sin(13.*r+grain.r*2.));
	paint*=mix(vec3(1.),oxide,thermal*.72);
	paint*=1.+.068*(grain.r-.5)+.085*(grit.b-.5)-.14*grime;
	paint*=1.-.068*(1.-step(0.,door))*show_door;
	paint*=1.-.79*joint+.085*bevel-.29*stud-.34*captive;
	paint=mix(paint,vec3(.34,.364,.39),min(.61,buff+streak+.18*captive));
	paint*=1.+weave*(stock==3?.19:.027);
	// Print on the uninterrupted cheek above the chine, clear of the
	// leading edge and its narrow satin lip. The belly carries a jack mark.
	if((zone==0 || zone==5) && stock==0){
		bool delta=frame_id==2;
		float station_rescue=delta ? -4.169 : -5.268;
		float height_rescue=delta ? .344 : .172;
		float rescue=decal(vec2((station_rescue-p.z)*sign(p.x),height_rescue+.069*(p.z-station_rescue)-p.y),vec2(.464,.114),0);
		if(delta && zone==0)rescue=0.;
		vec2 datum=delta ? vec2(-4.269,-.261) : vec2(-3.72,-.232);
		vec2 label=(datum-vec2(p.z,p.y))*vec2(sign(p.x),1.);
		float code=decal(label,delta ? vec2(.426,.1) : vec2(.608,.15),2);
		float flank_mask=smoothstep(.24,.74,abs(n.x));
		float light_skin=smoothstep(.177,.44,dot(body,vec3(.23,.66,.11)));
		vec3 safety=mix(vec3(.8,.45,.083),vec3(.427,.123,.032),light_skin);
		vec3 stencil=mix(vec3(.64,.68,.66),vec3(.026,.042,.054),light_skin);
		paint=mix(paint,safety,rescue*flank_mask);
		paint=mix(paint,stencil,code*flank_mask*.89);
		float port=decal(vec2(p.x,-p.z-4.0),vec2(.64,.15),3);
		paint=mix(paint,rim,port*smoothstep(.45,.84,-n.y));
	}
	float micro=(grit.g-.5)*.00032+(brushed.b-.5)*.00018;
	float height=(.00028*bevel-.0024*joint-.00094*stud-.0016*captive)*aa_fine;
	NORMAL=worn_normal(VERTEX,NORMAL,(height+micro*(1.-.36*finish)+.00017*ram)*(.72+.28*y));
	ALBEDO=max(paint,vec3(.002));
	METALLIC=clamp(metal+.29*buff+.21*thermal-.11*ram,.03,.85);
	ROUGHNESS=clamp(rough+.083*(grain.g-.5)+.077*(grit.b-.5)+.094*ram+.056*grime+.13*joint-.36*buff-streak,.225,.83);
	SPECULAR=.42;
	AO=clamp(1.-.49*joint-.16*stud-.08*grime,.31,1.);
	CLEARCOAT=stock<=2 ? .13-.099*finish : 0.;
	CLEARCOAT_ROUGHNESS=.41;
}
