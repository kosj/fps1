shader_type spatial;
// 저사양의 연기와 불(volume.gdshaderinc): 화면의 깊이와 흐름을 읽지 않는다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform, fog_disabled;

#define LOW_GRAPHICS
#include "res://game/fx/shaders/volume.gdshaderinc"
