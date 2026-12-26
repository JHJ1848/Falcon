shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform bool sheet;
uniform bool vertical;
uniform int airframe;
uniform int tier;
uniform float side;
uniform float force;
uniform float deflect;
uniform float phase;
uniform float gain;
uniform sampler2D field : filter_linear_mipmap, repeat_enable;
varying float lane;
varying float loft;
varying vec3 coord;

void vertex(){
	float u=UV.x;
	float v=UV.y;
	loft=0.;
	lane=0.;
	if(sheet){
		// The convex envelope follows the pressure drop at the shoulder.
		// Each isobar arches by a different amount as the wing bends.
		float arch=max(0.,sin(u*3.14159)*sin(v*3.14159));
		float ripple=sin(11.*u+6.*v-phase*3.)*.021+cos(24.*u+phase*2.)*.017;
		VERTEX.y+=.012+arch*gain*(.094+ripple+UV2.x*(.14+.135*force));
		loft=arch;
		lane=UV2.x;
		coord=VERTEX;
	}else{
		// Four rotating filaments around a tight core, and a diffuse envelope.
		// Compute the local ribbon width perpendicular to the actual vortex
		// tangent and the eye ray so that a top or rear view still has depth.
		lane=VERTEX.x;
		float age=u*mix(2.61,5.12,force);
		float twist=airframe==1?3.54:(airframe==2?2.66:3.18);
		float roll=side*(age*twist-phase*5.79)+lane*1.571;
		float spread=(.035+.265*u)*smoothstep(-.101,.36,u);
		spread*=lane>3.5?.032:.87+.14*sin(age*1.68+lane);
		float steady=1.-float(tier-1)*.072;
		vec2 axis=vec2(.061*u*side,-.108*u*u)*age;
		axis+=(vertical?vec2(deflect,.038):vec2(.014,deflect))*(1.-exp(-age))*1.06;
		axis+=vec2(sin(4.*age-phase*4.),sin(5.*age-phase*5.))*u*.044*steady;
		vec2 spin=vec2(cos(roll),sin(roll))*spread;
		vec3 core=vec3(axis+spin,age);
		vec3 tangent=vec3(-spin.y*side*twist,spin.x*side*twist,1.);
		vec3 eye=(inverse(MODEL_MATRIX)*INV_VIEW_MATRIX[3]).xyz-core;
		vec3 right=cross(tangent,eye);
		right*=inversesqrt(max(dot(right,right),.00001));
		float width=lane>4.5?.149+.533*u:(lane>3.5?.057+.158*u:.029+.095*u);
		VERTEX=core+right*v*width;
		coord=core;
	}
}

void fragment(){
	float u=UV.x;
	float v=UV.y;
	float opacity;
	float lit=1.;
	if(sheet){
		// Break up the vapour with large eddies feeding smaller shear ripples.
		vec2 q=vec2(coord.x*.417+.043*lane,coord.z*.19-phase*.285+lane*.056);
		float billow=texture(field,q).r;
		float mist=texture(field,q*vec2(3.34,2.17)+billow*.21+vec2(0.,phase*.069)).r;
		float density=clamp(1.69*billow+.76*mist-.61,.025,1.);
		float fall=1.-smoothstep(.33,.96,v+.155*(mist-.5));
		opacity=loft*fall*density*(.219-.033*lane);
		lit=.91+.37*lane-.29*billow;
	}else{
		float fade=smoothstep(.0,.046,u)*(1.-smoothstep(.245,1.,u));
		float noise=texture(field,vec2(coord.z*.368-.88*phase,.17*v+lane*.418)).r;
		float fragments=smoothstep(.11,.68,noise);
		float strand=mix(1.,.342+.708*fragments,smoothstep(.035,.81,u));
		float density=lane>4.5?.193:(lane>3.5?.547:.36);
		float r=v+clamp(noise-.5,-.31,.31)*u*.51;
		opacity=density*exp(-4.77*r*r)*fade*strand;
		lit=.822+.311*fragments;
	}
	ALBEDO=mix(vec3(.393,.556,.63),vec3(.79,.879,.961),force)*lit;
	ALPHA=opacity*gain;
}
