shader_type spatial;
render_mode cull_disabled;
// Forma solids are packed into motion groups. UV stores roughness and lamp
// membership. UV2 stores the first visible grade and the actuator index.
uniform float grade = 1.;
uniform vec4 finish : source_color = vec4(.23,.31,.4,1.);
uniform vec4 accent : source_color = vec4(.21,.9,1.,1.);
uniform vec4 motion = vec4(0.,0.,0.,0.); // actuator, pitch, lamp scan, energized
uniform float isolate = 0.;
uniform float start = 0.;
uniform int spindle = 0;
uniform bool preview = false;
varying vec3 local;
varying float lamp;
varying float step_id;
varying float part_enabled;
varying float coat;
varying vec3 paint;
varying float metal;

mat2 turn(float a) {
	float c=cos(a), s=sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}

void vertex(){
	float lv=floor(UV2.x*8.+.5);
	float id=floor(UV2.y*16.+.5);
	part_enabled=step(lv,grade+.001);
	lamp=UV.y;
	step_id=(id>=8.)? .25*(id-8.) : (.45-VERTEX.z*.58);
	metal=COLOR.a;
	coat=UV.x;
	paint=COLOR.rgb;
	if(part_enabled<.5) VERTEX=vec3(0.);
	else if(id==1.){
		// Independent variable-camber blades.
		float c=(UV2.x*8.-lv)/.45;
		mat2 m=turn(motion.x*.22);
		VERTEX.yz=m*(VERTEX.yz-vec2(.16,c))+vec2(.16,c);
		NORMAL.yz=m*NORMAL.yz;
	}else if(id==2. || id==12.){
		// Variable-area nozzle petals remain on their common gimbal.
		if(id==12.){
			vec2 radial=normalize(VERTEX.xy-vec2(0.,.205));
			float s=smoothstep(.348,.465,VERTEX.z);
			VERTEX.xy+=radial*s*(.021*motion.x-.012);
		}
		mat2 m=turn(motion.y*.39);
		VERTEX.yz=m*(VERTEX.yz-vec2(.2,.067))+vec2(.2,.067);
		NORMAL.yz=m*NORMAL.yz;
	}else if(id==6. && spindle!=0){
		float z=spindle==1 ? .204 : sign(VERTEX.z)*.204;
		mat2 m=turn(motion.z*9.);
		VERTEX.xz=m*(VERTEX.xz-vec2(0.,z))+vec2(0.,z);
		NORMAL.xz=m*NORMAL.xz;
	}else if(id==7.){
		VERTEX.z+=motion.x*.043;
	}else if(id==13.){
		float side=sign(VERTEX.x);
		vec2 axle=vec2(.128*side,.296);
		mat2 m=turn(side*motion.x*.66);
		VERTEX.xy=m*(VERTEX.xy-axle)+axle;
		NORMAL.xy=m*NORMAL.xy;
	}else if(id==14.){
		VERTEX.z-=motion.x*.039;
	}else if(id==15.){
		VERTEX.y+=.018*motion.x;
		mat2 m=turn(motion.y*.32);
		VERTEX.yz=m*(VERTEX.yz-vec2(.307,-.254))+vec2(.307,-.254);
		NORMAL.yz=m*NORMAL.yz;
	}
	local=VERTEX;
}

void fragment(){
	if(part_enabled<.5 || (isolate>.001 && local.x>.42-.49*isolate)) discard;
	float scan=smoothstep(step_id,step_id+.1,motion.w*1.12);
	float alloy=step(.24,metal)*step(paint.r,.058)*step(.032,paint.b);
	vec3 base=mix(paint,finish.rgb,alloy*.56);
	float cut=1.-smoothstep(.0,.004,abs(local.x-(.42-.49*isolate)));
	float grain=sin(local.z*1435.+sin(local.x*420.))*.023;
	ALBEDO=base*(1.+grain);
	METALLIC=metal;
	ROUGHNESS=clamp(coat+grain,.12,.83);
	SPECULAR=.46;
	float pulse=.85+.15*cos(motion.z*4.+local.z*12.);
	EMISSION=mix(paint,accent.rgb,.53)*lamp*(.035+scan*(1.7+start*2.7)*pulse);
	if(!FRONT_FACING){
		ALBEDO=vec3(.027,.058,.088);
		ROUGHNESS=.6;
	}
	if(isolate>.001) EMISSION+=accent.rgb*cut*.86;
	if(preview) {
		float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
		float trace=step(.88,fract(local.z*49.+motion.z));
		if(trace<.5 && rim<.21 && fract((FRAGCOORD.x+FRAGCOORD.y)*.25)<.8) discard;
		ALBEDO*=.18;
		EMISSION=accent.rgb*(.13+rim*1.26+trace*.52);
	}
}
