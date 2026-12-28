// The material thresholds and pigments are linear. Godot's Compatibility
// renderer samples source_color in sRGB and decodes ALBEDO after fragment().
// Keep the mobile and Forward+ paths as identities, including normal maps.
vec3 terrain_scan(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Cubic approximation for the multiple triplanar samples per fragment.
	return c * (c * (c * .305306 + .682171) + .012523);
#else
	return c;
#endif
}

vec3 terrain_albedo(vec3 linear_rgb) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 c = max(linear_rgb, vec3(0.));
	return mix(12.92*c, 1.055*pow(c,vec3(1./2.4))-.055,step(vec3(.0031308),c));
#else
	return linear_rgb;
#endif
}
