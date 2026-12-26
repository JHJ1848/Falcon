shader_type spatial;
render_mode unshaded,cull_disabled,shadows_disabled,fog_disabled;
// Soft falloff from the cool lights of a photographic test bay.
void fragment(){
	vec2 q=SCREEN_UV-vec2(.48,.44);
	float pool=exp(-dot(q*vec2(1.95,3.15),q*vec2(1.95,3.15)));
	float bounce=exp(-54.*pow(abs(q.y-.2),2.))*.24;
	float lamp=exp(-23.*dot(q+vec2(.24,.35),q+vec2(.24,.35)));
	ALBEDO=vec3(.006,.011,.019)+vec3(.024,.043,.068)*pool+vec3(.032,.038,.045)*bounce+vec3(.018,.026,.035)*lamp;
}