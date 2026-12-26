shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;

// Each slot vents once when the launch piston passes its actual station.
// Age follows the simulation clock so pausing never advances the plume.
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform vec2 wind;
uniform float clock;
varying vec3 parcel;

void vertex() {
	float t = clock - INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
	vec3 anchor = MODEL_MATRIX[3].xyz;
	float life = 1.45+seed*.82;
	float age = clamp(t/life,0.,1.);
	vec2 q = UV*2.-1.;
	float growth = 1.-exp(-age*4.);
	float height = .22 + growth*(.89+.89*seed);
	float width = .49 + growth*(1.7+1.48*seed);
	vec2 drift = age*(.34*wind+vec2(sin(seed*17.)*1.4, .91+seed*.7));
	vec3 offset = (q.x*width)*INV_VIEW_MATRIX[0].xyz +
		(-q.y*height)*INV_VIEW_MATRIX[1].xyz + vec3(drift.x,height*.8+age*1.15,drift.y);
	float strength = smoothstep(.0,.041,age)*(1.-smoothstep(.06,.94,age));
	VERTEX = anchor+(strength>.001 ? offset : vec3(0.));
	parcel = vec3(age,seed,strength);
}
void fragment() {
	vec2 radial = UV*2.-1.;
	vec2 p = UV*.63+vec2(parcel.y,parcel.x*.24);
	vec4 field = texture(wear,p*.61);
	float layer = texture(wear,p*1.24+vec2(field.a*.18,parcel.x*.36)).a;
	float blend = 1.-smoothstep(.07,1.,dot(radial,radial));
	float mist = smoothstep(.18,.79,.48*field.a+.52*layer);
	ALBEDO = vec3(.538,.615,.656);
	ALPHA = parcel.z*mist*blend*.55;
}
