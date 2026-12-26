shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, world_vertex_coords;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform int region;
uniform bool economy;
uniform float power;
uniform float impulse;
uniform float sim_time;
uniform float after;
uniform vec3 inbound;
varying vec4 stage;

void vertex(){
	float seed = INSTANCE_CUSTOM.r;
	float force = INSTANCE_CUSTOM.g;
	float mode = INSTANCE_CUSTOM.b;
	float kind = mod(mode, 3.);
	float t = max(0., (mode < 3. ? sim_time : after) - INSTANCE_CUSTOM.a);
	bool chip = mode > 5.5;
	float m = chip ? .28 : 1.;
	float k = fract(seed * 64.92);
	float j = fract(seed * 113.62);
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 outwards = MODEL_MATRIX[0].xyz;
	vec3 tangent = MODEL_MATRIX[2].xyz;
	vec3 up = vec3(0.,1.,0.);
	vec2 q = UV * 2. - 1.;
	vec3 offset;
	float drag = region == 0 ? 4.9 : (region == 1 ? 5.6 : 4.1);
	float expansion = 1. - exp(-t * drag);
	float gain = (.79 + .21 * impulse) * force * m;
	float momentum = (mode < 3. ? 8.6 : 3.3) * power;
	float alpha = smoothstep(.0,.019,t);
	float rise = region == 0 ? 11. : (region == 1 ? 4.6 : 7.5);
	if (kind < .5) {
		// Curved thin sheets, pinned to a travelling foot on the surface.
		// Their tips inherit more momentum than entrained water at the foot.
		float h = 1. - UV.y;
		float speed = 11. + 10.*seed;
		float radius = speed * expansion * gain;
		float shear = (mode < 3. ? 1. : .51) * expansion;
		float reach = radius * (.34 + .66 * h + .12*sin(h*3.14));
		float lift = rise * (1.08 + .64*k) * expansion * gain;
		float fall = min(1., 3.9 * t*t/max(.01,lift));
		float width = (.34 + expansion * (2.3 + j*2.2)) * (.84 + .29*h) * m;
		offset = outwards * reach + tangent * q.x * width;
		offset += up * (h * lift * (1. - fall) + .016);
		offset += inbound * shear * momentum * m * (.31 + .69*h);
		alpha *= (1. - fall) * (1. - smoothstep(.34,1.05 + k*.24,t));
	} else if (kind < 1.5) {
		// Drift and expansion of the finer cloud beyond the heavy front.
		float radius = expansion * (14. + k*10.) * gain;
		float height = rise * expansion * (.27 + seed*.68) * gain;
		float size = (.65 + (4.1 + 4.*j) * expansion) * m;
		offset = outwards * radius + inbound * momentum * expansion * m + up * height;
		// Stream-wise shear breaks each puff into a layer rather than a disc.
		vec3 sx = INV_VIEW_MATRIX[0].xyz;
		vec3 sy = INV_VIEW_MATRIX[1].xyz;
		vec3 drift = outwards + .52*inbound + up * (.18 + .54*seed);
		vec2 axis = normalize(vec2(dot(drift,sx),dot(drift,sy)) + vec2(.0001));
		vec2 bend = axis * (q.x * 1.29 + .26*q.y) + vec2(-axis.y,axis.x) * q.y * (.52 + .32*j);
		offset += (sx*bend.x + sy*bend.y) * size;
		alpha *= (1.-smoothstep(.36,1.29 + .98*k,t)) * (region == 1 ? .33 : .245);
	} else {
		// Drag decelerates droplets faster than gravel; snow clumps fall
		// somewhere in between. Align each fleck with its projected velocity.
		float loss = region == 0 ? 3.7 : (region == 1 ? 2.15 : 3.04);
		float integrated = (1. - exp(-loss*t)) / loss;
		vec3 v = (outwards * (21.+99.*j) + inbound*momentum*4.6 + up*rise*(1.2 + k*5.4))*gain;
		offset = v * integrated - up * 6.4 * t*t;
		vec3 motion = v*exp(-loss*t) - up*12.8*t;
		vec3 x = INV_VIEW_MATRIX[0].xyz;
		vec3 y = INV_VIEW_MATRIX[1].xyz;
		vec2 dir = normalize(vec2(dot(motion,x), dot(motion,y)) + vec2(.0001));
		float scale = (.37 + seed*.86) * sqrt(m);
		float width = region == 0 ? .026 : (region == 1 ? .097 : .064);
		float length_m = width * 1.31 + min(region == 0 ? .29 : .14,length(motion)*.0046);
		vec2 uv = (dir * q.y * length_m + vec2(-dir.y,dir.x) * q.x * width) * scale;
		alpha *= smoothstep(-.01,.12,offset.y) * (1.-smoothstep(.4,1.3 + seed*.42,t));
		offset += x*uv.x + y*uv.y;
	}
	if (chip) { alpha *= 1.-smoothstep(.26,.91,t); }
	stage = vec4(t,alpha,seed,kind);
	VERTEX = origin + (alpha > .003 ? offset : vec3(0.));
}

