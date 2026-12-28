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

void fragment() {
	// VERTEX는 눈 기준 위치다. 화면 한가운데에서 벗어난 각도(도).
	float away = degrees(atan(length(VERTEX.xy), -VERTEX.z));
	float soft = max(fwidth(away), 0.0001);
	float lit = 0.0;
	if (dot_deg > 0.0) {
		lit = 1.0 - smoothstep(dot_deg - soft * 0.5, dot_deg + soft * 0.5, away);
	}
	if (ring_deg > 0.0) {
		float edge = abs(away - ring_deg) - ring_width_deg * 0.5;
		lit = max(lit, 1.0 - smoothstep(-soft * 0.5, soft * 0.5, edge));
	}
	ALBEDO = mix(tint.rgb, reticle.rgb, lit);
	ALPHA = mix(tint.a, 1.0, lit);
}
