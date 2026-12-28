shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform bool line=false;
uniform bool both=false;
varying float fade;

void vertex(){
	vec3 centre=(MODELVIEW_MATRIX*vec4(0.,0.,0.,1.)).xyz;
	float d=length(centre);
	fade=smoothstep(22.,76.,d)*(1.-smoothstep(385.,810.,d));
	if(line){
		// The stroke is camera-facing around the route tangent, including
		// when looking along a horizontal straight at exactly gate height.
		vec3 f=normalize(MODELVIEW_MATRIX[2].xyz);
		vec3 side=cross(f,centre);
		if(length(side)<.5*max(1.,d)) side=MODELVIEW_MATRIX[0].xyz;
		vec3 pos=centre+f*VERTEX.z+normalize(side)*VERTEX.x*(.095+.00155*d);
		POSITION=PROJECTION_MATRIX*vec4(pos,1.);
	}else{
		POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
	}
}

void fragment(){
	float r=line?abs(UV.x*2.-1.):abs(UV.x);
	float px=max(.003,fwidth(line?UV.x*2.:UV.x));
	float w=line?.68:clamp(.025+.42*px,.03,.43);
	float inner=1.-smoothstep(max(0.,w-.52*px),w+.55*px,r);
	float outline=1.-smoothstep(w,w+1.22*px,r);
	ALBEDO=mix(vec3(.019,.046,.056),line?vec3(.50,.79,.82):vec3(.81,.90,.94),inner);
	float opacity=line?(both?.34:.51):.37;
	ALPHA=fade*opacity*max(inner,.46*outline);
}
