shader_type spatial;
// 효과 조각(particle.gdshaderinc). 화면의 깊이를 읽어 바닥과 벽에 닿는 자리를 풀어 그린다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled,
	skip_vertex_transform, fog_disabled;

#define SOFT_EDGE
#include "res://game/fx/shaders/particle.gdshaderinc"
