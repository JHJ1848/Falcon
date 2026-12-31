shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D pages : source_color, filter_linear, repeat_disable;
uniform bool economy;
uniform sampler2D touch_mask : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D touch_normal : hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform float daylight = 1.0;
uniform vec3 light_dir = vec3(.6,.7,-.3);
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec3 ray=normalize(local);
	float incidence=abs(ray.z);
	float fresnel=.032+.968*pow(1.-incidence,5.);
	vec3 data;
	if (economy) {
		data=texture(pages,UV).rgb;
	} else {
		// Sample the inclined pixel footprint of the live, unmipped viewport.
		vec2 dx=dFdx(UV)*.215;
		vec2 dy=dFdy(UV)*.215;
		data=.25*(texture(pages,UV+dx+dy).rgb+texture(pages,UV+dx-dy).rgb
			+texture(pages,UV-dx+dy).rgb+texture(pages,UV-dx-dy).rgb);
	}
	// The panel is recessed under the brow. Only grazing skylight reaches the top.
	float brow=smoothstep(-.02,.33,UV.y);
	float rim=smoothstep(0.,.015,min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y)*.4));
	// Both residue and the microscopic height field stay on the cover glass.
	vec2 grain_uv=UV*vec2(1.69,.677)+vec2(.17,.04);
	float smudge=economy?0.:texture(touch_mask,grain_uv).r;
	vec2 slope=economy?vec2(0.):texture(touch_normal,grain_uv).rg*2.-1.;
	vec3 reflected=reflect(ray,normalize(vec3(slope*.026,1.)));
	float shine=pow(max(0.,dot(reflected,light_dir)),54.);
	float iris=1.-smoothstep(.70,1.,length(UV-.5)*1.53);
	vec3 coat=vec3(.34,.48,.59)*fresnel*(.27+.59*brow+.22*shine)*daylight;
	float window=smoothstep(.14,.78,reflected.y)*(.55+.45*iris);
	coat+=vec3(.65,.76,.89)*daylight*(.009*window+.021*shine)*(.54+smudge*1.8);
	vec3 black=vec3(.003,.005,.006)+coat*(.29+.71*iris);
	data*=1.-smudge*.045;
	ALBEDO=(data*(.47+.56*daylight)*(.8+.2*incidence)+black)*(.6+.4*rim);
}
