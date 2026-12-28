shader_type spatial;
// 저사양의 연막탄 연기(smoke.gdshaderinc): 화면의 깊이를 읽지 않는다.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/fx/shaders/smoke.gdshaderinc"
