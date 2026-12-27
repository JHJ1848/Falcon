shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;

varying flat vec4 fragment_state;
void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 tangent = MODEL_MATRIX[2].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD-center;
	vec3 across = cross(normalize(tangent),to_eye/max(0.0001,length(to_eye)));
	if (dot(across,across)<0.00001) {across=INV_VIEW_MATRIX[0].xyz;}
	vec3 width = normalize(across)*length(MODEL_MATRIX[0].xyz);
	vec2 q = UV*2.0-1.0;
	VERTEX = center+tangent*q.y+width*q.x;
	fragment_state = INSTANCE_CUSTOM;
	fragment_state.g *= smoothstep(2.5,8.0,length(to_eye));
}
void fragment() {
	float age = fragment_state.r;
	float heat = fragment_state.b;
	vec2 q = UV*2.0-1.0;
	float width = mix(0.12,0.55,UV.y);
	float edge = exp(-q.x*q.x/(width*width));
	float stroke = smoothstep(0.0,0.78,UV.y)*(1.0-smoothstep(0.81,1.0,UV.y));
	vec3 ember = mix(vec3(1.48,0.14,0.017),vec3(5.1,1.68,0.269),heat);
	ALBEDO = mix(ember,vec3(6.7,3.3,1.02),heat*stroke*(1.0-age));
	ALPHA = stroke*edge*fragment_state.g;
}
