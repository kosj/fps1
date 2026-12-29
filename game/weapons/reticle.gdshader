// 조준경 유리와 조준점. 조준점은 유리에 그린 점이 아니라 무한히 먼 빛이라, 총이 흔들리거나 눈이 조금
// 비켜나도 화면 한가운데(탄이 가는 곳)에 있고 유리 밖으로 나가면 사라진다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.32, 0.5, 0.56, 0.1);
uniform vec4 reticle : source_color = vec4(1.0, 0.13, 0.07, 1.0);
// 점과 고리의 반지름(시선 기준 각도). 0이면 그리지 않는다.
uniform float dot_deg = 0.14;
uniform float ring_deg = 0.0;
uniform float ring_width_deg = 0.11;
// 조준점의 밝은 속(반지름의 몇 배까지)과 둘레의 가는 어두운 테(각도). 붉은 벽이나 밝은 하늘 앞에서도 보인다.
uniform vec4 core : source_color = vec4(1.0, 0.72, 0.6, 1.0);
const float CORE = 0.5;
const float EDGE_DEG = 0.035;
const float EDGE_DARK = 0.55;
// 깊이를 누르는 정도. 내 총의 유리는 HELD_DEPTH, 남이 든 총의 유리는 1(그대로)이다.
uniform float held = 1.0;

void vertex() {
	Z_CLIP_SCALE = held;
}

void fragment() {
	// VERTEX는 눈 기준 위치다. 화면 한가운데에서 벗어난 각도(도).
	float away = degrees(atan(length(VERTEX.xy), -VERTEX.z));
	float half_pixel = max(fwidth(away), 0.0001) * 0.5;
	// 점과 고리 가운데 가까운 쪽의 가장자리에서 바깥으로 벗어난 각도(안쪽은 음수).
	float outside = 1000.0;
	float inner = 0.0;
	if (dot_deg > 0.0) {
		outside = away - dot_deg;
		inner = 1.0 - smoothstep(-half_pixel, half_pixel, away - dot_deg * CORE);
	}
	if (ring_deg > 0.0) {
		outside = min(outside, abs(away - ring_deg) - ring_width_deg * 0.5);
	}
	float lit = 1.0 - smoothstep(-half_pixel, half_pixel, outside);
	// 테는 한 픽셀보다 가늘어지지 않는다.
	float rim = outside - max(EDGE_DEG, half_pixel * 2.0);
	float dark = EDGE_DARK * (1.0 - smoothstep(-half_pixel, half_pixel, rim));
	ALBEDO = mix(mix(tint.rgb, vec3(0.0), dark), mix(reticle.rgb, core.rgb, inner), lit);
	ALPHA = mix(max(tint.a, dark), 1.0, lit);
}
