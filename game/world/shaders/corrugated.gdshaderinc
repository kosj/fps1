// 컨테이너의 골판(tools/asset_pipeline/make_container.py와 같은 골: 2.5 m에 아홉 줄, 깊이 36 mm의 사다리꼴).
// 판은 평평한 모델이고, 골의 깊이는 여기서 눈길을 따라 재어 비스듬히 볼 때 골이 서로를 가리게 한다(릴리프).
// 삼각형을 쓰지 않고, 같은 계산을 스텐실(stencil.gdshaderinc)도 써서 글자가 골을 따라 꺾인다.

const float RIBS = 3.6;
const float RIB_DEPTH = 0.036;
const float RIB_OUTER = 0.259;
const float RIB_SLOPE = 0.2446;
const float RIB_INNER = 0.2518;
const int RIB_STEPS = 9;

// 가로 자리 u(m)에서 골이 들어간 깊이(m). 0이면 바깥 면이다.
float rib_depth(float u) {
	float at = fract(u * RIBS);
	float down = clamp((at - RIB_OUTER) / RIB_SLOPE, 0.0, 1.0);
	float up = clamp((at - RIB_OUTER - RIB_SLOPE - RIB_INNER) / RIB_SLOPE, 0.0, 1.0);
	return RIB_DEPTH * (down - up);
}

// 바깥 면의 u에서 눈길(판의 가로, 바깥)을 따라 들어가 골과 만나는 깊이(m).
float rib_hit(float u, float slant) {
	float before = 0.0;
	float layer = RIB_DEPTH / float(RIB_STEPS);
	float deep = 0.0;
	for (int index = 0; index < RIB_STEPS; index++) {
		if (deep >= rib_depth(u - slant * deep)) {
			break;
		}
		before = deep;
		deep += layer;
	}
	for (int index = 0; index < 3; index++) {
		float middle = (before + deep) * 0.5;
		if (middle >= rib_depth(u - slant * middle)) {
			deep = middle;
		} else {
			before = middle;
		}
	}
	return min(deep, RIB_DEPTH);
}

// 골의 다른 면이 해를 가리는 정도(1이면 다 보인다).
float rib_sun(float u, float deep, float slant) {
	float lit = 1.0;
	for (int index = 1; index <= 4; index++) {
		float at = deep * (1.0 - float(index) / 5.0);
		float over = at - rib_depth(u + slant * (deep - at));
		lit = min(lit, 1.0 - smoothstep(0.001, 0.007, over));
	}
	return lit;
}
