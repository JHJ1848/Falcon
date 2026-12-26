shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
uniform sampler2D waves : repeat_enable, filter_linear_mipmap;
uniform bool economy;
varying vec2 sea;
void vertex(){
	sea=VERTEX.xz;
}
void fragment(){
	vec2 flow=vec2(.79,-.613);
	vec2 outside=UV2/max(.01,length(UV2));
	float aspect=dot(flow,outside);
	float head=smoothstep(-.12,.88,-aspect);
	float lee=smoothstep(.04,.94,aspect);
	float d=max(0.,UV.x);
	float breadth=UV.y;
	float fade=1.-smoothstep(economy?170.:440.,economy?615.:1170.,length(VERTEX));
	vec2 advect=sea-flow*TIME*.91;
	vec4 roller=texture(waves,sea*.026+vec2(-.023,.017)*TIME);
	vec4 fleck=texture(waves,advect.yx*vec2(-.161,.109)+roller.rg*.058);
	vec4 lace=economy?fleck:texture(waves,advect*.351+vec2(.043,.017)*TIME+fleck.ar*.036);
	// A narrow windward lip and two oblique filaments peeling off the sides.
	float breakup=roller.a*.34+fleck.b*.34+lace.r*.32;
	float across=dot(sea,vec2(flow.y,-flow.x));
	float pulse=sin(dot(sea,flow)*.78-1.55*TIME+roller.a*4.);
	float front=sin(across*1.76+1.21*roller.g+.79*TIME)*.12+roller.r-.5;
	float eff=d/breadth;
	float curl=.135*head+.115*pulse+.42*(breakup-.46)+front*.21;
	float lip=(1.-smoothstep(.07,.54,eff-curl))*(.25+.61*head);
	float foam=lip*smoothstep(.34,.69,breakup+.47*front);
	float eddy=(1.-smoothstep(.17,1.1+lee*1.54,eff))*(.31+.51*lee);
	float filament=abs(sin(4.86*eff+front*2.1-1.02*TIME+.73*across));
	foam+=eddy*smoothstep(.49,.71,breakup+.084*pulse+.04*filament);
	float contact=(1.-smoothstep(.015,.35,eff))*.51;
	float wake=eddy*(.18+.32*fleck.a+.24*filament);
	float alpha=contact+wake+foam;
	vec3 tint=vec3(.002,.015,.024)*contact+vec3(.037,.189,.226)*wake+vec3(.464,.64,.638)*foam;
	ALBEDO=tint/max(alpha,.001);
	NORMAL=normalize((VIEW_MATRIX*vec4((fleck.r-.5)*.69,1.,(fleck.g-.5)*.69,0.)).xyz);
	ROUGHNESS=.79;
	ALPHA=clamp(alpha,0.,.78)*fade*(1.-smoothstep(.92+lee*1.21,1.13+lee*1.54,eff));
}
