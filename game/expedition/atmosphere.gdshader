shader_type sky;
// Keep the selected sector's HDR sun azimuth and cloud shapes. The
// transition through civil twilight also drives the reflected sky.
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float source_azimuth;
uniform float gain;
uniform vec3 solar;
uniform float front;
uniform vec3 mist;

float star_cell(vec3 p) {
	vec3 id = floor(p);
	vec3 r = fract(id * vec3(.1031,.11369,.13787));
	r += dot(r,r.yzx+19.83);
	float seed = fract((r.x+r.y)*r.z);
	float point = 1.-smoothstep(.035,.178,length(fract(p)-.5));
	return point * smoothstep(.971,.998,seed);
}

void sky() {
	vec3 dir = EYEDIR;
	vec2 az = normalize(solar.xz+vec2(.000001));
	float da = atan(az.x*dir.z-az.y*dir.x, dot(az,dir.xz));
	vec2 uv = vec2(source_azimuth + da/TAU,min(.5,SKY_COORDS.y));
	vec3 scan = min(texture(panorama,uv).rgb*gain,vec3(6.2,5.8,5.6));
	float day = smoothstep(-.23,.18,solar.y);
	float edge = (1.-smoothstep(.0,.43,abs(solar.y)));
	float up = clamp(dir.y,0.,1.);
	float horizon = pow(1.-up,8.);
	float mu = max(0.,dot(dir,solar));
	float lunar = max(0.,-dot(dir,solar));
	vec3 hue = mix(vec3(.94,.98,1.),vec3(1.078,.704,.54),edge);
	vec3 sunlit = scan*hue;
	sunlit *= mix(vec3(1.),vec3(1.79,.74,.39),edge*pow(mu,3.2)*(.36+.64*horizon));
	vec3 moonlit = pow(scan+.001,vec3(.57))*vec3(.028,.061,.139);
	moonlit += vec3(.008,.013,.029)+vec3(.14,.244,.48)*pow(lunar,85.);
	vec3 tone = mix(moonlit,sunlit,day);
	vec3 haze = mix(vec3(.107,.176,.256),mix(vec3(1.49,1.76,1.84),vec3(1.6,.73,.46),edge),day);
	tone = mix(tone,haze,horizon*(.28+.27*edge));
	float veil = front*(.34+.5*horizon);
	tone = mix(tone,mist*(.17+1.22*day)*(.46+.47*horizon+.12*length(scan)),veil);
	tone += vec3(1.,.71,.44)*(pow(mu,108.)*.67+edge*pow(mu,14.)*.81)*day;
	if (!AT_CUBEMAP_PASS) {
		float stars = star_cell(dir*232.3) + star_cell(dir*361.7 + vec3(13.3,.7,7.1))*.79;
		float glimmer = stars * smoothstep(.02,.41,up) * (1.-day)*(1.-front);
		tone += vec3(.82,.91,1.)*glimmer*3.;
		tone += vec3(1.,.84,.64)*smoothstep(.99994,.99999,mu)*15.*day*(1.-veil);
		tone += vec3(.71,.83,1.)*smoothstep(.999924,.99996,lunar)*3.6*(1.-day)*(1.-veil);
	}
	COLOR=tone;
}
