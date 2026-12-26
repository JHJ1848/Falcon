shader_type spatial;
// Powder-coat over galvanized plate. The plate, weld and rain scales stay
// fixed in metres whether the part is a ladder rung or an entire tank.
uniform sampler2D finish_map : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 coating : source_color = vec3(.72,.74,.74);
uniform float weathering = 1.;
uniform float metal = .15;
uniform float seam_spacing = 0.;
uniform bool salt_water;
uniform bool economy;
uniform bool lighthouse=false;
varying float height;
varying vec3 pos;
varying vec3 slope;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope=MODEL_NORMAL_MATRIX*NORMAL;
	height=VERTEX.y;
}
void fragment(){
	vec3 n=normalize(slope);
	vec3 w=pow(abs(n),vec3(4.));
	w/=max(dot(w,vec3(1.)),.001);
	vec3 p=pos*vec3(.158,.104,.158);
	float exposure=texture(finish_map,p.zy).r*w.x+texture(finish_map,p.xz).r*w.y+texture(finish_map,p.xy).r*w.z;
	float damp=0.;
	if(salt_water)damp=1.-smoothstep(.2,3.9,pos.y+exposure*12.);
	float oxide=0.;
	float stain=0.;
	if(length(VERTEX)<530. && !economy){
		vec2 uv=vec2(.569*pos.z+.637*pos.x,.034*pos.y+.13);
		float drip=texture(finish_map,uv).r;
		stain=(1.-smoothstep(.007,.034,drip))*(1.-w.y);
		oxide=smoothstep(.043,.12,abs(drip-.023))*(.14+.44*damp)*(1.-w.y);
	}
	float seam=0.;
	if(seam_spacing>0.){
		float joint=pos.y/seam_spacing;
		float width=fwidth(joint);
		seam=(1.-smoothstep(.002,.013+width,abs(fract(joint)-.5)))*(1.-smoothstep(.07,.26,width))*(1.-w.y);
	}
	float variation=.79+.26*smoothstep(.007,.072,exposure)-.20*stain-.24*seam;
	vec3 pigment=coating;
	if(lighthouse){
		float band=1.-smoothstep(.094,.105,abs(height-.037)+(exposure-.03)*.054);
		pigment=mix(pigment,vec3(.306,.064,.036),band);
	}
	vec3 base=pigment*mix(1.,variation,weathering);
	base=mix(base,vec3(.139,.064,.028),oxide*weathering);
	ALBEDO=base*(1.-damp*.46)*(.87+.13*max(0.,n.y));
	ROUGHNESS=clamp(.74+.12*stain-.145*damp-.06*metal,.4,.91);
	METALLIC=metal*(1.-oxide);
	SPECULAR=.245;
}
