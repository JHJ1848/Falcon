shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Share the hangar's closed proxy, exit ray and opaque depth clipping.
// This also works with the free camera physically inside the plume.
#include "res://menu/hangar/engine_trace.gdshaderinc"
#include "res://propulsion/flight_column.gdshaderinc"
