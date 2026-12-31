shader_type spatial;
render_mode cull_disabled;
#include "res://career/scenery/daylight.gdshaderinc"

uniform int region;
uniform float station_phase;
uniform bool economy;
uniform sampler2D joints : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_bump : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 pos;
varying vec3 slope;

void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope=MODEL_NORMAL_MATRIX*NORMAL;
}

vec3 escarpment(vec3 p,vec3 w){
	return texture(rock,p.zy).rgb*w.x+texture(rock,p.xz).rgb*w.y+texture(rock,p.xy).rgb*w.z;
}

// Jitter the texture origin independently at the three corners of a
// triangular lattice. Gradients are taken before jitter to keep mip selection
// continuous at cell boundaries, even in a 220 m/s low pass.
vec2 jitter(vec2 key){
	vec3 h=fract(key.xyx*vec3(.1031,.1030,.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.xx+h.yz)*h.zy);
}

vec3 sample_scatter(sampler2D tex,vec2 uv){
	vec2 p=vec2(uv.x-.577350269*uv.y,uv.y*1.15470054)*1.91;
	vec2 cell=floor(p);
	vec2 t=fract(p);
	float upper=step(1.,t.x+t.y);
	vec2 corner=cell+vec2(upper);
	vec2 k0=jitter(corner);
	vec2 k1=jitter(cell+vec2(1.,0.));
	vec2 k2=jitter(cell+vec2(0.,1.));
	vec3 w=vec3(abs(1.-t.x-t.y),abs(t.x-upper),abs(t.y-upper));
	w.yz=mix(w.yz,w.zy,upper);
	w=w*w;
	w/=max(dot(w,vec3(1.)),.0001);
	vec2 dx=dFdx(uv),dy=dFdy(uv);
	return textureGrad(tex,uv+k0,dx,dy).rgb*w.x
		+textureGrad(tex,uv+k1,dx,dy).rgb*w.y
		+textureGrad(tex,uv+k2,dx,dy).rgb*w.z;
}

