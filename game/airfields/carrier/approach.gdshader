shader_type spatial;
render_mode unshaded, specular_disabled;

// Port and starboard paired marker lenses. Timing is passed in per instance,
// so a travelling approach pulse needs just one draw and no per-light nodes.
uniform float inbound = 0.;
varying vec4 lamp;
void vertex() {
	lamp = INSTANCE_CUSTOM;
	float view_distance = length((MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz);
	VERTEX.xz *= 1.+1.25*smoothstep(110.,470.,view_distance);
}
void fragment() {
	float step_z = mix(lamp.w,1.-lamp.w,inbound);
	float run = fract(step_z*5.5+TIME*1.06);
	float flash = smoothstep(.38,.965,run);
	ALBEDO = lamp.rgb*(1.78+flash*5.4);
}
