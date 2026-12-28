shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

uniform sampler3D flow : repeat_enable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 emitter;
uniform bool economy = false;
varying flat vec3 local_eye;
varying flat vec4 parcel;
varying vec3 entry;
varying flat vec3 vertical;

void vertex() {
	vec3 delta = CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	float distance_m = max(0.001,length(delta));
	float emitter_distance = max(0.01,length(CAMERA_POSITION_WORLD-emitter));
	float width = length(MODEL_MATRIX[0].xyz);
	float span = length(MODEL_MATRIX[2].xyz);
	// A packet that would engulf the chase camera contributes almost no soot.
	// This is view-dependent attenuation, not a change to the recorded trail.
	float chase = smoothstep(0.64,0.99,abs(dot(axis,delta/distance_m)));
	float guard = smoothstep(max(2.1,span*1.15),max(6.0,span*2.3),distance_m)
			*smoothstep(0.23,0.7,distance_m/emitter_distance);
	parcel = INSTANCE_CUSTOM;
	parcel.g *= guard*mix(1.0,0.66,chase);
	// The model has three orthogonal, independently scaled columns.
	local_eye = (delta*mat3(MODEL_MATRIX))/max(vec3(0.000001),vec3(width*width,width*width,span*span));
	vertical = (vec3(0.0,1.0,0.0)*mat3(MODEL_MATRIX))/max(vec3(0.000001),vec3(width,width,span));
	if (parcel.g < 0.001) {
		VERTEX = vec3(0.0);
	}
	entry = VERTEX;
}

void fragment() {
	// Trace an ellipsoid, clipped to the depth of the airframe or terrain.
	vec3 ray = normalize(entry-local_eye);
	float mid = -dot(local_eye,ray);
	vec3 nearest = local_eye+mid*ray;
	float chord2 = 1.0-dot(nearest,nearest);
	if (chord2<=0.0) {discard;}
	float chord = sqrt(chord2);
	float front = max(0.0,mid-chord);
	float back = mid+chord;
	if (!economy) {
		float raw = textureLod(scene_depth,SCREEN_UV,0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		raw = raw * 2.0 - 1.0; // OpenGL clip space
#endif
		vec4 hit = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,raw,1.0);
		float metres = length((MODEL_MATRIX*vec4(ray,0.0)).xyz);
		back = min(back,length(hit.xyz)/max(hit.w*metres,0.000001));
	}
	if (back<=front) {discard;}
	float age = parcel.r;
	float warmth = parcel.b;
	float seed = parcel.a;
	int samples = economy ? 1 : 3;
	float step_length = (back-front)/float(samples);
	vec3 drift = vec3(seed,seed*2.21-age*0.21,age*0.39+seed*0.63);
	float thickness = 0.0;
	vec3 colour = vec3(0.0);
	for (int i=0; i<samples; i++) {
		vec3 p = local_eye+ray*(front+(float(i)+0.5)*step_length);
		vec3 uv = p*vec3(0.315,0.315,0.394)+drift;
		float large = textureLod(flow,uv,0.0).r-0.5;
		float small = textureLod(flow,uv.yzx*2.41+vec3(0.3*large,-age*0.21,0.29*large),0.0).r-0.5;
		float roll = 0.83*large+0.46*small;
		if (!economy) {
			roll += 0.144*(textureLod(flow,uv.zxy*5.4+vec3(roll,0.0,age*0.62),0.0).r-0.5);
		}
		float r = length(p);
		float dust = smoothstep(-0.147,0.294,0.644-r+roll)*(1.0-smoothstep(0.79,1.0,r));
		float sunlight = clamp(0.34+0.37*dot(p,vertical)+roll*0.37+age*0.22,0.0,1.0);
		vec3 tint = mix(vec3(0.0046,0.0044,0.0052),vec3(0.038,0.037,0.043),sunlight*sunlight);
		float flash = warmth*smoothstep(0.17,0.74,0.75-r+1.3*roll);
		// Dirty amber blowback is local to an individual misfire.
		tint += vec3(0.38,0.074,0.014)*flash+vec3(3.1,0.592,0.059)*flash*flash;
		colour += dust*tint;
		thickness += dust;
	}
	ALBEDO = colour/max(thickness,0.0001);
	ALPHA = min(0.606,1.0-exp(-1.74*step_length*thickness*parcel.g));
}
