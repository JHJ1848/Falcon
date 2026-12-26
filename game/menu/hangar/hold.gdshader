shader_type canvas_item;
render_mode unshaded;
uniform float fill = 0.0;
uniform float lock = -1.0;
uniform float corner = 14.0;
uniform vec2 extent = vec2(282.0,66.0);

void fragment() {
	vec2 p = UV * extent;
	vec2 box = abs(p - extent * .5) + corner - .5 * extent;
	float dist = length(max(box, vec2(0.0))) + min(max(box.x,box.y),0.0) - corner;
	float aa = max(fwidth(dist),.65);
	float edge = smoothstep(-2.25-aa,-2.25+aa,dist);
	float t = lock >= 0.0 ? 1.0 : fill;
	float x = p.x - extent.x*t;
	float band = 1.0-smoothstep(-1.3,.7,x);
	float shine = exp(-abs(x)*.14);
	float d = abs(fract((p.x+p.y*.19)*.043-TIME*(.6+1.5*t))-.5);
	float brush = (1.0-smoothstep(.06,.18,d)) * smoothstep(.0,.4,t);
	float latch = lock<0.0 ? 0.0 : smoothstep(.68,.83,lock)*(1.0-smoothstep(.89,1.,lock));
	vec3 ink = mix(vec3(.13,.72,.89),vec3(.55,.94,1.0),UV.y+shine*.4);
	ink += vec3(.30,.24,.18)*shine + brush*.058;
	ink = mix(ink,vec3(.67,1.,.89),latch);
	float bottom = smoothstep(extent.y-8.,extent.y-6.,p.y);
	float a = .63*band + shine*.29 + .3*bottom + .2*edge;
	COLOR = vec4(ink,clamp(a,0.,.98) * (1.-smoothstep(-aa,aa,dist)) * smoothstep(.0,.035,t));
}
