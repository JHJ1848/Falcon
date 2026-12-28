shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 axis=vec3(0.,0.,1.);
uniform vec2 bounds=vec2(-6.,6.);
uniform float strength=0.;
uniform float charge=0.;
uniform float lock=-1.;
uniform float rf=0.;
uniform float response=0.;
uniform float wave=0.;
uniform float bearing=0.;
uniform vec3 sample_at=vec3(0.);
uniform bool laminate=false;
uniform int bay=0;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 here;
void vertex(){
	here=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float hair(float d,float r){
	float pix=max(.0001,fwidth(d));
	return clamp((r-abs(d))/pix+.5,0.,min(1.,2.*r/pix));
}
// Only the near side of a depth discontinuity belongs to the chosen assembly.
// This also picks up exposed internal voids, movable leaves and through-holes.
float contour(vec2 uv, vec2 pixel, mat4 invproj, float z){
	vec2 u=vec2(pixel.x,0.), v=vec2(0.,pixel.y);
	vec4 d=vec4(textureLod(depth_map,uv-u,0.).r,textureLod(depth_map,uv+u,0.).r,
		textureLod(depth_map,uv+v,0.).r,textureLod(depth_map,uv-v,0.).r);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0; // OpenGL clip space
#endif
	vec4 linear=1./(d*invproj[2].w+invproj[3].w);
	float jump=max(max(linear.x,linear.y),max(linear.z,linear.w))-z;
	return smoothstep(.0028*z,.011*z,jump);
}
void fragment(){
	float incidence=clamp(dot(normalize(NORMAL),VIEW),0.,1.);
	float grazing=pow(1.-incidence,3.85);
	float coordinate=bay==2 ? abs(here.x) : dot(here,axis);
	float station=(coordinate-bounds.x)/(bounds.y-bounds.x);
	// Selecting a coating still leaves the canopy and interior uncoloured.
	float edge=contour(SCREEN_UV,vec2(1.75)/VIEWPORT_SIZE,INV_PROJECTION_MATRIX,-VERTEX.z);
	float pulse=lock<0. ? 0. : smoothstep(.735,.81,lock)*(1.-smoothstep(.81,.994,lock));
	float t=lock<0. ? charge*(.65+.35*charge) : smoothstep(.745,.993,lock);
	float energize=lock>=0. ? .51*(1.-smoothstep(.81,1.,lock))+.46*pulse : smoothstep(0.,.13,charge);
	// The receiving pass traverses the exposed part in reverse, crossing
	// its datum at the exchange. The later forward pass verifies seating.
	float exchange = laminate ? 0. : smoothstep(.19,.38,lock)*(1.-smoothstep(.46,.69,lock));
	if (exchange>0.) {
		t=1.-smoothstep(.19,.65,lock);
		energize+=.26*exchange;
	}
	float dist=station-mix(-.04,1.04,t);
	float stroke=hair(dist,max(.002,min(.012,.98*fwidth(station))));
	float caliper=hair(abs(dist)-.023,.0016);
	float ruled=1.-smoothstep(.07,.4,abs(dist));
	float hot=exp(-abs(dist)*54.);
	float front=(.62+.38*t)*energize+pulse;
	vec3 point=here+.003;
	vec3 face=normalize(abs((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz));
	vec2 uv=face.y>.55 ? point.xz : (face.x>face.z ? point.zy : point.xy);
	uv.x+=uv.y*.32;
	vec2 cell=mod(uv+.095,.19)-.095;
	float lines=hair(min(abs(cell.x),abs(cell.y)),.0025);
	lines=max(lines,hair(abs(cell.x)-abs(cell.y),.0014)*.58);
	vec2 mask=mod(uv+.57,1.14)-.57;
	float mark=max(hair(mask.x,.006)*(1.-step(.059,abs(mask.y))),hair(mask.y,.006)*(1.-step(.055,abs(mask.x))));
	mark=max(mark,hair(length(mask)-.078,.004)*step(.012,min(abs(mask.x),abs(mask.y))));
	float wire=(lines*.39+mark*.86)*energize*(.26+.74*ruled);
	float rim=grazing*(.31*strength+.26*energize)
		+edge*min(1.,.72*strength+.55*energize+.25*pulse);
	float band=front*(stroke+.26*caliper+.37*hot);
	band+=exchange*(.47*mark+.29*caliper+.21*hot)*ruled;
	float select=clamp(rim+strength*.011+wire+band,0.,.94);
	vec3 tint=mix(vec3(.018,.52,.98),vec3(.38,1.42,1.95),
		clamp(.38*grazing+.39*edge+1.5*band+.36*pulse,0.,1.));
	if(laminate){
		// Measure on the real curved skin, in the same basis and at the same
		// contact time as the freestanding wave fronts.
		vec3 delta=here-sample_at;
		vec2 azimuth=vec2(sin(bearing),-cos(bearing));
		float a=dot(delta.xz,azimuth)+.78*delta.y;
		float b=dot(delta.xz,vec2(-azimuth.y,azimuth.x));
		float radius=length(vec3(a*.673,b,delta.y));
		float zone=1.-smoothstep(.57,2.04,radius);
		float stamp=hair(radius-.797,.012)+.47*hair(radius-.843,.009);
		float graduations=abs(fract(atan(b,a+.0001)*7.6394)-.5);
		stamp+=hair(radius-.898,.033)*hair(graduations,.05);
		float f=fract(wave+.605);
		float distance_m=radius-(f-.12)*5.7;
		float absorbed=exp(-abs(distance_m)*3.86)*smoothstep(.005,.165,f)*(1.-smoothstep(.3,.83,f));
		float specular=exp(-abs(distance_m)*13.4)*(1.-response)*(1.-smoothstep(.51,.88,f));
		float scatter=hair(mod(radius+.086,.172)-.086,.01)*absorbed;
		float contact=exp(-.634*radius*radius-43.*(f-.126)*(f-.126));
		float current=hair(length(cell)-.052,.009)*zone;
		float echo=rf*(.66*stamp+zone*.05+(.25+.37*response)*absorbed+scatter*.38+current*(.56*absorbed+.24)+.29*contact);
		float sweep=dot(here.xz,azimuth);
		float rate=mod(wave+.516,1.);
		float peak=exp(-abs(sweep-mix(-10.,10.,rate))*1.5)*(1.-smoothstep(.85,1.,rate))*smoothstep(.0,.15,rate);
		float film=exp(-abs(here.z-mix(-11.,8.,smoothstep(.26,.82,lock)))*3.);
		float shade=lock>=0. ? film*(1.-smoothstep(.82,.96,lock)) : 0.;
		select+=echo+rf*(.25*peak+incidence*.022+specular*.75)+shade*.63;
		tint=mix(tint,vec3(.078,.822,.86),clamp(rf*.55+shade+echo,0.,1.));
		tint=mix(tint,vec3(1.36,.65,.146),rf*clamp(2.1*specular+.6*contact*(1.-response),0.,1.));
	}
	ALBEDO=tint;
	ALPHA=clamp(select,0.,1.);
}
