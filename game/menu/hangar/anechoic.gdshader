shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,shadows_disabled,depth_draw_never,fog_disabled;
uniform float phase;
uniform float strength;
uniform float attenuation;
uniform float angle;
uniform float power;
uniform float coating;
uniform float grade;
varying float edge;
varying float kind;
varying float descent;
varying float feature;
varying float energy;
void vertex(){
	kind=UV.y;
	edge=UV.x*2.-1.;
	descent=0.;
	feature=VERTEX.z;
	energy=1.;
	vec3 p=VERTEX;
	if(kind>1.5){
		descent=pow(clamp(-p.y/2.55,0.,1.),1.8);
		VERTEX=vec3(p.x,p.y,p.z+(.5-phase)*.45);
	} else {
		bool incoming=kind<.5;
		// Orthogonal beam coordinates at the sampled rib, positive Y up.
		vec3 azimuth=vec3(sin(angle),0.,-cos(angle));
		vec3 ray=normalize((incoming?azimuth:-azimuth)+vec3(0.,.78,0.));
		vec3 across=vec3(cos(angle),0.,sin(angle));
		vec3 vertical=cross(across,ray);
		float transmitted=1.-attenuation;
		float extent=incoming ? 6.28 : (2.07+3.58*sqrt(transmitted));
		float width=incoming ? .827 : (.53+.39*transmitted);
		if(feature<2.5) {
			// Curved wave fronts converge on the sample. The yellow return
			// begins at contact, with less power and a narrower aperture.
			float elapsed=fract(phase+.067*feature);
			float cycle=incoming ? elapsed*1.94 : (elapsed-.516)*2.066;
			float t=clamp(incoming ? 1.-cycle : cycle,0.,1.);
			energy=smoothstep(.0,.107,t)*(1.-smoothstep(.72,1.,t))*(1.-feature*.203);
			float dist=t*extent;
			float lateral=p.x*width*(1.+.124*dist);
			float bend=.333*lateral*lateral;
			VERTEX=ray*(dist-bend)+across*lateral+vertical*p.y*(feature<.5?.061:.036);
		} else {
			float t=UV.x;
			float dist=extent*t;
			float h=feature<4.5 ? (feature<3.5?-1.:1.)*width*(1.+.124*dist) : 0.;
			bool grid=feature>4.5;
			float stroke=grid ? .132 : .016;
			energy=(1.-smoothstep(.735,1.,t))*smoothstep(.057,.176,t);
			VERTEX=ray*dist+across*h+vertical*p.y*stroke;
			descent=p.y;
		}
		energy*=incoming ? 1. : min(1.,1.18*sqrt(transmitted))*smoothstep(.283,.446,power);
	}
}
void fragment(){
	vec3 colour=kind<.5 ? vec3(.081,.78,1.31) : vec3(1.541,.749,.173);
	float alpha=0.;
	if(kind>1.5){
		float grain=sin(84.*descent-54.*TIME+17.*edge);
		float mist=(1.-smoothstep(.0,1.,abs(edge)))*(1.-smoothstep(.45,1.,descent));
		alpha=mist*coating*(.86+.14*grain)*.32;
		colour=vec3(.52,.91,.88);
	} else if(feature<2.5) {
		float shape=1.-smoothstep(.58,1.,abs(edge));
		alpha=energy*shape*.9*strength;
		colour+=vec3(.225,.27,.283)*(1.-abs(edge));
	} else if(feature<4.5) {
		float dash=1.-smoothstep(.39,.46,abs(fract(UV.x*16.)-.5));
		alpha=energy*dash*.367*strength;
	} else {
		// Subdivision marks on the measurement axis. The final layer
		// resolves both polarisations in the narrower receive window.
		float ruler=kind<.5 ? 15. : 11.;
		float mark=abs(fract(UV.x*ruler)-.5);
		float major=(1.-smoothstep(.0,.065,mark));
		float probe=(1.-smoothstep(.0,.024,abs(fract(UV.x*ruler*2.)-.5)))*step(.997,grade);
		float trace=1.-smoothstep(.047,.121,abs(descent));
		float fine=1.-smoothstep(.16,.26,abs(descent));
		alpha=energy*(.235*trace+(.72*major+.63*probe*fine))*strength;
	}
	ALBEDO=colour;
	ALPHA=clamp(alpha,0.,1.);
}
