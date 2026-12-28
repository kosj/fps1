// 효과 셰이더가 함께 쓰는 것: 효과 그림(fx_atlas.png)의 칸 찾기와 불꽃 색.
// 채널: R 물체의 밝기(가리는 정도를 곱해 둔 값), G 열, A 가리는 정도 (tools/asset_pipeline/make_fx_atlas.py).

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
// 지금 시각(초). 효과 하나하나는 태어난 시각만 갖고 있고 모습은 여기서 계산한다.
uniform float now = 0.0;
// 그 맵의 공기 중 물체가 받는 밝기(연기와 먼지의 색). world_light.gd가 채운다.
global uniform vec3 air_light;

const float CELLS = 8.0;

// 칸 번호와 칸 안의 자리(0~1)로 그림 좌표를 만든다. span은 칸을 몇 개 이어 쓰는지(1 또는 2).
vec2 cell_uv(float cell, vec2 at, float span) {
	float column = mod(cell, CELLS);
	return (vec2(column, floor(cell / CELLS)) + clamp(at, 0.01, 0.99) * span) / CELLS;
}

// 열(0~1)에 따른 불꽃 색: 어두운 빨강, 주황, 노랑, 흰색.
// 뒤에 연기가 없는 불꽃(soot 0)은 가장자리도 밝은 주황이라, 밝은 벽 앞에서 검은 테가 생기지 않는다.
vec3 fire_color(float heat, float soot) {
	vec3 edge = mix(vec3(1.0, 0.42, 0.1), vec3(0.42, 0.07, 0.02), soot);
	vec3 color = mix(edge, vec3(1.05, 0.42, 0.08), smoothstep(0.05, 0.4, heat));
	color = mix(color, vec3(1.35, 1.0, 0.45), smoothstep(0.35, 0.75, heat));
	return mix(color, vec3(1.8, 1.7, 1.45), smoothstep(0.7, 1.0, heat));
}

// 섬광탄의 빛: 하얀 속에서 푸르스름한 둘레로 천천히 식는다. 넓은 흰 원판으로 뭉개지지 않는다.
vec3 flash_color(float heat) {
	return mix(vec3(0.36, 0.55, 1.0), vec3(1.7, 1.75, 1.8), smoothstep(0.12, 0.7, heat));
}

// 그림 한 점을 색과 가림으로. tint 물체 색, glow 열의 세기(음수면 흰 섬광).
vec4 fx_color(vec4 texel, vec3 tint, float opacity, float glow) {
	float hot = clamp(texel.g * abs(glow), 0.0, 1.0);
	float flame = glow < 0.0 ? smoothstep(0.0, 0.8, hot) : smoothstep(0.03, 0.4, hot);
	float cover = clamp(max(texel.a, flame), 0.0, 1.0);
	vec3 body = tint * air_light * (texel.r / max(texel.a, 0.02));
	vec3 bright = glow < 0.0 ? flash_color(hot) : fire_color(hot, smoothstep(0.1, 0.6, texel.a - texel.g));
	vec3 color = mix(body, bright, flame);
	if (!OUTPUT_IS_SRGB) {
		color = pow(color, vec3(2.2));
	}
	return vec4(color, cover * opacity);
}
