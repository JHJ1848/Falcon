shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 dust : source_color;
uniform float clock;
uniform float power;
uniform vec3 wind;
uniform bool fumes;
varying float density;
varying float phase;
void vertex() {
	vec4 info = INSTANCE_CUSTOM;
	vec2 q = UV * 2.0 - 1.0;
	float age = fract(clock * (0.44 + 0.5 * info.g) + info.r);
	vec3 right = MODEL_MATRIX[0].xyz;
	vec3 aft = MODEL_MATRIX[2].xyz;
	vec3 center = MODEL_MATRIX[3].xyz;
	float spread = mix(0.24, 3.8, age);
	float lateral = (info.b - 0.5) * spread * 2.9;
	float start = fumes ? 0.0 : 1.6;
	float y = age * (0.7 + info.g * 2.6) + start * 0.3;
	vec3 p = center + right * lateral + aft*(start+age*(6.0+power*12.0));
	p += vec3(0.0, y, 0.0) + wind * age * age * 0.46;
	float w = (0.41 + age*3.45) * (0.5+info.a);
	float h = (0.37 + age*1.8) * (0.63+info.g);
	VERTEX=p + INV_VIEW_MATRIX[0].xyz*q.x*w - INV_VIEW_MATRIX[1].xyz*q.y*h;
	density=power*smoothstep(0.0,0.12,age)*(1.0-smoothstep(0.2,1.0,age));
	phase=info.b+clock*.075;
}
void fragment(){
	vec2 q=2.0*UV-1.0;
	float mist=texture(noise_tex,UV*.41+vec2(phase,-.82*phase)).r;
	float plume=smoothstep(.22,.78,mist)*(1.0-smoothstep(.09,1.0,dot(q,q)));
	ALBEDO=dust*(.78+mist*.42);
	ALPHA=plume*density*.335;
}
