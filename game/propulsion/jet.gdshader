shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,cull_back,shadows_disabled;
uniform float clock;
uniform float burn;
varying vec3 local;
void vertex(){
 local=VERTEX;
 float k=clamp(local.y*.25+.5,0.,1.);
 VERTEX.xz*=1.+.115*sin(29.*k+clock*2.)+.13*k;
}
void fragment(){
 float u=clamp(local.y*.25+.5,0.,1.);
 float a=atan(local.x,local.z);
 float ripple=.5+.5*sin(32.*u-9.*clock+sin(a*8.+clock*4.)*.8);
 float cell=pow(.5+.5*cos(35.*u-1.1+sin(27.*a+clock*8.)*.28),4.);
 float wisps=.76+.11*sin(26.*a+4.*clock+41.*u)+.13*sin(77.*a+8.*clock-u*66.);
 float edge=pow(abs(dot(VIEW,NORMAL)),1.3);
 ALBEDO=mix(vec3(.71,.56,.37),vec3(.31,.42,.72),smoothstep(.0,.49,u));
 ALPHA=burn*wisps*(.19+.1*ripple+.26*cell)*edge*pow(1.-u,1.5);
}
