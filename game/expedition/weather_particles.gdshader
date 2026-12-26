shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
uniform vec3 drift;
uniform vec3 streak;
uniform vec3 tint;
uniform float density;
uniform float width;
varying float fade;

// Camera-relative lattice, world-relative flow. Wrap on a cube with a
// spherical fade at the boundary to avoid jumping particles during a turn.
void vertex(){
	vec3 rel = mod(MODEL_MATRIX[3].xyz+drift-CAMERA_POSITION_WORLD+vec3(34.),68.)-34.;
	vec3 mid = (VIEW_MATRIX*vec4(rel,0.)).xyz;
	vec2 velocity = (VIEW_MATRIX*vec4(streak,0.)).xy;
	vec2 tangent = normalize(velocity+vec2(.0001));
	vec2 across = vec2(tangent.y,-tangent.x);
	float range_m = length(rel);
	fade = smoothstep(2.7,7.,range_m)*(1.-smoothstep(19.,33.9,range_m));
	float diameter = width*(.8+INSTANCE_CUSTOM.r*.47);
	vec3 shift = vec3(diameter*across*VERTEX.x+(diameter+length(velocity))*tangent*VERTEX.y,0.);
	POSITION = PROJECTION_MATRIX*vec4(mid+shift,1.);
}

void fragment(){
	float halo = 1.-smoothstep(.0,.5,length(UV-.5));
	ALBEDO=tint;
	ALPHA=halo*fade*density;
}
