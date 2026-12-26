shader_type spatial;
render_mode unshaded, specular_disabled;

// The three colour bands share a single array of physical Fresnel lenses.
// R selects the type, G is the individual amber lens index from bottom to top.
uniform float ball = 3.;
uniform bool wave_off = false;
varying vec2 cell;
void vertex(){
	cell = INSTANCE_CUSTOM.rg;
	float dist = length((MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz);
	VERTEX.xy *= 1.+smoothstep(75.,620.,dist)*1.35;
}
void fragment(){
	vec3 lamp = vec3(.007,.014,.016);
	if (cell.x<.5) {
		lamp = vec3(.046,1.,.477)*4.1;
	} else if (cell.x<1.5) {
		float strength = 1.-smoothstep(.04,.97,abs(cell.y-ball));
		vec3 hue = cell.y<.5 ? vec3(1.,.043,.007) : vec3(1.,.426,.038);
		lamp += hue*7.4*strength;
	} else if (wave_off) {
		lamp = vec3(1.,.015,.002)*(.4+6.6*smoothstep(-.26,.02,sin(TIME*14.)));
	}
	ALBEDO = lamp;
}
