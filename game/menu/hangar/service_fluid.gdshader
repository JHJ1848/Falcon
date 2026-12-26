shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;
uniform float fill;
uniform float rate;
uniform float clock;
uniform float depth = .125;
uniform float width = .38;
uniform int cells = 1;
uniform float end_z = 2.6;
uniform sampler2D solids : hint_screen_texture, filter_linear, repeat_disable;
varying vec3 rest;
varying float height;
varying vec2 offset_from_baffle;

void vertex() {
	rest = VERTEX;
	// Physical compartments have independent free surfaces. Never interpolate
	// across a plate, even at the last station of the previous reservoir.
	float pitch = (end_z-.82)/float(cells);
	float f = clamp((UV.y-.82)/pitch,0.,float(cells)-.0001);
	float amount = clamp(fill*1.30-.30*floor(f)/float(max(1,cells-1)),0.,1.);
	offset_from_baffle = vec2(UV.x,(fract(f)-.5)*pitch);
	vec2 d = vec2(width,.5*pitch)-abs(offset_from_baffle);
	float meniscus = exp(-max(0.,min(d.x,d.y))*123.);
	float slosh = .0031*sin(UV.y*11.2-clock*5.1)+.0018*cos(rest.x*22.+clock*6.2);
	float angle = .008*rest.x*cos(clock*2.1);
	height = depth*(.04+amount*.95)+rate*(slosh+angle)+.004*meniscus;
	VERTEX.y+=height;
}

void fragment() {
	float pitch = (end_z-.82)/float(cells);
	vec2 d=vec2(width,.5*pitch)-abs(offset_from_baffle);
	float rim = exp(-max(0.,min(d.x,d.y))*62.);
	// Each submerged feeder excites its own short train of dispersing waves.
	vec2 port=offset_from_baffle+vec2(.105,.11*pitch);
	float r=length(port);
	float s=rest.z*15.-clock*6.+3.*sin(rest.x*11.+clock*1.9);
	float wave=sin(r*93.-clock*12.17)*exp(-r*5.21);
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	n*=sign(dot(n,NORMAL));
	vec2 ripple=port*wave/max(.014,r)+.39*vec2(cos(s),sin(s*1.77));
	vec3 bend=mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*vec3(ripple.x,0.,ripple.y);
	NORMAL=normalize(n+bend*.096*rate);
	float nv=clamp(abs(dot(NORMAL,VIEW)),.001,1.);
	float fresnel=.031+.969*pow(1.-nv,4.57);
	float path=height/sqrt(1.-(1.-nv*nv)/2.04);
	vec3 absorption=exp(-path*vec3(2.21,6.94,19.8));
	vec2 refract_uv=SCREEN_UV+vec2(-NORMAL.x,NORMAL.y)*.025*path*(1.-rim);
	vec3 bottom=textureLod(solids,refract_uv,0.).rgb;
	vec3 transmittance=bottom*absorption*(1.-fresnel);
	// Low scattering aviation fuel, retaining an amber cast at depth.
	float focus=pow(max(0.,.56+.31*sin(s)+.18*cos(rest.x*38.-clock*4.5)+.42*wave),3.);
	vec3 scatter=vec3(.187,.069,.009)*(1.-exp(-14.*path));
	ALBEDO=scatter*(.74+.4*focus+.25*rim);
	EMISSION=transmittance*.84+vec3(.35,.141,.011)*(.055+focus*.078*rate+rim*.091);
	ROUGHNESS=.102+.031*rim;
	METALLIC=0.;
	SPECULAR=.48;
	ALPHA=clamp(.63+.6*path+fresnel+.12*rim,.63,.97);
}
