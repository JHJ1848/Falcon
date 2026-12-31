shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
#include "res://impact/fuel.gdshaderinc"

// The closed proxy is seen from outside, inside and above the layer. Clip
// to the actual mountain / wing depth before accumulating optical depth.
uniform vec3 lighting;
uniform vec3 high_tint;
uniform vec3 low_tint;
uniform float daylight;
uniform int count=8;
uniform vec3 advection;
uniform float humidity;
varying vec3 camera;
varying vec3 boundary;

void vertex() {
	camera = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
	boundary = VERTEX;
}

void fragment(){
	vec3 ray = normalize(boundary-camera);
	float axis = -dot(camera,ray);
	vec3 perp = camera+ray*axis;
	float rr = 1.-dot(perp,perp);
	if(rr<=0.) {discard;}
	float r = sqrt(rr);
	vec3 metres = (MODEL_MATRIX*vec4(ray,0.)).xyz;
	float span = length(metres);
	float near_t = max(axis-r,4./span);
	float clipped = min(axis+r,scene_distance(SCREEN_UV,INV_PROJECTION_MATRIX)/span);
	if(near_t>=clipped) {discard;}
	float d = (axis+r-near_t)/float(count);
	float k = near_t;
	float light = 0.;
	float remain = 1.;
	vec3 phase = fract(MODEL_MATRIX[3].xyz*.0047);
	for(int i=0;i<count;i++){
		float step_len = min(d,clipped-k);
		vec3 p = camera+ray*(k+.5*step_len);
		vec3 uv = p*vec3(.48,.204,.42)+phase+advection;
		float broad = eddy(uv);
		float billow = eddy(uv.zxy*2.91-vec3(.11,.39,.2)+broad*.14);
		float event = .63+.18*humidity+1.12*broad+.61*billow-length(p);
		float density = smoothstep(-.18,.19,event)*(1.-smoothstep(.64,1.,dot(p,p)));
		// Keep the four-step low-quality march translucent instead of turning
		// the unlit underside into a solid dark slab across the windscreen.
		float absorb = 1.-exp(-density*step_len*span*(.002+.0015*humidity));
		float rim = smoothstep(-.34,.69,p.y+.37*dot(p,lighting)-.51*event+.32*billow);
		light += remain*absorb*rim;
		remain *= 1.-absorb;
		k+=d;
		if(remain<.03 || k>=clipped) {break;}
	}
	float forward = pow(max(0.,dot(normalize(metres),lighting)),8.);
	ALBEDO = mix(low_tint,high_tint,clamp(light/max(.001,1.-remain),0.,1.));
	ALBEDO += vec3(1.,.9,.76)*daylight*forward*.24;
	ALPHA = (1.-remain)*(1.-smoothstep(1700.,3750.,near_t*span))*.74;
}
