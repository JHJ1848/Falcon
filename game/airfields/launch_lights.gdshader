shader_type spatial;
render_mode unshaded, specular_disabled;
uniform float clock = 0.;
varying vec3 unit;
void vertex(){
	unit=INSTANCE_CUSTOM.rgb;
	float range_m=length((MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz);
	VERTEX.xz*=1.+2.*smoothstep(41.,181.,range_m);
}
void fragment(){
	float supply=smoothstep(unit.x,unit.x+.082,clock*.78);
	float front=fract(clock*1.27-unit.x*2.25);
	float strength=.05+supply*(1.2+4.15*(1.-smoothstep(.0,.26,front)));
	vec3 cold=mix(vec3(.28,.96,.9),vec3(.26,.64,1.),unit.z);
	ALBEDO=mix(cold,vec3(1.,.51,.12),unit.y)*strength;
}
