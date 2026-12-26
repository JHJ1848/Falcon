shader_type canvas_item;
render_mode unshaded;

uniform float selected : hint_range(0.,1.) = 0.;
uniform vec2 span = vec2(384.,216.);
uniform vec3 accent : source_color = vec3(.65,.91,1.);

void fragment() {
	vec2 uv = (UV - .5) / (1. + .045 * selected) + .5;
	vec3 scene = texture(TEXTURE, uv).rgb;
	vec2 d = abs((UV - .5)*span) - span*.5 + 22.;
	float sdf = length(max(d,vec2(0.))) + min(max(d.x,d.y),0.) - 22.;
	float aa = max(fwidth(sdf), .65);
	float shade = .05 + .81*smoothstep(.46,1.05,UV.y) + .19*(1.-smoothstep(.0,.42,UV.y));
	scene = mix(scene,vec3(.014,.039,.065),shade);
	scene *= .92 + selected*.08;
	vec3 edge = mix(vec3(.86,.93,1.),accent,selected);
	float rim = smoothstep(-2.7*aa,-.75*aa,sdf);
	scene = mix(scene,edge,(.22+.63*selected)*rim);
	COLOR = vec4(scene, COLOR.a * (1.-smoothstep(-.6*aa,.6*aa,sdf)));
}
