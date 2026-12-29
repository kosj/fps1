// 내 손에 든 것(총, 팔, 수류탄, 장식)이 함께 쓰는 것 두 가지.
// - HELD_DEPTH: vertex()에서 Z_CLIP_SCALE에 넣는다. 깊이만 눈앞으로 눌러, 벽에 붙어 서도 긴 총열이 벽 속에 묻히지
//   않는다. 손에 든 것끼리의 앞뒤는 그대로다. 셰이더를 쓰지 않는 것은 game/weapons/held_depth.gd가 맞춘다.
// - mirrored(): 쇠가 비추는 것. 엔진이 하늘로 만든 반사는 땅과 지평선이 없고 온통 파래서 쇠가 플라스틱 같다. 하늘,
//   구름, 지평선, 해가 드는 바닥, 둘레의 건물을 그린 그림(tools/asset_pipeline/make_gun_sky.py)을 대신 비춘다.

const float HELD_DEPTH = 0.2;

const float SKY_RANGE = 4.0;
// 거칠기 1에서 읽는 밉맵의 단계(256x128 그림).
const float SKY_BLUR = 5.5;
const float SKY_GAIN = 2.3;
const float SKY_LAMP = 1.6;
const float SKY_BACK = 0.55;

// 거칠기만큼 흐린 둘레의 빛(선형). way는 비춘 방향(월드), eye_way는 같은 것을 눈 기준으로 잰 것.
// 그림은 월드에 붙어 있어 돌아서면 반짝임이 미끄러진다. 눈의 왼쪽 위에는 옅은 등 하나를 늘 둬서, 어디를 보고 서도
// 모양이 읽힌다.
vec3 mirrored(sampler2D sky, vec3 way, vec3 eye_way, float rough) {
	vec2 at = vec2(atan(way.z, way.x) / TAU + 0.5, acos(clamp(way.y, -1.0, 1.0)) / PI);
	vec3 code = textureLod(sky, at, (1.0 - (1.0 - rough) * (1.0 - rough)) * SKY_BLUR).rgb;
	float soft = mix(0.04, 0.42, rough);
	float lamp = smoothstep(0.88 - soft, 0.88 + soft * 0.5, dot(eye_way, vec3(-0.36, 0.82, 0.445)));
	// 눈을 마주 보는 면(권총의 뒤, 가늠자 받침)은 내 등 뒤를 비춘다. 새까맣게 꺼지지 않게 옅은 빛을 준다.
	float back = max(eye_way.z, 0.0);
	return code * code * SKY_RANGE * SKY_GAIN + vec3(SKY_BACK * back * back) + vec3(1.02, 1.0, 0.96) * lamp * SKY_LAMP * (1.0 - 0.5 * rough);
}
