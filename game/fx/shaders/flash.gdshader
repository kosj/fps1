shader_type spatial;
// 총구 화염(game/fx/muzzle_flash.gd, game/weapons/side_glow.gd). 그림에는 열(0~1)만 있고 색은 여기서 정한다.
// 빛이라 뒤를 가리지 않고 더한다. 뜨거운 속만 뒤를 덮어 밝은 하늘 앞에서도 보인다.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
// 내 총의 화염은 총과 함께 깊이를 누른다(game/world/shaders/held.gdshaderinc). 1이면 그대로.
uniform float held = 1.0;

void vertex() {
	Z_CLIP_SCALE = held;
}

void fragment() {
	float heat = texture(sheet, UV).r;
	// 타는 가스의 색: 옅은 가장자리는 푸르고, 식은 자락은 주황, 속은 노란 흰빛이다.
	vec3 color = mix(vec3(0.40, 0.33, 0.52), vec3(1.0, 0.38, 0.09), smoothstep(0.02, 0.14, heat));
	color = mix(color, vec3(1.25, 0.72, 0.26), smoothstep(0.22, 0.52, heat));
	color = mix(color, vec3(1.7, 1.45, 1.05), smoothstep(0.50, 0.86, heat));
	if (!OUTPUT_IS_SRGB) {
		color = pow(color, vec3(2.2));
	}
	float glow = smoothstep(0.015, 0.34, heat);
	// 도는 판을 옆에서 스치듯 볼 때는 옅어진다: 종이처럼 서 있는 판이 보이지 않는다.
	float edge_on = smoothstep(0.16, 0.50, abs(dot(normalize(NORMAL), normalize(VIEW))));
	ALBEDO = color * glow * edge_on;
	ALPHA = smoothstep(0.30, 0.80, heat) * 0.92 * edge_on;
}