void fragment(){
	vec3 n=normalize(slope);
	vec3 w=pow(abs(n),vec3(4.));
	w/=max(dot(w,vec3(1.)),.001);
	float range=length(VERTEX);
	// World-space fracture and weathering directions. UV.y contains local
	// concavity. UV.x is cross-track distance on the two inland courses.
	vec3 fault_uv=pos*vec3(.0091,.0064,.0091);
	fault_uv.xz+=vec2(.17,-.29)*fault_uv.y;
	vec4 fx=texture(joints,fault_uv.zy);
	vec4 fz=texture(joints,fault_uv.xy+vec2(.3,.8));
	vec4 fy=texture(joints,fault_uv.xz*.58);
	vec4 f=fx*w.x+fz*w.z+fy*w.y;
	float ridge=f.r-.5;
	float cracks=f.g;
	vec3 relief=vec3(0.,fx.a-.5,fx.b-.5)*w.x+vec3(fz.b-.5,fz.a-.5,0.)*w.z;
	// The primary sample resolves individual blocks. The rotated second
	// exposure spans several ledges; use the local fracture field as a mask.
	vec3 q=pos*(region==0?.021:(region==1?.036:.029));
	q.y=-q.y;
	q.y+=.038*sin(pos.z*.039+pos.x*.027)+.072*ridge;
	q.xz+=vec2(.112,-.085)*(fy.r-.5);
	vec3 coarse=q*.437+vec3(.61,.2,.46);
	coarse.xz=mat2(vec2(.8,.6),vec2(-.6,.8))*coarse.xz;
	coarse.y+=.17*sin(.017*pos.z+.008*pos.x);
	vec3 face=escarpment(q,w);
	vec3 block=economy?face:escarpment(coarse,w);
	float overlap=smoothstep(-.25,.27,ridge)*.64+.12;
	vec3 stone=mix(terrain_scan(face),terrain_scan(block),overlap)*max(.28,1.01+.34*ridge-.54*cracks);
	float fleck=region==2?clamp((face.r-.014)*8.5,-.11,.22):face.r-.21;
	float variation=region==2?clamp((block.r-.014)*9.,-.125,.24):block.r-.19;

	vec2 uv=pos.xz*(region==0?.056:(region==1?.114:.0125));
	if(region==1)uv=mat2(vec2(.915,.403),vec2(-.403,.915))*uv;
	uv+=vec2(.19,-.077)*(fy.r-.5);
	vec2 second=mat2(vec2(.7071,.7071),vec2(-.7071,.7071))*uv*.338+vec2(.368,.793);
	vec3 dust=region==1?sample_scatter(floor_map,uv):texture(floor_map,uv).rgb;
	vec3 fines=region==1?sample_scatter(floor_map,second):texture(floor_map,second).rgb;
	dust=terrain_scan(dust);
	fines=terrain_scan(fines);
	vec3 weathered=mix(dust,fines,.2+.49*fy.r);
	float apron=smoothstep(.58,.94,n.y+fleck*.42-.14*cracks);
	float channel=UV.x-14.*sin(.018*pos.z)-26.*sin(.0068*pos.z)-2.5*sin(.062*pos.z);
	float edge=abs(channel+6.5*variation+4.6*fleck+ridge*7.7);
	vec3 paint;
	float cover=apron;
	float roughness=.88;
	float spec=.235;
	if(region==1){
		float strata=pos.y+.021*pos.z+2.61*sin(.028*pos.x+.016*pos.z)
			+variation*4.4+fleck*1.4+ridge*3.7+cracks*1.32;
		float band=.45*sin(.16*strata)+.27*sin(.42*strata)+.16*sin(.85*strata)+ridge*.67;
		band+=.34*sin(.017*pos.z-.027*pos.x+.064*pos.y);
		vec3 pigment=mix(vec3(1.14,.89,.91),vec3(1.54,1.36,1.64),smoothstep(-.39,.97,band));
		pigment*=.92+.059*sin(.95*strata)+.047*sin(2.61*strata);
		vec4 drift=texture(joints,pos.xz*vec2(.0057,.0024)+vec2(.416,.739));
		float ripple=drift.r*2.-1.;
		float outer=edge+4.4*sin(.027*pos.z)+5.3*variation+ripple*10.;
		float wash=1.-smoothstep(7.,17.,outer);
		float bank=smoothstep(.08,.48,drift.r)*smoothstep(.1,.86,fy.r);
		float gravel=smoothstep(.2,.42,fines.r+fleck*.37);
		float channel2=abs(channel+14.*sin(.0141*pos.z)+12.2*ripple-15.);
		float bar=(1.-smoothstep(1.,9.,channel2))*smoothstep(.1,.41,fy.r);
		vec3 silt=weathered*mix(vec3(.98,.65,.49),vec3(1.26,.97,.87),bank);
		vec3 bed=weathered*mix(vec3(.53,.53,.59),vec3(.98,.96,1.16),gravel);
		silt=mix(silt,bed,clamp(wash*.86+bar*.75,0.,1.));
		silt*=.91+.18*fy.r+.19*ripple;
		// The service tracks are baked into the valley surface. The low gravel
		// verge and the ruts draw continuously around every bend without coplanar
		// road meshes. The yard is keyed to the same station survey as the tanks.
		float ux=abs(UV.x);
		float road=ux-65.6;
		float aa=clamp(fwidth(road),.018,.95);
		if(ux>52.&&ux<110.){
			float block_id=floor(-pos.z/1110.);
			float plant=block_id*1110.+535.+sin(block_id*410.7+station_phase)*157.;
			float dz=-pos.z-plant;
			float station_side=1.-2.*mod(block_id,2.);
			float entrance=(1.-smoothstep(4.2,7.,abs(dz-67.)))*step(65.,ux)*step(ux,84.);
			float yard=(1.-smoothstep(13.,16.,abs(ux-83.)+2.*ripple))*(1.-smoothstep(97.,105.,abs(dz+13.)));
			float service=step(0.,station_side*UV.x)*max(entrance,yard);
			float paving=1.-smoothstep(2.9-aa,3.5+aa,abs(road)+.31*ripple+.34*(fy.b-.5));
			float verge=1.-smoothstep(3.6,5.5,abs(road)+ripple);
			float tracks=1.-smoothstep(.25,.74+aa,abs(abs(abs(road)-1.54)-.86));
			float road_dust=smoothstep(.1,.53,.23+drift.r*.35+ripple*.3+ridge*.56);
			vec3 pad=weathered*vec3(.71,.67,.79)*(.92+.25*fy.r);
			vec3 tar=vec3(.068,.064,.059)*(.85+.56*dust.r+fleck*.46);
			tar=mix(tar,pad,.08+.48*road_dust)*(.88+.16*tracks);
			silt=mix(silt,pad,max(verge,service)*.85);
			float edge_line=1.-smoothstep(.055,.105+aa,abs(abs(road)-2.94));
			float middle=(1.-smoothstep(.065,.105+aa,abs(road)))*step(.6,fract(-pos.z*.077));
			tar+=vec3(.32,.27,.195)*(edge_line+middle)*(1.-road_dust*.66)*(1.-service)*(1.-smoothstep(.1,.58,aa));
			silt=mix(silt,tar,paving);
		}
		paint=mix(stone*pigment,silt,apron*.96);
	} else if(region==2){
		float deposit=clamp((pos.y-100.)*.00052,-.06,.24);
		float wind=.08*sin(.023*pos.z+pos.x*.015)+.39*ridge+.09*cracks;
		float snow=smoothstep(.39,.632,n.y+deposit+wind+variation*.87+fleck*.72);
		snow=max(snow,smoothstep(.92,.99,n.y));
		// Lift the near-black scanner response into the range of blue slate.
		vec3 schist=vec3(.116,.145,.186)*sqrt(max(stone.r*39.,.005));
		schist*=.97+.48*ridge-.32*cracks;
		float snow_grain=clamp((weathered.r-.25)*1.52,-.32,.34);
		vec3 ice=vec3(.673,.745,.82)+snow_grain*vec3(.91,.83,.72);
		float frozen=1.-smoothstep(4.3,9.3,edge+1.9*sin(.043*pos.z)+7.*variation);
		float crust=smoothstep(.16,.38,dust.r+fleck*.56);
		ice=mix(ice,vec3(.196,.361,.478)*(.84+.48*crust),frozen*(.73-.41*crust));
		paint=mix(schist,ice,snow);
		spec=mix(.27,.36,snow);
		roughness=mix(.82,.61,snow)-frozen*snow*.16;
		cover=snow;
	} else {
		float grass=smoothstep(.56,.91,n.y+variation*.56+fleck*.37+ridge*.31)*smoothstep(4.,17.,pos.y);
		float wet=1.-smoothstep(.24,4.4,pos.y+fleck*2.);
		float value=dot(stone,vec3(.34,.46,.2));
		vec3 basalt=mix(value*vec3(.83,.95,1.),stone*vec3(.76,.99,1.56),.27);
		vec3 moss=weathered*vec3(.39,.77,1.68);
		paint=mix(basalt,moss,grass*.91)*mix(1.,.43,wet);
		roughness=mix(.89,.37,wet);
		spec=mix(.24,.39,wet);
		cover=grass;
	}
	// Distant slopes need features wider than a single rock scan.
	float shoulder=smoothstep(2150.,3450.,abs(pos.x));
	if(shoulder>0.0){
		vec3 strata=texture(joints,pos.xz*.00036+vec2(.33,.18)).rgb;
		float drainage=texture(joints,pos.xz*.0015+strata.gb*.11).r;
		float exposure=clamp(.52*strata.r+.34*drainage+.14*strata.g,0.,1.);
		vec3 tint=mix(vec3(.59,.62,.64),vec3(1.2,1.13,1.04),smoothstep(.23,.74,exposure));
		paint*=mix(vec3(1.),tint,shoulder);
	}
	ALBEDO=terrain_albedo(paint*mix(.63,1.,UV.y));
	if(range<640.){
		vec2 a=texture(detail,q.zy).rg*2.-1.;
		vec2 b=texture(detail,q.xz).rg*2.-1.;
		vec2 c=texture(detail,q.xy).rg*2.-1.;
		vec3 g=vec3(0.,a.y,a.x)*w.x+vec3(b.x,0.,-b.y)*w.y+vec3(c.x,c.y,0.)*w.z;
		vec2 ground=(region==1?sample_scatter(floor_bump,uv).rg:texture(floor_bump,uv).rg)*2.-1.;
		if(region==1)ground=mat2(vec2(.915,.403),vec2(-.403,.915))*ground;
		float softness=region==2?.44:(region==0?.32:.28);
		vec3 detail_n=mix(g*.76,vec3(ground.x,0.,-ground.y)*softness,cover);
		float fade=1.-smoothstep(140.,640.,range);
		n=normalize(n+fade*(detail_n-n*dot(n,detail_n)));
	}
	if(!economy)n=normalize(n-.6*(relief-n*dot(n,relief))*(1.-smoothstep(290.,1040.,range)));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	ROUGHNESS=roughness;
	SPECULAR=spec;
}
