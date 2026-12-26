shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://menu/hangar/engine_trace.gdshaderinc"

uniform float wet = 0.;
uniform float overload = 0.;
uniform float stability = 0.;
uniform float pitch_m = 1.13;
uniform float suppression = 0.;
uniform bool economy = false;
uniform vec4 plume_color : source_color = vec4(1.,1.,1.,0.);

void fragment() {
	vec3 dir = normalize(at_exit-origin);
	vec2 interval = trace_interval(dir,SCREEN_UV,INV_PROJECTION_MATRIX);
	float distance_m = interval.y-interval.x;
	if (distance_m<=.001 || run<=.002) discard;
	vec3 first = origin+dir*interval.x;
	// Clip against the physical stream before any noise fetches. The eight
	// corners of the rectangular proxy are empty, especially at dry power.
	vec2 a = first.xy/shape;
	vec2 b = dir.xy/shape;
	float c = dot(a,a)-1.2544*aperture*aperture;
	float slope = dot(b,b);
	if (slope>.00001) {
		float alignment = dot(a,b);
		float disc = alignment*alignment-slope*c;
		if (disc<=.0) discard;
		float delta = sqrt(disc);
		float begin = max(.0,(-alignment-delta)/slope);
		float end = min(distance_m,(-alignment+delta)/slope);
		if (end<=begin) discard;
		first += dir*begin;
		distance_m = end-begin;
	} else if (c>.0) {
		discard;
	}
	vec4 column = vec4(0.);
	float pilot = 0.;
	float exhaust = 0.;
	float wave = phase*17.53+noise_seed;
	float flow = 1.-.39*stability+.32*overload;
	float spark = smoothstep(.02,.19,run);
	float pitch = pitch_m*(1.+(.008+.011*overload)*sin(wave)*flow);
	int count = economy ? 10 : (abs(dir.z)>.82 ? 34 : 22);
	float step_m = distance_m/float(count);
	float first_disk = .813;
	float compression = 0.;
	float stream = 0.;
	float filament=0.;
	// Two oblique noise sections advect independently across the radial
	// shear layer. Neither the core nor the shocks are billboard surfaces.
	for (int i=0; i<count; i++) {
		vec3 p = first+dir*((float(i)+.5)*step_m);
		float f = clamp(p.z/span_z,0.,1.);
		float station = p.z/pitch-first_disk;
		float theta = 6.2831853*station;
		vec2 sample_a = vec2(p.x+.26*p.y,p.z*.45+p.y*.4)*.157+vec2(noise_seed,-phase*.67);
		vec2 sample_b = vec2(p.y-p.x*.475,p.z*.411-p.x*.36)*.213+vec2(.219,-phase*.91);
		vec2 curl = vec2(textureLod(field,sample_a,1.38).r,textureLod(field,sample_b,1.02).r)-.5;
		vec2 center = (.018+.13*f)*curl*flow+.012*vec2(sin(wave-f*17.),cos(wave*1.28-f*10.))*f;
		float shock = cos(theta);
		float radial = length((p.xy-center)/shape)/max(.06,aperture);
		// The expansion fan lives *inside* a continuous stream. Modulating the
		// full envelope by the cell frequency would turn the plume into beads.
		float local_r = .838-.029*shock*wet-.219*f+curl.x*(.047+.142*f)*flow;
		float r = radial/max(.12,local_r);
		float burn = smoothstep(.0,.092,p.z)*(1.-smoothstep(.59,.997,f))*(1.-.37*f);
		float envelope = 1.-smoothstep(.37,1.02+.15*f,r);
		float axial = exp(-9.86*radial*radial)*(.939+.265*wet*shock);
		float pressure = smoothstep(.066,.731,run);
		float core_radius = .211+.063*shock*wet-.089*f+.024*curl.x*flow;
		float speed = (1.-smoothstep(.1,.88,f))*(.77+.31*pressure);
		float tube = radial/max(.103,core_radius);
		compression += (1.-smoothstep(.21,1.165,tube))*burn*speed*step_m*(.43+.69*wet);
		// Bright streaks from the annular flame holders survive the first
		// expansion. Mix shear noise around, not across, the flow axis.
		float branch = radial-.412+.041*shock-.017*curl.y;
		float vein = sin(p.y*27.+p.x*18.+curl.x*2.+phase*12.7);
		// Flow-axis striations resolve the gap between the annular flame
		// holders and the hot central streak. Vary stream width, not opacity.
		float slot=atan(p.y/shape.y,p.x/shape.x+.00001)*13.+p.z*.652;
		float seed=sin(slot+curl.y*1.67+sin(phase*3.6)*.175);
		float delta_r=branch+.029*seed+.094*f;
		filament+=exp(-2440.*delta_r*delta_r)*burn*speed*step_m*(.32+.68*seed*seed);
		stream += exp(-294.*branch*branch)*burn*speed*step_m*(.76+.19*vein+.15*curl.x);
		exhaust += exp(-5.6*radial*radial-2.93*f)*burn*step_m*(.84+.21*curl.y);
		float shell = exp(-111.*(r-.759)*(r-.759));
		float crossing = abs(fract(station+.5)-.5)*2.;
		float diagonal = radial-(.062+.484*crossing)*(1.-.22*f);
		float cones = exp(-341.*diagonal*diagonal)*wet*(1.-.38*f);
		float streak = 1.+.29*curl.y+.082*sin(57.*radial+12.*curl.x-2.7*p.z);
		column += vec4(envelope,axial,shell,cones)*burn*streak*step_m;
		pilot += exp(-5.9*radial*radial-1.34*p.z*p.z)*burn*step_m;
	}
	// Bound each optical depth separately. Head-on, the path can be several
	// times longer than in profile; it must stay chromatic even in that case.
	vec4 layer = vec4(1.)-exp(-column*vec4(1.15,3.14,1.54,3.826));
	float coverage = dot(layer,vec4(.261,.445,.082,.25))*(.51+.49*run);
	vec3 gas = vec3(.035,.063,.317)+vec3(.148,.308,.775)*layer.y;
	gas += vec3(.059,.052,.361)*layer.z+vec3(.086,.318,.977)*layer.w;
	float periphery=1.-exp(-stream*4.84);
	float runners=1.-exp(-filament*11.2);
	gas+=vec3(.082,.132,.365)*periphery*wet+vec3(.214,.491,.828)*runners;
	coverage+=(1.-coverage)*.313*runners;
	float dye = plume_color.a*(.83-.46*layer.y);
	gas = mix(gas,plume_color.rgb*gas.b,dye);
	// The hot gas is continuous from the lip to the last shock. A
	// pale amber inner stream cools into a blue-violet mixing layer.
	float core_depth = 1.-exp(-2.83*exhaust);
	gas += vec3(.824,.419,.077)*core_depth*(.32+.68*wet);
	gas = mix(gas,vec3(2.16,.941,.192),1.-exp(-2.17*pilot));
	float cell=1.-exp(-compression*3.02);
	gas+=vec3(1.016,.621,.188)*cell*(1.-.44*plume_color.a);
	coverage+=(1.-coverage)*(.381*cell+.171*periphery*wet);
	coverage += (1.-coverage)*.472*core_depth;
	// Project each compression disk into the ray's anisotropic metric.
	// This resolves fine annuli head-on without hundreds of march steps.
	vec3 shocks = vec3(0.);
	vec3 metric = vec3(1./(shape*shape),12.);
	float inv_scale = 1./dot(dir*metric,dir);
	vec3 center_metric = vec3(1./(shape*shape),.039);
	float inv_center = 1./dot(dir*center_metric,dir);
	for (int i=0; i<6; i++) {
		float z = (first_disk+float(i))*pitch;
		if (z>=span_z || wet<=.001) break;
		float f = z/span_z;
		vec3 to_cell = vec3(0.,0.,z)-first;
		float target = clamp(dot(to_cell*metric,dir)*inv_scale,0.,distance_m);
		vec3 d = dir*target-to_cell;
		float radius = aperture*(.331-.131*f)*(1.+.066*sin(phase*20.5+float(i)*5.3));
		// Reproject onto the near side of the annulus at grazing angles.
		// Otherwise its edge-on silhouette degenerates into two dots.
		if (abs(dir.z)<.38) {
			vec3 rim = to_cell+vec3(radius*shape*normalize(d.xy/shape+vec2(.00001)),0.);
			target = clamp(dot(rim*metric,dir)*inv_scale,0.,distance_m);
			d = dir*target-to_cell;
		}
		float edge = length(d.xy/shape)-radius;
		float ring = exp(-679.*edge*edge-113.*d.z*d.z);
		ring *= .785+.213*sin(11.*d.x+34.*d.y+phase*15.);
		float axial_hit = clamp(dot(to_cell*center_metric,dir)*inv_center,0.,distance_m);
		vec3 core = dir*axial_hit-to_cell;
		float waist = length(core.xy/shape);
		float disk = exp(-89.*(dot(core*center_metric,core)+.175*abs(core.z)*waist));
		float keep = wet*(1.-smoothstep(.27,.943,f))*(1.-.545*pow(abs(dir.z),6.));
		shocks = max(shocks,vec3(ring,disk,disk*(1.-smoothstep(.13,.69,f)))*keep);
	}
	vec3 ring_light = mix(vec3(.21,.89,2.03),plume_color.rgb*1.16+vec3(.17),plume_color.a*.91);
	gas = mix(gas,ring_light,.525*shocks.x);
	gas += ring_light*(.591*shocks.x+.327*shocks.y);
	gas = mix(gas,vec3(3.473,1.82,.774),.798*shocks.z);
	coverage += (1.-coverage)*(.581*shocks.x+.38*shocks.y);
	coverage = clamp(coverage*spark,0.,.926);
	if (coverage<.001) discard;
	ALBEDO = gas*(1.-.14*suppression);
	ALPHA = coverage*(1.-.27*suppression);
}
