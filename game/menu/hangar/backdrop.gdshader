shader_type canvas_item;
render_mode unshaded;
// The photographic plate sits far beyond the focal plane. Only decentre
// the horizon when the observer descends into a virtual inspection pit.
uniform float pit=0.;
uniform float blur=0.;
void fragment(){
	vec2 uv=vec2(.5,0.)+(UV-vec2(.5,0.))*(1.-.343*pit);
	vec4 subject=texture(TEXTURE,uv);
	if(blur>.01){
		vec2 radius=blur*TEXTURE_PIXEL_SIZE;
		vec3 aperture=subject.rgb*2.;
		for(int i=0;i<12;i++){
			float a=float(i)*2.399963;
			vec2 offset=vec2(cos(a),sin(a))*sqrt((float(i)+.5)/12.);
			aperture+=texture(TEXTURE,uv+radius*offset).rgb;
		}
		subject.rgb=aperture/14.;
	}
	COLOR=subject;
}
