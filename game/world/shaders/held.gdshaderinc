// 내 손에 든 것(총, 팔, 수류탄, 장식)이 함께 쓰는 것 두 가지.
// - HELD_DEPTH: vertex()에서 Z_CLIP_SCALE에 넣는다. 깊이만 눈앞으로 눌러, 벽에 붙어 서도 긴 총열이 벽 속에 묻히지
//   않는다. 손에 든 것끼리의 앞뒤는 그대로다. 셰이더를 쓰지 않는 것은 game/weapons/held_depth.gd가 맞춘다.
// - studio(): 쇠가 비추는 것. 하늘을 그대로 비추면 윗면이 남색이 되므로, 사진관의 등 두 개와 어두운 바닥으로 바꾼다.

const float HELD_DEPTH = 0.2;

// 등의 가장자리가 번지는 폭은 거칠기를 따른다.
float studio_lamp(vec3 way, vec3 toward, float narrow, float soft) {
	return smoothstep(narrow - soft, narrow + soft, dot(way, toward));
}

// way는 비춘 방향(눈 기준, 길이 1), turn은 보는 쪽을 월드에서 잰 각의 (cos, sin). 선형의 빛.
// 등은 눈을 따라다니고(어디서나 모양이 읽힌다), 옆의 창빛만 돌아설 때 미끄러진다.
vec3 studio(vec3 way, vec2 turn, float rough) {
	float soft = mix(0.05, 0.75, rough);
	float up = way.y * 0.5 + 0.5;
	vec3 light = mix(vec3(0.05, 0.047, 0.044), vec3(0.26, 0.265, 0.28), up * up);
	light += vec3(4.6, 4.5, 4.3) * studio_lamp(way, vec3(-0.36, 0.82, 0.445), 0.86, soft * 0.42);
	vec2 side = normalize(way.xz + vec2(0.0001));
	float window = 0.5 + 0.5 * (side.x * turn.x - side.y * turn.y);
	light += vec3(1.1, 1.2, 1.32) * smoothstep(0.55 - soft * 0.5, 0.9 + soft * 0.3, window)
		* (1.0 - smoothstep(0.1, 0.55 + soft * 0.4, abs(way.y - 0.12)));
	return light;
}
