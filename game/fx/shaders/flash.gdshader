shader_type spatial;
// 총구 화염. 총구를 마주 보는 별 한 장과 총열 방향의 불길 두 장으로 된 메시에 입힌다(effects.gd).
// 빛이라 뒤를 가리지 않고 더한다. 뜨거운 속만 뒤를 덮어 밝은 하늘 앞에서도 보인다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/fx/shaders/fx_common.gdshaderinc"

// 내 총의 화염은 총과 함께 깊이를 누른다(game/world/shaders/held.gdshaderinc). 1이면 그대로.
uniform float held = 1.0;

void vertex() {
	Z_CLIP_SCALE = held;
}

void fragment() {
	float heat = clamp(texture(atlas, UV).g * 1.2, 0.0, 1.0);
	vec3 color = fire_color(heat, 0.0);
	if (!OUTPUT_IS_SRGB) {
		color = pow(color, vec3(2.2));
	}
	// 가장자리는 제곱으로 옅어진다: 오려 붙인 별처럼 보이지 않는다.
	float glow = heat * heat * (3.0 - 2.0 * heat);
	ALBEDO = color * glow;
	ALPHA = smoothstep(0.25, 0.85, heat) * 0.9;
}
