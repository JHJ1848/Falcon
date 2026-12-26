shader_type spatial;
render_mode unshaded,blend_add,cull_back,depth_draw_never,shadows_disabled,fog_disabled;
uniform float power=0.;
uniform float stamp=0.;
uniform float seed=2.;
uniform bool budget=false;
uniform vec4 plume_color : source_color = vec4(1.0,1.0,1.0,0.0);
uniform sampler2D turbulence : filter_linear_mipmap,repeat_enable;
varying vec3 localpos;
varying vec3 ray;

void vertex(){
	VERTEX.z=(VERTEX.z+4.5)*(.13+.87*power);
	localpos=VERTEX;
	ray=VERTEX-transpose(mat3(MODELVIEW_MATRIX))*(-MODELVIEW_MATRIX[3].xyz);
}

void fragment(){
	if (power<.055) discard;
	vec3 dir=normalize(ray);
	float len=9.*(.13+.87*power);
	vec3 far_bound=mix(vec3(-.88,-.88,0.), vec3(.88,.88,len),step(vec3(0.),dir));
	vec3 ends=abs(far_bound-localpos)/max(abs(dir),vec3(0.0001));
	float span=min(ends.x,min(ends.y,ends.z));
	int samples=budget?5:11;
	float stride=span/float(samples);
	vec3 sum=vec3(0.);
	float spacing=1.21+.49*power+.023*sin(stamp*14.+seed);
	float first=.47*spacing;
	float lit=smoothstep(.06,.47,power);
	// Swirling shear-layer eddies break up the edges. Concentrate emission
	// around the shock cells and let the hot stream diffuse downstream.
	for (int i=0; i<samples; i++) {
		vec3 p=localpos+dir*stride*(float(i)+.5);
		float f=clamp(p.z/len,0.,1.);
		float phase=(p.z-first)*6.283185/spacing;
		float cell=pow(max(0.,cos(phase)),3.);
		vec2 uv=p.xy*vec2(.189,.18)+vec2(-.65,.25)*f+vec2(stamp*.56,seed+stamp*.077);
		float noise=textureLod(turbulence,uv,1.6).r-.5;
		float r=length(p.xy+vec2(.9,-.52)*noise*(.06+.37*f));
		float rad=.50-.12*cos(phase)+.10*f+noise*(.16+.38*f);
		float rim=1.-smoothstep(.05,1.,r/max(.1,rad));
		float shell=exp(-115.*(r-rad*.78)*(r-rad*.78));
		float core=exp(-r*r*(17.+cell*9.));
		float energy=pow(1.-f,1.32)*(.86+.76*noise);
		vec3 hue=mix(vec3(1.,.39,.095),vec3(.32,.41,1.),smoothstep(.01,.31,f));
		sum+=(hue*(rim*.59+core*.41)+vec3(.18,.44,1.)*shell*.29*lit)*energy;
	}
	// Evaluate the thin compression disks analytically. A fixed sample
	// march alone skips entire rings when looking up the twin nozzles.
	vec3 shocks=vec3(0.);
	vec3 metric=vec3(1.,1.,9.);
	float projection=1./dot(dir*metric,dir);
	for(int i=0;i<5;i++){
		float z=first+float(i)*spacing;
		if(z>=len)break;
		float f=z/len;
		vec3 to_center=vec3(0.,0.,z)-localpos;
		float hit=clamp(dot(to_center*metric,dir)*projection,0.,span);
		vec3 d=dir*hit-to_center;
		float radius=.39-.13*f+.014*sin(stamp*22.+seed+float(i));
		float ring=length(d.xy)-radius;
		float halo=exp(-72.*(ring*ring+4.*d.z*d.z));
		float disk=exp(-dot(d*metric,d)*18.);
		float fade=lit*(1.-smoothstep(.40,1.,f))*(1.-.46*abs(dir.z));
		shocks+=(vec3(.43,.86,1.65)*halo+vec3(1.72,1.48,1.23)*disk)*fade;
	}
	// Keep the hottest cores incandescent. Only the cooler plume and
	// Mach-ring edges change hue; the stock map has zero tint.
	float tint=plume_color.a;
	float intensity=max(sum.r,max(sum.g,sum.b));
	sum=mix(sum,plume_color.rgb*intensity,tint*.87);
	vec3 halo_color=mix(plume_color.rgb,vec3(1.),.29);
	shocks=mix(shocks,halo_color*shocks.b,tint*.88*(1.-smoothstep(.1,1.7,shocks.r)));
	ALBEDO=sum*stride+shocks;
	ALPHA=clamp(power*.93,0.,1.);
}
