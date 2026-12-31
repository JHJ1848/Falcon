shader_type spatial;
render_mode unshaded, cull_front, blend_mix, fog_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D avionics : source_color, filter_linear, repeat_disable;
uniform sampler2D surface_grain : repeat_enable, filter_linear_mipmap;
uniform vec3 light_dir;
uniform float daylight;
uniform vec4 pcd; // distance, vertical offset, width, height in meters
varying vec3 point;
varying vec3 shell_normal;
void vertex(){
	point=VERTEX;
	shell_normal=NORMAL;
}
void fragment(){
	// One closed mesh drawn only from the inside. Use its real curvature
	// for view-angle reflectance and for the reflected ray to the display.
	vec3 n=normalize(shell_normal);
	vec3 v=normalize(point);
	float edge=1.-clamp(abs(dot(n,v)),0.,1.);
	float fresnel=.039+.961*pow(edge,5.);
	vec3 bounce=reflect(v,n);
	float t=(-pcd.x-point.z)/(abs(bounce.z)<.001?.001:bounce.z);
	vec3 hit=point+bounce*t;
	vec2 xy=vec2(hit.x/pcd.z+.5,(-hit.y-pcd.y)/pcd.w);
	float inside=step(0.,t)*smoothstep(0.,.085,min(min(xy.x,1.-xy.x),min(xy.y,1.-xy.y)));
	// A recessed, anti-reflective display reflects very weakly, especially by day.
	vec3 lcd=texture(avionics,clamp(xy,vec2(0.),vec2(1.))).rgb*inside*(.16-.09*daylight);
	float heat=pow(max(dot(v,light_dir),0.),24.);
	float scatter=texture(surface_grain,(point.xy+point.z*vec2(.37,.81))*2.8).r;
	float border=smoothstep(.54,.87,abs(v.x)+.14*abs(v.y));
	float lint=smoothstep(.82,.94,scatter)*heat;
	vec3 tint=mix(vec3(.114,.166,.192),vec3(.32,.239,.154),border*.58+edge*.35);
	ALBEDO=tint*(.26+.84*daylight)+vec3(1.,.86,.64)*(heat*.57+lint*.5)+lcd;
	ALPHA=clamp(.009+fresnel*(.25+border*.4)+heat*(.017+.022*scatter)+lint*.055+inside*.016,0.,.11);
}
