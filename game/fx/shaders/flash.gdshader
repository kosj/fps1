shader_type spatial;
// 총구 화염. 총구를 마주 보는 별 한 장과 총열 방향의 불길 두 장으로 된 메시에 입힌다(effects.gd).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/fx/shaders/fx_common.gdshaderinc"

void fragment() {
	vec4 drawn = fx_color(texture(atlas, UV), vec3(0.5), 1.0, 1.25);
	ALBEDO = drawn.rgb;
	ALPHA = drawn.a;
}
