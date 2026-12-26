shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform int region;
uniform bool economy;
uniform float sim_time;
uniform float after;
uniform float power;
uniform float impulse;

void fragment(){
	float t = sim_time;
	float wave = 1. - exp(-t * 6.8);
	float burst = 1. - exp(-after * 7.);
	vec2 p = UV - vec2(0., wave * 3.1 * power - 2.5);
	vec2 radial = p * vec2(1., .74 / power);
	float radius = 1.1 + (13. + 4. * impulse) * wave + burst * 6.7;
	if (length(radial) > radius * 1.19) { discard; }
	vec2 flow = p / max(1., length(p));
	float ripple = texture(field, UV * vec2(.064,.043) - flow * t * .41).r;
	float detail = texture(field, UV.yx * .29 + vec2(ripple*.42, -t*.33)).r;
	float grain = economy ? detail : texture(field, UV * 1.12 - flow*t).r;
	float noise = .55*ripple + .29*detail + .16*grain;
	float dist = length(radial) + (noise-.5) * (2.1+radius*.17);
	float edge = dist / radius;
	float front = 1. - smoothstep(.014,.21,abs(edge-.84));
	float disturbed = 1. - smoothstep(.35,.93,edge);
	float alpha;
	vec3 color;
	if (region == 0) {
		// A dark rarefaction trough, two broken white crests and aerated
		// patches behind the travelling pressure front.
		float inner = 1. - smoothstep(.008,.105,abs(edge-.63));
		float trough = 1. - smoothstep(.03,.15,abs(edge-.97));
		float foam = smoothstep(.39,.66,noise + .27*(grain-.5) + front*.115);
		float white = clamp(front * (.41 + .67 * foam) + inner*foam*.68 + disturbed*foam*.72,0.,1.);
		color = mix(vec3(.016,.129,.20),vec3(.68,1.02,1.13),white);
		alpha = .31*trough + .71*white + .12*disturbed;
		alpha *= (1. - smoothstep(.36,3.08,t)) * mix(.67,1.,smoothstep(.0,.085,after));
	} else {
		// Broken crust exposes darker compressed material, with a fine
		// line of brighter aggregate banked up against either edge.
		float scrape = abs(p.x + 1.54 * (ripple-.5)) / (2.6 + .22 * abs(p.y) + burst*2.);
		float furrow = (1. - smoothstep(.18,1.22,scrape)) * (1. - smoothstep(.56,1.,edge));
		float scuff = (front*.34 + disturbed*.64) * smoothstep(.23,.67,noise);
		float bank = smoothstep(.44,.83,scrape) * (1. - smoothstep(.86,1.6,scrape)) * disturbed;
		vec3 deep = region == 1 ? vec3(.095,.034,.013) : vec3(.068,.135,.19);
		vec3 fines = region == 1 ? vec3(.73,.37,.146) : vec3(.89,1.12,1.34);
		color = mix(deep, fines, clamp(.19*grain + bank + scuff,0.,1.));
		alpha = (furrow*.72 + bank*.6 + scuff*.67) * (1. - smoothstep(2.3,5.18,t));
	}
	ALBEDO = color;
	ALPHA = clamp(alpha * smoothstep(.0,.027,t),0.,.9);
}
