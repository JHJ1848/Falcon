shader_type sky;
// The sun and the luminous patch in the panorama share an azimuth. Clamp
// isolated HDR pixels before the convolution pass so metal doesn't sparkle.
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform vec3 light_dir;
uniform vec3 tint;
uniform vec3 haze;
uniform float source_azimuth;
uniform float gain;
uniform float sunset;
void sky() {
	vec2 az = normalize(light_dir.xz+vec2(.000001));
	float delta = atan(az.x*EYEDIR.z-az.y*EYEDIR.x, dot(az,EYEDIR.xz));
	float up = clamp(EYEDIR.y,0.,1.);
	float mu = clamp(dot(EYEDIR,light_dir),0.,1.);
	float horizon = pow(1.-up,8.);
	vec2 uv = vec2(source_azimuth + delta / TAU, min(.5, SKY_COORDS.y));
	vec3 cloud = texture(panorama,uv).rgb;
	vec3 sky_rgb = min(cloud*gain,vec3(6.2,5.8,5.6))*tint;
	sky_rgb=mix(sky_rgb,sky_rgb*vec3(1.68,.74,.38),sunset*pow(mu,3.2)*(.36+.64*horizon));
	sky_rgb=mix(sky_rgb,haze,horizon*(.24+.16*sunset));
	sky_rgb+=vec3(1.,.74,.5)*(pow(mu,112.)*.6+sunset*pow(mu,12.)*.61);
	sky_rgb+=vec3(1.,.84,.64)*smoothstep(.99994,.99999,mu)*14.;
	COLOR=sky_rgb;
}