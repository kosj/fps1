shader_type spatial;
// 연막탄의 연기(smoke.gdshaderinc).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#define SOFT_EDGE
#include "res://game/fx/shaders/smoke.gdshaderinc"
