shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 span = vec2(100.,60.);
uniform float radius = 22.;
uniform float frost = 3.75;
uniform vec4 tint : source_color = vec4(.066,.1,.14,.5);
uniform float shine = .21;
uniform float hover = 0.;
uniform float edge_strength = 1.;
uniform bool borderless = false;
void fragment(){
	vec2 d = abs((UV-.5)*span) - span*.5 + radius;
	float sd = length(max(d,vec2(0.))) + min(max(d.x,d.y),0.) - radius;
	float aa = clamp(fwidth(sd), .7, 2.0);
	float inner = 1.-smoothstep(-.55*aa,.55*aa,sd);
	float rim = smoothstep(-1.56*aa,-.23*aa,sd);
	vec2 shift = (UV-.5) * SCREEN_PIXEL_SIZE * (1.8+4.*exp(min(sd,0.)*.22));
	vec3 behind = textureLod(screen_tex,SCREEN_UV-shift,frost).rgb;
	float light = (1.-UV.y)*.38 + .32 + .17*pow(abs(UV.x-.5)*2.,4.);
	float luminance=dot(behind,vec3(.213,.715,.072));
	// Preserve the backdrop but stop bright sky from turning the secondary
	// controls into silver buttons as the background camera moves.
	bool active=dot(tint.rgb,vec3(.333))>.4;
	if(!active)behind*=1.-.57*smoothstep(.09,.8,luminance);
	vec3 body = mix(behind,tint.rgb,tint.a);
	body += vec3(.80,.92,1.)*(shine*(.065*(1.-UV.y)+.014)+hover*.043);
	body = mix(body,vec3(.94,.98,1.),clamp(rim*light*(.46+hover*.16)*edge_strength,0.,1.));
	body += smoothstep(-3.,0.,sd)*vec3(.01,.012,.014);
	// Use the same material for an unboxed item and its hover / focus state.
	float response = borderless ? hover * .78 : 1.;
	COLOR=vec4(body,inner*COLOR.a*response);
}
