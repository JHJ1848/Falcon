shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
#include "res://menu/hangar/engine_trace.gdshaderinc"

uniform sampler2D solid : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D backdrop : source_color, filter_linear, repeat_disable;
uniform float turbulence = 1.;

vec3 background(vec2 uv) {
	vec4 in_scene = textureLod(solid,uv,0.);
	// The hangar is composed behind the transparent 3D texture. Refracting
	// the transparent viewport alone would leave the air outside it inert.
	vec3 hangar = textureLod(backdrop,uv,0.).rgb;
	float vignette = dot(uv-.5,uv-.5)*.2666;
	float lower = smoothstep(.59,1.09,uv.y)*.63;
	float top = .61*(1.-smoothstep(-.07,.27,uv.y));
	float left = (1.-smoothstep(-.1,.72,uv.x))*smoothstep(.5,.82,uv.y)*.31;
	float shade = clamp((top+lower+left+vignette)*1.32+.044,0.,.93);
	hangar = mix(hangar,vec3(.001,.003,.007),shade);
	return mix(hangar,in_scene.rgb,clamp(in_scene.a,0.,1.));
}

void fragment() {
	vec3 dir = normalize(at_exit-origin);
	vec2 interval = trace_interval(dir,SCREEN_UV,INV_PROJECTION_MATRIX);
	if (interval.y<=interval.x || run<.004) discard;
	vec3 first = origin+dir*interval.x;
	vec2 ray = dir.xy/shape;
	float hit = clamp(-dot(ray,first.xy/shape)/max(.00001,dot(ray,ray)),0.,interval.y-interval.x);
	vec3 p = first+dir*hit;
	float f = clamp(p.z/span_z,0.,1.);
	float footprint = aperture*(1.31+f*.63);
	float radial = length(p.xy/shape)/max(.01,footprint);
	float shear = mix(smoothstep(.16,.59,radial),1.,smoothstep(.58,.83,f));
	float mask = shear*(1.-smoothstep(.57,1.,radial))
			*(1.-smoothstep(.55,1.,f))*smoothstep(0.,.095,f);
	if (mask<.004) discard;
	vec2 uv = vec2(p.x+.41*p.y,p.z*.38+p.y*.62)*.447+vec2(noise_seed,-.91*phase);
	vec2 turbulence_uv = vec2(p.y-.54*p.x,p.z*.46-p.x*.43)*.31+vec2(.57,-1.09*phase);
	vec2 bend = vec2(textureLod(field,uv,1.03).r,textureLod(field,turbulence_uv,1.34).r)-.5;
	float strength = run*mask*turbulence;
	vec2 displacement = bend*vec2(.010,.014)*strength;
	ALBEDO = background(clamp(SCREEN_UV+displacement,vec2(.001),vec2(.999)));
	// Vary the refraction vector rather than cutting random holes in the jet.
	ALPHA = min(.253,.208*strength);
}
