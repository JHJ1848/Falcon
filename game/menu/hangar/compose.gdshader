shader_type canvas_item;
render_mode unshaded;
uniform float openness=0.;
// In extreme close-ups the aircraft can span the entire canvas. Fade only
// behind the fixed typography and the bottom controls, leaving the parts sharp.
void fragment(){
	// Integrate the supersampled footprint, including tiny fasteners crossing
	// the output grid. Avoid filtering the surrounding user interface.
	vec2 half_px=.29*max(fwidth(UV),TEXTURE_PIXEL_SIZE);
	vec2 tilt=vec2(half_px.x,-half_px.y);
	vec4 filtered=.25*(texture(TEXTURE,UV+half_px)+texture(TEXTURE,UV-half_px)
		+texture(TEXTURE,UV+tilt)+texture(TEXTURE,UV-tilt));
	vec4 layer=mix(texture(TEXTURE,UV),filtered,.68);
	vec2 p=UV*vec2(1280.,720.);
	float top=1.-smoothstep(72.,161.,p.y);
	float name=(1.-smoothstep(185.,251.,p.y))*(1.-smoothstep(459.,629.,p.x));
	float controls=smoothstep(503.,599.,p.y);
	float side=max(1.-smoothstep(82.,317.,p.x),smoothstep(868.,1100.,p.x));
	float protect=max(max(.91*top,.86*name),max(.81*controls,.86*side));
	protect*=1.-openness;
	layer.rgb*=1.-protect*.78;
	layer.a*=1.-.49*protect;
	COLOR=layer;
}
