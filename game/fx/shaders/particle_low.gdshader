shader_type spatial;
// 저사양의 효과 조각(particle.gdshaderinc): 화면의 깊이를 읽지 않는다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform, fog_disabled;

#include "res://game/fx/shaders/particle.gdshaderinc"
