shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
uniform vec2 attitude;
uniform float daylight=1.;
float band(float edge,float px) {return 1.-smoothstep(.55*px,1.25*px,abs(edge));}
void fragment(){
	vec2 p=(UV-.5)*vec2(1.,1.24);
	float px=max(.008,fwidth(p.x));
	float c=cos(attitude.x),s=sin(attitude.x);
	vec2 q=mat2(vec2(c,s),vec2(-s,c))*p;
	q.y-=clamp(attitude.y*.83,-.32,.32);
	vec3 ground=vec3(.144,.064,.027);
	vec3 sky=vec3(.013,.107,.21);
	vec3 panel=mix(sky,ground,smoothstep(-px,px,q.y));
	float pitch=abs(mod(q.y+.074,.148)-.074);
	float line=max(band(q.y,px),band(pitch,px*.7)*(1.-smoothstep(.086,.105,abs(q.x))));
	panel+=vec3(.71,.85,.88)*line;
	float bar=band(p.y,px)*(1.-smoothstep(.079,.095,abs(abs(p.x)-.134)));
	bar=max(bar,1.-smoothstep(.013,.022+px,length(p)));
	panel=mix(panel,vec3(.97,.7,.17),bar);
	float arc=band(length(p)-.346,px*.5)*step(p.y,-.22);
	float marker=step(abs(p.x),.025)*step(abs(p.y+.316),.033);
	panel+=vec3(.65,.75,.69)*max(arc,marker);
	float sides=1.-smoothstep(.415,.44,abs(p.x));
	float lit=(1.-smoothstep(.37,.39,length(p)))*sides;
	float tape=band(mod(p.y,.066)-.033,px*.65)*step(abs(abs(p.x)-.43),.024)*step(abs(p.y),.368);
	ALBEDO=vec3(.009,.017,.019)+panel*lit+vec3(.30,.45,.43)*tape;
	ALBEDO*=.46+.54*daylight;
}
