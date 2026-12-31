shader_type spatial;
render_mode cull_disabled, fog_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D alloy_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alloy_rough : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D resin_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D resin_rough : repeat_enable, filter_linear_mipmap_anisotropic;
// COLOR_0 encodes swatch and finish. UV0 = 100 mm / tile. UV2.x = baked cavity.
void fragment(){
	float kind=COLOR.a;
	float seal=1.-smoothstep(.12,.21,kind);
	float coat=smoothstep(.20,.24,kind)*(1.-smoothstep(.44,.61,kind));
	float lamp=smoothstep(.94,.965,kind);
	float alloy=smoothstep(.49,.78,kind)*(1.-lamp);
	float glass=step(.5,kind)*(1.-step(.6,kind))*(1.-smoothstep(.12,.24,COLOR.r));
	float cavity=clamp(UV2.x,.25,1.);
	float film=texture(grain,UV*.291).r-.5;
	float wear=texture(grain,UV*1.44).r-.5;
	vec2 brushed=UV*vec2(.55,.93);
	vec2 grained=UV*.68;
	float relief=mix(texture(resin_rough,grained).r,texture(alloy_rough,brushed).r,alloy);
	float rub=clamp(.48+wear*.57+film*.79,0.,1.);
	vec3 enamel=pow(COLOR.rgb,vec3(2.05));
	float occlusion=cavity;
	ALBEDO=enamel*(1.+wear*.17+film*.14+.15*(relief-.57))*mix(.53,1.,occlusion);
	METALLIC=mix(.025,.91,alloy)*(1.-glass);
	ROUGHNESS=clamp(.64 + .15*seal - .29*alloy - coat*.13 + .16*wear + .07*film + .32*(relief-.52) - .09*rub,.23,.93);
	ROUGHNESS=mix(ROUGHNESS,.127,glass);
	NORMAL_MAP=mix(texture(resin_normal,grained).rgb,texture(alloy_normal,brushed).rgb,alloy);
	NORMAL_MAP_DEPTH=mix(.52+.12*seal+.26*coat,.84,alloy)*(1.-glass);
	SPECULAR=.33+alloy*.135+.15*glass;
	AO=occlusion;
	AO_LIGHT_AFFECT=.66;
	EMISSION=lamp*enamel*1.76+enamel*vec3(.194,.214,.24)*occlusion;
}