void fragment(){
	vec2 q = UV*2. - 1.;
	float t = stage.x;
	float opacity = stage.y * smoothstep(1.5,5.7,length(VERTEX));
	float seed = stage.z;
	float kind = stage.w;
	vec3 base = region == 0 ? vec3(.16,.42,.55) : (region == 1 ? vec3(.30,.11,.037) : vec3(.30,.44,.62));
	vec3 lit = region == 0 ? vec3(1.02,1.27,1.41) : (region == 1 ? vec3(.86,.44,.19) : vec3(1.14,1.31,1.54));
	vec3 color;
	if (kind > 1.5) {
		float mask = region == 0 ? dot(q,q) : max(abs(q.y),abs(q.x+.27*q.y)) + abs(q.x-.22*q.y)*.32;
		opacity *= 1. - smoothstep(.57,.98,mask);
		float shade = .38 + .53*seed + .34*step(.03,q.x - .52*q.y);
		color = (region == 1 ? base*.57 : lit) * shade;
	} else {
		float h = 1. - UV.y;
		vec2 p = UV*vec2(.82,.64) + seed*11.2;
		float a = texture(field,p + vec2(t*.14, t*.5)).r;
		float b = texture(field,p.yx*3.74 + vec2(a*.63,-.26*t)).r;
		float grain = texture(field, p * vec2(22.,17.) + t*.86).r;
		float salt = economy ? grain : texture(field, p.yx * vec2(81.,91.) - t*.72).r;
		float noise = .45*a + .32*b + .17*grain + .06*salt;
		float density = smoothstep(.28,.68,noise + .035);
		float edges = 1. - smoothstep(.69,.99,max(abs(q.x),abs(q.y)));
		vec2 shape = q + vec2(.97*a + .64*b - .805, .9*b - .76*a - .07);
		float rim = exp(-2.44*dot(shape,shape)) * edges;
		float flecks = smoothstep(.55,.77,salt + .26*(grain-.5));
		if (kind < .5) {
			// Tear out streaks at the tips of the jet and leave the point
			// of contact open enough to see the shearing airframe.
			float wick = abs(q.x + (a-.5)*.78 + (grain-.5)*.43);
			float tips = h + (noise-.51)*1.31;
			rim = (1. - smoothstep(.09,.94,wick)) * (1. - smoothstep(.35,.98,tips));
			rim *= smoothstep(.06,.31,h) * edges;
			opacity *= region == 0 ? .48 : .39;
			density *= .37 + .66 * smoothstep(.25,.73,grain);
		}
		float detail = .46 + .47 * smoothstep(.29,.67,b) + .74 * flecks;
		color = mix(base,lit,clamp(.09 + .37*h + .21*density + .23*grain + .24*flecks,0.,1.));
		opacity *= rim * (.12 + density) * detail * mix(.64,1.,smoothstep(.0,.08,after));
	}
	ALBEDO = color;
	ALPHA = clamp(opacity,0.,.92);
}
