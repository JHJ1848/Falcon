shader_type spatial;
render_mode unshaded,blend_add,cull_back,depth_draw_never,shadows_disabled,fog_disabled;
uniform float power=0.;
uniform float stamp=0.;
uniform float seed=2.;
uniform bool budget=false;
uniform sampler2D turbulence : filter_linear_mipmap,repeat_enable;
varying vec3 localpos;
varying vec3 ray;

void vertex(){
	VERTEX.z=(VERTEX.z+3.5)*(.13+.87*power);
	localpos=VERTEX;
	ray=VERTEX-transpose(mat3(MODELVIEW_MATRIX))*(-MODELVIEW_MATRIX[3].xyz);
}

void fragment(){
	if (power<.055) discard;
	vec3 dir=normalize(ray);
	float len=7.*(.13+.87*power);
	vec3 far_bound=mix(vec3(-.88,-.88,0.), vec3(.88,.88,len),step(vec3(0.),dir));
	vec3 ends=abs(far_bound-localpos)/max(abs(dir),vec3(0.0001));
	float span=min(ends.x,min(ends.y,ends.z));
	int samples=budget?5:11;
	float stride=span/float(samples);
	vec3 sum=vec3(0.);
	// Swirling shear-layer eddies break up the edges. Concentrate emission
	// around the shock cells and let the hot stream diffuse downstream.
	for (int i=0; i<samples; i++) {
		vec3 p=localpos+dir*stride*(float(i)+.5);
		float f=clamp(p.z/len,0.,1.);
		float phase=p.z*3.94+sin(p.z*1.7)*.41+power*1.7;
		float cell=pow(max(0.,cos(phase)),3.);
		vec2 uv=p.xy*vec2(.189,.18)+vec2(-.65,.25)*f+vec2(stamp*.56,seed+stamp*.077);
		float noise=textureLod(turbulence,uv,1.6).r-.5;
		float r=length(p.xy+vec2(.9,-.52)*noise*(.08+.46*f));
		float rad=.50+.03*cos(phase-1.)+.10*f+noise*(.21+.50*f);
		float rim=1.-smoothstep(.05,1.,r/max(.1,rad));
		float core=exp(-r*r*(17.+cell*9.));
		float energy=pow(1.-f,1.78)*(.81+.80*noise);
		vec3 hue=mix(vec3(1.,.44,.115),vec3(.44,.45,.77),smoothstep(.02,.32,f));
		sum+=(hue*rim*.57+vec3(.84,.56,.311)*core*(cell*.84+.29))*energy;
	}
	ALBEDO=sum*stride;
	ALPHA=clamp(power*.72,0.,1.);
}