shader_type spatial;
render_mode cull_disabled;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;
varying vec3 norm;
varying vec4 coverage;
void vertex() {
    world=VERTEX;
    norm=NORMAL;
    coverage=COLOR;
}
vec3 planar(sampler2D tex,vec3 p,vec3 weights){
    return texture(tex,p.zy).rgb*weights.x+texture(tex,p.xz).rgb*weights.y+texture(tex,p.xy).rgb*weights.z;
}
// Rotate each normal sample into its projection plane before blending.
vec3 rock_gradient(vec3 p,vec3 weights,vec3 n){
    vec2 a=texture(detail,p.zy).rg*2.0-1.0;
    vec2 b=texture(detail,p.xz).rg*2.0-1.0;
    vec2 c=texture(detail,p.xy).rg*2.0-1.0;
    vec3 g=vec3(0.0,a.y,a.x)*weights.x+vec3(b.x,0.0,-b.y)*weights.y+vec3(c.x,c.y,0.0)*weights.z;
    return g-n*dot(n,g);
}
void fragment(){
    vec3 w=normalize(norm);
    vec3 weights=pow(abs(w),vec3(3.0));
    weights/=max(dot(weights,vec3(1.0)),0.0001);
    vec3 q=world*vec3(.049,-.072,.049);
    vec3 stone_a=planar(stone,q,weights);
    vec3 stone_b=planar(stone,q*.226+vec3(.71,.11,.24),weights);
    vec3 sand_a=texture(sand,world.xz*.088).rgb;
    vec3 sand_b=texture(sand,world.xz*.018+vec2(.37,.64)).rgb;
    // Broad, continuous deposits avoid the hard wrap of a repeating sawtooth.
    float strata=world.y+.023*world.z+2.2*sin(world.z*.016)+.88*sin(world.x*.16)+stone_b.r*2.2;
    float seam=.96+.075*sin(strata*.68)+.035*cos(strata*1.87);
    vec3 rockColor=mix(stone_a,stone_b,.395)*mix(vec3(.93,.79,.69),vec3(1.12,1.02,.94),coverage.b)*seam;
    vec3 sandColor=mix(sand_a,sand_b,.46)*vec3(.603,.613,.64);
    float blend=smoothstep(.09,.85,coverage.g+(1.-abs(w.y))*.82+stone_a.r*.41);
    ALBEDO=mix(sandColor,rockColor,blend)*mix(.15,1.,coverage.r);
    float relief=mix(.048,.27,blend)*(1.-smoothstep(50.,270.,length(VERTEX)));
    vec3 b=normalize(w+relief*rock_gradient(q,weights,w));
    NORMAL=normalize((VIEW_MATRIX*vec4(b,0.)).xyz);
    ROUGHNESS=.93;
    SPECULAR=.21;
}
